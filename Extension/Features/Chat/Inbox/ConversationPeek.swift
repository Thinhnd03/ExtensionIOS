import SwiftUI

/// What a long press on a conversation shows above its menu, like Messages: the person and the last messages (as kept
/// on this iPhone since the conversation was last opened), to read without opening it.
struct ConversationPeek: View {
    let conversation: Conversation
    @Environment(ChatStore.self) private var chat

    var body: some View {
        let messages = recent
        VStack(spacing: 0) {
            HStack(spacing: Space.m) {
                Avatar(name: conversation.customer.name, url: conversation.customer.pictureUrl, size: Size.control)
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text(verbatim: conversation.customer.name)
                        .font(.headline)
                        .lineLimit(1)
                    if let ch = chat.channel(conversation.channelId) {
                        HStack(spacing: Space.xxs) {
                            ProviderMark(provider: ch.provider, size: Space.m)
                            Text(verbatim: "\(ch.provider.title) · \(ch.name)")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(Space.l)

            Divider()

            VStack(spacing: Space.xs) {
                Spacer(minLength: 0)
                if messages.isEmpty {
                    line(text: conversation.lastText, out: conversation.lastDirection == "out")
                } else {
                    ForEach(messages) { m in line(text: summary(m), out: m.isOut) }
                }
            }
            .padding(Space.l)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .frame(width: 320, height: 420)
        .background(Color(.systemBackground))
    }

    /// The last messages kept on this iPhone (the conversation's cache), newest at the bottom.
    private var recent: [Message] {
        Array((Cache.read([Message].self, "thread.\(conversation.id)") ?? []).suffix(8))
    }

    private func summary(_ m: Message) -> String {
        if !m.text.isEmpty { return m.text }
        switch m.attachments.first?.type {
        case "image": return String(localized: "Ảnh", bundle: .app)
        case "video": return String(localized: "Video", bundle: .app)
        case "audio": return String(localized: "Tin nhắn thoại", bundle: .app)
        case "sticker": return String(localized: "Nhãn dán", bundle: .app)
        case "animation": return "GIF"
        default: return String(localized: "Tệp đính kèm", bundle: .app)
        }
    }

    /// One message as a small bubble: answers on the right in the accent color, the customer's on the left.
    private func line(text: String, out: Bool) -> some View {
        Text(verbatim: text)
            .font(.subheadline)
            .lineLimit(3)
            .foregroundStyle(out ? Color.white : Color.primary)
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.s)
            .background(out ? Color.accentColor : Color(.secondarySystemBackground),
                        in: .rect(cornerRadius: Radius.bubble, style: .continuous))
            .frame(maxWidth: .infinity, alignment: out ? .trailing : .leading)
    }
}
