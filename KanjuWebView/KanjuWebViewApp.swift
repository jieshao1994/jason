import SwiftUI
import UIKit

final class VideoOrientationManager {
    static var supportedOrientations: UIInterfaceOrientationMask = .allButUpsideDown

    static func setVideoFullscreen(_ fullscreen: Bool) {
        supportedOrientations = fullscreen ? .landscape : .portrait

        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first else {
            return
        }

        if #available(iOS 16.0, *) {
            scene.requestGeometryUpdate(
                .iOS(interfaceOrientations: supportedOrientations)
            ) { _ in }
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
