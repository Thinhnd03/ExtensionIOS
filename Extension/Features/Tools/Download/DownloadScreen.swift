import AVFoundation
import SwiftUI

/// Paste a TikTok or Facebook link, see the video, download it (progress), save to Photos or share (Files,
/// AirDrop...).
struct DownloadScreen: View {
    let platform: VideoPlatform
    /// On the menu by itself (Cài đặt → Menu): a large title and the tab bar stays.
    var asTab = false
    @State private var model: DownloadModel

    init(platform: VideoPlatform = .tiktok, asTab: Bool = false) {
        self.platform = platform
        self.asTab = asTab
        _model = State(initialValue: DownloadModel(platform: platform))
    }
    @State private var savedFeedback = 0
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: Space.xl) {
                input
                if model.phase == .finding {
                    ProgressView("Đang tìm video…").padding(.top, Space.xxl)
                }
                if let error = model.error {
                    Label(error, systemImage: "exclamationmark.circle.fill")
                        .foregroundStyle(.red)
                        .font(.subheadline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let v = model.video { card(v) }
                if model.video == nil, model.phase == .idle, model.error == nil { howTo }
            }
            .padding(Space.l)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollBounceBehavior(.basedOnSize) // no pulling when everything fits on the screen
        .background(Color(.systemGroupedBackground))
        .animation(.bouncy(duration: 0.35), value: model.link.isEmpty)
        .navigationTitle(platform == .tiktok ? LocalizedStringKey("Tải video TikTok") : LocalizedStringKey("Tải video Facebook"))
        .navigationBarTitleDisplayMode(asTab ? .large : .inline)
        .animation(.smooth, value: model.phase)
        .sensoryFeedback(.success, trigger: savedFeedback)
        .sensoryFeedback(.selection, trigger: model.video?.id)
    }

    /// The copied link into the field, then looks for the video at once.
    private func paste() {
        guard let text = UIPasteboard.general.string, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            model.error = String(localized: "Bộ nhớ tạm trống: hãy sao chép link video trước.", bundle: .app)
            return
        }
        focused = false
        model.link = DownloadModel.linkOf(text)
        Task { await model.find() }
    }

    private var input: some View {
        GlassEffectContainer(spacing: Space.s) {
            HStack(spacing: Space.s) {
                HStack {
                    Image(systemName: "link").foregroundStyle(.secondary)
                    TextField(platform == .tiktok ? LocalizedStringKey("Dán link video TikTok") : LocalizedStringKey("Dán link video Facebook"),
                              text: $model.link)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .focused($focused)
                        .onSubmit { Task { await model.find() } }
                    if !model.link.isEmpty {
                        Button { model.link = ""; model.reset() } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Xoá link"))
                    }
                }
                .padding(.horizontal, Space.l)
                .frame(minHeight: Size.field)
                .glassEffect(.regular.interactive(), in: .capsule)

                if model.link.isEmpty {
                    // empty field: the button pastes. Our own button, as big as the search button that replaces it
                    // (the system's paste button cannot be sized); iOS asks "Allow Paste" unless the app is allowed in
                    // Settings → Apps → Extension → Paste from Other Apps.
                    Button(action: paste) {
                        Image(systemName: "doc.on.clipboard")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(width: Size.field, height: Size.field)
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.tint(.accentColor).interactive(), in: .circle)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                    .accessibilityLabel(Text("Dán link"))
                } else {
                    Button {
                        focused = false
                        Task { await model.find() }
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(width: Size.field, height: Size.field)
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.tint(.accentColor).interactive(), in: .circle)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                    .accessibilityLabel(Text("Tìm video"))
                }
            }
        }
    }

    private var howTo: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            if platform == .tiktok {
                Label("Trong TikTok, bấm Chia sẻ → Sao chép liên kết.", systemImage: "1.circle.fill")
            } else {
                Label("Trong Facebook, bấm Chia sẻ → Sao chép liên kết của video hoặc reel (video công khai).", systemImage: "1.circle.fill")
            }
            Label("Quay lại đây, bấm nút Dán.", systemImage: "2.circle.fill")
            Label("Bấm Tải video rồi Lưu vào Ảnh.", systemImage: "3.circle.fill")
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Space.l)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: Radius.card, style: .continuous))
    }

    private func card(_ v: FoundVideo) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            // the box is sized first (the video's shape, fitted in the room it has), the picture fills it after: a
            // picture never sizes the box itself (a frame taller than the room spilled over the whole screen)
            Color.clear
                .aspectRatio(v.aspect, contentMode: .fit)
                .overlay {
                    if v.covers.isEmpty {
                        VideoFrame(url: v.video) // Facebook gives no cover: a frame of the video itself
                    } else {
                        RemoteImage(url: v.covers.first, fallbacks: Array(v.covers.dropFirst()), size: DownloadModel.coverPixels / 3) {
                            Rectangle().fill(Color(.tertiarySystemFill)).overlay { ProgressView() }
                        }
                    }
                }
                .clipShape(.rect(cornerRadius: Radius.inner(Radius.card, padding: Space.l), style: .continuous))
                .overlay(alignment: .bottomLeading) {
                    HStack(spacing: Space.xs) {
                        if v.hd { Text(verbatim: "HD").font(.caption2.bold()) }
                        if v.duration > 0 { Text(Duration.seconds(v.duration).formatted(.time(pattern: .minuteSecond))) }
                        if v.size > 0 { Text(Int64(v.size).formatted(.byteCount(style: .file))) }
                    }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, Space.s)
                    .padding(.vertical, Space.xs)
                    .glassEffect(.regular, in: .capsule)
                    .padding(Space.s)
                }
                // 4/10 of the screen's height: the whole card (cover, name, text, button) fits without scrolling
                .containerRelativeFrame(.vertical) { height, _ in height * 0.4 }
                .frame(maxWidth: .infinity)

            if !v.author.isEmpty {
                Text(verbatim: "@\(v.author)").font(.headline)
            }
            if !v.title.isEmpty {
                Text(v.title).font(.subheadline).foregroundStyle(.secondary).lineLimit(4)
            }

            actions(v)
        }
        .padding(Space.l)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: Radius.card, style: .continuous))
        .transition(.opacity.combined(with: .scale(scale: 0.97)))
    }

    @ViewBuilder private func actions(_ v: FoundVideo) -> some View {
        switch model.phase {
        case .downloading(let part):
            VStack(alignment: .leading, spacing: Space.s) {
                ProgressView(value: part)
                HStack {
                    Text(progressText).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    Spacer()
                    Button("Huỷ", role: .cancel) { model.cancel() }.font(.caption)
                }
            }
        case .ready, .saved:
            let url = model.file
            GlassEffectContainer(spacing: Space.m) {
                HStack(spacing: Space.m) {
                    Button {
                        guard let url else { return }
                        Task {
                            if await PhotoSaver.saveVideo(at: url) {
                                model.markSaved()
                                savedFeedback += 1
                            } else {
                                model.error = String(localized: "Không lưu được vào Ảnh. Hãy cho phép ứng dụng thêm ảnh trong Cài đặt.", bundle: .app)
                            }
                        }
                    } label: {
                        Label(model.phase == .saved ? "Đã lưu vào Ảnh" : "Lưu vào Ảnh",
                              systemImage: model.phase == .saved ? "checkmark" : "square.and.arrow.down")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(model.phase == .saved)
                    if let url {
                        ShareLink(item: url) {
                            Label("Chia sẻ", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.glass)
                    }
                }
                .controlSize(.large)
            }
        default:
            Button(action: model.start) {
                Label("Tải video", systemImage: "arrow.down.circle.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
        }
    }

    private var progressText: String {
        let got = model.received.formatted(.byteCount(style: .file))
        guard model.expected > 0 else { return got }
        return "\(got) / \(model.expected.formatted(.byteCount(style: .file)))"
    }
}

/// A frame of a video at its first second, made on the phone (AVFoundation reads only the start of the file).
private struct VideoFrame: View {
    let url: URL
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill().transition(.opacity)
            } else {
                Rectangle().fill(Color(.tertiarySystemFill)).overlay { ProgressView() }
            }
        }
        .task(id: url) {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: DownloadModel.coverPixels, height: DownloadModel.coverPixels)
            if let frame = try? await generator.image(at: CMTime(seconds: 1, preferredTimescale: 600)).image {
                withAnimation(.easeOut(duration: 0.2)) { image = UIImage(cgImage: frame) }
            }
        }
    }
}
