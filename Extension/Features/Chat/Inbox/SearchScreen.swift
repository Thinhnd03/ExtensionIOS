import SwiftUI

/// The conversations found by the inbox's search field: a customer's name or a message's text (Vietnamese accents
/// ignored: "cam on" finds "cảm ơn"). Shown in place of the inbox while something is typed.
struct SearchResults: View {
    let text: String

    @Environment(ChatStore.self) private var chat
    @State private var results: [Conversation] = []
    @State private var searching = false
    @State private var error: String?

    private var query: String { text.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        Group {
            if query.count < 2 {
                EmptyState(title: "Tìm hội thoại", symbol: "magnifyingglass",
                           text: String(localized: "Nhập tên khách hoặc nội dung tin nhắn, không cần gõ dấu.", bundle: .app))
            } else if searching, results.isEmpty {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error {
                EmptyState(title: "Không tìm được", symbol: "wifi.exclamationmark", text: error)
            } else if results.isEmpty {
                ContentUnavailableView.search(text: query)
            } else {
                List(results) { c in ConversationLink(conversation: c) }
                .listStyle(.plain)
            }
        }
        .task(id: query) { await search() }
    }

    private func search() async {
        guard query.count >= 2, !chat.locked else { return results = [] }
        try? await Task.sleep(for: .milliseconds(350)) // typing: only the last text is searched
        guard !Task.isCancelled else { return }
        searching = true
        defer { searching = false }
        do {
            results = try await chat.search(query)
            error = nil
        } catch {
            if !error.isCancellation { self.error = error.shownText }
        }
    }
}
