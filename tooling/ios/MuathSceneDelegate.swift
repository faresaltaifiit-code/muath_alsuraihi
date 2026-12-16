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
    openWidgetPage(connectionOptions.urlContexts)
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    if !openWidgetPage(URLContexts) { super.scene(scene, openURLContexts: URLContexts) }
  }

  /// The address each widget carries, see StarWidgets.swift.
  @discardableResult
  private func openWidgetPage(_ contexts: Set<UIOpenURLContext>) -> Bool {
    guard let url = contexts.first(where: { $0.url.scheme == "moeen-widget" })?.url,
          let app = UIApplication.shared.delegate as? AppDelegate else { return false }
    switch url.host {
    case "prayer": app.openPage(payload: "open_prayer_times", eventId: "widget|\(Date().timeIntervalSince1970)")
    case "khatma": app.openPage(payload: "open_khatma", eventId: "widget|\(Date().timeIntervalSince1970)")
    default: break
    }
    return true
  }
}
