import PhotosUI
import SwiftUI

/// Cài đặt → Giao diện → Hình nền khung chat: none, six ready-made ones, or the user's own (icons they pick, a color,
/// an arrangement made at random and shuffled again on demand), or a photo of theirs. Each is shown as a small
/// conversation. Kept on this iPhone only (nothing goes to the server).
struct WallpaperScreen: View {
    @AppStorage(ChatWallpaper.key) private var raw = ""
    private var wallpaper: ChatWallpaper { ChatWallpaper.decode(raw) }
    @State private var choosingPhoto = false
    @State private var photo: PhotosPickerItem?
    @State private var error: String?

    private let grid = [GridItem(.adaptive(minimum: 96), spacing: Space.m)]

    var body: some View {
        List {
            Section {
                LazyVGrid(columns: grid, spacing: Space.l) {
                    choice("none")
                    ForEach(ChatWallpaper.presets) { p in choice(p.id) }
                    choice("custom")
                    choice("photo")
                }
                .padding(.vertical, Space.s)
            } footer: {
                Text("Hình nền hiện sau tin nhắn trong mọi hội thoại, tự đổi màu theo chế độ sáng / tối. Chỉ lưu trên iPhone này.")
            }

            if wallpaper.isCustom {
                custom
            }
            if wallpaper.isPhoto {
                Section {
                    Button("Chọn ảnh khác", systemImage: "photo.on.rectangle") { choosingPhoto = true }
                }
            }
        }
        .photosPicker(isPresented: $choosingPhoto, selection: $photo, matching: .images)
        .onChange(of: photo) { _, item in
            guard let item else { return }
            photo = nil
            Task { await use(item) }
        }
        .errorAlert($error)
        .navigationTitle("Hình nền khung chat")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: raw)
    }

    private func update(_ change: (inout ChatWallpaper) -> Void) {
        var w = wallpaper
        change(&w)
        withAnimation(.smooth) { raw = w.encoded }
    }

    /// One wallpaper: a small conversation on it, its name, a tick when picked.
    private func choice(_ kind: String) -> some View {
        var shown = wallpaper
        shown.kind = kind
        let picked = wallpaper.kind == kind
        return Button {
            // the photo: picked first when there is none yet (or tapped again to change it)
            if kind == "photo", !WallpaperPhoto.exists || picked {
                choosingPhoto = true
            } else {
                update { $0.kind = kind }
            }
        } label: {
            VStack(spacing: Space.s) {
                WallpaperPreview(wallpaper: shown)
                    .frame(height: 150)
                    .clipShape(.rect(cornerRadius: Space.m, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: Space.m, style: .continuous)
                            .strokeBorder(picked ? Color.accentColor : Color(.separator), lineWidth: picked ? 2.5 : 1)
                    }
                    .overlay {
                        if (kind == "custom" || kind == "photo") && !picked {
                            Image(systemName: kind == "photo" ? "photo.badge.plus" : "paintbrush.pointed.fill")
                                .font(.title2)
                                .foregroundStyle(.white)
                                .padding(Space.m)
                                .glassEffect(.regular, in: .circle)
                        }
                    }
                Text(shown.title)
                    .font(.footnote.weight(picked ? .semibold : .regular))
                    .foregroundStyle(picked ? Color.accentColor : .primary)
                    .lineLimit(1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(shown.title))
        .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
    }

    /// A picked photo saved on this iPhone, then shown.
    private func use(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self), WallpaperPhoto.save(data) else {
            error = String(localized: "Không dùng được ảnh này. Hãy chọn ảnh khác.", bundle: .app)
            return
        }
        update {
            $0.kind = "photo"
            $0.photoVersion = UInt32.random(in: 1...UInt32.max)
        }
    }

    // ---- the user's own ----

    @ViewBuilder private var custom: some View {
        Section {
            ScrollView(.horizontal) {
                HStack(spacing: Space.m) {
                    ForEach(WallpaperPalette.all.indices, id: \.self) { i in
                        let p = WallpaperPalette.all[i]
                        Button {
                            update { $0.palette = i }
                        } label: {
                            Circle()
                                .fill(LinearGradient(colors: [Color(rgb: p.light.top), Color(rgb: p.light.bottom)],
                                                     startPoint: .top, endPoint: .bottom))
                                .frame(width: Size.control, height: Size.control)
                                .overlay {
                                    if wallpaper.palette == i {
                                        Circle().strokeBorder(Color.accentColor, lineWidth: 3)
                                        Image(systemName: "checkmark").font(.headline).foregroundStyle(.white)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Màu \(i + 1)"))
                        .accessibilityAddTraits(wallpaper.palette == i ? .isSelected : [])
                    }
                }
                .padding(.vertical, Space.xs)
            }
            .scrollIndicators(.hidden)
        } header: {
            Text("Màu nền")
        }

        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: Size.control), spacing: Space.s)], spacing: Space.s) {
                ForEach(ChatWallpaper.choices, id: \.self) { s in
                    let on = wallpaper.symbols.contains(s)
                    Button {
                        update { w in
                            if on {
                                if w.symbols.count > 1 { w.symbols.removeAll { $0 == s } }
                            } else if w.symbols.count < ChatWallpaper.maxSymbols {
                                w.symbols.append(s)
                            }
                        }
                    } label: {
                        Image(systemName: s)
                            .font(.title3)
                            .frame(width: Size.control, height: Size.control)
                            .foregroundStyle(on ? Color.white : Color.primary)
                            .background(on ? Color.accentColor : Color(.tertiarySystemFill), in: .circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: s))
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.vertical, Space.xs)
        } header: {
            Text("Biểu tượng")
        } footer: {
            Text("Chọn từ 1 đến \(ChatWallpaper.maxSymbols) biểu tượng. Vị trí, cỡ, góc xoay và hướng do app tự xếp ngẫu nhiên.")
        }

        Section {
            Button("Xếp lại ngẫu nhiên", systemImage: "shuffle") {
                update { $0.seed = UInt32.random(in: 1...UInt32.max) }
            }
        }
    }
}

/// A wallpaper with two bubbles on it (one from the customer, one answer), as it will look in a conversation.
private struct WallpaperPreview: View {
    let wallpaper: ChatWallpaper

    var body: some View {
        WallpaperView(wallpaper: wallpaper, columns: 3)
            .overlay(alignment: .bottom) {
                VStack(spacing: Space.xs) {
                    Capsule()
                        .fill(Color(.secondarySystemBackground))
                        .frame(width: 48, height: 14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Capsule()
                        .fill(Color.accentColor)
                        .frame(width: 40, height: 14)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(Space.s)
            }
    }
}
