import Foundation
import SwiftData

/// One cached answer of the API (the list of channels, the first page of the inbox, a conversation's latest
/// messages), so the app shows them at once when opened and while offline. The server stays the source of truth:
/// each is replaced by the fresh answer as soon as it arrives.
@Model
final class CachedBlob {
    @Attribute(.unique) var key: String
    var data: Data
    var updatedAt: Date

    init(key: String, data: Data, updatedAt: Date = .now) {
        self.key = key
        self.data = data
        self.updatedAt = updatedAt
    }
}

enum Cache {
    /// Conversations whose messages are kept (the most recently opened ones).
    private static let maxThreads = 40

    static let container: ModelContainer? = {
        let config = ModelConfiguration("Cache", schema: Schema([CachedBlob.self]), isStoredInMemoryOnly: false)
        return try? ModelContainer(for: CachedBlob.self, configurations: config)
    }()

    private static var context: ModelContext? { container?.mainContext }

    /// Every blob (a few dozen at most: filtering them here is cheaper than a predicate's setup).
    private static func all() -> [CachedBlob] {
        guard let context else { return [] }
        return (try? context.fetch(FetchDescriptor<CachedBlob>())) ?? []
    }

    static func read<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let blob = all().first(where: { $0.key == key }) else { return nil }
        return try? JSON.decoder().decode(T.self, from: blob.data)
    }

    static func write(_ value: some Encodable, _ key: String) {
        guard let context, let data = try? JSON.encoder().encode(value) else { return }
        if let blob = all().first(where: { $0.key == key }) {
            blob.data = data
            blob.updatedAt = .now
        } else {
            context.insert(CachedBlob(key: key, data: data))
        }
        if key.hasPrefix("thread.") { trimThreads() }
        try? context.save()
    }

    /// Only the latest *maxThreads* conversations keep their messages.
    private static func trimThreads() {
        guard let context else { return }
        let threads = all().filter { $0.key.hasPrefix("thread.") }.sorted { $0.updatedAt > $1.updatedAt }
        for old in threads.dropFirst(maxThreads) { context.delete(old) }
    }

    /// Signed out: nothing of the account stays on the phone.
    static func clearAll() {
        guard let context else { return }
        try? context.delete(model: CachedBlob.self)
        try? context.save()
    }
}
