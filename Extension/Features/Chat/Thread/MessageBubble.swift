import SwiftUI

/// A picture, video or sound opened full screen.
struct MediaItem: Identifiable, Hashable {
    enum Kind: Hashable { case image, video }
    let id: String
    let url: URL?
    let kind: Kind
    var localImage: Data?
}

/// One message: a bubble (answers on the right in the accent color, the customer's on the left), its attachments,
/// the message it answers, the customer's reaction; long press for Reply / Copy / Save.
struct MessageBubble: View {
    let message: Message
    let isGroup: Bool
    /// The first / last of a run of messages from the same sender (rounder corners, sender's name and picture).
    let first: Bool
    let last: Bool
    let seen: Bool
    let canQuote: Bool
    let media: Namespace.ID
    @Binding var viewing: MediaItem?
    var onReply: () -> Void
    var onRetry: () -> Void
    var onDiscard: () -> Void
    var onRefresh: () -> Void

    @Environment(\.openURL) private var openURL
    @State private var saved = 0

    /// The size a picture of a bubble is loaded at (the full-screen viewer shows it first, from memory).
    static let pictureSize: CGFloat = 260

    private var out: Bool { message.isOut }
    /// Where a customer's bubble starts: after the sender's picture in a group.
    private var bubbleStart: CGFloat { showsAvatar ? Size.groupAvatar + Space.s : 0 }
    /// The empty side of a row, so a bubble never spans the whole width.
    private let farSide = Space.xxl + Space.l
    private var showsAvatar: Bool { isGroup && !out }

