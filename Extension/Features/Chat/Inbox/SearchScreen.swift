import SwiftUI

/// The search tab: a customer's name or a message's text (Vietnamese accents ignored: "cam on" finds "cảm ơn").
struct SearchScreen: View {
    @Environment(ChatStore.self) private var chat
    @State private var text = ""
    @State private var results: [Conversation] = []
    @State private var searching = false
    @State private var error: String?
    @State private var path: [ChatRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if text.trimmingCharacters(in: .whitespaces).count < 2 {
                    EmptyState(title: "Tìm hội thoại", symbol: "magnifyingglass",
                               text: String(localized: "Nhập tên khách hoặc nội dung tin nhắn, không cần gõ dấu."))
                } else if searching, results.isEmpty {
                    ProgressView()
                } else if let error {
                    EmptyState(title: "Không tìm được", symbol: "wifi.exclamationmark", text: error)
                } else if results.isEmpty {
                    ContentUnavailableView.search(text: text)
                } else {
                    List(results) { c in
                        NavigationLink(value: ChatRoute.conversation(c.id)) { ConversationRow(conversation: c) }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Tìm kiếm")
            .searchable(text: $text, prompt: Text("Tên khách, nội dung tin nhắn"))
            .chatDestinations()
            .task(id: text) { await search() }
        }
    }

    private func search() async {
        let q = text.trimmingCharacters(in: .whitespaces)
        guard q.count >= 2, !chat.locked else { return results = [] }
        try? await Task.sleep(for: .milliseconds(350)) // typing: only the last text is searched
        guard !Task.isCancelled else { return }
        searching = true
        defer { searching = false }
        do {
            results = try await chat.search(q)
            error = nil
        } catch {
            if !error.isCancellation { self.error = error.shownText }
        }
    }
}
