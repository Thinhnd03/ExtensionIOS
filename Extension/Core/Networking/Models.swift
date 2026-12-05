import Foundation

// What the API gives (D:\Tool\ExtensionApi\src\chat\service.ts: *Dto, src\auth\router.ts: publicUser).
// Ids are strings, dates ISO 8601 with milliseconds. `nonisolated`: plain values, usable from any actor.

nonisolated enum Provider: String, Codable, Sendable, CaseIterable {
    case facebook, telegram, zalo

    var title: String {
        switch self {
        case .facebook: "Facebook"
        case .telegram: "Telegram"
        case .zalo: "Zalo"
        }
    }

    /// The platform's logo in Assets.xcassets (vector).
    var logo: String {
        switch self {
        case .facebook: "FacebookLogo"
        case .telegram: "TelegramLogo"
        case .zalo: "ZaloLogo"
        }
    }

    /// Replies to a given message ("Trả lời") exist on Telegram and Zalo, not on Facebook Pages.
    var canQuote: Bool { self != .facebook }
}

nonisolated struct User: Codable, Sendable, Equatable {
    var id: String
    var email: String
    var displayName: String
    var createdAt: Date
    /// Opens the admin pages of the web (ADMIN_EMAILS); always has Chat.
    var admin: Bool
    /// Chat may be used until then (nil: not paid or not approved yet).
    var chatUntil: Date?

    var hasChat: Bool { admin || (chatUntil.map { $0 > .now } ?? false) }
}

nonisolated struct SignIn: Decodable, Sendable {
    var accessToken: String
    var expiresIn: Int
    var refreshToken: String
    var user: User
}

nonisolated struct Channel: Codable, Sendable, Identifiable, Hashable {
    var id: String
    var provider: Provider
    var externalId: String
    var name: String
    var pictureUrl: String?
    /// "active" or "error".
    var status: String
    var error: String?
    var connectedAt: Date
    var lastSyncAt: Date?
    /// In the inbox ("Hiện trong hộp thư"); false: its conversations are not listed.
    var shown: Bool?

    var isActive: Bool { status == "active" }
    var isShown: Bool { shown ?? true }
}

nonisolated struct Customer: Codable, Sendable, Hashable {
    var name: String
    var pictureUrl: String?
}

nonisolated struct Conversation: Codable, Sendable, Identifiable, Hashable {
    var id: String
    var channelId: String
    var externalId: String
    var customer: Customer
    var tagIds: [String]
    var unread: Int
    var lastMessageAt: Date
    var lastText: String
    /// "in" (the customer's) or "out"; nil when empty.
    var lastDirection: String?
    /// Until when the Page may answer (Facebook: 24 h / 7 days after the customer's last message).
    var replyUntil: Date?
    /// The customer has seen the messages sent up to this time.
    var readAt: Date?
    var pinnedAt: Date?
    var hiddenAt: Date?
    var mutedAt: Date?
    var lockedAt: Date?
    /// "group": a Telegram / Zalo group (each message has its sender).
    var kind: String?
    /// A search found this message text (the part around what was searched).
    var match: String?
    /// A Zalo group where only its owner and deputies may send (and this account is neither): no composer.
    var readOnly: Bool?
    /// A group's number of members (Telegram, Zalo); nil: the platform did not say.
    var members: Int?

    var isPinned: Bool { pinnedAt != nil }
    var isHidden: Bool { hiddenAt != nil }
    var isMuted: Bool { mutedAt != nil }
    var isLocked: Bool { lockedAt != nil }
    var isGroup: Bool { kind == "group" }
    var isReadOnly: Bool { readOnly ?? false }
    var waiting: Bool { lastDirection == "in" }
}

nonisolated struct Attachment: Codable, Sendable, Hashable {
    /// image | video | audio | file | sticker | unsupported ...
    var type: String
    var url: String?
    var name: String?
}

nonisolated struct ReplyRef: Codable, Sendable, Hashable {
    var id: String
    var direction: String
    var text: String
    var name: String?
}

nonisolated struct Sender: Codable, Sendable, Hashable {
    var id: String
    var name: String
    var pictureUrl: String?
}

