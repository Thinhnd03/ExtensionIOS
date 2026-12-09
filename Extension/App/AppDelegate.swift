import UIKit

/// UIKit's side of the app: which ways the screen may turn (held sideways while a PC is controlled, `Orientation`).
final class AppDelegate: NSObject, UIApplicationDelegate {
    /// Every way the app's Info.plist allows (upside down only on iPad).
    static let free: UIInterfaceOrientationMask = UIDevice.current.userInterfaceIdiom == .pad ? .all : .allButUpsideDown
    static var orientations = free

    func application(
        _ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        Self.orientations
    }
}
