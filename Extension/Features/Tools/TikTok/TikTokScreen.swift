import SwiftUI

/// Paste a TikTok link, see the video, download it (progress), save to Photos or share (Files, AirDrop...).
struct TikTokScreen: View {
    /// On the menu by itself (Cài đặt → Menu): a large title and the tab bar stays.
    var asTab = false
    @State private var model = TikTokModel()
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
        .navigationTitle("Tải video TikTok")
        .navigationBarTitleDisplayMode(asTab ? .large : .inline)
        .toolbar(asTab ? .visible : .hidden, for: .tabBar)
        .animation(.smooth, value: model.phase)
        .sensoryFeedback(.success, trigger: savedFeedback)
        .sensoryFeedback(.selection, trigger: model.video?.id)
    }

    private var input: some View {
        GlassEffectContainer(spacing: Space.s) {
            HStack(spacing: Space.s) {
                HStack {
                    Image(systemName: "link").foregroundStyle(.secondary)
                    TextField("Dán link video TikTok", text: $model.link)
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
                    // empty field: the button pastes (the system's paste button: no "Allow Paste" question)
                    PasteButton(payloadType: String.self) { strings in
                        guard let text = strings.first else { return }
                        Task { @MainActor in
                            model.link = TikTokModel.linkOf(text)
                            await model.find()
                        }
                    }
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .tint(.accentColor)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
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
            Label("Trong TikTok, bấm Chia sẻ → Sao chép liên kết.", systemImage: "1.circle.fill")
            Label("Quay lại đây, bấm nút Dán.", systemImage: "2.circle.fill")
            Label("Bấm Tải video rồi Lưu vào Ảnh.", systemImage: "3.circle.fill")
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Space.l)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: Radius.card, style: .continuous))
    }

    private func card(_ v: TikTokVideo) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            RemoteImage(url: v.covers.first, fallbacks: Array(v.covers.dropFirst()), size: TikTokModel.coverPixels / 3) {
                Rectangle().fill(Color(.tertiarySystemFill)).overlay { ProgressView() }
            }
            .aspectRatio(9 / 16, contentMode: .fit)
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

    @ViewBuilder private func actions(_ v: TikTokVideo) -> some View {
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
