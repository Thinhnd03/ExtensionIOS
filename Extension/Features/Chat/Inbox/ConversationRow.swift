import SwiftUI

/// A conversation of a list, opening it: a line under it from the name on and no chevron (like Messages), the same room above
/// and below it (8 pt) and the screen's 16 pt gutter on both sides.
struct ConversationLink: View {
    let conversation: Conversation
    @Environment(AppRouter.self) private var router

    var body: some View {
        Button {
            router.chatPath.append(.conversation(conversation.id))
        } label: {
            ConversationRow(conversation: conversation)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: Space.s + Space.xxs, leading: Space.l, bottom: Space.s + Space.xxs, trailing: Space.l))
        // a line between conversations, like Messages: from under the name to the edge, not under the picture
        .alignmentGuide(.listRowSeparatorLeading) { d in d[.leading] + Size.rowAvatar + Space.m }
    }
}

/// One conversation in the list: the picture centered on the text beside it.
struct ConversationRow: View {
    let conversation: Conversation
    @Environment(ChatStore.self) private var chat

    var body: some View {
        let c = conversation
        let unread = c.unread > 0
        HStack(alignment: .center, spacing: Space.m) {
            Avatar(name: c.customer.name, url: c.customer.pictureUrl, size: Size.rowAvatar)
                // the platform on the picture's top left corner, ringed with the background so it stands off it
                .overlay(alignment: .topLeading) {
                    if let p = chat.channel(c.channelId)?.provider {
                        ProviderMark(provider: p, size: Space.l, ring: true).offset(x: -Space.xxs, y: -Space.xxs)
                    }
                }
            VStack(alignment: .leading, spacing: Space.xxs) {
                HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                    if c.isGroup {
                        Image(systemName: "person.2.fill").font(.caption).foregroundStyle(.secondary)
                    }
                    Text(c.customer.name)
                        .font(.body.weight(unread ? .bold : .semibold))
                        .lineLimit(1)
                    Spacer(minLength: Space.xs)
                    if c.isPinned { Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.orange) }
                    if c.isMuted { Image(systemName: "bell.slash.fill").font(.caption2).foregroundStyle(.secondary) }
                    Text(When.short(c.lastMessageAt))
                        .font(.subheadline)
                        .foregroundStyle(unread ? Color.accentColor : .secondary)
                        .monospacedDigit()
                }
                HStack(alignment: .top, spacing: Space.s) {
                    preview
                        .font(.subheadline)
                        .foregroundStyle(unread ? .primary : .secondary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if unread {
                        Text(c.unread > 99 ? "99+" : "\(c.unread)")
                            .font(.caption2.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, Space.xs + Space.xxs)
                            .frame(minWidth: Size.dot + Space.s, minHeight: Size.dot + Space.s)
                            .background(c.isMuted ? Color.gray : Color.accentColor, in: .capsule)
                    }
                }
                let tags = c.tagIds.compactMap(chat.tag)
                if !tags.isEmpty {
                    HStack(spacing: Space.xs) { ForEach(tags.prefix(3)) { TagChip(tag: $0) } }
                        .padding(.top, Space.xxs)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var preview: some View {
        let c = conversation
        if let match = c.match {
            Text(match)
        } else if c.lastDirection == "out" {
            Text("Bạn: \(c.lastText)")
        } else {
            Text(c.lastText)
        }
    }
}

/// The actions of a conversation (long press in the list, the menu of the open conversation).
struct ConversationActions: View {
    let conversation: Conversation
    @Binding var tagging: Conversation?
    @Binding var error: String?
    @Environment(ChatStore.self) private var chat

    var body: some View {
        let c = conversation
        Button { act { try await chat.setPinned(c, !c.isPinned) } } label: {
            Label(c.isPinned ? "Bỏ ghim" : "Ghim lên đầu", systemImage: c.isPinned ? "pin.slash" : "pin")
        }
        Button { tagging = c } label: { Label("Gắn tag", systemImage: "tag") }
        Button { act { try await chat.setMuted(c, !c.isMuted) } } label: {
            Label(c.isMuted ? "Bật thông báo" : "Tắt thông báo", systemImage: c.isMuted ? "bell" : "bell.slash")
        }
        Button { act { try await chat.setLocked(c, !c.isLocked) } } label: {
            Label(c.isLocked ? "Cho phép trả lời" : "Tạm chặn trả lời", systemImage: c.isLocked ? "lock.open" : "lock")
        }
        Divider()
        Button(role: c.isHidden ? nil : .destructive) { act { try await chat.setHidden(c, !c.isHidden) } } label: {
            Label(c.isHidden ? "Hiện lại trong hộp thư" : "Ẩn khỏi hộp thư", systemImage: c.isHidden ? "eye" : "eye.slash")
        }
    }

    private func act(_ work: @escaping () async throws -> Void) {
        Task {
            do { try await work() } catch { if !error.isCancellation { self.error = error.shownText } }
        }
    }
}
