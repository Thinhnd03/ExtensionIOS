import SwiftUI

/// Cài đặt → Giao diện: light or dark (or as the iPhone is) and the app's language, both applied at once.
struct AppearanceScreen: View {
    @AppStorage(AppTheme.key) private var theme = AppTheme.system
    @AppStorage(AppLanguage.key) private var language = AppLanguage.system
    // @AppStorage(ChatWallpaper.key) private var wallpaper = "" // CHAT-HIDDEN

    var body: some View {
        List {
            Section {
                HStack(alignment: .top, spacing: Space.m) {
                    ForEach(AppTheme.allCases) { t in
                        ThemeChoice(theme: t, picked: theme == t) {
                            withAnimation(.smooth) { theme = t }
                        }
                    }
                }
                .cardInsets()
            } header: {
                Text("Chế độ")
            } footer: {
                Text("Tự động: đổi sáng / tối cùng iPhone.")
            }

            // CHAT-HIDDEN
            // Section {
            //     NavigationLink {
            //         WallpaperScreen()
            //     } label: {
            //         LabeledContent("Hình nền khung chat") { Text(ChatWallpaper.decode(wallpaper).title) }
            //     }
            // }

            Section {
                ForEach(AppLanguage.allCases) { l in
                    Button {
                        language = l
                    } label: {
                        HStack(spacing: Space.s) {
                            if let name = l.nativeName {
                                Text(verbatim: name)
                            } else {
                                Text("Theo ngôn ngữ của iPhone")
                            }
                            Spacer()
                            if language == l {
                                Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(.tint)
                            }
                        }
                        .contentShape(.rect)
                    }
                    .tint(.primary)
                    .accessibilityAddTraits(language == l ? .isSelected : [])
                }
            } header: {
                Text("Ngôn ngữ")
            }
        }
        .navigationTitle("Giao diện")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: theme)
    }
}

/// One of the three looks: a small drawing of a screen in that look, its name, a tick when picked.
private struct ThemeChoice: View {
    let theme: AppTheme
    let picked: Bool
    let pick: () -> Void

    var body: some View {
        Button(action: pick) {
            VStack(spacing: Space.s) {
                preview
                    .frame(height: 96)
                    .clipShape(.rect(cornerRadius: Space.m, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: Space.m, style: .continuous)
                            .strokeBorder(picked ? Color.accentColor : Color(.separator), lineWidth: picked ? 2.5 : 1)
                    }
                // one line for all three (a name on two lines pushed its circle lower than the others')
                Label(title, systemImage: theme.symbol)
                    .labelStyle(.titleAndIcon)
                    .font(.footnote.weight(picked ? .semibold : .regular))
                    .foregroundStyle(picked ? Color.accentColor : .primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(picked ? Color.accentColor : Color(.tertiaryLabel))
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
    }

    private var title: LocalizedStringKey {
        switch theme {
        case .system: "Tự động"
        case .light: "Sáng"
        case .dark: "Tối"
        }
    }

    /// A tiny screen: background, a title bar and two rows, in the look's colors (half and half for the system).
    @ViewBuilder private var preview: some View {
        switch theme {
        case .light: mini(.light)
        case .dark: mini(.dark)
        case .system:
            HStack(spacing: 0) {
                mini(.light)
                mini(.dark)
            }
        }
    }

    private func mini(_ scheme: ColorScheme) -> some View {
        let dark = scheme == .dark
        let bg = dark ? Color(white: 0.08) : Color(white: 0.96)
        let line = dark ? Color(white: 0.28) : Color(white: 0.82)
        return VStack(alignment: .leading, spacing: Space.xs + Space.xxs) {
            Capsule().fill(line).frame(width: 28, height: 6)
            ForEach(0..<2, id: \.self) { _ in
                HStack(spacing: Space.xs) {
                    Circle().fill(Color.accentColor.opacity(0.8)).frame(width: 12, height: 12)
                    Capsule().fill(line).frame(height: 5)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(Space.s)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(bg)
    }
}
