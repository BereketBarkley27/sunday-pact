import SwiftUI

/// Getting started, one decision at a time. Everything lives in the store's draft, so closing the app loses nothing.
struct OnboardingView: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var calm
    @AppStorage("practiced") private var practiced = false  // has played or skipped the practice week
    @State private var trail: (from: Int, to: Int)?  // the last two places, so pages know which way they came in

    /// How far along this step is. Going back always lands on a smaller number.
    private var place: Int {
        let order = switch step {
        case .welcome: 0
        case .link: store.draft.written ? 5 : 1  // also opens from the group step
        case .resolution: 2
        case .promise: 3
        case .group: 4
        case .join: 6
        case .sending: 7
        case .share: 8
        case .remind: 9
        }
        return order + store.draft.others.count * 10
    }

    private var way: Int {
        guard let trail else { return 0 }
        return place == trail.to ? (trail.to - trail.from).signum() : (place - trail.to).signum()
    }

    private var step: Draft.Step {
        let step = store.draft.step
        guard store.signedIn else {
            switch step {
            case .sending: return store.draft.invite == nil ? .group : .join  // the group was lost; trying again finds the same one
            case .share, .remind: return .welcome
            default: return step
            }
        }
        switch step {
        case .sending, .share, .remind: return step
        case .resolution, .promise: return step
        default:  // signed in from another phone, or the app closed at just the wrong moment
            return store.draft.written ? .sending : store.state?.goals.isEmpty == false ? .remind : .resolution
        }
    }

    /// The practice week comes right before the first thing to write, however they got there.
    private var practicing: Bool {
        !practiced && !store.signedIn && step == .resolution && store.draft.others.isEmpty && store.draft.resolution.isEmpty
    }

    var body: some View {
        Group {
            if store.signedIn && store.state == nil && step != .sending {
                LoadingView()
            } else if practicing {
                PracticeWeek(back: { store.draft.step = store.draft.invite == nil ? .welcome : .link }) { practiced = true }.transition(.opacity)
            } else {
                page.id(step).transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.page)
        .animation(calm ? nil : .snappy, value: step)
        .animation(calm ? nil : .snappy, value: practicing)
        .environment(\.way, way)
        .onAppear { if trail == nil { trail = (place, place) } }
        .onChange(of: place) { old, new in trail = (old, new) }
        .task(id: store.draft.invite) { await store.lookUpInvite() }
    }

    @ViewBuilder private var page: some View {
        switch step {
        case .welcome: WelcomePage()
        case .link: LinkPage()
        case .resolution: ResolutionPage()
        case .promise: PromisePage()
        case .group: StartPage()
        case .join: JoinPage()
        case .sending: SendingPage()
        case .share: SharePage()
        case .remind: RemindPage()
        }
    }
}

/// 1 when the page was reached by going on, -1 by going back, 0 when it is the first one.
private struct WayKey: EnvironmentKey { static let defaultValue = 0 }

private extension EnvironmentValues {
    var way: Int {
        get { self[WayKey.self] }
        set { self[WayKey.self] = newValue }
    }
}

/// The frame every step shares: a way back, how far along you are, and the buttons, which stay above the keyboard.
private struct Page<Content: View, Buttons: View>: View {
    let title: String
    var text = ""
    var at: Int?
    var back: Draft.Step?
    var goBack: (() -> Void)?  // instead of `back`, when going back does more
    var stage: Int?  // how far the plant has grown by this step; no scene without it
    var before: Int?  // and by the step before it
    var friends = 0
    var sun = GrowScene.day
    var share: CGFloat = 0.3  // of the screen, for the scene
    @ViewBuilder let content: Content
    @ViewBuilder let buttons: Buttons
    @Environment(Store.self) private var store
    @Environment(\.way) private var way
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var here = false

