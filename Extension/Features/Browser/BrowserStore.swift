@preconcurrency import AVFoundation
import Observation
import Synchronization
import UIKit
@preconcurrency import WebKit

/// Trình duyệt: its tabs (kept while the app runs, also when Trình duyệt is left), the favorites, the history, the
/// downloaded videos and the switches (kept between launches). Made with the app but started only when Trình duyệt
/// is first opened (its files, the ad rules, the download session), so the app opens as fast as before.
@Observable
final class BrowserStore {
    private(set) var tabs: [BrowserTab] = []
    var currentID: UUID? = nil
    private(set) var favorites: [SitePage] = []
    private(set) var history: [SitePage] = []
    private(set) var saved: [SavedVideo] = []
    private(set) var downloads: [VideoDownload] = []
    /// An error to show.
    var message: String? = nil

    private(set) var adBlock: Bool
    /// New visits are not written to the history (what is there stays).
    private(set) var noHistory: Bool
    /// How far a double tap on a video jumps, in seconds.
    private(set) var seek: Int
    /// The speed every video plays at (the pages' and the downloaded ones).
    private(set) var speed: Double

    @ObservationIgnored private var adRules: WKContentRuleList?
    /// The private tabs' cookies and storage, in memory only (gone with the last private tab).
    @ObservationIgnored private var privateData: WKWebsiteDataStore?
    /// Started (once, when Trình duyệt is first opened): files read, tabs of the last launch put back.
    @ObservationIgnored private var started = false
    @ObservationIgnored private var memoryWatch: (any NSObjectProtocol)?

    /// An HLS stream read, its quality to pick.
    var choosing: StreamChoice? = nil
    /// A video of a page in the app's own player.
    var playing: PlayerSource? = nil
    /// Reading a stream's qualities.
    private(set) var preparing = false
    /// AVFoundation's downloads of HLS streams (a background session, as it requires).
    @ObservationIgnored private var streamSession: AVAssetDownloadURLSession?
    @ObservationIgnored private var streamItems: [Int: VideoDownload] = [:]

    init() {
        adBlock = UserDefaults.standard.object(forKey: BrowserPrefs.adBlockKey) as? Bool ?? true
        noHistory = UserDefaults.standard.bool(forKey: BrowserPrefs.noHistoryKey)
        seek = BrowserPrefs.seek
        speed = BrowserPrefs.speed
    }

