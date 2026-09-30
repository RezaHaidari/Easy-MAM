import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  // Files opened with the app ("Open in…", Share, AirDrop) are imported into the library.
  override func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    let urls = connectionOptions.urlContexts.map(\.url)
    if !urls.isEmpty { PlatformServices.shared.open(urls) }
  }

  override func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) {
    super.scene(scene, openURLContexts: contexts)
    PlatformServices.shared.open(contexts.map(\.url))
  }
}
