import Foundation
import Observation

/// What the inbox shows: one of the quick views, narrowed to some channels or a tag.
nonisolated struct InboxFilter: Equatable, Sendable, Codable {
    nonisolated enum Show: String, Codable, Sendable, CaseIterable { case all, unread, waiting, hidden }

    var show: Show = .all
    /// Channels picked in the filter; empty = every channel shown in the inbox.
    var channels: Set<String> = []
    var tag: String?

    var isNarrowed: Bool { show != .all || !channels.isEmpty || tag != nil }

    func query(search: String = "") -> [URLQueryItem] {
        var q: [URLQueryItem] = []
        if !channels.isEmpty { q.append(.init(name: "channel", value: channels.sorted().joined(separator: ","))) }
        if let tag { q.append(.init(name: "tag", value: tag)) }
        switch show {
        case .all: break
        case .unread: q.append(.init(name: "unread", value: "1"))
        case .waiting: q.append(.init(name: "waiting", value: "1"))
        case .hidden: q.append(.init(name: "hidden", value: "1"))
        }
        let text = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { q.append(.init(name: "q", value: text)) }
        return q
    }
}

/// Chat's state for the whole app: channels, tags, the inbox list and the realtime stream. The open conversation
/// (ThreadModel) listens to the same events through `listen`.
@Observable
final class ChatStore {
    let api: APIClient
    private let stream = EventStream()

    private(set) var channels: [Channel] = []
    private(set) var tags: [Tag] = []
    private(set) var telegramReady = false
    private(set) var zaloReady = false
    /// The account has no Chat plan (403 CHAT_LOCKED): the app shows how to pay.
    private(set) var locked = false
    private(set) var conversations: [Conversation] = []
    private(set) var next: String?
    private(set) var loading = false
    private(set) var loadingMore = false
    private(set) var error: String?
    private(set) var live: EventStream.State = .offline
    /// The last time the list came from the server.
    private(set) var updatedAt: Date?
    /// The server has given the channels / the tags since sign-in: until then an empty list means "not known yet"
    /// (screens show a spinner), not "none".
    private(set) var channelsLoaded = false
    private(set) var tagsLoaded = false

    var filter = InboxFilter() {
        didSet {
            guard filter != oldValue else { return }
            UserDefaults.standard.set(try? JSON.encoder().encode(filter), forKey: "inbox.filter")
            Task { await loadConversations() }
        }
    }

    /// The conversation on screen (no alert for its messages).
    var openConversationId: String?
    /// A message of a customer arrived (the app posts an alert when it should).
    var onIncoming: ((Conversation, Message) -> Void)?

    /// The newest hidden conversations ("Đoạn chat đã ẩn" at the top of the inbox; opened with Face ID).
    private(set) var hidden: [Conversation] = []
    /// More hidden conversations than those read.
    private(set) var hiddenMore = false

    private var listeners: [UUID: (ChatEvent) -> Void] = [:]
    private var started = false

    init(api: APIClient) {
        self.api = api
        if let data = UserDefaults.standard.data(forKey: "inbox.filter"),
           let saved = try? JSON.decoder().decode(InboxFilter.self, from: data) {
            filter = saved
        }
        if filter.show == .hidden { filter.show = .all } // hidden ones are behind Face ID now, not a filter
    }

    var unreadTotal: Int { conversations.reduce(0) { $0 + ($1.isMuted ? 0 : $1.unread) } }

    func channel(_ id: String) -> Channel? { channels.first { $0.id == id } }
    func tag(_ id: String) -> Tag? { tags.first { $0.id == id } }

    // ---- lifecycle ----

    /// Signed in: the cached inbox at once, then the server's; the realtime stream while in the foreground.
    func start() async {
        if !started {
            started = true
            channels = Cache.read([Channel].self, "channels") ?? []
            tags = Cache.read([Tag].self, "tags") ?? []
            if filter == InboxFilter(), let cached = Cache.read([Conversation].self, "inbox") { conversations = cached }
        }
        resume()
        await refresh()
    }

    /// Back in the foreground.
    func resume() {
        guard !locked else { return }
        stream.start(
            api: api,
            onState: { [weak self] state in self?.live = state },
            onLocked: { [weak self] in self?.locked = true },
            onEvent: { [weak self] event in self?.apply(event) })
    }

    /// In the background: the stream stops (iOS would end it anyway).
    func pause() {
        stream.stop()
        live = .offline
    }