nonisolated struct Message: Codable, Sendable, Identifiable, Hashable {
    var id: String
    var conversationId: String
    var direction: String
    var text: String
    var attachments: [Attachment]
    var sentAt: Date
    var clientId: String?
    var reaction: String?
    var sender: Sender?
    var replyTo: ReplyRef?

    // Only in the app: an answer on its way, or refused (the error code); the picked file shown meanwhile.
    var pending: Pending?
    var errorCode: String?
    var localImage: Data?

    nonisolated enum Pending: String, Codable, Sendable { case sending, failed }

    var isOut: Bool { direction == "out" }

    private nonisolated enum CodingKeys: String, CodingKey {
        case id, conversationId, direction, text, attachments, sentAt, clientId, reaction, sender, replyTo
    }
}

nonisolated struct Tag: Codable, Sendable, Identifiable, Hashable {
    var id: String
    var name: String
    /// "#RRGGBB".
    var color: String
}

/// Where a Zalo QR sign-in is (POST /zalo/status).
nonisolated struct ZaloStatus: Decodable, Sendable {
    /// waiting | scanned | expired | declined | failed
    var state: String?
    var name: String?
    var avatar: String?
    var channel: Channel?
}

/// "Lấy tin cũ từ điện thoại" (Zalo): where it is, and what it brought.
nonisolated struct ZaloHistory: Decodable, Sendable {
    /// idle | starting | confirm | receiving | done | failed
    var step: String
    var conversations: Int?
    var messages: Int?
    var code: String?
}

nonisolated struct SyncResult: Decodable, Sendable {
    var channel: Channel
    var conversations: Int
    var messages: Int
}

nonisolated struct FacebookResult: Decodable, Sendable {
    var connected: Int
    var taken: Int
    var over: Int
    var max: Int
}

// ---- Chat plan (/api/v1/billing/chat) ----

nonisolated struct Price: Codable, Sendable, Hashable, Identifiable {
    var months: Int
    var amount: Int
    var id: Int { months }
}

nonisolated struct PlanRequest: Codable, Sendable, Hashable {
    var months: Int
    var amount: Int
    var at: Date
}

nonisolated struct BankAccount: Codable, Sendable, Hashable {
    var bank: String
    var accountNo: String
    var accountName: String
}

nonisolated struct PlanState: Codable, Sendable {
    var active: Bool
    var admin: Bool
    var until: Date?
    var request: PlanRequest?
    var prices: [Price]
    var maxPages: Int
    var bank: BankAccount?
    /// The transfer note that tells the admin whose payment it is ("CHAT 1A2B3C4D").
    var note: String
}

// ---- Realtime (/api/v1/chat/events) ----

nonisolated enum ChatEvent: Sendable {
    case message(Conversation, Message)
    case messageChanged(Message)
    case conversation(Conversation)
    case conversationDeleted(String)
    case channel(Channel)
    case channelDeleted(String)
    case tags([Tag])
    case reload
}

extension ChatEvent: Decodable {
    private nonisolated enum Keys: String, CodingKey { case type, conversation, message, channel, tags, id }

    nonisolated init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        switch try c.decode(String.self, forKey: .type) {
        case "message":
            self = .message(try c.decode(Conversation.self, forKey: .conversation), try c.decode(Message.self, forKey: .message))
        case "message-changed": self = .messageChanged(try c.decode(Message.self, forKey: .message))
        case "conversation": self = .conversation(try c.decode(Conversation.self, forKey: .conversation))
        case "conversation-deleted": self = .conversationDeleted(try c.decode(String.self, forKey: .id))
        case "channel": self = .channel(try c.decode(Channel.self, forKey: .channel))
        case "channel-deleted": self = .channelDeleted(try c.decode(String.self, forKey: .id))
        case "tags": self = .tags(try c.decode([Tag].self, forKey: .tags))
        default: self = .reload
        }
    }
}

// ---- JSON ----

nonisolated enum JSON {
    static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let c = try decoder.singleValueContainer()
            let text = try c.decode(String.self)
            if let date = parseDate(text) { return date }
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Not an ISO 8601 date: \(text)")
        }
        return d
    }

    static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .custom { date, encoder in
            var c = encoder.singleValueContainer()
            try c.encode(date.formatted(withMilliseconds))
        }
        return e
    }

    private static let withMilliseconds = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let withoutMilliseconds = Date.ISO8601FormatStyle()

    /// "2026-12-05T01:02:03.456Z" (the API) or without the milliseconds.
    static func parseDate(_ text: String) -> Date? {
        if let d = try? Date(text, strategy: withMilliseconds) { return d }
        return try? Date(text, strategy: withoutMilliseconds)
    }
}
