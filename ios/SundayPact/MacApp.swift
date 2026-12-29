#if os(macOS)
import SwiftUI

/// Gives the menu bar's window the look picked in Settings. `preferredColorScheme` only reaches ordinary windows.
private struct Appearance: NSViewRepresentable {
    let look: Look

    final class Reader: NSView {
        var picked: NSAppearance? { didSet { window?.appearance = picked } }
        override func viewDidMoveToWindow() { window?.appearance = picked }
    }

    func makeNSView(context: Context) -> Reader { Reader() }
    func updateNSView(_ view: Reader, context: Context) { view.picked = look.scheme.flatMap { NSAppearance(named: $0 == .dark ? .darkAqua : .aqua) } }
}

/// Where I am in the Mac window. The menus and the menu bar change it too.
@MainActor @Observable final class MacPlace {
    static let shared = MacPlace()
    var screen = Screen(rawValue: UserDefaults.standard.string(forKey: "startTab") ?? "") ?? .today
    var practicing = false
    var touring: TourStop?
    var taps = 0  // goes up when the sidebar is clicked, so a screen's own pages close

    func go(_ screen: Screen) {
        (self.screen, taps) = (screen, taps + 1)
        if screen == .tree && touring == nil { FirstTry.did(.tree) }
    }

    /// Starts the tour, or moves it to another stop.
    func tour(from stop: TourStop = TourStop(rawValue: Launch.number("tourStop")) ?? .sidebar) {
        touring = stop
        if screen != stop.screen { go(stop.screen) }
    }
}

struct MacScenes: Scene {
    let store: Store
    @AppStorage("look") private var look = Look.system
    @AppStorage("menuBar") private var menuBar = true
    @AppStorage("checklistHidden") private var checklistHidden = false
    @AppStorage("tried") private var tried = ""
    @Environment(\.openWindow) private var openWindow
    private var place: MacPlace { .shared }
    /// There is a week on screen. Asked when a menu item is picked, since the menus don't hear about it by themselves.
    private var ready: Bool { store.finishedSetup && store.state != nil }

    /// The menus work with the window closed too.
    private func inWindow(_ act: () -> Void) {
        openWindow(id: "main")
        act()
    }

    var body: some Scene {
        Window("New Me", id: "main") {
            RootView()
                .ours()
                .environment(store)
                .preferredColorScheme(look.scheme)
                .tint(.leaf)
                .frame(minWidth: 980, minHeight: 640)
                .background(Color.page)
                .ignoresSafeArea(edges: .top)  // the sidebar goes on behind the window's buttons
                #if DEBUG
                .sheet(isPresented: .constant(Launch.opens("menu"))) { MenuCard().ours().environment(store) }  // for its picture
                #endif
                .onOpenURL { store.open(link: $0.absoluteString) }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1220, height: 800)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { inWindow { place.go(.settings) } }.keyboardShortcut(",")
            }
            CommandGroup(before: .sidebar) {
                ForEach(Array(Screen.allCases.dropLast().enumerated()), id: \.element) { i, screen in
                    Button(screen.name) {
                        inWindow { place.go(screen) }
                        if NSApp.currentEvent?.type == .keyDown { FirstTry.did(.shortcut) }  // the keys, not the menu
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
                }
                Divider()
                Button("Refresh") { Task { await store.load() } }.keyboardShortcut("r")
                Divider()
            }
            CommandGroup(replacing: .help) {
                Button("Take the Tour") { inWindow { if ready { place.tour(from: .sidebar) } } }
                Button("Show the Checklist") {
                    inWindow {
                        guard ready else { return }
                        if !checklistHidden || FirstTry.tried(tried).count == FirstTry.allCases.count { tried = "" }
                        checklistHidden = false
                        place.go(.today)
                    }
                }
                Button("How It Works") { inWindow { place.practicing = true } }
                Link("Group Rules", destination: Site.page("rules.html"))
                Link("Privacy", destination: Site.page("privacy.html"))
            }
        }
        MenuBarExtra("New Me", systemImage: "leaf.fill", isInserted: $menuBar) {
            MenuCard().ours().environment(store).tint(.leaf).background(Appearance(look: look))
        }
        .menuBarExtraStyle(.window)
    }
}

