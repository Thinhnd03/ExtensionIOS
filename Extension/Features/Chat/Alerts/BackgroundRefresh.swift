import BackgroundTasks
import Foundation

/// While the app is closed, iOS runs this now and then (when it decides: minutes to hours apart): it reads the
/// unread conversations and alerts the new customers' messages. The best possible without push (no paid account).
enum BackgroundRefresh {
    static let id = "vn.id.thinhnd.extension.refresh"
    private static let seenKey = "background.lastSeen"

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: id)
        request.earliestBeginDate = Date.now.addingTimeInterval(15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    static func run() async {
        schedule() // the next one
        let app = AppModel.shared
        guard app.api.hasSignIn else { return }
        struct Answer: Decodable { var conversations: [Conversation] }
        guard let a: Answer = try? await app.api.send(
            "GET", "chat/conversations", query: [.init(name: "unread", value: "1")])
        else { return }
        let seen = UserDefaults.standard.object(forKey: seenKey) as? Date ?? .now.addingTimeInterval(-3600)
        let channels = Cache.read([Channel].self, "channels") ?? []
        for c in a.conversations where c.lastMessageAt > seen && c.waiting && !c.isMuted {
            let m = Message(
                id: "bg-\(c.id)-\(Int(c.lastMessageAt.timeIntervalSince1970))", conversationId: c.id, direction: "in",
                text: c.lastText, attachments: [], sentAt: c.lastMessageAt, clientId: nil, reaction: nil, sender: nil,
                replyTo: nil, pending: nil, errorCode: nil, localImage: nil)
            app.notifier.post(c, m, channel: channels.first { $0.id == c.channelId })
        }
        UserDefaults.standard.set(Date.now, forKey: seenKey)
        app.notifier.setBadge(a.conversations.reduce(0) { $0 + ($1.isMuted ? 0 : $1.unread) })
    }

    /// The app is open: what it shows needs no alert later.
    static func markSeen() {
        UserDefaults.standard.set(Date.now, forKey: seenKey)
    }
}
