import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate, UINavigationControllerDelegate {
    override func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        super.scene(scene, willConnectTo: session, options: connectionOptions)
        guard let window, let controller = window.rootViewController as? FlutterViewController else {
            return
        }

        // Keep native preview push/pop navigation in the scene-owned window.
        let navigationController = UINavigationController(rootViewController: controller)
        navigationController.delegate = self
        window.rootViewController = navigationController
        window.makeKeyAndVisible()
    }

    func navigationController(
        _ navigationController: UINavigationController,
        willShow viewController: UIViewController,
        animated: Bool
    ) {
        navigationController.setNavigationBarHidden(viewController is FlutterViewController, animated: animated)
    }
}
