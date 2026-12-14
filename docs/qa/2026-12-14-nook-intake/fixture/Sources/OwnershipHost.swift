import UIKit
import SwiftUI
import NookReaderUI
@main @MainActor
final class OwnershipHostAppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: "Ownership", sessionRole: session.role)
        configuration.delegateClass = OwnershipHostSceneDelegate.self
        return configuration
    }
}
@MainActor
final class OwnershipHostSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = UIHostingController(rootView: NavigationStack { ArticleWorkspace(onExitToLibrary: {}) })
        window.makeKeyAndVisible()
        self.window = window
    }
}
