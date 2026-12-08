import SwiftUI

/// Which conversations the inbox lists: a quick view, some channels, a tag.
struct FilterMenu: View {
    @Environment(ChatStore.self) private var chat

    var body: some View {
        @Bindable var chat = chat
        Menu {
            Picker("Hiển thị", selection: $chat.filter.show) {
                Label("Tất cả", systemImage: "tray").tag(InboxFilter.Show.all)
                Label("Chưa đọc", systemImage: "envelope.badge").tag(InboxFilter.Show.unread)
                Label("Chờ trả lời", systemImage: "clock").tag(InboxFilter.Show.waiting)
            }
            let shown = chat.channels.filter(\.isShown)
            if shown.count > 1 {
                Menu {
                    ForEach(shown) { ch in
                        Toggle(isOn: Binding(
                            get: { chat.filter.channels.contains(ch.id) },
                            set: { on in
                                if on { chat.filter.channels.insert(ch.id) } else { chat.filter.channels.remove(ch.id) }
                            })
                        ) {
                            Text(verbatim: "\(ch.name) · \(ch.provider.title)")
                        }
                    }
                } label: {
                    Label("Kênh", systemImage: "bubble.left.and.bubble.right")
                }
            }
            if !chat.tags.isEmpty {
                Picker(selection: $chat.filter.tag) {
                    Text("Mọi tag").tag(String?.none)
                    ForEach(chat.tags) { t in Text(t.name).tag(Optional(t.id)) }
                } label: {
                    Label("Tag", systemImage: "tag")
                }
                .pickerStyle(.menu)
            }
            if chat.filter.isNarrowed {
                Divider()
                Button(role: .destructive) { chat.filter = InboxFilter() } label: {
                    Label("Bỏ lọc", systemImage: "xmark.circle")
                }
            }
        } label: {
            Label("Lọc", systemImage: chat.filter.isNarrowed
                  ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
    }
}
