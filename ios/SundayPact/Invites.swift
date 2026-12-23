import CloudKit
import UIKit

/// iOS hands an opened invite link to the scene delegate, not to SwiftUI. This passes it on, and keeps it until the store is ready.
@MainActor enum Invites {
    private static var waiting: String?
    static var open: ((String) -> Void)? { didSet { deliver() } }

    static func arrived(_ metadata: CKShare.Metadata) {
        waiting = metadata.share.url?.absoluteString
        deliver()
    }

    private static func deliver() {
        guard let open, let link = waiting else { return }
        waiting = nil
        open(link)
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let scene = UISceneConfiguration(name: nil, sessionRole: session.role)
        scene.delegateClass = SceneDelegate.self
        return scene
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        if let metadata = options.cloudKitShareMetadata { Invites.arrived(metadata) }
    }

    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {
        Invites.arrived(metadata)
    }
}