extension Screen {
    var name: String { rawValue.capitalized }
    var icon: String {
        switch self { case .today: "sun.max"; case .tree: "tree"; case .friends: "person.2"; case .you: "leaf"; case .settings: "gearshape" }
    }
}

/// The app in its window: a sidebar, and the screen it picked.
struct MacView: View {
    let state: PactState
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var covered = false
    @State private var showingGroup = false
    @AppStorage("toured") private var toured = false
    private var place: MacPlace { .shared }

    var body: some View {
        @Bindable var place = place
        HStack(spacing: 0) {
            sidebar
            Group {
                switch place.screen {
                case .today: TodayView(state: state, open: { place.go($0) }, covered: $covered)
                case .tree: TreeScreen(state: state, covered: covered)
                case .friends: FriendsView(state: state, openTree: { place.go(.tree) })
                case .you: YouView(state: state, openToday: { place.go(.today) })
                case .settings: SettingsView()
                }
            }
            .id("\(place.screen) \(place.taps)")
            .frame(maxWidth: 1240).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.page)
        }
        .overlay { BadgeCelebration(state: state, held: covered || !toured || place.touring != nil) }
        .tour(state)
        .onChange(of: state.boosts.sent.count) { old, new in if new > old { FirstTry.did(.root) } }
        .cover(isPresented: $place.practicing) { PracticeWeek(again: true) { place.practicing = false } }
        .sheet(isPresented: $showingGroup) { GroupPage() }
        .task {  // the window can stay open for days, so it looks for news and a new day by itself
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(600))
                if !Task.isCancelled { await store.load() }
            }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Screen.allCases, id: \.self) { screen in
                    let on = place.screen == screen
                    Button { place.go(screen) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: screen.icon).font(.system(size: 15)).frame(width: 22)
                            Text(screen.name).font(on ? .strong(14) : .body(14))
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(on ? Color.leaf : .ink)
                        .padding(.horizontal, 10).frame(minHeight: 36)
                        .background(on ? Color.well : .clear, in: .rect(cornerRadius: Corner.control)).contentShape(.rect)
                    }
                    .buttonStyle(PressStyle()).accessibilityAddTraits(on ? .isSelected : [])
                }
                .animation(calm ? nil : .snappy(duration: 0.18), value: place.screen)
            }
            .tourSpot(.sidebar)
            Spacer()
            Divider().overlay(Color.line).padding(.bottom, 10)
            Button { showingGroup = true } label: {
                VStack(alignment: .leading, spacing: 8) {
                    Faces(state: state)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.group.name).font(.strong(14)).lineLimit(2).multilineTextAlignment(.leading)
                        Text(week.owes ? "Your week is ready to post" : week.toSunday).font(.body(13)).foregroundStyle(Color.muted)
                    }
                }
                .padding(.horizontal, 6).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(PressStyle()).accessibilityHint("Shows everyone in the group")
        }
        .padding(.horizontal, 14).padding(.top, 52).padding(.bottom, 18)
        .frame(width: 212).background(Color.card)
    }

    private var week: WeekSoFar { WeekSoFar(state: state, marks: DayMarks(Data())) }
}

/// My week from the menu bar: mark a day, then get back to what I was doing.
struct MenuCard: View {
    @Environment(Store.self) private var store
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var calm
    @AppStorage(DayMarks.place) private var saved = Data()
    @AppStorage(GoalPlans.place) private var plans = Data()

