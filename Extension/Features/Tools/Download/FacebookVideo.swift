import Foundation

/// A Facebook video from its link (a video, a reel, fb.watch, a shared link): its page, read on the phone as a
/// browser would, holds the video's own files (browser_native_hd_url / _sd_url). Only public videos: one that needs
/// signing in to Facebook has none in its page.
nonisolated enum FacebookVideo {
    static func find(_ link: String) async throws -> FoundVideo {
        guard let url = URL(string: link.hasPrefix("http") ? link : "https://\(link)") else {
            throw DownloadError(message: String(localized: "Link không hợp lệ.", bundle: .app))
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        // as a desktop browser opening the page (the mobile site has no video links in it)
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
            forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
        request.setValue("vi-VN,vi;q=0.9,en;q=0.8", forHTTPHeaderField: "Accept-Language")
        request.setValue("navigate", forHTTPHeaderField: "Sec-Fetch-Mode")
        request.setValue("document", forHTTPHeaderField: "Sec-Fetch-Dest")
        request.setValue("none", forHTTPHeaderField: "Sec-Fetch-Site")
        let (data, response) = try await URLSession.shared.data(for: request)
        let html = String(decoding: data, as: UTF8.self)
        return try parse(html, pageURL: response.url ?? url)
    }

    /// The video of a Facebook page's HTML.
    static func parse(_ html: String, pageURL: URL) throws -> FoundVideo {
        let hd = string("browser_native_hd_url", in: html) ?? string("playable_url_quality_hd", in: html)
        let sd = string("browser_native_sd_url", in: html) ?? string("playable_url", in: html)
        guard let link = hd ?? sd, let video = URL(string: link) else {
            throw DownloadError(message: String(
                localized: "Không tìm thấy video. Video phải để chế độ công khai (không cần đăng nhập Facebook mới xem được).",
                bundle: .app))
        }
        let id = first(#""video_id":"(\d+)""#, in: html) ?? idFromLink(pageURL) ?? String(abs(link.hashValue))
        // the page's title: "2,8M lượt xem · 1,3K cảm xúc | <the video's text> | <the Page>"
        let og = meta("og:title", in: html) ?? meta("twitter:title", in: html) ?? ""
        let parts = og.components(separatedBy: " | ").map { $0.trimmingCharacters(in: .whitespaces) }
        let title = parts.count >= 3 ? parts[1..<(parts.count - 1)].joined(separator: " | ") : (parts.first ?? "")
        let author = parts.count >= 2 ? parts[parts.count - 1] : ""
        let ms = first(#""playable_duration_in_ms":(\d+)"#, in: html).flatMap(Int.init) ?? 0
        var aspect = 16.0 / 9.0
        if let w = first(#""id":"\#(id)"[^{}]{0,400}?"width":(\d+)"#, in: html).flatMap(Double.init),
           let h = first(#""id":"\#(id)"[^{}]{0,400}?"height":(\d+)"#, in: html).flatMap(Double.init), w > 0, h > 0 {
            aspect = w / h
        }
        return FoundVideo(
            id: id, title: title, author: author == "Facebook" ? "" : author, video: video, covers: [],
            duration: ms / 1000, size: 0, hd: hd != nil, aspect: aspect)
    }

    /// The video's number in its link (/videos/123, /reel/123, ?v=123).
    private static func idFromLink(_ url: URL) -> String? {
        if let v = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "v" })?.value,
           v.allSatisfy(\.isNumber) { return v }
        return url.pathComponents.last { !$0.isEmpty && $0.allSatisfy(\.isNumber) }
    }

    /// A JSON string field of the page ("key":"value", escapes read as JSON does).
    private static func string(_ key: String, in html: String) -> String? {
        guard let raw = first(#""\#(key)":"((?:[^"\\]|\\.)*)""#, in: html), !raw.isEmpty else { return nil }
        return (try? JSONDecoder().decode(String.self, from: Data("\"\(raw)\"".utf8))) ?? raw
    }

    /// A <meta property="og:..." content="..."> of the page, its HTML entities read.
    private static func meta(_ property: String, in html: String) -> String? {
        let escaped = NSRegularExpression.escapedPattern(for: property)
        guard let raw = first(#"<meta (?:property|name)="\#(escaped)" content="([^"]*)""#, in: html) else { return nil }
        return entities(raw)
    }

    private static func entities(_ text: String) -> String {
        var out = text
        for (name, char) in [("&amp;", "&"), ("&quot;", "\""), ("&#039;", "'"), ("&#39;", "'"), ("&lt;", "<"), ("&gt;", ">")] {
            out = out.replacingOccurrences(of: name, with: char)
        }
        // &#xb7; &#183;
        let numeric = try? NSRegularExpression(pattern: "&#(x?)([0-9a-fA-F]+);")
        let ns = out as NSString
        var result = ""
        var last = 0
        for m in numeric?.matches(in: out, range: NSRange(location: 0, length: ns.length)) ?? [] {
            result += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            let hex = ns.substring(with: m.range(at: 1)) == "x"
            let digits = ns.substring(with: m.range(at: 2))
            if let code = UInt32(digits, radix: hex ? 16 : 10), let scalar = Unicode.Scalar(code) {
                result.unicodeScalars.append(scalar)
            }
            last = m.range.location + m.range.length
        }
        result += ns.substring(from: last)
        return result
    }

    /// The first capture group of *pattern* in *text*.
    private static func first(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              m.numberOfRanges > 1, let r = Range(m.range(at: 1), in: text)
        else { return nil }
        return String(text[r])
    }
}
