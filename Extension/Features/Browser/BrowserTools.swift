import SwiftUI

/// An HLS stream with several qualities: which one to download (height, bit rate, about how big).
struct StreamQualityScreen: View {
    let choice: StreamChoice
    @Environment(BrowserStore.self) private var store

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(choice.qualities) { quality in
                        Button { store.startStream(choice, quality: quality) } label: {
                            HStack(spacing: Space.m) {
                                VStack(alignment: .leading, spacing: Space.xxs) {
                                    if quality.height > 0 {
                                        Text(verbatim: "\(quality.height)p").font(.body.weight(.semibold))
                                    } else {
                                        Text("Chất lượng gốc").font(.body.weight(.semibold))
                                    }
                                    if quality.bitRate > 0 {
                                        Text(verbatim: (quality.bitRate / 1_000_000).formatted(.number.precision(.fractionLength(1))) + " Mb/s")
                                            .font(.footnote)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer(minLength: 0)
                                if quality.size > 0 {
                                    Text(verbatim: "≈ " + quality.size.formatted(.byteCount(style: .file)))
                                        .font(.subheadline.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .tint(.primary)
                    }
                } header: {
                    Text(verbatim: choice.video.title)
                } footer: {
                    Text("Dài \(length). Video tải về chỉ xem được trong app.")
                }
            }
            .navigationTitle("Chọn chất lượng")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Huỷ", systemImage: "xmark") { store.choosing = nil }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var length: String {
        Duration.seconds(choice.duration)
            .formatted(.time(pattern: choice.duration >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }
}

/// The page's article alone (no ads, no menus): its title, its text and pictures, in the size picked.
struct ReaderScreen: View {
    let tab: BrowserTab
    @Environment(\.dismiss) private var dismiss
    @AppStorage("browser.readerSize") private var size = 18.0
    @State private var article: ReaderArticle? = nil
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Group {
                if let article, !article.blocks.isEmpty {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: Space.l) {
                            Text(verbatim: article.site)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(verbatim: article.title)
                                .font(.system(size: size * 1.5, weight: .bold, design: .serif))
                            ForEach(Array(article.blocks.enumerated()), id: \.offset) { _, block in
                                blockView(block)
                            }
                        }
                        .textSelection(.enabled)
                        .padding(Space.l)
                        .frame(maxWidth: 720)
                        .frame(maxWidth: .infinity)
                    }
                } else if loaded {
                    EmptyState(
                        title: "Không có bài để đọc", symbol: "doc.plaintext",
                        text: String(localized: "Trang này không có đoạn văn nào đủ dài.", bundle: .app))
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("Chế độ đọc")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong", systemImage: "checkmark") { dismiss() }
                }
                ToolbarItemGroup(placement: .bottomBar) {
                    Button("Chữ nhỏ hơn", systemImage: "textformat.size.smaller") { size = max(14, size - 2) }
                        .disabled(size <= 14)
                    Spacer()
                    Button("Chữ lớn hơn", systemImage: "textformat.size.larger") { size = min(30, size + 2) }
                        .disabled(size >= 30)
                }
            }
        }
        .task {
            article = await tab.article()
            loaded = true
        }
    }

    @ViewBuilder private func blockView(_ block: ReaderArticle.Block) -> some View {
        switch block.kind {
        case "h":
            Text(verbatim: block.text)
                .font(.system(size: size * 1.2, weight: .semibold, design: .serif))
                .padding(.top, Space.s)
        case "li":
            HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                Text(verbatim: "•")
                Text(verbatim: block.text)
            }
            .font(.system(size: size, design: .serif))
        case "quote":
            Text(verbatim: block.text)
                .font(.system(size: size, design: .serif).italic())
                .padding(.leading, Space.m)
                .overlay(alignment: .leading) {
                    Rectangle().fill(.tint).frame(width: Space.xs / 2)
                }
        case "caption":
            Text(verbatim: block.text)
                .font(.footnote)
                .foregroundStyle(.secondary)
        case "img":
            AsyncImage(url: URL(string: block.text)) { image in
                image.resizable().scaledToFit()
            } placeholder: {
                Color.secondary.opacity(0.1).frame(height: Size.chart)
            }
            .clipShape(.rect(cornerRadius: Radius.inner(Radius.card, padding: Space.l), style: .continuous))
        default:
            Text(verbatim: block.text)
                .font(.system(size: size, design: .serif))
                .lineSpacing(size * 0.35)
        }
    }
}

/// The parts of pages hidden by hand, per site: one taken off shows again.
struct HiddenPartsScreen: View {
    @Environment(BrowserStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.hidden.keys.sorted(), id: \.self) { host in
                    Section {
                        ForEach(store.hidden[host] ?? [], id: \.self) { selector in
                            Text(verbatim: selector)
                                .font(.footnote.monospaced())
                                .lineLimit(2)
                                .swipeActions {
                                    Button("Hiện lại", systemImage: "eye", role: .destructive) {
                                        store.unhide(selector, on: host)
                                    }
                                }
                        }
                    } header: {
                        Text(verbatim: host)
                    }
                }
            }
            .overlay {
                if store.hidden.isEmpty {
                    EmptyState(
                        title: "Chưa ẩn phần tử nào", symbol: "eye.slash",
                        text: String(localized: "Trên một trang, mở menu ··· → Ẩn phần tử trên trang, rồi chạm vào phần muốn ẩn.", bundle: .app))
                }
            }
            .navigationTitle("Phần tử đã ẩn")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong", systemImage: "checkmark") { dismiss() }
                }
            }
        }
    }
}
