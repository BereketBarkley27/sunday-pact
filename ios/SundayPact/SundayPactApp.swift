import SwiftUI

@main
struct SundayPactApp: App {
    @State private var store = Store()
    @AppStorage("look") private var look = Look.system

    #if os(macOS)
    @NSApplicationDelegateAdaptor(MacDelegate.self) private var delegate
    #endif

    var body: some Scene {
        #if os(macOS)
        MacScenes(store: store)
        #else
        WindowGroup {
            RootView()
                .environment(store)
                .preferredColorScheme(look.scheme)
                .tint(.leaf)
                .onOpenURL { store.open(link: $0.absoluteString) }
        }
        #endif
    }
}

/// The main screens. Settings has its own only on the Mac; on iPhone it opens from You.
enum Screen: String, CaseIterable { case today, tree, friends, you, settings }

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var phase

    var body: some View {
        @Bindable var store = store
        Group {
            if !store.signedIn || !store.finishedSetup {
                OnboardingView()
            } else if let state = store.state {
                #if os(macOS)
                MacView(state: state)
                #else
                MainView(state: state)
                #endif
            } else {
                LoadingView()
            }
        }
        .font(.body(15))
        .foregroundStyle(Color.ink)
        .task(id: store.signedIn) { await store.load() }
        .onChange(of: phase) { _, now in
            if now == .active { Task { await store.load() } }
        }
        .alert("Something went wrong", isPresented: $store.showsError) {
            Button("OK") {}
        } message: {
            Text(store.errorText)
        }
    }
}

struct LoadingView: View {
    @Environment(Store.self) private var store

    var body: some View {
        VStack(spacing: 16) {
            if store.loadFailed {
                Text("Can’t reach New Year, New Me").font(.title(20))
                Text(store.loadProblem).foregroundStyle(Color.muted).multilineTextAlignment(.center)
                Button("Try again") { Task { await store.load() } }.buttonStyle(MainButton())
            } else {
                ProgressView()
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.page)
    }
}

#if os(iOS)
struct MainView: View {
    typealias Tab = Screen
    let state: PactState
    @State private var tab = Tab(rawValue: UserDefaults.standard.string(forKey: "startTab") ?? "") ?? .today
    @State private var covered = false

    var body: some View {
        TabView(selection: $tab) {
            TodayView(state: state, open: { tab = $0 }, covered: $covered)
                .tabItem { Label("Today", systemImage: "sun.max") }.tag(Tab.today)
            TreeScreen(state: state, covered: covered)
                .tabItem { Label("Tree", systemImage: "tree") }.tag(Tab.tree)
            FriendsView(state: state, openTree: { tab = .tree })
                .tabItem { Label("Friends", systemImage: "person.2") }.tag(Tab.friends)
            YouView(state: state, openToday: { tab = .today })
                .tabItem { Label("You", systemImage: "leaf") }.tag(Tab.you)
        }
        .overlay { BadgeCelebration(state: state, held: covered) }
    }
}
#endif
