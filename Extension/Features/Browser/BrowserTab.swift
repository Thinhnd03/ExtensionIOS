import Observation
import UIKit
@preconcurrency import WebKit

/// A button under a video of the page was tapped: download it, or play it in the app's own player.
nonisolated struct VideoAction: Sendable {
    nonisolated enum Kind: String, Sendable {
        case download, player
    }

    let kind: Kind
    /// Its file or HLS playlist (nil: the page gives none the app can use, a blob video).
    let url: URL?
    let page: URL?
    let title: String
    /// Where it was (the player goes on from there).
    let time: Double
    let duration: Double
    let stream: Bool

    var video: PageVideo? {
        url.map {
            PageVideo(url: $0, stream: stream, page: page, title: title, duration: duration)
        }
    }
}

/// One tab of Trình duyệt: its own web view, kept while the tab is open, so its page, its history and where it was
/// scrolled stay as they were when another tab is shown. A private tab keeps nothing (no history, no cookies kept,
/// not reopened at the next launch).
@Observable
final class BrowserTab: Identifiable {
    let id = UUID()
    let webView: WKWebView
    let isPrivate: Bool
    private(set) var title = ""
    private(set) var url: URL? = nil
    private(set) var progress = 0.0
    private(set) var isLoading = false
    private(set) var canGoBack = false
    private(set) var canGoForward = false
    /// Scrolled down: the bar is hidden, only the page shows (scrolled up: back).
    private(set) var compact = false
    /// A tab of the last launch, opened when it is first shown.
    private(set) var pending: SitePage? = nil
    /// How it looked when last left (the tabs' grid).
    var snapshot: UIImage? = nil

    @ObservationIgnored weak var store: BrowserStore?
    private let relay = TabRelay()
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []
    @ObservationIgnored private var lastOffset: CGFloat = 0

    /// A new tab, or the one a page opens (a link to a new window: WebKit's configuration, with this tab's own
    /// scripts).
    init(store: BrowserStore, configuration: WKWebViewConfiguration, isPrivate: Bool, pending: SitePage? = nil) {
        self.store = store
        self.isPrivate = isPrivate
        self.pending = pending
        configuration.userContentController = WKUserContentController()
        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsLinkPreview = true
        relay.tab = self
        webView.navigationDelegate = relay
        webView.uiDelegate = relay
        let controller = webView.configuration.userContentController
        controller.add(relay, name: BrowserScript.actionHandler)
        observations = [
            watch(\.title), watch(\.url), watch(\.estimatedProgress), watch(\.isLoading), watch(\.canGoBack),
            watch(\.canGoForward),
            webView.scrollView.observe(\.contentOffset, options: [.new]) { [weak self] scroll, _ in
                guard let self else { return }
                MainActor.assumeIsolated { self.scrolled(scroll) }
            },
        ]
        if let pending { title = pending.title }
    }

