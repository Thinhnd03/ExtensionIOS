import UIKit

/// The phone's taps that go with an action.
enum Haptics {
    /// Leaving a feature for Tiện ích by holding its "Trang chủ" (felt at once, before the screen changes).
    static func leave() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
}
