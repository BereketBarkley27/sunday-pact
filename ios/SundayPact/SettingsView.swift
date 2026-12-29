import SwiftUI

/// Follow the phone, or stay light or dark.
enum Look: String, CaseIterable {
    case system, light, dark
    var name: String { self == .system ? "Automatic" : rawValue.capitalized }
    var scheme: ColorScheme? { self == .light ? .light : self == .dark ? .dark : nil }
}

struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    @AppStorage("look") private var look = Look.system
    @Environment(\.accessibilityReduceMotion) private var calm
    #if os(macOS)
    @AppStorage("menuBar") private var menuBar = true
    #endif
    @State private var reminding = false
    @State private var remindAt = Reminder.time
    @State private var midweek = Reminder.midweek
    @State private var denied = false
    @State private var leaving = false
    @State private var practicing = Launch.opens("practice")

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Device.isMac ? 20 : 28) {
                Text("Settings").font(.title(24)).accessibilityAddTraits(.isHeader)
                Columns {
                    section("Appearance") {
                        HStack(spacing: 8) {
                            ForEach(Look.allCases, id: \.self) { one in
                                Button(one.name) { look = one }.buttonStyle(ChoiceButton(picked: look == one))
                                    .accessibilityAddTraits(look == one ? .isSelected : [])
                            }
                        }
                        .animation(calm ? nil : .snappy(duration: 0.2), value: look)
                    }
                    section("Reminders") {
                        Toggle("Remind me on Sundays", isOn: Binding(get: { reminding }, set: setReminder)).tint(.leaf)
                        if reminding {
                            DatePicker("Time", selection: $remindAt, displayedComponents: .hourAndMinute)
                                .onChange(of: remindAt) { _, new in Reminder.time = new }
                            Toggle("A nudge on Wednesdays too", isOn: $midweek).tint(.leaf)
                                .onChange(of: midweek) { _, new in Reminder.midweek = new }
                            Text("If you haven’t posted by Monday, you get one more. If you go quiet, so do we.").font(.body(13)).foregroundStyle(Color.muted)
                        }
                    }
                    #if os(macOS)
                    section("On your iPhone too") {
                        Text("Your group, the days you mark and your goal plans stay the same on both. They travel through your own iCloud.").foregroundStyle(Color.muted)
                        Text("Use the same Apple Account on each.").font(.body(13)).foregroundStyle(Color.muted)
                    }
                    #endif
                } aside: {
                #if os(macOS)
                    section("Menu bar") {
                        Toggle("Show New Me in the menu bar", isOn: $menuBar)
                        Text("Mark a day without opening the window.").font(.body(13)).foregroundStyle(Color.muted)
                    }
                #endif
                    section("About") {
                        Button { practicing = true } label: {
                            HStack {
                                Text("How it works")
                                Spacer()
                                Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(Color.muted).accessibilityHidden(true)
                            }
                            .foregroundStyle(Color.ink).frame(minHeight: 32).contentShape(.rect)
                        }
                        #if os(macOS)
                        Button { MacPlace.shared.tour(from: .sidebar) } label: {
                            HStack {
                                Text("Take the tour")
                                Spacer()
                                Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(Color.muted).accessibilityHidden(true)
                            }
                            .foregroundStyle(Color.ink).frame(minHeight: 32).contentShape(.rect)
                        }
                        #endif
                        link("Group rules", "rules.html")
                        link("Privacy", "privacy.html")
                        link("Contact", "rules.html#contact")
                    }
                    Button("Leave group and delete my data") { leaving = true }.buttonStyle(TextLink(color: .muted)).frame(maxWidth: .infinity)
                }
            }
            .padding(Device.isMac ? 28 : 20)
        }
        .background(Color.page)
        .smallTitle()
        .task { reminding = await Reminder.isOn() }
        .cover(isPresented: $practicing) { PracticeWeek(again: true) { practicing = false } }
        .alert("Notifications are off", isPresented: $denied) {
            Button("Open Settings") { if let url = Device.notifications { openURL(url) } }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("Turn them on for New Me, then try again.")
        }
        .confirmationDialog("Leave \(store.state?.group.name ?? "the group")?", isPresented: $leaving, titleVisibility: .visible) {
            Button("Leave and delete my data", role: .destructive) { Task { await store.leave() } }
        } message: {
            Text("This deletes your resolutions, notes and replies. It can’t be undone.")
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.body(13)).foregroundStyle(Color.muted).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 14) { content() }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.card, in: .rect(cornerRadius: Corner.block))
        }
    }

    private func link(_ title: String, _ path: String) -> some View {
        Link(destination: Site.page(path)) {
            HStack {
                Text(title)
                Spacer()
                Image(systemName: "arrow.up.right").font(.system(size: 12)).foregroundStyle(Color.muted)
            }
            .foregroundStyle(Color.ink).frame(minHeight: 32).contentShape(.rect)
        }
    }

    private func setReminder(_ on: Bool) {
        guard on else { reminding = false; return Reminder.turnOff() }
        Task {
            reminding = await Reminder.turnOn()
            denied = !reminding
        }
    }
}
