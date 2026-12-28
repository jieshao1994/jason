import SwiftUI
import UIKit

final class VideoOrientationManager {
    static var supportedOrientations: UIInterfaceOrientationMask = .allButUpsideDown

    static func setVideoFullscreen(_ fullscreen: Bool) {
        let orientations: UIInterfaceOrientationMask = fullscreen
            ? .landscape
            : .portrait
        supportedOrientations = orientations

        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) else {
            return
        }

        if #available(iOS 16.0, *) {
            // Ask the app's view-controller hierarchy to re-read the supported mask.
            scene.windows
                .first(where: { $0.isKeyWindow })?
                .rootViewController?
                .setNeedsUpdateOfSupportedInterfaceOrientations()

            scene.requestGeometryUpdate(
                .iOS(interfaceOrientations: orientations)
            ) { error in
                NSLog("Kanju orientation request failed: %@", error.localizedDescription)
            }
        }
    }
}

final class KanjuAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        VideoOrientationManager.supportedOrientations
    }
}

@main
struct KanjuWebViewApp: App {
    @UIApplicationDelegateAdaptor(KanjuAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
