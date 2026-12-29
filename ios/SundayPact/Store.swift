import Foundation
import Observation

@MainActor @Observable
final class Store {
    private(set) var state: PactState?
    private(set) var loadFailed = false
    private(set) var busy = false
    var draft = Draft.load() { didSet { draft.save() } }
    private(set) var found: Invite?  // who sent the invite in the draft
    private(set) var inviteError: String?
    private(set) var deliveryError: String?
    var showsError = false
    private(set) var errorText = ""
    var finishedSetup = UserDefaults.standard.bool(forKey: "finishedSetup") {
        didSet { UserDefaults.standard.set(finishedSetup, forKey: "finishedSetup") }
    }
    private(set) var place: Place? { didSet { if keeps { Kept.place = place } } }
    private var pact: Pact?
    private var checkedBan = false
    private let cloud: any Cloud
    private let keeps: Bool  // a sample group leaves nothing behind on the phone

    init() {
        #if DEBUG
        if let sample = SampleCloud(UserDefaults.standard.string(forKey: "demo")) {
            (cloud, keeps) = (sample, false)
            place = SampleCloud.stages.contains(UserDefaults.standard.string(forKey: "demo") ?? "") ? SampleCloud.place : nil
            return
        }
        #endif
        (cloud, keeps) = (ICloud(), true)
        place = Kept.place
        if let place, let pact = Kept.pact { try? show(pact, place) }  // something to look at while iCloud answers
    }

    var signedIn: Bool { place != nil }
    var canInvite: Bool { state.map { $0.me.creator && !$0.group.full } ?? false }
    var inviteURL: URL? { state?.group.invite.flatMap(URL.init) }
    private(set) var loadProblem = ""

    func load() async {
        guard let place else { return await restore() }
        do {
            try show(try await cloud.load(place), place)
            loadFailed = false
            if !checkedBan {
                checkedBan = true
                if await cloud.banned(place.me) {
                    await leave()
                    fail("You were removed from New Year, New Me for breaking the group rules.")
                }
            }
        } catch let error as PactError where error.kind == .signedOut {
            if pact?.member(place.me)?.left != nil { try? await cloud.leave(place, last: false) }  // someone removed me
            signOut()
            fail(error.message)
        } catch is CancellationError {
        } catch {
            loadProblem = explain(error)
            loadFailed = true  // keep showing what we have; LoadingView explains when there is nothing
        }
    }

    /// On a new phone, picks up the group this person is already in.
    private func restore() async {
        guard let found = try? await cloud.find(), place == nil, !busy else { return }
        place = found
    }

    private func show(_ fresh: Pact, _ place: Place) throws {
        pact = fresh
        let seen = try fresh.state(for: place.me, now: Clock.now)
        state = seen
        if keeps {
            Kept.pact = fresh
            Linked.shared.follow(place.key)
        }
        #if os(macOS)
        guard keeps else { return }  // the sample group stays out of the widgets and reminders
        #endif
        WidgetSnapshot.publish(seen)
        Reminder.follow(seen)
    }

    /// Loads the newest records, makes one change and saves it. If my other phone saved first, it starts over with that.
    private func make(_ change: PactChange) async throws {
        guard let place else { return }
        for attempt in 0... {
            var fresh = try await cloud.load(place)
            try fresh.apply(change, by: place.me, now: Clock.now)
            do {
                try await cloud.save(fresh, in: place)
                return (try? show(fresh, place)) ?? ()  // after leaving there is nothing left to show
            } catch is Conflict where attempt < 3 {}
        }
    }

    /// Makes one change. Returns whether it was saved.
    @discardableResult
    func change(_ change: PactChange) async -> Bool {
        guard !busy else { return false }
        busy = true
        defer { busy = false }
        do {
            try await make(change)
            return true
        } catch {
            fail(explain(error))
            await load()
            return false
        }
    }

    func report(_ who: String, _ reason: String) async -> Bool {
        guard !busy, let place, let pact else { return false }
        busy = true
        defer { busy = false }
        do {
            try await cloud.report(pact.report(on: who, by: place.me, now: Clock.now), reason: reason)
            return true
        } catch {
            fail(explain(error))
            return false
        }
    }

    /// Starts a group, or joins the one from the invite, then sends the resolutions.
    func enter() async {
        guard !busy, !signedIn else { return }
        busy = true
        do {
            let name = draft.name.trimmed, now = Clock.now
            if let key = draft.invite.flatMap(GroupKey.init(link:)) {
                let (there, _) = try await cloud.look(key)
                place = try await cloud.join(there, name: name, now: now)
            } else {
                guard let key = GroupKey(draft.key) else { return busy = false }
                let group = GroupRecord(name: try Pact.kind(draft.group, 40), stake: try Pact.kind(draft.stake, 100, least: 0),
                                        tz: TimeZone.current.identifier, first: draft.first)
                place = try await cloud.start(key, group: group, name: name, now: now)
            }
            finishedSetup = false
            state = nil
            draft.step = .sending
        } catch {
            fail(explain(error))
        }
        busy = false
    }