    /// The first time Trình duyệt opens: its lists, the ad rules, the download session, the tabs of the last launch
    /// (each opens its page when shown); memory short later: the tabs not on screen let their page go.
    private func start() {
        guard !started else { return }
        started = true
        favorites = BrowserFiles.load("favorites.json", as: [SitePage].self) ?? []
        history = BrowserFiles.load("history.json", as: [SitePage].self) ?? []
        saved = BrowserFiles.load("videos.json", as: [SavedVideo].self) ?? []
        loadAdRules()
        startStreamSession()
        let session = BrowserFiles.load("tabs.json", as: SavedTabs.self)
        for page in session?.pages ?? [] {
            make(BrowserTab.configuration(privateData: nil), isPrivate: false, pending: page)
        }
        if let index = session?.current, tabs.indices.contains(index) { currentID = tabs[index].id }
        memoryWatch = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            MainActor.assumeIsolated { self.sleepTabs() }
        }
    }

    /// Memory is short: every tab but the one on screen lets its page go (back when it is shown again).
    private func sleepTabs() {
        for tab in tabs where tab.id != currentID { tab.sleep() }
    }

    var current: BrowserTab? { tabs.first { $0.id == currentID } }

    // ---- switches ----

    func setAdBlock(_ on: Bool) {
        adBlock = on
        UserDefaults.standard.set(on, forKey: BrowserPrefs.adBlockKey)
        applyAdRules()
        applyScripts()
        if current?.url != nil { current?.webView.reload() }
    }

    func setNoHistory(_ on: Bool) {
        noHistory = on
        UserDefaults.standard.set(on, forKey: BrowserPrefs.noHistoryKey)
    }

    func setSeek(_ seconds: Int) {
        seek = seconds
        UserDefaults.standard.set(seconds, forKey: BrowserPrefs.seekKey)
        applyScripts()
    }

    func setSpeed(_ value: Double) {
        speed = value
        UserDefaults.standard.set(value, forKey: BrowserPrefs.speedKey)
        applyScripts()
    }

    /// What the page script of every tab is told.
    private var scriptConfig: ScriptConfig {
        ScriptConfig(
            seek: seek, speed: speed,
            labels: ScriptConfig.Labels(
                pip: String(localized: "Hình trong hình", bundle: .app),
                download: String(localized: "Tải video", bundle: .app),
                player: String(localized: "Trình phát", bundle: .app)))
    }

    private func applyScripts() {
        let config = scriptConfig
        tabs.forEach { $0.setScript(config, blockAds: adBlock) }
    }

    // ---- tabs ----

    /// At least one tab: the ones of the last launch the first time (each opens its page when shown), else a new
    /// one (Trình duyệt opened for the first time, or its last tab closed).
    func ensureTab() {
        start()
        if tabs.isEmpty { newTab() }
        if current == nil { currentID = tabs.last?.id }
    }

    @discardableResult
    func newTab(url: URL? = nil, isPrivate: Bool = false) -> BrowserTab {
        let tab = make(configuration(isPrivate: isPrivate), isPrivate: isPrivate)
        if let url { tab.load(url) }
        persistTabs()
        return tab
    }

    private func configuration(isPrivate: Bool) -> WKWebViewConfiguration {
        guard isPrivate else { return BrowserTab.configuration(privateData: nil) }
        let data = privateData ?? WKWebsiteDataStore.nonPersistent()
        privateData = data
        return BrowserTab.configuration(privateData: data)
    }

    @discardableResult
    private func make(_ configuration: WKWebViewConfiguration, isPrivate: Bool, pending: SitePage? = nil) -> BrowserTab {
        let tab = BrowserTab(store: self, configuration: configuration, isPrivate: isPrivate, pending: pending)
        tab.setScript(scriptConfig, blockAds: adBlock)
        tab.setAdRules(adBlock ? adRules : nil, compiled: adRules)
        tabs.append(tab)
        currentID = tab.id
        return tab
    }

    func select(_ tab: BrowserTab) {
        currentID = tab.id
        persistTabs()
    }

    func close(_ tab: BrowserTab) {
        guard let index = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        tab.close()
        tabs.remove(at: index)
        if currentID == tab.id { currentID = tabs.indices.contains(index) ? tabs[index].id : tabs.last?.id }
        dropPrivateData()
        ensureTab()
        persistTabs()
    }

    /// Every tab of one kind (the private ones, or the others) closed.
    func closeAll(isPrivate: Bool) {
        let closing = tabs.filter { $0.isPrivate == isPrivate }
        closing.forEach { $0.close() }
        tabs.removeAll { $0.isPrivate == isPrivate }
        if current == nil { currentID = tabs.last?.id }
        dropPrivateData()
        ensureTab()
        persistTabs()
    }

    /// The last private tab closed: what it kept (cookies, sign-ins) goes with it.
    private func dropPrivateData() {
        if !tabs.contains(where: \.isPrivate) { privateData = nil }
    }

    /// An address or words typed in the bar, or a page picked from a list: in the tab on screen.
    func open(_ url: URL) {
        ensureTab()
        current?.load(url)
    }

    /// A page finished loading: in the history and the tabs to put back (not a private tab's).
    func pageFinished(_ tab: BrowserTab) {
        guard !tab.isPrivate else { return }
        record(tab)
        persistTabs()
    }

    /// The tabs (not the private ones) and the one on screen, for the next launch.
    private func persistTabs() {
        var pages: [SitePage] = []
        var shown: Int?
        for tab in tabs where !tab.isPrivate {
            let page = tab.url.map { SitePage(url: $0, title: tab.title) } ?? tab.pending
            guard let page else { continue }
            if tab.id == currentID { shown = pages.count }
            pages.append(page)
        }
        BrowserFiles.save(SavedTabs(pages: pages, current: shown), "tabs.json")
    }

    // ---- favorites, history ----

    func isFavorite(_ url: URL?) -> Bool {
        guard let url else { return false }
        return favorites.contains { $0.url.absoluteString == url.absoluteString }
    }

    /// The star of the address bar: the page on screen into the favorites, or out of them (a private tab's too).
    func toggleFavorite(_ tab: BrowserTab) {
        guard let url = tab.url else { return }
        if isFavorite(url) {
            favorites.removeAll { $0.url.absoluteString == url.absoluteString }
        } else {
            favorites.insert(SitePage(url: url, title: tab.title), at: 0)
        }
        BrowserFiles.save(favorites, "favorites.json")
    }

    func removeFavorite(_ page: SitePage) {
        favorites.removeAll { $0.id == page.id }
        BrowserFiles.save(favorites, "favorites.json")
    }

    /// A page finished loading: in the history (newest first, at most 1000), unless "Không lưu lịch sử" is on.
    private func record(_ tab: BrowserTab) {
        guard !noHistory, let url = tab.webView.url, ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return }
        if let first = history.first, first.url.absoluteString == url.absoluteString {
            history[0].title = tab.title
            history[0].date = .now
        } else {
            history.insert(SitePage(url: url, title: tab.title), at: 0)
            if history.count > 1000 { history.removeLast(history.count - 1000) }
        }
        BrowserFiles.save(history, "history.json")
    }

    /// The favorites, then the history, whose address or title has the words typed (the bar's suggestions).
    func suggestions(_ text: String) -> [SitePage] {
        let words = text.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return Array(favorites.prefix(8)) }
        var seen = Set<String>()
        return (favorites + history)
            .filter { $0.url.absoluteString.localizedCaseInsensitiveContains(words) || $0.title.localizedCaseInsensitiveContains(words) }
            .filter { seen.insert($0.url.absoluteString).inserted }
            .prefix(8)
            .map { $0 }
    }

    // ---- ad blocker ----

    /// The rules compiled by WebKit at an earlier launch (compiled only the first time, or when they change: a new
    /// identifier).
    private func loadAdRules() {
        guard let store = WKContentRuleListStore.default() as WKContentRuleListStore? else { return }
        // WebKit answers on the main thread
        store.lookUpContentRuleList(forIdentifier: AdRules.identifier) { [weak self] found, _ in
            guard let self else { return }
            MainActor.assumeIsolated {
                if let found {
                    self.useAdRules(found)
                } else {
                    self.compileAdRules(store)
                }
            }
        }
    }

    private func compileAdRules(_ store: WKContentRuleListStore) {
        store.compileContentRuleList(
            forIdentifier: AdRules.identifier, encodedContentRuleList: AdRules.json
        ) { [weak self] compiled, _ in
            guard let self, let compiled else { return }
            MainActor.assumeIsolated { self.useAdRules(compiled) }
        }
    }

    private func useAdRules(_ list: WKContentRuleList) {
        adRules = list
        applyAdRules()
    }

    private func applyAdRules() {
        tabs.forEach { $0.setAdRules(adBlock ? adRules : nil, compiled: adRules) }
    }

    // ---- downloads ----

    /// A button under a video of the page: download it, or play it in the app's own player (with the page's
    /// headers, from where it was). A blob video the page gives no file or playlist for cannot.
    func videoAction(_ action: VideoAction, from tab: BrowserTab) {
        guard let video = action.video else {
            message = String(localized: "Trang này không cho lấy video này (video phát từ dữ liệu tạm của trang).", bundle: .app)
            return
        }
        switch action.kind {
        case .download:
            download(video, from: tab)
        case .player:
            Task {
                let fields = await headers(for: video, webView: tab.webView)
                playing = PlayerSource(
                    url: video.url, title: video.title, headers: fields, start: action.time,
                    duration: action.duration)
            }
        }
    }

    /// A video of the page into the app's own data, with its progress in "Video đã tải".
    /// A plain file: at once. An HLS stream: its qualities read first (one: at once; more: to pick).
    func download(_ video: PageVideo, from tab: BrowserTab) {
        guard !downloads.contains(where: { $0.video.url == video.url && $0.failure == nil }) else { return }
        if video.stream {
            Task { await prepareStream(video, webView: tab.webView) }
            return
        }
        let item = VideoDownload(video: video)
        downloads.insert(item, at: 0)
        Task { await start(item, webView: tab.webView) }
    }

    /// What the page itself would send: its address as the referer, the browser's name, the site's cookies (a video
    /// behind a sign-in).
    func headers(for video: PageVideo, webView: WKWebView) async -> [String: String] {
        var fields: [String: String] = [:]
        if let page = video.page { fields["Referer"] = page.absoluteString }
        if let agent = try? await webView.evaluateJavaScript("navigator.userAgent") as? String {
            fields["User-Agent"] = agent
        }
        let host = video.url.host() ?? ""
        let cookies = await webView.configuration.websiteDataStore.httpCookieStore.allCookies().filter { cookie in
            let domain = cookie.domain.hasPrefix(".") ? String(cookie.domain.dropFirst()) : cookie.domain
            return host == domain || host.hasSuffix("." + domain)
        }
        for (field, value) in HTTPCookie.requestHeaderFields(with: cookies) {
            fields[field] = value
        }
        return fields
    }

    private func start(_ item: VideoDownload, webView: WKWebView) async {
        var request = URLRequest(url: item.video.url)
        for (field, value) in await headers(for: item.video, webView: webView) {
            request.setValue(value, forHTTPHeaderField: field)
        }
        guard downloads.contains(where: { $0 === item }) else { return } // cancelled meanwhile

        let relay = DownloadRelay(
            folder: BrowserFiles.videos, name: UUID().uuidString,
            progress: { [weak item] done, total in
                guard let item else { return }
                Task { @MainActor in item.update(done, total) }
            },
            finished: { [weak self, weak item] result in
                guard let self, let item else { return }
                Task { @MainActor in await self.finish(item, result) }
            })
        let session = URLSession(configuration: .default, delegate: relay, delegateQueue: nil)
        let task = session.downloadTask(with: request)
        item.task = task
        task.resume()
        session.finishTasksAndInvalidate()
    }

    private func finish(_ item: VideoDownload, _ result: Result<URL, any Error>) async {
        switch result {
        case .success(let file):
            let video = SavedVideo(
                title: item.title, file: file.lastPathComponent, page: item.video.page,
                size: BrowserFiles.size(of: file), duration: item.duration)
            downloads.removeAll { $0 === item }
            saved.insert(video, at: 0)
            BrowserFiles.save(saved, "videos.json")
            await Self.makeThumbnail(of: video.url, to: video.thumbnail)
            // the list shows the picture once it is there
            if let index = saved.firstIndex(where: { $0.id == video.id }) { saved[index] = video }
        case .failure(let error):
            if (error as NSError).code == NSURLErrorCancelled { return }
            item.failure = error.localizedDescription
        }
    }

    // ---- HLS streams ----

    /// The session of the HLS downloads, once per launch; what the last launch left unfinished is dropped.
    private func startStreamSession() {
        let relay = StreamRelay { [weak self] id, location, error in
            guard let self else { return }
            Task { @MainActor in await self.streamEnded(id, location, error) }
        }
        let session = AVAssetDownloadURLSession(
            configuration: .background(withIdentifier: "vn.id.thinhnd.extension.hls"),
            assetDownloadDelegate: relay, delegateQueue: nil)
        streamSession = session
        Task {
            for task in await session.allTasks { task.cancel() }
        }
    }

    /// The stream's length and qualities (read with the page's headers). A live stream cannot be downloaded.
    private func prepareStream(_ video: PageVideo, webView: WKWebView) async {
        guard !preparing else { return }
        preparing = true
        defer { preparing = false }
        let fields = await headers(for: video, webView: webView)
        let asset = AVURLAsset(url: video.url, options: ["AVURLAssetHTTPHeaderFieldsKey": fields])
        do {
            let (length, variants) = try await asset.load(.duration, .variants)
            guard length.isNumeric, length.seconds > 0 else {
                message = String(localized: "Đây là video phát trực tiếp, không tải được.", bundle: .app)
                return
            }
            let choice = StreamChoice(
                video: video, asset: asset, duration: length.seconds,
                qualities: StreamQuality.list(variants, duration: length.seconds))
            if choice.qualities.count <= 1 {
                startStream(choice, quality: choice.qualities.first)
            } else {
                choosing = choice
            }
        } catch {
            message = String(localized: "Không đọc được video: \(error.localizedDescription)", bundle: .app)
        }
    }

    /// The stream in the quality picked (none: the one iOS picks), with its progress in "Video đã tải".
    func startStream(_ choice: StreamChoice, quality: StreamQuality?) {
        choosing = nil
        guard let session = streamSession else { return }
        let item = VideoDownload(video: choice.video)
        item.duration = choice.duration
        downloads.insert(item, at: 0)
        let configuration = AVAssetDownloadConfiguration(asset: choice.asset, title: item.title)
        if let quality {
            configuration.primaryContentConfiguration.variantQualifiers = [
                AVAssetVariantQualifier(variant: quality.variant),
            ]
        }
        let task = session.makeAssetDownloadTask(downloadConfiguration: configuration)
        item.task = task
        item.watch(task.progress)
        streamItems[task.taskIdentifier] = item
        task.resume()
    }

    /// A stream's download ended: its package into the videos folder (iOS plays it without the network).
    private func streamEnded(_ id: Int, _ location: URL?, _ error: (any Error)?) async {
        guard let item = streamItems.removeValue(forKey: id) else {
            // left by the last launch
            if let location { try? FileManager.default.removeItem(at: location) }
            return
        }
        if let error {
            if let location { try? FileManager.default.removeItem(at: location) }
            await finish(item, .failure(error))
            return
        }
        guard let location else {
            await finish(item, .failure(DownloadFailure.notVideo))
            return
        }
        let target = BrowserFiles.videos.appending(path: UUID().uuidString + ".movpkg", directoryHint: .isDirectory)
        do {
            try FileManager.default.moveItem(at: location, to: target)
            await finish(item, .success(target))
        } catch {
            await finish(item, .failure(error))
        }
    }

    func cancel(_ item: VideoDownload) {
        item.task?.cancel()
        downloads.removeAll { $0 === item }
    }

    func delete(_ video: SavedVideo) {
        try? FileManager.default.removeItem(at: video.url)
        try? FileManager.default.removeItem(at: video.thumbnail)
        saved.removeAll { $0.id == video.id }
        BrowserFiles.save(saved, "videos.json")
    }

    /// The first picture of a downloaded video, for its list.
    private nonisolated static func makeThumbnail(of video: URL, to file: URL) async {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: video))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 480, height: 480)
        guard let picture = try? await generator.image(at: CMTime(seconds: 1, preferredTimescale: 600)).image,
              let data = UIImage(cgImage: picture).jpegData(compressionQuality: 0.8)
        else { return }
        try? data.write(to: file, options: .atomic)
    }
}

