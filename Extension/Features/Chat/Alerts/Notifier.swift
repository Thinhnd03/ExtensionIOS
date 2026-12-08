import Foundation
import UserNotifications

/// Alerts for customers' messages. The app is installed without a paid Apple account, so there is no push from a
/// server: alerts come from the app itself while it runs (and from the background refresh, when iOS runs it).
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    /// A tapped alert: open its conversation.
    var onOpen: ((String) -> Void)?

    private var center: UNUserNotificationCenter { .current() }

    /// Cài đặt → Chat → Tắt thông báo: no alert and no count on the app's icon (unread is still counted in the app).
    nonisolated static let offKey = "chat.notifications.off"
    nonisolated static var off: Bool { UserDefaults.standard.bool(forKey: offKey) }

    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    /// Asked once, after the first sign-in.
    func askPermission() async {
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    func post(_ c: Conversation, _ m: Message, channel: Channel?) {
        guard !Self.off else { return }
        let content = UNMutableNotificationContent()
        content.title = c.customer.name
        if let channel { content.subtitle = "\(channel.provider.title) · \(channel.name)" }
        let who = c.isGroup ? m.sender.map { "\($0.name): " } ?? "" : ""
        content.body = who + Self.preview(of: m)
        content.sound = .default
        content.threadIdentifier = c.id
        content.userInfo = ["conversationId": c.id]
        center.add(UNNotificationRequest(identifier: m.id, content: content, trigger: nil)) { _ in }
    }

    func setBadge(_ count: Int) {
        center.setBadgeCount(Self.off ? 0 : count) { _ in }
    }

    /// The text of a message, or what it carries ("Ảnh", "Video"...).
    static func preview(of m: Message) -> String {
        if !m.text.isEmpty { return m.text }
        switch m.attachments.first?.type {
        case "image": return String(localized: "Ảnh", bundle: .app)
        case "video": return String(localized: "Video", bundle: .app)
        case "audio": return String(localized: "Tin nhắn thoại", bundle: .app)
        case "sticker": return String(localized: "Nhãn dán", bundle: .app)
        case "animation": return "GIF"
        case nil: return ""
        default: return String(localized: "Tệp đính kèm", bundle: .app)
        }
    }

    // ---- UNUserNotificationCenterDelegate (called off the main thread) ----

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard let id = response.notification.request.content.userInfo["conversationId"] as? String else { return }
        await MainActor.run { self.onOpen?(id) }
    }
}
