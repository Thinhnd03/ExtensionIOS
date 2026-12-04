import Foundation
import LocalAuthentication

/// Face ID / Touch ID, or the iPhone's passcode when they are not set up or fail (`deviceOwnerAuthentication`).
enum DeviceLock {
    /// true when the person proved it is them. A phone with no passcode at all has nothing to ask: it opens.
    static func unlock(reason: String) async -> Bool {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return (error as? LAError)?.code == .passcodeNotSet
        }
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            return false
        }
    }
}
