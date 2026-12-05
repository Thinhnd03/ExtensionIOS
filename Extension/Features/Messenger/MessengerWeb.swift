import Observation
import UIKit
import WebKit

/// Messenger with a personal account, as Facebook's own web app (messenger.com) inside the app: its chats are
/// end-to-end encrypted and only Facebook's app can open them, so it is shown as it is, not read into Extension's
/// Chat. Signed in on this iPhone only (WebKit keeps the cookies; nothing goes to Extension's server), from the
/// iPhone's own connection, as in Safari.
///
/// One web view for the whole app, kept while switching tabs, so the chats stay loaded and the number of unread
/// chats (the page's title, "(3) Messenger") can show on the menu.
@Observable
final class MessengerWeb: NSObject {
    static let home = URL(string: "https://www.messenger.com/")!
    /// Opened once already: from then on the page loads when the app starts (for the number on the menu).
    private static let usedKey = "messenger.used"

    private(set) var unread = 0
    private(set) var loading = false
    private(set) var canGoBack = false
    private(set) var failed = false

    @ObservationIgnored private var observers: [NSKeyValueObservation] = []
    @ObservationIgnored private var loaded = false

    @ObservationIgnored lazy var webView: WKWebView = {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default() // kept on this iPhone between launches
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        // the computer's site: on a phone, messenger.com only says "get the app"
        config.defaultWebpagePreferences.preferredContentMode = .desktop
        config.userContentController.addUserScript(WKUserScript(
            source: Self.fitScript, injectionTime: .atDocumentEnd, forMainFrameOnly: true))

        let view = WKWebView(frame: .zero, configuration: config)
        view.customUserAgent = Self.desktopAgent
        view.allowsBackForwardNavigationGestures = true
        view.navigationDelegate = self
        view.uiDelegate = self
        view.isInspectable = false
        view.scrollView.keyboardDismissMode = .interactive

        let refresh = UIRefreshControl()
        refresh.addTarget(self, action: #selector(pulled(_:)), for: .valueChanged)
        view.scrollView.refreshControl = refresh

        // WebKit tells these on the main thread: read and kept there
        observers = [
            view.observe(\.title, options: [.initial, .new]) { [weak self] view, _ in
                MainActor.assumeIsolated { self?.readUnread(view.title) }
            },
            view.observe(\.isLoading, options: [.new]) { [weak self] view, _ in
                MainActor.assumeIsolated { self?.loading = view.isLoading }
            },
            view.observe(\.canGoBack, options: [.new]) { [weak self] view, _ in
                MainActor.assumeIsolated { self?.canGoBack = view.canGoBack }
            },
        ]
        return view
    }()

    /// The tab is opened: the page, once.
    func open() {
        UserDefaults.standard.set(true, forKey: Self.usedKey)
        loadOnce()
    }

    /// The app starts: the page in the background if Messenger was used before (the number on the menu).
    func warmUp() {
        if UserDefaults.standard.bool(forKey: Self.usedKey) { loadOnce() }
    }

    private func loadOnce() {
        guard !loaded else { return }
        loaded = true
        webView.load(URLRequest(url: Self.home))
    }

    func reload() {
        failed = false
        if webView.url == nil { webView.load(URLRequest(url: Self.home)) } else { webView.reload() }
    }

    func goHome() {
        failed = false
        webView.load(URLRequest(url: Self.home))
    }

    func goBack() { webView.goBack() }

    /// Signs Messenger out of this iPhone: Facebook's and Messenger's cookies and storage are deleted.
    func signOut() async {
        let store = webView.configuration.websiteDataStore
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        let records = await store.dataRecords(ofTypes: types)
        let ours = records.filter { Self.isFacebook($0.displayName) }
        await store.removeData(ofTypes: types, for: ours)
        unread = 0
        goHome()
    }

    @objc private func pulled(_ control: UIRefreshControl) {
        reload()
        control.endRefreshing()
    }

    private func readUnread(_ title: String?) {
        // "(3) Messenger": three chats not read; no number: none
        guard let title, title.hasPrefix("("), let close = title.firstIndex(of: ")"),
              let n = Int(title[title.index(after: title.startIndex)..<close])
        else {
            unread = 0
            return
        }
        unread = n
    }

    // ---- what stays inside, what opens in Safari ----

    static func isFacebook(_ host: String) -> Bool {
        let h = host.lowercased()
        return ["messenger.com", "facebook.com", "fbcdn.net", "fbsbx.com", "facebook.net", "fb.com"]
            .contains { h == $0 || h.hasSuffix("." + $0) }
    }

    /// What Facebook's sign-in needs besides its own sites: the "I'm not a robot" check (Google's reCAPTCHA).
    static func isSignInHelper(_ host: String) -> Bool {
        let h = host.lowercased()
        return ["google.com", "gstatic.com", "recaptcha.net"].contains { h == $0 || h.hasSuffix("." + $0) }
    }

    /// Facebook's own pages (and its sign-in checks) stay here; only other links open in Safari.
    fileprivate func keepsInside(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return true }
        if scheme == "about" || scheme == "blob" || scheme == "data" { return true }
        guard scheme == "https" || scheme == "http", let host = url.host() else { return false }
        return Self.isFacebook(host) || Self.isSignInHelper(host)
    }

    /// Safari on a Mac: messenger.com serves its full web app to it.
    private static let desktopAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    /// The computer's site at the phone's width (it adapts to narrow windows), not shrunk to fit a computer screen.
    private static let fitScript = """
    (function () {
      var m = document.querySelector('meta[name=viewport]');
      if (!m) { m = document.createElement('meta'); m.name = 'viewport'; document.head.appendChild(m); }
      m.content = 'width=device-width, initial-scale=1, maximum-scale=1, viewport-fit=cover';
    })();
    """
}

extension MessengerWeb: WKNavigationDelegate, WKUIDelegate {
    /// Everything Facebook loads by itself stays in the app (frames inside the page such as the sign-in's robot
    /// check, redirects, scripts); only a link the person taps to another site opens in Safari.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url,
              action.targetFrame?.isMainFrame != false, // a frame inside the page: always here
              action.navigationType == .linkActivated,
              !keepsInside(url)
        else { return .allow }
        _ = await UIApplication.shared.open(url)
        return .cancel
    }

    /// A link that asks for a new window: Facebook's in the same view, others in Safari.
    func webView(
        _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
        for action: WKNavigationAction, windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = action.request.url {
            if keepsInside(url) { webView.load(URLRequest(url: url)) } else { UIApplication.shared.open(url) }
        }
        return nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        failed = false
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code != NSURLErrorCancelled { failed = true }
    }

    /// The page's camera and microphone (video calls, voice messages): asked the iPhone's way, as Safari does.
    func webView(
        _ webView: WKWebView, decideMediaCapturePermissionsFor origin: WKSecurityOrigin,
        initiatedBy frame: WKFrameInfo, type: WKMediaCaptureType
    ) async -> WKPermissionDecision {
        Self.isFacebook(origin.host) ? .prompt : .deny
    }

    /// The page's own questions ("Leave this call?"): answered yes, as there is no browser window to ask in.
    func webView(
        _ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo
    ) async -> Bool {
        true
    }
}
