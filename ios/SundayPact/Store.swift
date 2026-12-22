import Foundation
import Observation

@MainActor @Observable
final class Store {
    private(set) var state: PactState?
    private(set) var loadFailed = false
    private(set) var busy = false
    var invite: String?  // the code from an invite link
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
    var inviteURL: URL? { state.flatMap { URL(string: $0.group.invite, relativeTo: API.base)?.absoluteURL } }

    func load() async {
        guard signedIn else { return }
        do {
            let fresh: PactState = try await api.get("/api/state")
            state = fresh
            WidgetSnapshot.publish(fresh)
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

    /// Starts or joins a group.
    func enter(_ path: String, _ body: [String: Any]) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            struct Entered: Decodable { let token: String }
            let token = try JSONDecoder().decode(Entered.self, from: try await api.send("POST", path, body)).token
            Keychain.write(token)
            finishedSetup = false
            invite = nil
            state = nil
            api.token = token
        } catch {
            show(error)
        }
    }

    func lookUp(_ code: String) async -> Invite? {
        do { return try await api.get("/api/invite/\(code)") } catch { show(error); return nil }
    }

    /// Accepts an app link, a web link, or a bare code.
    func open(link: String) {
        let code = link.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "/").last ?? ""
        guard !code.isEmpty, code.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }) else {
            return fail("That doesn’t look like an invite link.")
        }
        if signedIn {
            fail("You’re already in a group. Leave it from the Me tab before joining another.")
        } else {
            invite = code
        }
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
        WidgetSnapshot.publish(nil)
        Reminder.turnOff()
    }

    private func show(_ error: Error) {
        fail(error is APIError ? error.localizedDescription : "Check your connection and try again.")
    }

    private func fail(_ message: String) {
        errorText = message
        showsError = true
    }
}