    var body: some View {
        VStack(alignment: out ? .trailing : .leading, spacing: Space.xxs) {
            if showsAvatar, first, let name = message.sender?.name {
                Text(name)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, bubbleStart + Space.m)
            }
            HStack(alignment: .bottom, spacing: Space.s) {
                if out { Spacer(minLength: farSide) }
                if showsAvatar {
                    Group {
                        if last {
                            Avatar(name: message.sender?.name ?? "", url: message.sender?.pictureUrl, size: Size.groupAvatar)
                        } else {
                            Color.clear
                        }
                    }
                    .frame(width: Size.groupAvatar, height: Size.groupAvatar)
                }
                content
                    .overlay(alignment: out ? .bottomLeading : .bottomTrailing) { reaction }
                    .contextMenu { menu }
                if !out { Spacer(minLength: farSide) }
            }
            status
        }
        .sensoryFeedback(.success, trigger: saved)
    }

    // ---- the bubble ----

    @ViewBuilder private var content: some View {
        let pictures = message.attachments.filter { $0.type == "image" || $0.type == "sticker" }
        let gifs = message.attachments.filter { $0.type == "animation" }
        let others = message.attachments.filter { !["image", "sticker", "animation"].contains($0.type) }
        VStack(alignment: out ? .trailing : .leading, spacing: Space.xs) {
            ForEach(Array(pictures.enumerated()), id: \.offset) { i, a in
                picture(a, index: i)
            }
            ForEach(Array(gifs.enumerated()), id: \.offset) { _, a in
                gif(a)
            }
            if !message.text.isEmpty || !others.isEmpty || message.replyTo != nil {
                VStack(alignment: .leading, spacing: Space.s) {
                    if let r = message.replyTo { quote(r) }
                    ForEach(Array(others.enumerated()), id: \.offset) { _, a in attachment(a) }
                    if !message.text.isEmpty {
                        Text(message.text)
                            .textSelection(.enabled)
                    }
                }
                .padding(.horizontal, Space.m)
                .padding(.vertical, Space.s)
                .foregroundStyle(out ? Color.white : Color.primary)
                .background(out ? Color.accentColor : Color(.secondarySystemBackground), in: shape)
                .opacity(message.pending == .sending ? 0.7 : 1)
            }
        }
    }

    /// Rounder outer corners at the start and end of a run, like Messages.
    private var shape: UnevenRoundedRectangle {
        let big = Radius.bubble
        let small = Radius.joined
        return UnevenRoundedRectangle(
            topLeadingRadius: out ? big : (first ? big : small),
            bottomLeadingRadius: out ? big : (last ? big : small),
            bottomTrailingRadius: out ? (last ? big : small) : big,
            topTrailingRadius: out ? (first ? big : small) : big,
            style: .continuous)
    }

    @ViewBuilder private func picture(_ a: Attachment, index: Int) -> some View {
        let sticker = a.type == "sticker"
        let item = MediaItem(id: "\(message.id)-\(index)", url: AppConfig.url(a.url), kind: .image,
                             localImage: message.localImage)
        Button {
            if !sticker { viewing = item }
        } label: {
            Group {
                if let data = message.localImage, a.url == nil, let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    RemoteImage(url: item.url, size: sticker ? 140 : Self.pictureSize) {
                        Rectangle().fill(Color(.tertiarySystemFill))
                            .overlay { Image(systemName: "photo").foregroundStyle(.secondary) }
                    }
                }
            }
            .frame(width: sticker ? 120 : 230, height: sticker ? 120 : 230)
            .clipShape(.rect(cornerRadius: sticker ? 0 : Radius.bubble, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // the zoom starts from the bubble's own rounded shape
        .matchedTransitionSource(id: item.id, in: media) { source in
            source.clipShape(.rect(cornerRadius: Radius.bubble, style: .continuous))
        }
        .accessibilityLabel(Text(sticker ? "Nhãn dán" : "Ảnh"))
    }

    /// A GIF (a short silent video): plays by itself in a loop, no bubble, no controls, like a sticker.
    @ViewBuilder private func gif(_ a: Attachment) -> some View {
        if let url = AppConfig.url(a.url) {
            LoopingVideo(url: url)
                .frame(width: 200, height: 200)
                .clipShape(.rect(cornerRadius: Radius.bubble, style: .continuous))
                .accessibilityLabel(Text(verbatim: "GIF"))
        }
    }

    @ViewBuilder private func attachment(_ a: Attachment) -> some View {
        switch a.type {
        case "video", "audio":
            Button {
                viewing = MediaItem(id: "\(message.id)-\(a.url ?? "")", url: AppConfig.url(a.url), kind: .video)
            } label: {
                Label(a.type == "video" ? "Video" : "Tin nhắn thoại",
                      systemImage: a.type == "video" ? "play.rectangle.fill" : "waveform")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.plain)
            .disabled(a.url == nil)
        case "unsupported":
            Label("Tin nhắn này chưa xem được trong app", systemImage: "exclamationmark.bubble")
                .font(.subheadline.italic())
                .opacity(0.8)
        default:
            Button {
                if let url = AppConfig.url(a.url) { openURL(url) }
            } label: {
                Label {
                    Text(a.name ?? String(localized: "Tệp đính kèm", bundle: .app)).lineLimit(2)
                } icon: {
                    Image(systemName: "doc.fill")
                }
                .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.plain)
            .disabled(a.url == nil)
        }
    }

    private func quote(_ r: ReplyRef) -> some View {
        HStack(spacing: Space.s) {
            Capsule().fill(out ? Color.white.opacity(0.7) : Color.accentColor).frame(width: 3)
            VStack(alignment: .leading, spacing: 0) {
                Text(r.name ?? (r.direction == "out" ? String(localized: "Bạn", bundle: .app) : String(localized: "Khách", bundle: .app)))
                    .font(.caption.weight(.semibold))
                Text(r.text.isEmpty ? String(localized: "Tệp đính kèm", bundle: .app) : r.text)
                    .font(.caption)
                    .lineLimit(2)
            }
            .opacity(0.85)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var reaction: some View {
        if let r = message.reaction, !r.isEmpty {
            Text(r)
                .font(.caption)
                .padding(Space.xs)
                .background(.regularMaterial, in: .capsule)
                .offset(x: out ? -Space.s : Space.s, y: Space.m)
        }
    }

    @ViewBuilder private var status: some View {
        if message.pending == .failed {
            Button(action: onRetry) {
                Label {
                    Text("\(failure) Chạm để gửi lại.")
                } icon: {
                    Image(systemName: "exclamationmark.circle.fill")
                }
                .font(.caption)
                .foregroundStyle(.red)
                .multilineTextAlignment(.trailing)
            }
            .buttonStyle(.plain)
            .padding(.top, Space.xxs)
        } else if message.pending == .sending, last {
            Text("Đang gửi…").font(.caption2).foregroundStyle(.secondary)
        } else if seen {
            Text("Đã xem").font(.caption2.weight(.medium)).foregroundStyle(.secondary)
        } else if last {
            Text(message.sentAt.formatted(date: .omitted, time: .shortened))
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .padding(.horizontal, bubbleStart + Space.xs)
        }
    }

    /// Why the answer was not sent.
    private var failure: String { APIError.text(for: message.errorCode ?? "NETWORK") }

    // ---- long press ----

    @ViewBuilder private var menu: some View {
        if message.pending == .failed {
            Button(action: onRetry) { Label("Gửi lại", systemImage: "arrow.clockwise") }
            Button(role: .destructive, action: onDiscard) { Label("Bỏ tin này", systemImage: "trash") }
        } else {
            if canQuote, message.pending == nil {
                Button(action: onReply) { Label("Trả lời", systemImage: "arrowshape.turn.up.left") }
            }
            if !message.text.isEmpty {
                Button {
                    UIPasteboard.general.string = message.text
                } label: {
                    Label("Sao chép", systemImage: "doc.on.doc")
                }
            }
            if let a = message.attachments.first(where: { $0.type == "image" }), let url = AppConfig.url(a.url) {
                Button {
                    Task {
                        if await PhotoSaver.saveImage(from: url) { saved += 1 }
                    }
                } label: {
                    Label("Lưu vào Ảnh", systemImage: "square.and.arrow.down")
                }
                ShareLink(item: url) { Label("Chia sẻ", systemImage: "square.and.arrow.up") }
            }
            if !message.attachments.isEmpty, message.pending == nil {
                Button(action: onRefresh) { Label("Tải lại tệp", systemImage: "arrow.clockwise") }
            }
        }
    }
}
