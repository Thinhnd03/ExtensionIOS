import Foundation
import Observation

/// Where a video comes from: each has its own tool (Tiện ích, and on the menu by itself).
nonisolated enum VideoPlatform: String, Sendable {
    case tiktok, facebook

    /// The link is one of this platform's.
    func accepts(_ link: String) -> Bool {
        guard let host = URL(string: link.hasPrefix("http") ? link : "https://\(link)")?.host()?.lowercased() else { return false }
        let domains = self == .tiktok ? ["tiktok.com"] : ["facebook.com", "fb.watch", "fb.com"]
        return domains.contains { host == $0 || host.hasSuffix(".\($0)") }
    }
}

/// A video found from its link: TikTok's as tikwm.com gives it, Facebook's as its page holds it.
nonisolated struct FoundVideo: Sendable, Equatable {
    var id: String
    var title: String
    var author: String
    var video: URL
    /// The cover: a small portrait JPEG first (fastest to load), then the larger WebP. Empty (Facebook): a frame
    /// of the video itself is shown.
    var covers: [URL]
    var duration: Int
    var size: Int
    var hd: Bool
    /// Width / height (TikTok: 9:16).
    var aspect: Double = 9.0 / 16.0
}

/// A video link → the original video file, downloaded with its progress, then saved to Photos or shared.
/// TikTok: the free tikwm.com API (no TikTok logo), as the web tool does. Facebook: the video's own page, read on
/// the phone (VideoToolkit's servers are not used).
@Observable
final class DownloadModel {
    enum Phase: Equatable { case idle, finding, found, downloading(Double), ready(URL), saved }

    var link = ""
    private(set) var phase = Phase.idle
    private(set) var video: FoundVideo?
    private(set) var received: Int64 = 0
    private(set) var expected: Int64 = 0
    /// The downloaded file (kept after it is saved, for sharing).
    private(set) var file: URL?
    var error: String?

    let platform: VideoPlatform
    private var download: Task<Void, Never>?

    init(platform: VideoPlatform = .tiktok) {
        self.platform = platform
    }
    /// The cover's size on screen, in pixels (300 pt at 3x): the prefetch and the card ask for the same one.
    static let coverPixels: CGFloat = 900

    private nonisolated static let api = URL(string: "https://www.tikwm.com")!