    private var count: Int { (store.signedIn ? store.canInvite : store.draft.invite == nil) ? 5 : 4 }  // only starters share the invite

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if let stage {
                    GrowScene(days: stage, from: way > 0 ? before : nil, friends: friends, sun: sun).scenic(share)
                }
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(title).font(.title(25)).accessibilityAddTraits(.isHeader)
                        if !text.isEmpty { Text(text).font(.body(15)).foregroundStyle(Color.muted) }
                    }
                    content
                }
                .padding(.horizontal, 24).padding(.vertical, 16)
                .frame(maxWidth: .infinity, alignment: .leading).column()
                .geometryGroup()  // rows that are still arriving slide along with the page
                .offset(x: here || calm ? 0 : CGFloat(way) * 24)  // the page itself fades
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .top, spacing: 0) { bar }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 4) { buttons }.padding(.horizontal, 24).padding(.vertical, 12).column().background(Color.page)
        }
        .background(Color.page)
        .onAppear { withAnimation(.snappy(duration: 0.4)) { here = true } }
    }

    private var bar: some View {
        HStack(spacing: 8) {
            if back != nil || goBack != nil {
                Button { if let goBack { goBack() } else if let back { store.draft.step = back } } label: {
                    Image(systemName: "chevron.left").font(.system(size: 17, weight: .medium)).frame(width: 44, height: 44).contentShape(.rect)
                }
                .foregroundStyle(Color.ink).accessibilityLabel("Back").disabled(store.busy)
            }
            if let at {
                let reached = here || calm ? at : at - way  // starts where the last page left it
                HStack(spacing: 6) {
                    ForEach(1...count, id: \.self) { i in
                        Rectangle().fill(Color.leaf).scaleEffect(x: i <= reached ? 1 : 0.001, anchor: .leading)
                            .background(Color.card).clipShape(.capsule).frame(height: 6)
                    }
                }
                .padding(.leading, back == nil && goBack == nil ? 12 : 0)
                .accessibilityElement(children: .ignore).accessibilityLabel("Step \(at) of \(count)")
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44).padding(.leading, 12).padding(.trailing, 24).padding(.top, Device.isMac ? 12 : 0).column().background(Color.page)
    }
}

/// The sun comes up, and the plant grows until it flowers.
private struct WelcomePage: View {
    @Environment(Store.self) private var store
    @Environment(\.way) private var way
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var up = false
    @State private var days = -1
    @State private var flowering = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                GrowScene(days: days, flowering: flowering, full: 100, sun: up || calm ? GrowScene.day : CGPoint(x: 0.8, y: -0.1)).scenic(0.68)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Keep your resolutions together").font(.title(28)).accessibilityAddTraits(.isHeader).arrive(4)
                    Text("Promise something small each week. On Sunday, find out how your friends really did.")
                        .foregroundStyle(Color.muted).arrive(6)
                }
                .padding(24).column()
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(alignment: .top) { Color.sky.frame(height: 200).ignoresSafeArea() }  // the sky goes on behind the clock
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 4) {
                Button("Get started") { store.draft.step = .resolution }.buttonStyle(MainButton())
                Button("I have an invite") { store.draft.step = .link }.buttonStyle(TextLink()).frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 24).padding(.vertical, 12).column().background(Color.page)
        }
        .task { await grow() }
    }

    private func grow() async {
        if calm || way < 0 { return (up, days, flowering) = (true, 4, true) }  // seen it already
        up = true
        for next in 0...4 {
            try? await Task.sleep(for: .seconds(next == 0 ? 0.6 : 0.26))
            guard !Task.isCancelled else { return }
            days = next
        }
        try? await Task.sleep(for: .seconds(0.35))
        flowering = true
    }
}

private struct LinkPage: View {
    @Environment(Store.self) private var store
    @State private var link = ""

    var body: some View {
        Page(title: "Join your friends", text: "Open their invite link on this \(Device.name), or paste it here.",
             back: store.draft.written ? .group : .welcome, stage: store.draft.written ? 3 : -1, share: 0.44) {
            Field(label: "Invite link", text: $link, limit: 300)
                .linkField()
        } buttons: {
            Button("Continue") { store.open(link: link) }.buttonStyle(MainButton()).disabled(link.trimmed.isEmpty)
        }
    }
}

private struct ResolutionPage: View {
    @Environment(Store.self) private var store
    private static let ideas = ["Run every week", "Stop scrolling in bed", "Save $1,000", "Finish my novel"]

    var body: some View {
        @Bindable var store = store
        Page(title: another ? "What else this year?" : "What do you want to do this year?", text: intro, at: 1,
             back: store.signedIn ? nil : .welcome, goBack: another ? { store.draft.skipThis() } : nil,
             stage: store.draft.resolution.trimmed.isEmpty ? -1 : 0, before: -1) {
            Field(label: "My resolution", prompt: "Read more books", text: $store.draft.resolution).submitLabel(.done)
            VStack(alignment: .leading, spacing: 8) {
                Text("Or try one of these").font(.body(13)).foregroundStyle(Color.muted)
                ForEach(Array(ideas.enumerated()), id: \.element) { i, idea in
                    let picked = store.draft.resolution == idea
                    Button { store.draft.resolution = idea } label: {
                        HStack(spacing: 12) {
                            LeafShape().fill(picked ? Color.leaf : .pale).frame(width: 14, height: 14).pop(on: picked, by: picked ? 1.35 : 1)
                            Text(idea).font(.body(15)).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 16).frame(minHeight: 52).background(Color.card, in: .rect(cornerRadius: Corner.block)).contentShape(.rect)
                    }
                    .buttonStyle(PressStyle()).arrive(i)
                    .accessibilityAddTraits(picked ? .isSelected : [])
                }
            }
        } buttons: {
            Button("Continue") {
                store.draft.suggest()
                store.draft.step = .promise
            }
            .buttonStyle(MainButton()).disabled(store.draft.resolution.trimmed.isEmpty || store.draft.repeats)
            if another { Button("Skip this one") { store.draft.skipThis() }.buttonStyle(TextLink()) }
        }
    }

