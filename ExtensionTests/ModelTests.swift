import Foundation
import Testing
@testable import Extension

/// The app reads the API's answers as the server writes them (D:\Tool\ExtensionApi\src\chat\service.ts).
struct ModelTests {
    @Test func conversationPageDecodes() throws {
        let json = """
        {"conversations":[{"id":"c1","channelId":"ch1","externalId":"psid","customer":{"name":"Khách Một","pictureUrl":null},
        "tagIds":["t1"],"unread":2,"lastMessageAt":"2026-12-05T01:02:03.456Z","lastText":"Còn hàng không?",
        "lastDirection":"in","replyUntil":"2026-12-06T01:02:03.456Z","readAt":null,"pinnedAt":null,"kind":"group"}],
        "next":"2026-12-05T01:02:03.456Z_0123456789abcdef01234567"}
        """
        struct Page: Decodable { var conversations: [Conversation]; var next: String? }
        let page = try JSON.decoder().decode(Page.self, from: Data(json.utf8))
        let c = try #require(page.conversations.first)
        #expect(c.customer.name == "Khách Một")
        #expect(c.unread == 2)
        #expect(c.waiting)
        #expect(c.isGroup)
        #expect(!c.isPinned)
        #expect(c.lastMessageAt == JSON.parseDate("2026-12-05T01:02:03.456Z"))
        #expect(page.next != nil)
    }

    @Test func messageWithAttachmentsAndReply() throws {
        let json = """
        {"id":"m1","conversationId":"c1","direction":"out","text":"","attachments":[{"type":"image","url":"/api/v1/chat/tg/m/m1/0?e=1&s=x"}],
        "sentAt":"2026-12-05T01:02:03.000Z","clientId":"abc","reaction":"❤️","replyTo":{"id":"m0","direction":"in","text":"Hi"}}
        """
        let m = try JSON.decoder().decode(Message.self, from: Data(json.utf8))
        #expect(m.isOut)
        #expect(m.pending == nil)
        #expect(m.replyTo?.id == "m0")
        #expect(AppConfig.url(m.attachments.first?.url)?.absoluteString == "https://thinhnd.id.vn/api/v1/chat/tg/m/m1/0?e=1&s=x")
        #expect(Notifier.preview(of: m).isEmpty == false)
    }