    /// A WebKit configuration for a new tab: videos play in the page and in their little window, a player may take
    /// the full screen itself (so the gestures work there too), Safari's name in the user agent (sites give their
    /// full page). A private tab's data is kept in memory only.
    static func configuration(privateData: WKWebsiteDataStore?) -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.allowsPictureInPictureMediaPlayback = true
        configuration.preferences.isElementFullscreenEnabled = true
        configuration.applicationNameForUserAgent = "Version/26.0 Mobile/15E148 Safari/604.1"
        if let privateData { configuration.websiteDataStore = privateData }
        return configuration
    }

    private func watch<Value>(_ path: KeyPath<WKWebView, Value>) -> NSKeyValueObservation {
        webView.observe(path, options: []) { [weak self] _, _ in
            guard let self else { return }
            MainActor.assumeIsolated { self.sync() }
        }
    }

    /// What the web view says, written only when it changed (each write redraws the bar).
    private func sync() {
        if pending == nil {
            set(\.title, webView.title ?? "")
            set(\.url, webView.url)
        }
        set(\.progress, webView.estimatedProgress)
        set(\.isLoading, webView.isLoading)
        set(\.canGoBack, webView.canGoBack)
        set(\.canGoForward, webView.canGoForward)
    }

    private func set<Value: Equatable>(_ path: ReferenceWritableKeyPath<BrowserTab, Value>, _ value: Value) {
        if self[keyPath: path] != value { self[keyPath: path] = value }
    }

    /// Scrolling down (by the finger) hides the bar; up, or the top of the page, shows it again.
    private func scrolled(_ scroll: UIScrollView) {
        let offset = scroll.contentOffset.y
        let delta = offset - lastOffset
        let top = -scroll.adjustedContentInset.top
        if offset <= top + Space.xs {
            if compact { compact = false }
        } else if scroll.isTracking || scroll.isDecelerating {
            if delta > Space.m, !compact {
                compact = true
            } else if delta < -Space.m, compact {
                compact = false
            }
        }
        if abs(delta) > Space.m || !(scroll.isTracking || scroll.isDecelerating) { lastOffset = offset }
    }

    // ---- what the store sets ----

    /// The page script with the settings (pages already open take them at once), and YouTube's ad remover while
    /// the ad blocker is on (from the next page loaded).
    func setScript(_ config: ScriptConfig, blockAds: Bool) {
        let controller = webView.configuration.userContentController
        controller.removeAllUserScripts()
        controller.addUserScript(WKUserScript(
            source: BrowserScript.source(config), injectionTime: .atDocumentStart, forMainFrameOnly: false))
        if blockAds {
            controller.addUserScript(WKUserScript(
                source: BrowserScript.youtube, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        }
        webView.evaluateJavaScript(BrowserScript.update(config), completionHandler: nil)
    }

    /// The ad blocker on (`rules`) or off.
    func setAdRules(_ rules: WKContentRuleList?, compiled: WKContentRuleList?) {
        let controller = webView.configuration.userContentController
        if let compiled { controller.remove(compiled) }
        if let rules { controller.add(rules) }
    }

    func load(_ url: URL) {
        pending = nil
        webView.load(URLRequest(url: url))
    }

    /// Memory is short and the tab is not on screen: its page goes (an empty one instead), it comes back when the
    /// tab is shown (`wake`).
    func sleep() {
        guard pending == nil, let url else { return }
        pending = SitePage(url: url, title: title)
        webView.stopLoading()
        webView.loadHTMLString("", baseURL: nil)
    }

    /// A tab of the last launch, or one asleep, shown: its page now.
    func wake() {
        guard let page = pending else { return }
        load(page.url)
    }

    /// The tab is closed: nothing of it keeps running.
    func close() {
        webView.stopLoading()
        webView.configuration.userContentController.removeAllScriptMessageHandlers()
        observations.forEach { $0.invalidate() }
        observations = []
    }

    // ---- what WebKit says (through the relay) ----

    fileprivate func committed() {
        compact = false
        lastOffset = 0
        sync()
    }

    fileprivate func finished() {
        sync()
        store?.pageFinished(self)
    }

    fileprivate func failed(_ error: any Error) {
        sync()
        let error = error as NSError
        // stopped, replaced by another page, or a file WebKit hands to its player: not a failure
        if error.domain == NSURLErrorDomain, error.code == NSURLErrorCancelled { return }
        if error.domain == "WebKitErrorDomain", error.code == 102 || error.code == 204 { return }
        store?.message = String(localized: "Không mở được trang: \(error.localizedDescription)", bundle: .app)
    }

    fileprivate func receivedAction(_ body: [String: Any]) {
        guard let kind = (body["action"] as? String).flatMap({ VideoAction.Kind(rawValue: $0) }) else { return }
        let address = body["url"] as? String ?? ""
        let action = VideoAction(
            kind: kind, url: address.isEmpty ? nil : URL(string: address),
            page: (body["page"] as? String).flatMap { URL(string: $0) }, title: body["title"] as? String ?? "",
            time: (body["time"] as? NSNumber)?.doubleValue ?? 0,
            duration: (body["duration"] as? NSNumber)?.doubleValue ?? 0,
            stream: (body["stream"] as? NSNumber)?.boolValue ?? false)
        store?.videoAction(action, from: self)
    }

    fileprivate func openInNewTab(_ url: URL) {
        store?.newTab(url: url, isPrivate: isPrivate)
    }

}

/// WebKit's delegates for a tab (apart from it: WebKit keeps the script handler, which must not keep the tab).
private final class TabRelay: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    weak var tab: BrowserTab?

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        tab?.committed()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        tab?.finished()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        tab?.failed(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        tab?.failed(error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }

    /// Links that are not web pages (phone, mail, App Store) go to the app that opens them.
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = navigationAction.request.url, let scheme = url.scheme?.lowercased() else { return .allow }
        if ["http", "https", "about", "data", "blob", "file", "javascript"].contains(scheme) { return .allow }
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
        return .cancel
    }

    /// A page never opens a tab by itself (ad pages jump to new tabs): a link meant for a new tab (target=_blank)
    /// opens here, a script's new window (window.open) only when it stays on the same site, here too; anything
    /// else is dropped. Holding a link still offers "Mở trong tab mới".
    func webView(
        _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        guard let url = navigationAction.request.url else { return nil }
        if navigationAction.navigationType == .linkActivated || Self.sameSite(url, webView.url) {
            webView.load(navigationAction.request)
        }
        return nil
    }

    /// The same site: the last two parts of the address match ("m.youtube.com" and "www.youtube.com").
    private static func sameSite(_ a: URL, _ b: URL?) -> Bool {
        func site(_ url: URL?) -> String? {
            guard let host = url?.host()?.lowercased() else { return nil }
            return host.split(separator: ".").suffix(2).joined(separator: ".")
        }
        guard let left = site(a) else { return false }
        return left == site(b)
    }

    func webViewDidClose(_ webView: WKWebView) {
        guard let tab else { return }
        tab.store?.close(tab)
    }

    /// Holding a link: open it in a new tab, here, or copy it.
    func webView(
        _ webView: WKWebView, contextMenuConfigurationForElement elementInfo: WKContextMenuElementInfo
    ) async -> UIContextMenuConfiguration? {
        guard let url = elementInfo.linkURL else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            UIMenu(title: url.absoluteString, children: [
                UIAction(
                    title: String(localized: "Mở trong tab mới", bundle: .app),
                    image: UIImage(systemName: "plus.square.on.square")
                ) { _ in self?.tab?.openInNewTab(url) },
                UIAction(title: String(localized: "Mở", bundle: .app), image: UIImage(systemName: "safari")) { _ in
                    webView.load(URLRequest(url: url))
                },
                UIAction(
                    title: String(localized: "Sao chép liên kết", bundle: .app), image: UIImage(systemName: "doc.on.doc")
                ) { _ in UIPasteboard.general.url = url },
            ])
        }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any] else { return }
        tab?.receivedAction(body)
    }
}
