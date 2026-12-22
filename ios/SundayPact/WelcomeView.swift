import SwiftUI

/// The first screen: start a group, or join one from an invite.
struct WelcomeView: View {
    enum Step: Hashable { case start, join }
    @Environment(Store.self) private var store
    @State private var step: Step?
    @State private var link = ""
    @State private var found: Invite?
    @State private var name = ""
    @State private var group = ""
    @State private var stake = ""
    @State private var first = Day.upcomingSundays()[0]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack {
                    Text("Sunday Pact").font(.strong(17))
                    Spacer()
                    if step != nil {
                        Button("Back") { step = nil; found = nil; store.invite = nil }.buttonStyle(TextLink(color: .white))
                    }
                }
                .frame(minHeight: 44)
                switch step {
                case nil: intro
                case .start: start
                case .join: join
                }
            }
            .padding(24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .foregroundStyle(.white)
        .background(Color.deep.ignoresSafeArea())
        .animation(.snappy, value: step)
        .task(id: store.invite) {
            guard let code = store.invite else { return }
            step = .join
            found = await store.lookUp(code)
            if found == nil { store.invite = nil }
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 16) {
            YearRing().frame(maxWidth: 300).frame(maxWidth: .infinity).padding(.vertical, 28)
            Text("Keep your resolutions together").font(.title(34))
            Text("Promise something small each week. Every Sunday, your friends find out how it really went.")
                .foregroundStyle(Color.pale)
            Button("Start a group") { step = .start }.buttonStyle(MainButton(onDark: true)).padding(.top, 8)
            Button("I have an invite") { step = .join }.buttonStyle(TextLink(color: .white)).frame(maxWidth: .infinity)
        }
    }

    private var start: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Start a group").font(.title(34))
            Field(label: "Your name", text: $name, limit: 24, onDark: true).textContentType(.givenName)
            Field(label: "Group name", prompt: "The Sunday crew", text: $group, limit: 40, onDark: true)
            Field(label: "If the group misses its target, everyone has to", prompt: "Post a karaoke video", text: $stake, limit: 100, onDark: true)
            VStack(alignment: .leading, spacing: 6) {
                Text("First check-in").font(.strong(14)).foregroundStyle(Color.pale)
                Picker("First check-in", selection: $first) {
                    ForEach(Day.upcomingSundays(), id: \.self) { Text(Day.long($0)).tag($0) }
                }
                .tint(.ink).frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                .background(.white, in: .rect(cornerRadius: 12))
            }
            Button("Start the group") {
                Task {
                    await store.enter("/api/groups", ["name": name.trimmed, "group": group.trimmed, "stake": stake.trimmed,
                                                      "first_sunday": first, "tz": TimeZone.current.identifier])
                }
            }
            .buttonStyle(MainButton(onDark: true)).disabled(name.trimmed.isEmpty || group.trimmed.isEmpty || store.busy)
        }
    }

    @ViewBuilder private var join: some View {
        if let found, let code = store.invite {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: -8) {
                    ForEach(Array(found.names.enumerated()), id: \.offset) { i, who in
                        Avatar(name: who, index: i, size: 44).padding(3).background(Color.deep, in: .circle)
                    }
                }
                Text("Join \(found.group)").font(.title(34))
                Text("\(found.names.formatted()) \(found.names.count == 1 ? "is" : "are") in. Every promise you keep grows a leaf on the group’s tree.")
                    .foregroundStyle(Color.pale)
                Field(label: "Your name", text: $name, limit: 24, onDark: true).textContentType(.givenName)
                Button("Join the group") { Task { await store.enter("/api/join", ["code": code, "name": name.trimmed]) } }
                    .buttonStyle(MainButton(onDark: true)).disabled(name.trimmed.isEmpty || store.busy)
            }
        } else if store.invite != nil {
            ProgressView().tint(.white).frame(maxWidth: .infinity, minHeight: 200)
        } else {
            VStack(alignment: .leading, spacing: 18) {
                Text("Join your friends").font(.title(34))
                Text("Open the invite link on this phone, or paste it here.").foregroundStyle(Color.pale)
                Field(label: "Invite link", text: $link, limit: 300, onDark: true)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                Button("Find the group") { store.open(link: link) }
                    .buttonStyle(MainButton(onDark: true)).disabled(link.trimmed.isEmpty)
            }
        }
    }
}

/// One mark for every week of the year.
struct YearRing: View {
    var body: some View {
        ZStack {
            ForEach(0..<52, id: \.self) { i in
                Capsule().fill(i == 0 ? Color.fresh : .branch).frame(width: 4, height: 28)
                    .offset(y: -132).rotationEffect(.degrees(Double(i) / 52 * 360))
            }
            VStack(spacing: 6) {
                Image(systemName: "leaf.fill").font(.system(size: 52)).foregroundStyle(Color.fresh)
                Text("One check-in each Sunday").foregroundStyle(Color.pale)
            }
        }
        .frame(width: 300, height: 300)
        .accessibilityHidden(true)
    }
}