    /// The first link in a pasted text ("Xem video này https://vt.tiktok.com/xyz/ ...").
    static func linkOf(_ text: String) -> String {
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        let range = NSRange(text.startIndex..., in: text)
        if let found = detector?.firstMatch(in: text, range: range)?.url { return found.absoluteString }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func isTikTok(_ link: String) -> Bool { VideoPlatform.tiktok.accepts(link) }

    func find() async {
        let clean = Self.linkOf(link)
        link = clean
        reset()
        guard !clean.isEmpty else { return }
        guard platform.accepts(clean) else {
            error = platform == .tiktok
                ? String(localized: "Đây không phải link TikTok. Hãy dán link video TikTok (Chia sẻ → Sao chép liên kết).", bundle: .app)
                : String(localized: "Đây không phải link Facebook. Hãy dán link video Facebook (Chia sẻ → Sao chép liên kết).", bundle: .app)
            return
        }
        phase = .finding
        do {
            let found: FoundVideo
            if platform == .facebook {
                found = try await FacebookVideo.find(clean)
            } else {
                var c = URLComponents(url: Self.api.appending(path: "api/"), resolvingAgainstBaseURL: false)!
                c.queryItems = [.init(name: "url", value: clean), .init(name: "hd", value: "1")]
                let (data, _) = try await URLSession.shared.data(from: c.url!)
                found = try Self.parse(data)
            }
            // the cover starts loading now, while the card appears (the card's image joins this download)
            if let cover = found.covers.first {
                Task { _ = await ImagePipeline.shared.image(cover, pixels: Self.coverPixels) }
            }
            video = found
            phase = .found
        } catch {
            phase = .idle
            if !error.isCancellation {
                self.error = String(localized: "Không lấy được video: \(error.localizedDescription)", bundle: .app)
            }
        }
    }

    nonisolated static func parse(_ data: Data) throws -> FoundVideo {
        nonisolated struct Answer: Decodable {
            nonisolated struct Author: Decodable { var unique_id: String?; var nickname: String? }
            nonisolated struct Info: Decodable {
                var id: String
                var title: String?
                var author: Author?
                var play: String?
                var hdplay: String?
                var cover: String?
                var origin_cover: String?
                var duration: Int?
                var size: Int?
                var hd_size: Int?
                var images: [String]?
            }
            var code: Int
            var msg: String?
            var data: Info?
        }
        let a = try JSONDecoder().decode(Answer.self, from: data)
        guard a.code == 0, let d = a.data else { throw DownloadError(message: a.msg ?? "") }
        guard let link = d.hdplay ?? d.play, let url = absolute(link) else {
            throw DownloadError(message: d.images != nil
                ? String(localized: "Đây là bài đăng ảnh, không phải video.", bundle: .app)
                : String(localized: "Không tìm thấy video.", bundle: .app))
        }
        let hd = d.hdplay != nil
        return FoundVideo(
            id: d.id, title: d.title ?? "", author: d.author?.unique_id ?? d.author?.nickname ?? "",
            video: url, covers: [d.cover, d.origin_cover].compactMap { $0.flatMap(absolute) }, duration: d.duration ?? 0,
            size: (hd ? d.hd_size : d.size) ?? 0, hd: hd)
    }

    private nonisolated static func absolute(_ link: String) -> URL? {
        guard !link.isEmpty else { return nil }
        return link.hasPrefix("http") ? URL(string: link) : URL(string: link, relativeTo: api)?.absoluteURL
    }

    /// Downloads the video into a temporary file named after its title.
    func start() {
        guard let video else { return }
        download?.cancel()
        received = 0
        expected = Int64(video.size)
        phase = .downloading(0)
        download = Task {
            do {
                // the download task holds the model until it ends (or is cancelled) anyway
                let temporary = try await Downloader.download(video.video) { got, total in
                    Task { @MainActor in self.progress(got, total) }
                }
                let target = FileManager.default.temporaryDirectory.appending(path: Self.fileName(video, platform: platform))
                try? FileManager.default.removeItem(at: target)
                try FileManager.default.moveItem(at: temporary, to: target)
                file = target
                phase = .ready(target)
            } catch {
                phase = .found
                if !error.isCancellation {
                    self.error = String(localized: "Tải không thành công: \(error.localizedDescription)", bundle: .app)
                }
            }
        }
    }

    func cancel() {
        download?.cancel()
        download = nil
        phase = video == nil ? .idle : .found
    }

    func markSaved() { phase = .saved }

    func reset() {
        download?.cancel()
        video = nil
        file = nil
        phase = .idle
        error = nil
    }

    private func progress(_ got: Int64, _ total: Int64) {
        guard case .downloading = phase else { return }
        received = got
        if total > 0 { expected = total }
        phase = .downloading(expected > 0 ? min(1, Double(got) / Double(expected)) : 0)
    }

    static func fileName(_ v: FoundVideo, platform: VideoPlatform = .tiktok) -> String {
        let base = v.title
            .components(separatedBy: CharacterSet(charactersIn: "\\/:*?\"<>|#\n\r\t"))
            .joined(separator: " ")
            .split(separator: " ").joined(separator: " ")
        let short = String(base.prefix(60)).trimmingCharacters(in: .whitespaces)
        return "\(short.isEmpty ? platform.rawValue : short)-\(v.id).mp4"
    }
}

nonisolated struct DownloadError: LocalizedError {
    var message: String
    var errorDescription: String? { message.isEmpty ? nil : message }
}

/// A download with its progress (URLSession's delegate), into a temporary file.
nonisolated final class Downloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let onProgress: @Sendable (Int64, Int64) -> Void
    private var continuation: CheckedContinuation<URL, Error>?

    private init(onProgress: @escaping @Sendable (Int64, Int64) -> Void) {
        self.onProgress = onProgress
    }

    static func download(_ url: URL, progress: @escaping @Sendable (Int64, Int64) -> Void) async throws -> URL {
        let delegate = Downloader(onProgress: progress)
        let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let task = session.downloadTask(with: url)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<URL, Error>) in
                delegate.continuation = c
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        onProgress(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        if let http = downloadTask.response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            finish(.failure(DownloadError(message: "HTTP \(http.statusCode)")))
            return
        }
        // the file is deleted when this returns: keep it under another name
        let keep = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".mp4")
        do {
            try FileManager.default.moveItem(at: location, to: keep)
            finish(.success(keep))
        } catch {
            finish(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error { finish(.failure(error)) }
    }

    private func finish(_ result: Result<URL, Error>) {
        guard let c = continuation else { return }
        continuation = nil
        c.resume(with: result)
    }
}
