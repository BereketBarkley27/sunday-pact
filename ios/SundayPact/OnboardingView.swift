import SwiftUI

/// Getting started, one decision at a time. Everything lives in the store's draft, so closing the app loses nothing.
struct OnboardingView: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var calm

    private var step: Draft.Step {
        let step = store.draft.step
        guard store.signedIn else {
            switch step {
            case .sending: return store.draft.invite == nil ? .group : .join  // the sign-in was lost; trying again finds the same account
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

    var body: some View {
        Group {
            if store.signedIn && store.state == nil && step != .sending {
                LoadingView()
            } else {
                page.id(step).transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white)
        .animation(calm ? nil : .snappy, value: step)
        .task(id: store.draft.invite) { await store.lookUpInvite() }
    }

    @ViewBuilder private var page: some View {
        switch step {
        case .welcome: WelcomePage()
        case .link: LinkPage()
        case .resolution: ResolutionPage()
        case .promise: PromisePage()
        case .group: GroupPage()
        case .join: JoinPage()
        case .sending: SendingPage()
        case .share: SharePage()
        case .remind: RemindPage()
        }
    }
}

/// The frame every step shares: a way back, how far along you are, and the buttons, which stay above the keyboard.
private struct Page<Content: View, Buttons: View>: View {
    let title: String
    var text = ""
    var at: Int?
    var back: Draft.Step?
    var goBack: (() -> Void)?  // instead of `back`, when going back does more
    @ViewBuilder let content: Content
    @ViewBuilder let buttons: Buttons
    @Environment(Store.self) private var store

    private var count: Int { (store.signedIn ? store.canInvite : store.draft.invite == nil) ? 5 : 4 }  // only starters share the invite

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(title).font(.title(32)).accessibilityAddTraits(.isHeader)
                    if !text.isEmpty { Text(text).font(.body(17)).foregroundStyle(Color.muted) }
                }
                content
            }
            .padding(.horizontal, 24).padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .top) { bar }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 4) { buttons }.padding(.horizontal, 24).padding(.vertical, 12).background(.white)
        }
        .background(Color.white)
    }

    private var bar: some View {
        HStack(spacing: 8) {
            if back != nil || goBack != nil {
                Button { if let goBack { goBack() } else if let back { store.draft.step = back } } label: {
                    Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44).contentShape(.rect)
                }
                .foregroundStyle(Color.ink).accessibilityLabel("Back").disabled(store.busy)
            }
            if let at {
                HStack(spacing: 6) {
                    ForEach(1...count, id: \.self) { i in
                        Capsule().fill(i <= at ? Color.leaf : .mist).frame(height: 6)
                    }
                }
                .padding(.leading, back == nil && goBack == nil ? 12 : 0)
                .accessibilityElement(children: .ignore).accessibilityLabel("Step \(at) of \(count)")
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44).padding(.leading, 12).padding(.trailing, 24).background(.white)
    }
}

private struct WelcomePage: View {
    @Environment(Store.self) private var store

    private static let leaves = zip("SMTPJSMTPJSM", [true, true, false, true, true, true, false, true, true, false, true, true])
        .map { Leaf(letter: String($0), kept: $1) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Sunday Pact").font(.strong(17)).foregroundStyle(Color.leaf)
                TreeView(leaves: Self.leaves, bloomed: true, onWhite: true)
                    .frame(maxWidth: 380).frame(maxWidth: .infinity).padding(.vertical, 28).accessibilityHidden(true)
                Text("Keep your resolutions together").font(.title(36)).accessibilityAddTraits(.isHeader)
                Text("Promise something small each week. On Sunday, find out how your friends really did.")
                    .font(.body(17)).foregroundStyle(Color.muted)
            }
            .padding(24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 4) {
                Button("Get started") { store.draft.step = .resolution }.buttonStyle(MainButton())
                Button("I have an invite") { store.draft.step = .link }.buttonStyle(TextLink()).frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 24).padding(.vertical, 12).background(.white)
        }
    }
}

private struct LinkPage: View {
    @Environment(Store.self) private var store
    @State private var link = ""

