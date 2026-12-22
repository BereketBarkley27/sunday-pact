import SwiftUI

@main
struct SundayPactApp: App {
    @State private var store = Store()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .preferredColorScheme(.light)
                .tint(.leaf)
                .onOpenURL { store.open(link: $0.absoluteString) }
        }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var phase

    var body: some View {
        @Bindable var store = store
        Group {
            if !store.signedIn {
                WelcomeView()
            } else if let state = store.state {
                if !store.finishedSetup {
                    SetupView(state: state)
                } else {
                    MainView(state: state)
                }
            } else {
                LoadingView()
            }
        }
        .font(.body(16))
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
                Text("Can’t reach Sunday Pact").font(.title(24))
                Text("Check your connection and try again.").foregroundStyle(Color.muted)
                Button("Try again") { Task { await store.load() } }.buttonStyle(MainButton())
            } else {
                ProgressView()
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white)
    }
}

struct MainView: View {
    enum Tab: String { case week, buddy, me }
    let state: PactState
    @State private var tab = Tab(rawValue: UserDefaults.standard.string(forKey: "startTab") ?? "") ?? .week
    @State private var covered = false

    var body: some View {
        TabView(selection: $tab) {
            WeekView(state: state, openBuddy: { tab = .buddy }, covered: $covered)
                .tabItem { Label("Week", systemImage: "leaf") }.tag(Tab.week)
            BuddyView(state: state, openWeek: { tab = .week })
                .tabItem { Label("Buddy", systemImage: "bubble.left") }.tag(Tab.buddy)
            MeView(state: state)
                .tabItem { Label("Me", systemImage: "person") }.tag(Tab.me)
        }
        .overlay { BadgeCelebration(state: state, held: covered) }
    }
}
