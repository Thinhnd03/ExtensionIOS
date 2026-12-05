import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The answer bar, floating on Liquid Glass over the messages: attach (photos, videos, files), the text, send.
struct Composer: View {
    @Bindable var model: ThreadModel
    @Binding var sent: Int
    /// The photos and videos picked (kept by the screen, so a new bar does not lose them).
    @Binding var picked: [PhotosPickerItem]

    @Environment(ChatStore.self) private var chat
    @State private var text = ""
    @State private var showFiles = false
    @State private var error: String?
    @FocusState private var focused: Bool

    /// Facebook takes attachments up to 25 MB.
    private static let maxFile = 25 * 1024 * 1024

    var body: some View {
        VStack(spacing: Space.s) {
            if let c = model.conversation, c.isLocked {
                notice("Hội thoại đang tạm chặn trả lời.", button: "Cho phép") {
                    Task {
                        do { try await chat.setLocked(c, false) } catch { self.error = error.shownText }
                    }
                }
            } else if let c = model.conversation, c.isReadOnly {
                notice("Chỉ trưởng nhóm và phó nhóm được gửi tin nhắn trong nhóm này.", symbol: "person.2.badge.key.fill")
            } else if model.replyClosed {
                notice("Đã hết thời gian Facebook cho phép trả lời khách này. Khách nhắn lại thì trả lời được tiếp.")
            } else {
                if let r = model.replyTo { replying(r) }
                bar
            }
        }
        .padding(.horizontal, Space.l)
        .padding(.bottom, Space.s)
        .animation(.smooth(duration: 0.25), value: model.replyTo?.id)
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.item]) { result in
            if case .success(let url) = result { Task { await sendFile(at: url) } }
        }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            Task { await send(items) }
        }
        .errorAlert($error)
    }

    private var canSend: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var bar: some View {
        GlassEffectContainer(spacing: Space.s) {
            HStack(alignment: .bottom, spacing: Space.s) {
                Menu {
                    // the system's own photo picker item: it opens the picker itself once the menu has closed (a
                    // button that asked for it while the menu was closing opened it only now and then)
                    PhotosPicker(selection: $picked, maxSelectionCount: 5, matching: .any(of: [.images, .videos])) {
                        Label("Ảnh hoặc video", systemImage: "photo.on.rectangle")
                    }
                    Button { showFiles = true } label: { Label("Tệp", systemImage: "doc") }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 19, weight: .semibold))
                        .frame(width: Size.control, height: Size.control)
                        .contentShape(.circle)
                }
                .tint(.primary)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel(Text("Đính kèm"))

                HStack(alignment: .bottom, spacing: Space.s) {
                    TextField("Tin nhắn", text: $text, axis: .vertical)
                        .lineLimit(1...6)
                        .focused($focused)
                        .padding(.vertical, Space.m - Space.xxs) // one line: 44 pt with the body font
                        .frame(minHeight: Size.control)
                    // always there; faded and not tappable while there is nothing to send
                    Button(action: submit) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: Size.inner, height: Size.inner)
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.tint(canSend ? .accentColor : .gray).interactive(), in: .circle)
                    .opacity(canSend ? 1 : 0.4)
                    .scaleEffect(canSend ? 1 : 0.92)
                    .disabled(!canSend)
                    .padding(.bottom, sendInset)
                    .accessibilityLabel(Text("Gửi"))
                }
                .padding(.leading, Space.l)
                .padding(.trailing, sendInset)
                .glassEffect(.regular.interactive(), in: .rect(cornerRadius: Radius.control, style: .continuous))
                .animation(.snappy(duration: 0.2), value: canSend)
            }
        }
    }

    /// The send button sits this far inside the field, on every side (concentric corners).
    private var sendInset: CGFloat { (Size.control - Size.inner) / 2 }

    private func replying(_ m: Message) -> some View {
        HStack(spacing: Space.s) {
            Image(systemName: "arrowshape.turn.up.left.fill").foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 0) {
                Text("Trả lời \(replyName(m))")
                    .font(.caption.weight(.semibold))
                Text(Notifier.preview(of: m)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Button {
                model.replyTo = nil
            } label: {
                Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Bỏ trả lời"))
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.s)
        .frame(minHeight: Size.control)
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.control, style: .continuous))
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    /// Who wrote the message being answered.
    private func replyName(_ m: Message) -> String {
        if let name = m.sender?.name { return name }
        if m.isOut { return String(localized: "bạn", bundle: .app) }
        return model.conversation?.customer.name ?? ""
    }

    private func notice(
        _ text: LocalizedStringKey, symbol: String = "lock.fill", button: LocalizedStringKey? = nil, action: (() -> Void)? = nil
    ) -> some View {
        HStack(spacing: Space.s) {
            Image(systemName: symbol).foregroundStyle(.secondary)
            Text(text).font(.footnote).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            if let button, let action {
                Button(button, action: action).buttonStyle(.glass)
            }
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.m)
        .frame(minHeight: Size.control)
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.control, style: .continuous))
    }

    // ---- sending ----

    private func submit() {
        let body = text
        guard canSend else { return }
        text = ""
        sent += 1
        Task { await model.send(body) }
    }

    /// Photos are sent as JPEG (Facebook does not take HEIC); videos as they are.
    private func send(_ items: [PhotosPickerItem]) async {
        for item in items {
            let isVideo = item.supportedContentTypes.contains { $0.conforms(to: .movie) }
            guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
            if isVideo {
                let type = item.supportedContentTypes.first { $0.conforms(to: .movie) }
                guard fits(data) else { continue }
                let ext = type?.preferredFilenameExtension ?? "mp4"
                await model.sendFile(data, name: "video.\(ext)", type: type?.preferredMIMEType ?? "video/mp4", preview: nil)
            } else {
                guard let image = UIImage(data: data), let jpeg = image.jpegData(compressionQuality: 0.85), fits(jpeg) else { continue }
                await model.sendFile(jpeg, name: "photo.jpg", type: "image/jpeg", preview: jpeg)
            }
            sent += 1
        }
    }

    private func sendFile(at url: URL) async {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), fits(data) else { return }
        let type = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        let preview = type.hasPrefix("image/") ? data : nil
        await model.sendFile(data, name: url.lastPathComponent, type: type, preview: preview)
        sent += 1
    }

    private func fits(_ data: Data) -> Bool {
        if data.isEmpty { error = APIError.text(for: "FILE_EMPTY"); return false }
        if data.count > Self.maxFile { error = APIError.text(for: "FILE_TOO_BIG"); return false }
        return true
    }
}