    /// Sends the resolutions. The words stay on the phone until iCloud has them, and are never sent twice.
    func deliver() async {
        guard signedIn, !busy, draft.written else { return }
        busy = true
        deliveryError = nil
        defer { busy = false }
        do {
            guard let place else { return }
            try show(try await cloud.load(place), place)
            var room = Draft.most - (state?.goals.count ?? 0)
            for (i, goal) in draft.goals.enumerated() where room > 0 && state?.goals.contains(where: { $0.text == goal.text }) != true {
                do {
                    try await make(.addGoal(text: goal.text, weekly: goal.weekly, hidden: goal.hidden == true))
                } catch let error as PactError where error.kind == .badWords && i < draft.others.count {
                    draft.others[i] = Draft.Goal(text: draft.resolution.trimmed, weekly: draft.weekly.trimmed, hidden: draft.hidden)
                    (draft.resolution, draft.weekly, draft.hidden) = (goal.text, goal.weekly, goal.hidden)  // the one to change comes up first
                    throw error
                }
                room -= 1
            }
            var next = Draft()
            next.step = canInvite ? .share : .remind
            draft = next
        } catch let error as PactError where error.kind == .signedOut {
            signOut()
        } catch {
            deliveryError = explain(error)
        }
    }

    func finishSetup() {
        draft = Draft()
        finishedSetup = true
    }

    /// Finds out whose invite this is. A link that doesn't work is forgotten; without a connection it is kept.
    func lookUpInvite() async {
        guard !signedIn, let text = draft.invite, let key = GroupKey(link: text) else { return found = nil }
        inviteError = nil
        do {
            let (place, pact) = try await cloud.look(key)
            guard draft.invite == text else { return }
            if !place.me.isEmpty { return self.place = place }  // already in
            found = Invite(group: pact.group.name, names: pact.crew.map(\.name), first: pact.group.first)
        } catch let error as PactError where error.kind == .badInvite {
            guard draft.invite == text else { return }
            draft.invite = nil
            found = nil
            if draft.step == .join { draft.step = .link }
            fail(error.message)
        } catch is CancellationError {
        } catch {
            if draft.invite == text { inviteError = explain(error) }
        }
    }

    /// Opens an invite link, from the web page or straight from the app. Anything already written stays.
    func open(link: String) {
        guard let key = GroupKey(link: link.trimmed) else { return fail("That doesn’t look like an invite link.") }
        let link = key.link
        guard !signedIn else {
            guard link != state?.group.invite else { return }
            return fail("You’re already in a group. Leave it from Settings before joining another.")
        }
        if draft.invite != link { found = nil }
        draft.invite = link
        switch draft.step {
        case .resolution, .promise: break
        default: draft.step = draft.written ? .join : .resolution
        }
    }

    func startOwnGroup() {
        draft.invite = nil
        found = nil
        draft.step = .group
    }

    func leave() async {
        guard let place, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await make(.remove(place.me))
            try? await cloud.leave(place, last: pact?.crew.isEmpty == true)  // my words are gone already, so this can fail quietly
            signOut()
        } catch { fail(explain(error)) }
    }

    private func signOut() {
        place = nil
        pact = nil
        state = nil
        if keeps {
            Kept.pact = nil
            Linked.shared.erase()
            UserDefaults.standard.removeObject(forKey: DayMarks.place)
            UserDefaults.standard.removeObject(forKey: GoalPlans.place)
        }
        finishedSetup = false
        deliveryError = nil
        checkedBan = false
        var fresh = Draft()  // a resolution that never arrived is worth keeping
        fresh.others = draft.others
        fresh.resolution = draft.resolution
        fresh.weekly = draft.weekly
        fresh.suggested = draft.suggested
        draft = fresh
        WidgetSnapshot.publish(nil)
        Reminder.follow(nil)
        Reminder.turnOff()
    }

    private func fail(_ message: String) {
        errorText = message
        showsError = true
    }
}

/// What this phone remembers between launches: where the group is, and how it last looked.
private enum Kept {
    private struct Copy: Codable {
        let group: GroupRecord
        let members: [MemberRecord]
        let invite: String?
    }

    static var place: Place? {
        get { UserDefaults.standard.data(forKey: "place").flatMap { try? JSONDecoder().decode(Place.self, from: $0) } }
        set { UserDefaults.standard.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "place") }
    }

    private static var file: URL { URL.applicationSupportDirectory.appending(path: "pact.json") }

    static var pact: Pact? {
        get { (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Copy.self, from: $0) }.map { Pact(group: $0.group, members: $0.members, invite: $0.invite) } }
        set {
            guard let pact = newValue else { return (try? FileManager.default.removeItem(at: file)) ?? () }
            try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
            try? JSONEncoder().encode(Copy(group: pact.group, members: pact.members, invite: pact.invite)).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }
}