    var body: some View {
        Group {
            if store.finishedSetup, let state = store.state { card(state) } else { empty }
        }
        .frame(width: 330).font(.body(14)).foregroundStyle(Color.ink).background(Color.page)
        .task { await store.load() }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 0) {
            WeekScene(days: 0, flowering: false, height: 130)
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Nothing planted yet").font(.title(17))
                    Text("Set up your group, and your week shows up here.").font(.body(13)).foregroundStyle(Color.muted)
                }
                Button("Open New Me") { open() }.buttonStyle(MainButton())
            }
            .padding(18)
        }
    }

    private func card(_ state: PactState) -> some View {
        let marks = DayMarks(saved), week = WeekSoFar(state: state, marks: marks)
        return VStack(alignment: .leading, spacing: 0) {
            WeekScene(days: week.active, flowering: week.met, height: 130)
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(week.owes ? "How did your week go?" : week.cheer.title).font(.title(17)).accessibilityAddTraits(.isHeader)
                    Text(week.owes ? "Your group is waiting to hear." : week.goals.isEmpty ? week.cheer.text : "\(week.toSunday). Click a day to mark it.").font(.body(13)).foregroundStyle(Color.muted)
                }
                if let sunday = week.marking {
                    let list = VStack(alignment: .leading, spacing: 14) {
                        ForEach(week.goals) { goal in promise(goal, named: week.goals.count > 1 && !goal.hidden, Day.week(ending: sunday), marks, state.today) }
                    }
                    if week.goals.count > 5 { ScrollView { list }.frame(height: 335) } else { list }  // so the card stays on the screen
                }
                if !state.boosts.from.isEmpty {
                    HStack(spacing: 10) {
                        Image(systemName: "heart.fill").font(.system(size: 13)).foregroundStyle(Color.leaf)
                        Text("\(state.boosts.from.formatted()) \(state.boosts.from.count == 1 ? "is" : "are") rooting for you").font(.body(13)).foregroundStyle(Color.muted)
                    }
                }
                Button(week.owes ? "Post my week" : "Open New Me") { open(.today) }.buttonStyle(MainButton())
            }
            .padding(18)
        }
        .animation(calm ? nil : .snappy, value: saved)
    }

    private func promise(_ goal: Goal, named: Bool, _ days: [String], _ marks: DayMarks, _ today: String) -> some View {
        let asks = Asks(goal), small = asks.small(GoalPlans(plans)[goal.id])
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(named ? goal.text : goal.weekly).lineLimit(1).help(goal.weekly)  // several promises can say the same
                Spacer(minLength: 8)
                if !small.isEmpty, days.contains(today), !marks.has(goal.id, today) {
                    Button(small) { mark(goal.id, today, marks) }.font(.body(13)).foregroundStyle(Color.leaf).lineLimit(1)
                        .help(asks.stopping ? "Did this when the urge hit? Mark today." : "On a rough day, your tiny version counts too").accessibilityHint("Marks today")
                }
            }
            HStack(spacing: 0) {
                ForEach(days, id: \.self) { day in
                    DayLeaf(day: day, label: Day.letter(day), on: marks.has(goal.id, day), today: today) { mark(goal.id, day, marks) }
                }
            }
        }
    }

    private func mark(_ goal: String, _ day: String, _ marks: DayMarks) {
        if !marks.has(goal, day) { FirstTry.did(.menuBar) }
        saved = marks.toggled(goal, day)
    }

    private func open(_ screen: Screen? = nil) {
        if let screen { MacPlace.shared.go(screen) }
        openWindow(id: "main")
        NSApp.activate()
    }
}