    @Test func eventsDecode() throws {
        let decoder = JSON.decoder()
        let deleted = try decoder.decode(ChatEvent.self, from: Data(#"{"type":"conversation-deleted","id":"c9"}"#.utf8))
        guard case .conversationDeleted("c9") = deleted else { Issue.record("wrong event \(deleted)"); return }
        let unknown = try decoder.decode(ChatEvent.self, from: Data(#"{"type":"something-new"}"#.utf8))
        guard case .reload = unknown else { Issue.record("an unknown event should reload"); return }
    }

    @Test func userPlan() throws {
        let json = #"{"id":"u1","email":"khach@example.test","displayName":"Khách","createdAt":"2026-01-01T00:00:00.000Z","admin":false,"chatUntil":"2020-01-01T00:00:00.000Z"}"#
        let u = try JSON.decoder().decode(User.self, from: Data(json.utf8))
        #expect(!u.hasChat) // ended
        var admin = u
        admin.admin = true
        #expect(admin.hasChat)
    }

    @Test func filterQuery() {
        var f = InboxFilter()
        #expect(f.query().isEmpty)
        #expect(!f.isNarrowed)
        f.show = .unread
        f.channels = ["b", "a"]
        f.tag = "t1"
        let q = Dictionary(uniqueKeysWithValues: f.query(search: " cam on ").map { ($0.name, $0.value ?? "") })
        #expect(q == ["channel": "a,b", "tag": "t1", "unread": "1", "q": "cam on"])
    }
}

struct TikTokTests {
    @Test func linkInSharedText() {
        #expect(DownloadModel.linkOf("Xem video này https://vt.tiktok.com/ZSabc123/ nhé") == "https://vt.tiktok.com/ZSabc123/")
        #expect(DownloadModel.isTikTok("https://www.tiktok.com/@a/video/1"))
        #expect(DownloadModel.isTikTok("vt.tiktok.com/x"))
        #expect(!DownloadModel.isTikTok("https://www.facebook.com/watch?v=1"))
        #expect(!DownloadModel.isTikTok("https://nottiktok.com/x"))
    }

    @Test func answerOfTikwm() throws {
        let json = """
        {"code":0,"msg":"success","data":{"id":"7300","title":"Một video: hay/quá","author":{"unique_id":"shop"},
        "play":"/video/media/play/7300.mp4","hdplay":"https://cdn.example.test/hd.mp4","cover":"/video/cover/7300.webp",
        "duration":15,"size":1000,"hd_size":2000}}
        """
        let v = try DownloadModel.parse(Data(json.utf8))
        #expect(v.hd)
        #expect(v.size == 2000)
        #expect(v.video.absoluteString == "https://cdn.example.test/hd.mp4")
        #expect(v.covers.first?.absoluteString == "https://www.tikwm.com/video/cover/7300.webp")
        #expect(DownloadModel.fileName(v) == "Một video hay quá-7300.mp4")
    }

    @Test func photoPostIsNotAVideo() {
        let json = #"{"code":0,"data":{"id":"1","images":["a.jpg"]}}"#
        #expect(throws: DownloadError.self) { try DownloadModel.parse(Data(json.utf8)) }
    }
}

struct FacebookTests {
    @Test func linksOfFacebook() {
        #expect(VideoPlatform.facebook.accepts("https://www.facebook.com/reel/123"))
        #expect(VideoPlatform.facebook.accepts("https://fb.watch/abcd/"))
        #expect(VideoPlatform.facebook.accepts("m.facebook.com/watch/?v=1"))
        #expect(!VideoPlatform.facebook.accepts("https://www.tiktok.com/@a/video/1"))
        #expect(!VideoPlatform.tiktok.accepts("https://www.facebook.com/reel/123"))
    }

    @Test func videoOfAPage() throws {
        let html = #"""
        <meta property="og:title" content="2,8M lượt xem &#xb7; 1,3K cảm xúc | Video thử &amp; mẫu | Shop Mẫu" />
        "video_id":"123","browser_native_hd_url":null,"browser_native_sd_url":"https:\/\/video.example.test\/v.mp4?a=1\u00262",
        "playable_duration_in_ms":15000,"id":"123","is_live":false,"width":720,"height":1280
        """#
        let v = try FacebookVideo.parse(html, pageURL: URL(string: "https://www.facebook.com/reel/123")!)
        #expect(v.id == "123")
        #expect(v.video.absoluteString == "https://video.example.test/v.mp4?a=1&2")
        #expect(!v.hd)
        #expect(v.title == "Video thử & mẫu")
        #expect(v.author == "Shop Mẫu")
        #expect(v.duration == 15)
        #expect(abs(v.aspect - 720.0 / 1280.0) < 0.001)
        #expect(v.covers.isEmpty)
    }

    @Test func privateVideoHasNoLinks() {
        #expect(throws: DownloadError.self) {
            try FacebookVideo.parse("<html>Đăng nhập Facebook</html>", pageURL: URL(string: "https://www.facebook.com/x")!)
        }
    }
}

struct ZaloTests {
    @Test func qrFromDataURL() {
        // a 1 x 1 PNG
        let png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
        #expect(ZaloConnectSheet.image(fromDataURL: "data:image/png;base64,\(png)") != nil)
        #expect(ZaloConnectSheet.image(fromDataURL: "not a data url") == nil)
    }

    @Test func initialsSkipMarksBeforeTheName() {
        #expect(Avatar.initials(of: "- IT - Nhanh.vn thangcv") == "NT")
        #expect(Avatar.initials(of: "-Dev Hải") == "DH")
        #expect(Avatar.initials(of: "Đỗ Đức Độ") == "ĐĐ")
        #expect(Avatar.initials(of: "🌸 Lan") == "L")
        #expect(Avatar.initials(of: "- | -") == "")
    }

    @Test func wallpaperRoundTrips() {
        var w = ChatWallpaper.none
        #expect(w.look == nil)
        w.kind = "ocean"
        #expect(ChatWallpaper.decode(w.encoded) == w)
        #expect(w.look?.symbols.contains("fish") == true)
        w.kind = "custom"
        w.symbols = ["cat"]
        #expect(w.look?.symbols == ["cat"])
        #expect(ChatWallpaper.decode("not json") == .none)
    }

    /// Chi tiêu cá nhân: a cycle and its entries as the API writes them (ExtensionApi: src/expenses/router.ts).
    @Test func expenseCycleDecodesAndAddsUp() throws {
        let json = """
        {"cycle":{"id":"c1","name":"Tháng 12","startAmount":5000000,"startedAt":"2026-12-01T01:00:00.000Z",
        "endedAt":null,"endAmount":null,"active":true,"added":1000000,"spent":1500000},
        "entries":[{"id":"e1","cycleId":"c1","kind":"out","amount":1500000,"note":null,"categoryId":"k1",
        "at":"2026-12-03T05:00:00.000Z","createdAt":"2026-12-03T05:00:00.000Z"},
        {"id":"e2","cycleId":"c1","kind":"in","amount":1000000,"note":"Lương tháng 12","categoryId":null,
        "at":"2026-12-02T05:00:00.000Z","createdAt":"2026-12-02T05:00:00.000Z"}]}
        """
        struct Detail: Decodable { var cycle: ExpenseCycle; var entries: [ExpenseEntry] }
        let d = try JSON.decoder().decode(Detail.self, from: Data(json.utf8))
        #expect(d.cycle.total == 6_000_000)
        #expect(d.cycle.balance == 4_500_000)
        #expect(d.cycle.remaining == 0.75)
        #expect(d.entries.map(\.kind) == [.spending, .income])
        #expect(d.entries[1].note == "Lương tháng 12")

        var over = d.cycle
        over.spent = 7_000_000
        #expect(over.balance == -1_000_000)
        #expect(over.remaining == 0)
        var empty = d.cycle
        empty.startAmount = 0
        empty.added = 0
        empty.spent = 0
        #expect(empty.remaining == 0)
    }
}