    /// Signed out: nothing of the account stays in memory.
    func reset() {
        pause()
        started = false
        channels = []
        tags = []
        conversations = []
        next = nil
        hidden = []
        hiddenMore = false
        locked = false
        error = nil
        updatedAt = nil
        channelsLoaded = false
        tagsLoaded = false
    }

    func refresh() async {
        async let c: Void = loadChannels()
        async let t: Void = loadTags()
        async let l: Void = loadConversations()
        async let h: Void = loadHidden()
        _ = await (c, t, l, h)
    }

    /// The first page of hidden conversations (their names for the row, how many).
    func loadHidden() async {
        struct Answer: Decodable { var conversations: [Conversation]; var next: String? }
        var query = InboxFilter()
        query.show = .hidden
        if let a: Answer = try? await api.send("GET", "chat/conversations", query: query.query()) {
            hidden = a.conversations
            hiddenMore = a.next != nil
        }
    }

    /// Chat was paid meanwhile: try again.
    func unlock() async {
        locked = false
        resume()
        await refresh()
    }

    // ---- channels and tags ----

    func loadChannels() async {
        struct Answer: Decodable { var channels: [Channel]; var telegram: Bool?; var zalo: Bool? }
        do {
            let a: Answer = try await api.send("GET", "chat/channels")
            channels = a.channels
            telegramReady = a.telegram ?? false
            zaloReady = a.zalo ?? false
            Cache.write(a.channels, "channels")
            channelsLoaded = true
        } catch {
            handle(error)
        }
    }

    func loadTags() async {
        struct Answer: Decodable { var tags: [Tag] }
        if let a: Answer = try? await api.send("GET", "chat/tags") {
            tags = a.tags
            Cache.write(a.tags, "tags")
            tagsLoaded = true
        }
    }

    func setTags(_ list: [Tag]) {
        tags = list
        Cache.write(list, "tags")
    }

    func upsert(_ channel: Channel) {
        if let i = channels.firstIndex(where: { $0.id == channel.id }) { channels[i] = channel } else { channels.append(channel) }
        Cache.write(channels, "channels")
    }

    func removeChannel(_ id: String) {
        channels.removeAll { $0.id == id }
        conversations.removeAll { $0.channelId == id }
        hidden.removeAll { $0.channelId == id }
        filter.channels.remove(id)
        Cache.write(channels, "channels")
    }

    /// The channels listed in the inbox (at least one).
    func setShown(_ ids: Set<String>) async throws {
        struct Answer: Decodable { var channels: [Channel] }
        let a: Answer = try await api.send("PUT", "chat/channels/shown", json: ["ids": Array(ids)])
        channels = a.channels
        Cache.write(a.channels, "channels")
        await loadConversations()
    }

    // ---- the inbox ----

    func loadConversations() async {
        struct Answer: Decodable { var conversations: [Conversation]; var next: String? }
        loading = true
        defer { loading = false }
        let asked = filter
        do {
            let a: Answer = try await api.send("GET", "chat/conversations", query: asked.query())
            guard asked == filter else { return } // the filter changed meanwhile: its own load wins
            conversations = a.conversations
            next = a.next
            error = nil
            updatedAt = .now
            if asked == InboxFilter() { Cache.write(a.conversations, "inbox") }
        } catch {
            handle(error)
        }
    }

    func loadMore() async {
        struct Answer: Decodable { var conversations: [Conversation]; var next: String? }
        guard let cursor = next, !loadingMore else { return }
        loadingMore = true
        defer { loadingMore = false }
        let asked = filter
        do {
            let a: Answer = try await api.send(
                "GET", "chat/conversations", query: asked.query() + [.init(name: "before", value: cursor)])
            guard asked == filter else { return }
            let known = Set(conversations.map(\.id))
            conversations += a.conversations.filter { !known.contains($0.id) }
            next = a.next
        } catch {
            handle(error)
        }
    }

    /// Searched conversations (name or a message's text, accents ignored).
    func search(_ text: String) async throws -> [Conversation] {
        struct Answer: Decodable { var conversations: [Conversation] }
        let a: Answer = try await api.send("GET", "chat/conversations", query: InboxFilter().query(search: text))
        return a.conversations
    }

    // ---- one conversation ----

    private func change(_ id: String, _ path: String, _ body: [String: Bool]) async throws {
        struct Answer: Decodable { var conversation: Conversation }
        let a: Answer = try await api.send("PUT", "chat/conversations/\(id)/\(path)", json: body)
        place(a.conversation)
    }

