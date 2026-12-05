import UIKit

/// The swipe from the left edge that goes back, kept on screens that draw their own top bar (the conversation): UIKit
/// turns it off when the navigation bar is hidden; this turns it back on whenever there is a screen to go back to.
/// (iOS 26's swipe from anywhere on the screen keeps UIKit's own rules: they know when a scroll or a slider should win.)
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer == interactivePopGestureRecognizer else { return true }
        return viewControllers.count > 1 && transitionCoordinator == nil
    }
}