/// A video being downloaded.
@Observable
final class VideoDownload: Identifiable {
    let id = UUID()
    let video: PageVideo
    private(set) var received: Int64 = 0
    private(set) var total: Int64 = 0
    /// An HLS stream's progress (AVFoundation's, by the length downloaded).
    private(set) var streamFraction: Double? = nil
    var failure: String? = nil
    /// Its length (a stream's is read before it starts).
    var duration: Double
    @ObservationIgnored var task: URLSessionTask?
    @ObservationIgnored private var progressWatch: NSKeyValueObservation?

    init(video: PageVideo) {
        self.video = video
        duration = video.duration
    }

    /// 0...1, or nil while the size is not known.
    var fraction: Double? {
        if let streamFraction { return streamFraction }
        return total > 0 ? Double(received) / Double(total) : nil
    }

    /// The page's title, else its site, else the file's name.
    var title: String {
        let title = video.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? (video.page?.host() ?? video.url.lastPathComponent) : title
    }

    /// A stream's progress, as AVFoundation counts it.
    func watch(_ progress: Progress) {
        progressWatch = progress.observe(\.fractionCompleted, options: [.initial]) { @Sendable [weak self] progress, _ in
            let value = progress.fractionCompleted
            guard let self else { return }
            Task { @MainActor in self.streamFraction = value }
        }
    }