    private var ideas: [String] { Self.ideas.filter { idea in !store.draft.others.contains { $0.text == idea } } }

    private var another: Bool { !store.draft.others.isEmpty }

    private var intro: String {
        if another { return "Add as many as you want to keep, up to ten." }
        if let found = store.found { return "You’re joining \(found.group). Bring one resolution, or a few." }
        return "Start with one. You can add the rest after."
    }
}

private struct PromisePage: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        Page(title: "Now make it small", text: "What can you promise every week, even a busy one?", at: 2, back: .resolution,
             stage: store.draft.weekly.trimmed.isEmpty ? 0 : 2, before: 0, share: 0.38) {
            HStack(spacing: 12) {
                LeafShape().fill(Color.leaf).frame(width: 18, height: 18)
                Text(store.draft.resolution.trimmed).font(.strong(15))
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.card, in: .rect(cornerRadius: Corner.block))
            Field(label: "Each week I promise", prompt: "Do it once", text: $store.draft.weekly).submitLabel(.done)
            Text("Keep it and a leaf grows on your group’s tree. You can change it any time.")
                .font(.body(14)).foregroundStyle(Color.muted)
            PrivateToggle(isOn: Binding(get: { store.draft.hidden == true }, set: { store.draft.hidden = $0 }))
            if !store.draft.others.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Also this year").font(.body(13)).foregroundStyle(Color.muted)
                    ForEach(store.draft.others, id: \.text) { goal in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(goal.text).font(.strong(15))
                                Text(goal.weekly).font(.body(13)).foregroundStyle(Color.muted)
                            }
                            Spacer(minLength: 0)
                            Button { store.draft.others.removeAll { $0 == goal } } label: {
                                Image(systemName: "xmark").font(.system(size: 13, weight: .medium)).foregroundStyle(Color.muted)
                                    .frame(width: 44, height: 44).contentShape(.rect)
                            }
                            .accessibilityLabel("Remove \(goal.text)")
                        }
                        .padding(.leading, 16).padding(.vertical, 8).background(Color.card, in: .rect(cornerRadius: Corner.block))
                    }
                }
            }
        } buttons: {
            Button("Continue") { store.draft.step = store.signedIn ? .sending : store.draft.invite == nil ? .group : .join }
                .buttonStyle(MainButton()).disabled(!store.draft.written)
            if store.draft.goals.count < Draft.most {
                Button("Add another resolution") { store.draft.addAnother() }.buttonStyle(TextLink()).disabled(!store.draft.written)
            }
        }
    }
}

private struct StartPage: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        Page(title: "Start your group", text: "Up to ten friends share one tree.", at: 3, back: .promise, stage: 3, before: 2, friends: 2) {
            VStack(alignment: .leading, spacing: 18) {
                Field(label: "Your name", text: $store.draft.name, limit: 24).textContentType(.givenName)
                Field(label: "Group name", prompt: "The Sunday crew", text: $store.draft.group, limit: 40)
                Field(label: "If we miss our target, we all have to (optional)", prompt: "Post a karaoke video", text: $store.draft.stake, limit: 100)
                VStack(alignment: .leading, spacing: 6) {
                    Text("First check in").font(.body(13)).foregroundStyle(Color.muted).accessibilityHidden(true)
                    Menu {
                        Picker("First check in", selection: $store.draft.first) {
                            ForEach(Day.upcomingSundays(), id: \.self) { Text(Day.long($0)).tag($0) }
                        }
                    } label: {
                        HStack {
                            Text(Day.long(store.draft.first)).font(.body(15)).foregroundStyle(Color.ink)
                            Spacer()
                            Image(systemName: "chevron.down").font(.system(size: 13, weight: .medium)).foregroundStyle(Color.muted)
                        }
                        .padding(14).frame(minHeight: 50)
                        .background(Color.well, in: .rect(cornerRadius: Corner.control))
                        .contentShape(.rect)
                    }
                    .accessibilityLabel("First check in, \(Day.long(store.draft.first))")
                }
                Agreement()
            }
        } buttons: {
            Button("Start the group") { Task { await store.enter() } }
                .buttonStyle(MainButton()).disabled(store.draft.name.trimmed.isEmpty || store.draft.group.trimmed.isEmpty || store.busy)
            Button("I have an invite") { store.draft.step = .link }.buttonStyle(TextLink()).disabled(store.busy)
        }
    }
}

