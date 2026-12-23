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
    private var api = API(token: Store.savedToken)

    private static var savedToken: String? {
        #if DEBUG  // lets the demo and screenshots sign in with a launch argument: -debugToken <token>
        if let token = UserDefaults.standard.string(forKey: "debugToken") { return token }
        #endif
        return Keychain.read()
    }

    var signedIn: Bool { api.token != nil }
    var canInvite: Bool { state.map { $0.me.creator && !$0.group.full } ?? false }
    var inviteURL: URL? { state.flatMap { URL(string: $0.group.invite, relativeTo: API.base)?.absoluteURL } }

    func load() async {
        guard signedIn else { return }
        do {
            let fresh: PactState = try await api.get("/api/state")
            state = fresh
            WidgetSnapshot.publish(fresh)
            Reminder.follow(fresh)
            loadFailed = false
        } catch let error as APIError where error.status == 401 {
            signOut()
        } catch is CancellationError {
        } catch {
            loadFailed = true  // keep showing what we have; LoadingView explains when there is nothing
        }
    }

    /// Sends one change, then refreshes. Returns whether it was saved.
    @discardableResult
    func change(_ method: String, _ path: String, _ body: [String: Any]? = nil) async -> Bool {
        guard !busy else { return false }
        busy = true
        defer { busy = false }
        do {
            try await api.send(method, path, body)
            await load()
            return true
        } catch {
            show(error)
            if (error as? APIError)?.status == 401 { signOut() } else { await load() }
            return false
        }
    }

    /// Starts a group, or joins the one from the invite, then sends the resolutions.
    func enter() async {
        guard !busy, !signedIn else { return }
        busy = true
        do {
            struct Entered: Decodable { let token: String }
            var body: [String: Any] = ["name": draft.name.trimmed, "key": draft.key]
            if let code = draft.invite {
                body["code"] = code
            } else {
                body.merge(["group": draft.group.trimmed, "stake": draft.stake.trimmed, "first_sunday": draft.first,
                            "tz": TimeZone.current.identifier]) { $1 }
            }
            let answer = try await api.send("POST", draft.invite == nil ? "/api/groups" : "/api/join", body)
            let token = try JSONDecoder().decode(Entered.self, from: answer).token
            Keychain.write(token)
            finishedSetup = false
            state = nil
            draft.step = .sending
            api.token = token
        } catch {
            show(error)
        }
        busy = false
    }

    /// Sends the resolutions. The words stay on the phone until the server has them, and are never sent twice.
    func deliver() async {
        guard signedIn, !busy, draft.written else { return }
        busy = true
        deliveryError = nil
        defer { busy = false }
        do {
            var fresh: PactState = try await api.get("/api/state")
            var room = Draft.most - fresh.goals.count
            for (i, goal) in draft.goals.enumerated() where room > 0 && !fresh.goals.contains(where: { $0.text == goal.text }) {
                do {
                    try await api.send("POST", "/api/goals", ["text": goal.text, "weekly": goal.weekly])
                } catch let error as APIError where error.status == 422 && i < draft.others.count {
                    draft.others[i] = Draft.Goal(text: draft.resolution.trimmed, weekly: draft.weekly.trimmed)
                    (draft.resolution, draft.weekly) = (goal.text, goal.weekly)  // the one to change comes up first
                    throw error
                }
                room -= 1
            }
            fresh = try await api.get("/api/state")
            state = fresh
            Reminder.follow(fresh)
            var next = Draft()
            next.step = canInvite ? .share : .remind
            draft = next
        } catch let error as APIError where error.status == 401 {
            signOut()
        } catch {
            deliveryError = message(for: error)
        }
    }

    func finishSetup() {
        draft = Draft()
        finishedSetup = true
    }

    /// Finds out whose invite this is. A link that doesn't work is forgotten; without a connection it is kept.
    func lookUpInvite() async {
        guard let code = draft.invite else { return found = nil }
        inviteError = nil
        do {
            let invite: Invite = try await api.get("/api/invite/\(code)")
            if draft.invite == code { found = invite }
        } catch let error as APIError where error.status == 404 {
            guard draft.invite == code else { return }
            draft.invite = nil
            found = nil
            if draft.step == .join { draft.step = .link }
            show(error)
        } catch is CancellationError {
        } catch let error as URLError where error.code == .cancelled {
        } catch {
            if draft.invite == code { inviteError = message(for: error) }
        }
    }

    /// Accepts an app link, a web link, or a bare code. Anything already written stays.
    func open(link: String) {
        let code = link.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "/").last ?? ""
        guard !code.isEmpty, code.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }) else {
            return fail("That doesn’t look like an invite link.")
        }
        guard !signedIn else {
            return fail("You’re already in a group. Leave it from the Me tab before joining another.")
        }
        if draft.invite != code { found = nil }
        draft.invite = code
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
        guard let id = state?.me.id else { return }
        busy = true
        defer { busy = false }
        do {
            try await api.send("DELETE", "/api/members/\(id)", nil)
            signOut()
        } catch { show(error) }
    }

    private func signOut() {
        Keychain.write(nil)
        api.token = nil
        state = nil
        finishedSetup = false
        deliveryError = nil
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

    private func show(_ error: Error) {
        fail(message(for: error))
    }

    private func message(for error: Error) -> String {
        error is APIError ? error.localizedDescription : "Check your connection and try again."
    }

    private func fail(_ message: String) {
        errorText = message
        showsError = true
    }
}