    var body: some View {
        Page(title: "Join your friends", text: "Open their invite link on this phone, or paste it here.",
             back: store.draft.written ? .group : .welcome) {
            Field(label: "Invite link", text: $link, limit: 300)
                .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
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
             back: store.signedIn ? nil : .welcome, goBack: another ? { store.draft.skipThis() } : nil) {
            Field(label: "My resolution", prompt: "Read more books", text: $store.draft.resolution).submitLabel(.done)
            VStack(alignment: .leading, spacing: 8) {
                Text("Or try one of these").font(.strong(14)).foregroundStyle(Color.muted)
                ForEach(Self.ideas.filter { idea in !store.draft.others.contains { $0.text == idea } }, id: \.self) { idea in
                    Button { store.draft.resolution = idea } label: {
                        HStack(spacing: 12) {
                            LeafShape().fill(store.draft.resolution == idea ? Color.leaf : .pale).frame(width: 14, height: 14)
                            Text(idea).font(.strong(16)).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 16).frame(minHeight: 52).background(Color.mist, in: .rect(cornerRadius: 14)).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(store.draft.resolution == idea ? .isSelected : [])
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

    private var another: Bool { !store.draft.others.isEmpty }

    private var intro: String {
        if another { return store.draft.others.count == 1 ? "This is your second. You can bring up to three." : "This is your third and last." }
        if let found = store.found { return "You’re joining \(found.group). Bring one to three resolutions." }
        return "Start with one. You can bring up to three."
    }
}

private struct PromisePage: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        Page(title: "Now make it small", text: "What can you promise every week, even a busy one?", at: 2, back: .resolution) {
            HStack(spacing: 12) {
                LeafShape().fill(Color.leaf).frame(width: 18, height: 18)
                Text(store.draft.resolution.trimmed).font(.strong(17))
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.mist, in: .rect(cornerRadius: 14))
            Field(label: "Each week I promise", prompt: "Do it once", text: $store.draft.weekly).submitLabel(.done)
            Text("Keep it and a leaf grows on your group’s tree. You can change it any time.")
                .font(.body(15)).foregroundStyle(Color.muted)
            if !store.draft.others.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Also this year").font(.strong(14)).foregroundStyle(Color.muted)
                    ForEach(store.draft.others, id: \.text) { goal in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(goal.text).font(.strong(16))
                                Text(goal.weekly).font(.body(14)).foregroundStyle(Color.muted)
                            }
                            Spacer(minLength: 0)
                            Button { store.draft.others.removeAll { $0 == goal } } label: {
                                Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.muted)
                                    .frame(width: 44, height: 44).contentShape(.rect)
                            }
                            .accessibilityLabel("Remove \(goal.text)")
                        }
                        .padding(.leading, 16).padding(.vertical, 8).background(Color.mist, in: .rect(cornerRadius: 14))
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

private struct GroupPage: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        Page(title: "Start your group", text: "Up to ten friends share one tree.", at: 3, back: .promise) {
            VStack(alignment: .leading, spacing: 18) {
                Field(label: "Your name", text: $store.draft.name, limit: 24).textContentType(.givenName)
                Field(label: "Group name", prompt: "The Sunday crew", text: $store.draft.group, limit: 40)
                Field(label: "If we miss our target, we all have to (optional)", prompt: "Post a karaoke video", text: $store.draft.stake, limit: 100)
                VStack(alignment: .leading, spacing: 6) {
                    Text("First check in").font(.strong(14)).foregroundStyle(Color.muted).accessibilityHidden(true)
                    Menu {
                        Picker("First check in", selection: $store.draft.first) {
                            ForEach(Day.upcomingSundays(), id: \.self) { Text(Day.long($0)).tag($0) }
                        }
                    } label: {
                        HStack {
                            Text(Day.long(store.draft.first)).font(.body(16)).foregroundStyle(Color.ink)
                            Spacer()
                            Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.muted)
                        }
                        .padding(14).frame(minHeight: 50)
                        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.edge) }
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
        Text("By continuing, you agree to the [group rules](\(address("/rules"))) and [privacy policy](\(address("/privacy"))).")
            .font(.body(14)).foregroundStyle(Color.muted).tint(.leaf)
    }

    private func address(_ path: String) -> String { URL(string: path, relativeTo: API.base)?.absoluteString ?? "" }
}

private struct JoinPage: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        Page(title: store.found.map { "Join \($0.group)" } ?? "Join your friends", text: store.found.map(who) ?? "", at: 3, back: .promise) {
            if let found = store.found {
                HStack(spacing: -8) {
                    ForEach(Array(found.names.enumerated()), id: \.offset) { i, name in
                        Avatar(name: name, index: i, size: 44).padding(3).background(.white, in: .circle)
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
                Text("Your resolution didn’t send").font(.title(24))
                Text("You’re in the group, and your words are safe on this phone. \(problem)").foregroundStyle(Color.muted)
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
                         bloomed: false, onWhite: true)
                    .frame(maxWidth: 380).frame(maxWidth: .infinity)
            }
        } buttons: {
            if let url = store.inviteURL, let name = store.state?.group.name {
                ShareLink(item: url, message: Text("Join \(name) on Sunday Pact")) { Text("Share the invite") }.buttonStyle(MainButton())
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
             at: store.canInvite ? 5 : 4, back: store.canInvite ? .share : nil) {
            DatePicker("Sunday reminder time", selection: $time, displayedComponents: .hourAndMinute)
                .datePickerStyle(.wheel).labelsHidden().frame(maxWidth: .infinity)
        } buttons: {
            Button("Remind me at \(time.formatted(date: .omitted, time: .shortened))") {
                asking = true
                Reminder.time = time
                Task {
                    _ = await Reminder.turnOn()  // a no is fine, and Me has the switch
                    store.finishSetup()
                }
            }
            .buttonStyle(MainButton()).disabled(asking)
            Button("Not now") { store.finishSetup() }.buttonStyle(TextLink()).disabled(asking)
        }
    }
}