private struct Agreement: View {
    var body: some View {
        Text("By continuing, you agree to the [group rules](\(Site.page("rules.html"))) and [privacy policy](\(Site.page("privacy.html"))).")
            .font(.body(13)).foregroundStyle(Color.muted).tint(.leaf)
    }
}

private struct JoinPage: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        Page(title: store.found.map { "Join \($0.group)" } ?? "Join your friends", text: store.found.map(who) ?? "", at: 3, back: .promise,
             stage: 3, before: 2, friends: store.found?.names.count ?? 0) {
            if let found = store.found {
                HStack(spacing: -8) {
                    ForEach(Array(found.names.enumerated()), id: \.offset) { i, name in
                        Avatar(name: name, index: i, size: 44).padding(3).background(Color.page, in: .circle)
                    }
                }
                .padding(.leading, -3)
                Field(label: "Your name", text: $store.draft.name, limit: 24).textContentType(.givenName).submitLabel(.done)
                Agreement()
            } else if let problem = store.inviteError {
                Text(problem).foregroundStyle(Color.muted)
                Button("Try again") { Task { await store.lookUpInvite() } }.buttonStyle(TextLink())
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 120)
            }
        } buttons: {
            Button("Join the group") { Task { await store.enter() } }
                .buttonStyle(MainButton()).disabled(store.found == nil || store.draft.name.trimmed.isEmpty || store.busy)
            Button("Start my own group instead") { store.startOwnGroup() }.buttonStyle(TextLink()).disabled(store.busy)
        }
    }

    private func who(_ invite: Invite) -> String {
        let there = "\(invite.names.formatted()) \(invite.names.count == 1 ? "is" : "are") in."
        return invite.first < Day.today ? there : "\(there) The first check in is \(Day.long(invite.first))."
    }
}

private struct SendingPage: View {
    @Environment(Store.self) private var store

    var body: some View {
        VStack(spacing: 16) {
            if let problem = store.deliveryError {
                Text("Your resolution didn’t send").font(.title(20))
                Text("You’re in the group, and your words are safe on this \(Device.name). \(problem)").foregroundStyle(Color.muted)
                Button("Try again") { Task { await store.deliver() } }.buttonStyle(MainButton())
                Button("Change my resolution") { store.draft.step = .resolution }.buttonStyle(TextLink())
            } else {
                ProgressView()
                Text("Planting your leaf").foregroundStyle(Color.muted)
            }
        }
        .multilineTextAlignment(.center).padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .disabled(store.busy)
        .onAppear { Task { await store.deliver() } }
    }
}

private struct SharePage: View {
    @Environment(Store.self) private var store

    var body: some View {
        Page(title: "Your tree is planted", text: "Invite your friends. Everyone who joins brings their own leaves.", at: 4) {
            if let state = store.state {
                TreeView(leaves: state.members.flatMap { m in (0..<m.goals).map { _ in Leaf(letter: m.name.prefix(1).uppercased(), kept: true) } },
                         bloomed: false)
                    .frame(maxWidth: Device.isMac ? 480 : 380).frame(maxWidth: .infinity)
            }
        } buttons: {
            if let url = store.inviteURL, let name = store.state?.group.name {
                InviteButton(url: url, group: name)
            }
            Button("Continue") { store.draft.step = .remind }.buttonStyle(TextLink())
        }
    }
}

private struct RemindPage: View {
    @Environment(Store.self) private var store
    @State private var time = Reminder.time
    @State private var asking = false

    var body: some View {
        Page(title: "When should we remind you?", text: "A nudge each Sunday to post your week, and one on Monday if you haven’t.",
             at: store.canInvite ? 5 : 4, back: store.canInvite ? .share : nil, stage: 4, before: 3, sun: GrowScene.sun(at: time), share: 0.38) {
            #if os(macOS)
            HStack {
                Text("Every Sunday at")
                Spacer()
                DatePicker("Sunday reminder time", selection: $time, displayedComponents: .hourAndMinute).hourWheel().labelsHidden().controlSize(.large)
            }
            .padding(.horizontal, 16).frame(minHeight: 56).background(Color.card, in: .rect(cornerRadius: Corner.block))
            #else
            DatePicker("Sunday reminder time", selection: $time, displayedComponents: .hourAndMinute)
                .hourWheel().labelsHidden().frame(maxWidth: .infinity)
            #endif
        } buttons: {
            Button("Remind me at \(time.formatted(date: .omitted, time: .shortened))") {
                asking = true
                Reminder.time = time
                Task {
                    _ = await Reminder.turnOn()  // a no is fine, and Settings has the switch
                    store.finishSetup()
                }
            }
            .buttonStyle(MainButton()).disabled(asking)
            Button("Not now") { store.finishSetup() }.buttonStyle(TextLink()).disabled(asking)
        }
    }
}