    func update(_ received: Int64, _ total: Int64) {
        self.received = received
        self.total = total
    }
}

/// Why a download failed.
nonisolated enum DownloadFailure: LocalizedError {
    case status(Int)
    case notVideo

    var errorDescription: String? {
        switch self {
        case .status(let code): String(localized: "Máy chủ trả về mã \(code).", bundle: .app)
        case .notVideo: String(localized: "Tệp tải về không phải video.", bundle: .app)
        }
    }
}

/// A stream read, waiting for its quality.
struct StreamChoice: Identifiable {
    let id = UUID()
    let video: PageVideo
    let asset: AVURLAsset
    let duration: Double
    let qualities: [StreamQuality]
}

/// A quality of a stream: its height, its bit rate, about how big the video will be.
struct StreamQuality: Identifiable {
    let id = UUID()
    let variant: AVAssetVariant
    let height: Int
    let bitRate: Double
    let size: Int64

    /// The qualities with a picture, best first, one per height (all of them when none says its picture).
    static func list(_ variants: [AVAssetVariant], duration: Double) -> [StreamQuality] {
        let withPicture = variants.filter { $0.videoAttributes != nil }
        var seen = Set<Int>()
        return (withPicture.isEmpty ? variants : withPicture)
            .map { variant in
                let rate = variant.peakBitRate ?? variant.averageBitRate ?? 0
                return StreamQuality(
                    variant: variant, height: Int(variant.videoAttributes?.presentationSize.height ?? 0),
                    bitRate: rate, size: Int64(rate * duration / 8))
            }
            .sorted { $0.bitRate > $1.bitRate }
            .filter { $0.height == 0 || seen.insert($0.height).inserted }
    }
}