    func setPinned(_ c: Conversation, _ on: Bool) async throws { try await change(c.id, "pin", ["pinned": on]) }
    func setHidden(_ c: Conversation, _ on: Bool) async throws { try await change(c.id, "hide", ["hidden": on]) }
    func setMuted(_ c: Conversation, _ on: Bool) async throws { try await change(c.id, "mute", ["muted": on]) }
    func setLocked(_ c: Conversation, _ on: Bool) async throws { try await change(c.id, "lock", ["locked": on]) }

    func setTags(of c: Conversation, _ ids: [String]) async throws {
        struct Answer: Decodable { var conversation: Conversation }
        let a: Answer = try await api.send("PUT", "chat/conversations/\(c.id)/tags", json: ["tagIds": ids])
        place(a.conversation)
    }

    func markRead(_ id: String) async {
        struct Answer: Decodable { var conversation: Conversation }
        if let i = conversations.firstIndex(where: { $0.id == id }) { conversations[i].unread = 0 }
        if let a: Answer = try? await api.send("POST", "chat/conversations/\(id)/read") { place(a.conversation) }
    }

    /// Every unread conversation of the channels shown (or of those picked in the filter) marked read.
    func markAllRead() async throws -> Int {
        struct Answer: Decodable { var read: Int }
        let a: Answer = try await api.send(
            "POST", "chat/conversations/read-all", json: ["channels": Array(filter.channels)])
        for i in conversations.indices { conversations[i].unread = 0 }
        if filter.show == .unread { conversations = [] }
        return a.read
    }

    // ---- realtime ----

    /// The open conversation hears every event too; the returned id stops it.
    func listen(_ fn: @escaping (ChatEvent) -> Void) -> UUID {
        let id = UUID()
        listeners[id] = fn
        return id
    }

    func stopListening(_ id: UUID) { listeners[id] = nil }

    private func apply(_ event: ChatEvent) {
        switch event {
        case .message(let c, let m):
            place(c, moved: true)
            if m.direction == "in", !c.isMuted, c.id != openConversationId { onIncoming?(c, m) }
        case .messageChanged: break
        case .conversation(let c): place(c)
        case .conversationDeleted(let id):
            conversations.removeAll { $0.id == id }
            hidden.removeAll { $0.id == id }
        case .channel(let ch): upsert(ch)
        case .channelDeleted(let id): removeChannel(id)
        case .tags(let list): setTags(list)
        case .reload: Task { await refresh() }
        }
        for fn in listeners.values { fn(event) }
    }

    /// A conversation as the server now has it: replaced in the list, placed by its time (pinned ones first), or
    /// left out when the filter would not list it.
    func place(_ c: Conversation, moved: Bool = false) {
        placeHidden(c)
        let index = conversations.firstIndex { $0.id == c.id }
        guard fits(c) else {
            if let index { conversations.remove(at: index) }
            return
        }
        if let index, !moved, conversations[index].isPinned == c.isPinned {
            conversations[index] = c
            return
        }
        if let index { conversations.remove(at: index) }
        let at = conversations.firstIndex { other in
            if other.isPinned != c.isPinned { return c.isPinned }
            return other.lastMessageAt < c.lastMessageAt
        } ?? conversations.endIndex
        // past the last loaded one: it belongs to a page not read yet
        if at == conversations.endIndex, next != nil, index == nil { return }
        conversations.insert(c, at: at)
    }

    /// Keeps the hidden list in step: in it (newest first) while hidden, out of it once shown again.
    private func placeHidden(_ c: Conversation) {
        hidden.removeAll { $0.id == c.id }
        guard c.isHidden else { return }
        let at = hidden.firstIndex { $0.lastMessageAt < c.lastMessageAt } ?? hidden.endIndex
        hidden.insert(c, at: at)
    }

    private func fits(_ c: Conversation) -> Bool {
        if let ch = channel(c.channelId), !ch.isShown { return false }
        if !filter.channels.isEmpty, !filter.channels.contains(c.channelId) { return false }
        if let tag = filter.tag, !c.tagIds.contains(tag) { return false }
        switch filter.show {
        case .all: return !c.isHidden
        case .unread: return !c.isHidden && c.unread > 0
        case .waiting: return !c.isHidden && c.waiting
        case .hidden: return c.isHidden
        }
    }

    private func handle(_ error: Error) {
        if let e = error as? APIError, e.code == "CHAT_LOCKED" {
            locked = true
            pause()
            return
        }
        if error.isCancellation { return }
        self.error = error.shownText
    }
}
