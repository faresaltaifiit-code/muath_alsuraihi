import Flutter
import UIKit

/// Attaches the phone to the engine that also serves CarPlay.
final class MuathSceneDelegate: FlutterSceneDelegate {
  override func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
                      options connectionOptions: UIScene.ConnectionOptions) {
    guard let windowScene = scene as? UIWindowScene,
          let app = UIApplication.shared.delegate as? AppDelegate,
          let engine = app.sharedFlutterEngine else { return }
    registerSceneLifeCycle(with: engine)
    window = UIWindow(windowScene: windowScene)
    window?.rootViewController = FlutterViewController(engine: engine, nibName: nil, bundle: nil)
    window?.makeKeyAndVisible()
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }
}