/// The HLS session's delegate: where each package was put, then the end of its download.
private nonisolated final class StreamRelay: NSObject, AVAssetDownloadDelegate, Sendable {
    private let locations = Mutex<[Int: URL]>([:])
    let ended: @Sendable (Int, URL?, (any Error)?) -> Void

    init(ended: @escaping @Sendable (Int, URL?, (any Error)?) -> Void) {
        self.ended = ended
    }

    /// Where the package goes, said when it starts (newer iOS) and again when it is done.
    func urlSession(
        _ session: URLSession, assetDownloadTask: AVAssetDownloadTask, willDownloadTo location: URL
    ) {
        locations.withLock { $0[assetDownloadTask.taskIdentifier] = location }
    }

    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didFinishDownloadingTo location: URL) {
        locations.withLock { $0[assetDownloadTask.taskIdentifier] = location }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let location = locations.withLock { $0.removeValue(forKey: task.taskIdentifier) }
        ended(task.taskIdentifier, location, error)
    }
}

/// URLSession's delegate for one download: its progress, then the file moved into the videos folder.
private nonisolated final class DownloadRelay: NSObject, URLSessionDownloadDelegate, Sendable {
    let folder: URL
    let name: String
    let progress: @Sendable (Int64, Int64) -> Void
    let finished: @Sendable (Result<URL, any Error>) -> Void

    init(
        folder: URL, name: String, progress: @escaping @Sendable (Int64, Int64) -> Void,
        finished: @escaping @Sendable (Result<URL, any Error>) -> Void
    ) {
        self.folder = folder
        self.name = name
        self.progress = progress
        self.finished = finished
    }

    func urlSession(
        _ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64
    ) {
        progress(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let response = downloadTask.response as? HTTPURLResponse else {
            finished(.failure(DownloadFailure.notVideo))
            return
        }
        guard (200..<300).contains(response.statusCode) else {
            finished(.failure(DownloadFailure.status(response.statusCode)))
            return
        }
        let type = response.mimeType?.lowercased() ?? ""
        if type.hasPrefix("text/") || type.contains("json") || type.contains("mpegurl") {
            finished(.failure(DownloadFailure.notVideo))
            return
        }
        let target = folder.appending(path: name + "." + Self.fileExtension(response))
        do {
            try FileManager.default.moveItem(at: location, to: target)
            finished(.success(target))
        } catch {
            finished(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        if let error { finished(.failure(error)) }
    }

    private static func fileExtension(_ response: HTTPURLResponse) -> String {
        let known = ["mp4", "m4v", "mov", "webm"]
        if let ext = response.url?.pathExtension.lowercased(), known.contains(ext) { return ext }
        switch response.mimeType?.lowercased() {
        case "video/quicktime": return "mov"
        case "video/webm": return "webm"
        case "video/x-m4v": return "m4v"
        default: return "mp4"
        }
    }
}
