import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  // Files opened with the app ("Open in…", Share, AirDrop) are added to the library: in
  // place when they come from the Files app, else as a copy in Documents/Received.
  override func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    let items = connectionOptions.urlContexts.map { ($0.url, $0.options.openInPlace) }
    if !items.isEmpty { PlatformServices.shared.open(items) }
  }

  override func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) {
    super.scene(scene, openURLContexts: contexts)
    PlatformServices.shared.open(contexts.map { ($0.url, $0.options.openInPlace) })
  }
}