@MainActor final class MacDelegate: NSObject, NSApplicationDelegate {
    /// Closing the window leaves the menu bar's leaf, unless that is switched off.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        UserDefaults.standard.object(forKey: "menuBar") as? Bool == false
    }

    #if DEBUG
    /// `-steps "544,454; type Good week; esc"` clicks those points of the front window, from its top left, and types or presses Esc or Tab, before the
    /// picture. "cmd 2" presses those keys, "pick Take the Tour" chooses that from the menus, and "menu bar" opens the card. They are real mouse events, so this tries the buttons themselves.
    private func act(on window: NSWindow) async {
        let steps = (UserDefaults.standard.string(forKey: "steps") ?? "").split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
        for (n, step) in steps.enumerated() {
            let card = NSApp.windows.first { $0.isVisible && $0.className.contains("MenuBarExtra") }
            let front = window.attachedSheet ?? card ?? window
            var did = true
            if step == "menu bar" {
                let bar = NSApp.windows.first { $0.className.contains("StatusBar") }
                did = bar?.contentView.flatMap(button).map { $0.performClick(nil) } != nil
            } else if step == "esc" {
                for kind in [NSEvent.EventType.keyDown, .keyUp] {
                    NSEvent.keyEvent(with: kind, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: front.windowNumber,
                                     context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53).map { NSApp.sendEvent($0) }
                }
            } else if step == "tab" {
                NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: front.windowNumber,
                                 context: nil, characters: "\t", charactersIgnoringModifiers: "\t", isARepeat: false, keyCode: 48).map { front.sendEvent($0) }
            } else if step.hasPrefix("cmd ") {
                let key = String(step.dropFirst(4)), code = ["1": 18, "2": 19][key] ?? 0
                NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: front.windowNumber,
                                 context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: UInt16(code)).map { NSApp.postEvent($0, atStart: false) }
            } else if step.hasPrefix("pick ") {
                let menus = NSApp.mainMenu?.items.compactMap(\.submenu) ?? []
                menus.forEach { $0.update() }
                let found = menus.lazy.compactMap { menu in menu.items.firstIndex { $0.title == step.dropFirst(5) && $0.isEnabled }.map { (menu, $0) } }.first
                found.map { $0.performActionForItem(at: $1) }
                did = found != nil
            } else if step.hasPrefix("type ") {
                did = (front.firstResponder as? NSTextView)?.insertText(String(step.dropFirst(5)), replacementRange: NSRange(location: NSNotFound, length: 0)) != nil
            } else {
                let spot = step.split(separator: ",").compactMap { Double($0) }
                if spot.count == 2 { click(NSPoint(x: spot[0], y: front.frame.height - spot[1]), in: front) } else { did = false }
            }
            print(did ? "did    " : "MISSED ", step)
            try? await Task.sleep(for: .seconds(1.2))
            if UserDefaults.standard.bool(forKey: "each") { save(window.attachedSheet ?? NSApp.windows.first { $0.isVisible && $0.className.contains("MenuBarExtra") } ?? window, "\(UserDefaults.standard.string(forKey: "shot") ?? "")-\(n + 1).png") }
        }
    }

    private func button(in view: NSView) -> NSButton? { view as? NSButton ?? view.subviews.lazy.compactMap(button).first }

    private func click(_ spot: NSPoint, in window: NSWindow) {
        for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            NSEvent.mouseEvent(with: kind, location: spot, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                               context: nil, eventNumber: 0, clickCount: 1, pressure: 1).map { window.sendEvent($0) }
        }
    }

    /// `-shot /path/name` saves a picture of the window, and of a pop-up on it, then quits. See mac-screenshots.sh.
    func applicationDidFinishLaunching(_ note: Notification) {
        guard let path = UserDefaults.standard.string(forKey: "shot") else { return }
        NSApp.setActivationPolicy(.accessory)  // stays out of the way of whoever is using the Mac
        Task {
            try? await Task.sleep(for: .seconds(max(UserDefaults.standard.double(forKey: "after"), 3.4)))
            guard let window = NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain }) else { exit(1) }
            window.setContentSize(UserDefaults.standard.bool(forKey: "small") ? NSSize(width: 980, height: 640) : NSSize(width: 1220, height: 800))
            try? await Task.sleep(for: .seconds(0.8))
            await act(on: window)
            save(window, path + ".png")
            if let menu = NSApp.windows.first(where: { $0.isVisible && $0.className.contains("MenuBarExtra") }) { save(menu, path + "-menu.png") }
            if let sheet = window.attachedSheet { save(sheet, path + "-popup.png") }
            exit(0)
        }
    }

    private func save(_ window: NSWindow, _ path: String) {
        // Asks the window server for our own window, even behind others. Swift hides this function, and a view's own drawing leaves out what scrolls.
        typealias Shoot = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let found = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return }
        let image = unsafeBitCast(found, to: Shoot.self)(.null, 1 << 3, UInt32(window.windowNumber), 1 << 0)?.takeRetainedValue()
        try? image.flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) }?.write(to: URL(filePath: path))
    }
    #endif
}
#endif
