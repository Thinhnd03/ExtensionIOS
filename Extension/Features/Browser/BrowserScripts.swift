import Foundation

/// What the page script is told (and told again when it changes, `update`).
nonisolated struct ScriptConfig: Encodable, Sendable {
    /// How far a double tap on a video jumps, in seconds.
    var seek: Int
    /// The speed videos play at.
    var speed: Double
    /// The parts hidden by hand, per site ("vnexpress.net": [CSS selectors]).
    var hide: [String: [String]]
    /// The ad boxes hidden (counted, when the ad blocker is on; empty when off).
    var ads: String

    var json: String {
        guard let data = try? JSONEncoder().encode(self) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }
}

/// The script put in every page and frame of Trình duyệt, before the page's own scripts:
/// - on a video: two taps on its left half jump back, on its right half forward (shown on it); held while it plays,
///   it plays at 2x with a "2×" label, back to its speed when let go; every video plays at the speed picked. In the
///   page and in a player's own full screen (element full screen); not in iOS's native full screen player.
/// - lists the videos that can be downloaded (`vtkVideos`): plain http files, and HLS streams (.m3u8): a video's own
///   source, or the playlist a player (hls.js…) fetches for a blob video. The first playlist of a folder is the
///   main one; the qualities' playlists under it are left out.
/// - counts the ad boxes hidden, hides the parts hidden by hand on this site.
/// - picks a part of the page to hide (`vtkPick`), reads the article for the reader, starts picture in picture.
nonisolated enum BrowserScript {
    static let videosHandler = "vtkVideos"
    static let pickHandler = "vtkPick"

    static func source(_ config: ScriptConfig) -> String {
        code.replacingOccurrences(of: "__CONFIG__", with: config.json)
    }

    /// The pages already open take the new settings at once.
    static func update(_ config: ScriptConfig) -> String {
        "window.__vtkConfig && window.__vtkConfig(\(config.json));"
    }

    static let pickStart = "window.__vtkPick && window.__vtkPick.start();"
    static let pickParent = "window.__vtkPick && window.__vtkPick.parent();"
    static let pickCancel = "window.__vtkPick && window.__vtkPick.cancel();"
    static let reader = "window.__vtkReader ? window.__vtkReader() : '';"
    static let pictureInPicture = "window.__vtkPiP ? window.__vtkPiP() : false;"

    private static let code = #"""
    (function () {
      if (window.__vtk) { return; }
      window.__vtk = true;
      var config = __CONFIG__;
      var host = location.hostname.replace(/^www\./, '');

      // ---- parts hidden by hand ----
      var style = document.createElement('style');
      function applyHide() {
        var list = (config.hide && config.hide[host]) || [];
        style.textContent = list.length ? list.join(', ') + ' { display: none !important; }' : '';
        if (!style.parentNode && document.documentElement) { document.documentElement.appendChild(style); }
      }
      applyHide();

      // ---- speed ----
      var fast = null;
      function applySpeed(v) {
        if (fast && fast.video === v) { return; }
        v.defaultPlaybackRate = config.speed;
        if (Math.abs(v.playbackRate - config.speed) > 0.01) { v.playbackRate = config.speed; }
      }
      document.addEventListener('play', function (e) { if (e.target.tagName === 'VIDEO') { applySpeed(e.target); } }, true);
      document.addEventListener('loadedmetadata', function (e) { if (e.target.tagName === 'VIDEO') { applySpeed(e.target); } }, true);

      window.__vtkConfig = function (c) {
        config = c;
        applyHide();
        document.querySelectorAll('video').forEach(applySpeed);
        report();
      };

      // ---- gestures on videos ----
      function videoAt(x, y) {
        var list = document.querySelectorAll('video');
        for (var i = 0; i < list.length; i++) {
          var r = list[i].getBoundingClientRect();
          if (r.width > 40 && r.height > 40 && x >= r.left && x <= r.right && y >= r.top && y <= r.bottom) { return list[i]; }
        }
        return null;
      }
      function layer() { return document.fullscreenElement || document.webkitFullscreenElement || document.body || document.documentElement; }
      function label(video, text, where) {
        var el = document.createElement('div');
        el.textContent = text;
        el.style.cssText = 'position:fixed;z-index:2147483647;padding:6px 14px;border-radius:999px;' +
          'background:rgba(0,0,0,.55);color:#fff;font:600 15px -apple-system,system-ui,sans-serif;' +
          'pointer-events:none;-webkit-backdrop-filter:blur(12px);backdrop-filter:blur(12px);transition:opacity .25s';
        layer().appendChild(el);
        var r = video.getBoundingClientRect();
        var x = where === 'left' ? r.left + r.width / 4 : where === 'right' ? r.left + r.width * 3 / 4 : r.left + r.width / 2;
        var y = where ? r.top + r.height / 2 - el.offsetHeight / 2 : r.top + 16;
        el.style.left = (x - el.offsetWidth / 2) + 'px';
        el.style.top = y + 'px';
        return el;
      }
      function flash(video, text, where) {
        var el = label(video, text, where);
        setTimeout(function () { el.style.opacity = '0'; setTimeout(function () { el.remove(); }, 300); }, 600);
      }

      var lastTap = 0, lastX = 0, lastY = 0, startX = 0, startY = 0, timer = null, swallow = false;
      function stopTimer() { if (timer) { clearTimeout(timer); timer = null; } }
      function release() {
        stopTimer();
        if (!fast) { return false; }
        fast.video.playbackRate = fast.rate;
        fast.el.remove();
        fast = null;
        swallow = true;
        setTimeout(function () { swallow = false; }, 400);
        return true;
      }

      document.addEventListener('touchstart', function (e) {
        if (picking) { return; }
        if (e.touches.length !== 1) { release(); return; }
        var t = e.touches[0];
        var v = videoAt(t.clientX, t.clientY);
        if (!v) { return; }
        startX = t.clientX; startY = t.clientY;
        stopTimer();
        if (!v.paused && !v.ended) {
          timer = setTimeout(function () {
            timer = null;
            fast = { video: v, rate: v.playbackRate, el: label(v, '2×', null) };
            v.playbackRate = 2;
          }, 450);
        }
      }, { capture: true, passive: true });

      document.addEventListener('touchmove', function (e) {
        if (!timer) { return; }
        var t = e.touches[0];
        if (Math.abs(t.clientX - startX) > 10 || Math.abs(t.clientY - startY) > 10) { stopTimer(); }
      }, { capture: true, passive: true });

      document.addEventListener('touchend', function (e) {
        if (picking) { return; }
        if (release()) { e.preventDefault(); e.stopPropagation(); lastTap = 0; return; }
        var t = e.changedTouches[0];
        var v = videoAt(t.clientX, t.clientY);
        if (!v) { lastTap = 0; return; }
        var now = Date.now();
        if (now - lastTap < 300 && Math.abs(t.clientX - lastX) < 40 && Math.abs(t.clientY - lastY) < 40) {
          e.preventDefault();
          e.stopPropagation();
          lastTap = 0;
          var r = v.getBoundingClientRect();
          var back = t.clientX < r.left + r.width / 2;
          var end = isFinite(v.duration) ? v.duration : Infinity;
          v.currentTime = Math.max(0, Math.min(end, v.currentTime + (back ? -config.seek : config.seek)));
          flash(v, (back ? '−' : '+') + config.seek + 's', back ? 'left' : 'right');
        } else {
          lastTap = now; lastX = t.clientX; lastY = t.clientY;
        }
      }, { capture: true, passive: false });

      document.addEventListener('touchcancel', function () { release(); }, { capture: true, passive: true });
      document.addEventListener('click', function (e) {
        if (swallow) { swallow = false; e.preventDefault(); e.stopPropagation(); }
      }, true);

      // ---- videos to download ----
      var streams = [];
      function folder(u) { return u.split('?')[0].replace(/[^\/]*$/, ''); }
      function noteStream(u) {
        try { u = new URL(u, location.href).href; } catch (e) { return; }
        if (!/^https?:/i.test(u) || !/\.m3u8(\?|#|$)/i.test(u)) { return; }
        var dir = folder(u);
        for (var i = 0; i < streams.length; i++) {
          if (streams[i] === u || dir.indexOf(folder(streams[i])) === 0) { return; }
        }
        streams.push(u);
        report();
      }
      var fetch0 = window.fetch;
      if (fetch0) {
        window.fetch = function (input) {
          try { noteStream(typeof input === 'string' ? input : (input && input.url) || String(input)); } catch (e) {}
          return fetch0.apply(this, arguments);
        };
      }
      var open0 = XMLHttpRequest.prototype.open;
      XMLHttpRequest.prototype.open = function (method, url) {
        try { noteStream(String(url)); } catch (e) {}
        return open0.apply(this, arguments);
      };

      function videos() {
        var out = [], seen = {};
        document.querySelectorAll('video').forEach(function (v) {
          var sources = [v.currentSrc, v.src];
          v.querySelectorAll('source').forEach(function (s) { sources.push(s.src); });
          sources.forEach(function (s) {
            if (!s || seen[s] || !/^https?:/i.test(s) || /\.mpd(\?|#|$)/i.test(s)) { return; }
            if (/\.m3u8(\?|#|$)/i.test(s)) { noteStream(s); return; }
            seen[s] = true;
            out.push({ url: s, stream: false, poster: v.poster || '', duration: isFinite(v.duration) ? v.duration : 0,
                       width: v.videoWidth || 0, height: v.videoHeight || 0 });
          });
        });
        streams.forEach(function (s) {
          if (seen[s]) { return; }
          seen[s] = true;
          out.push({ url: s, stream: true, poster: '', duration: 0, width: 0, height: 0 });
        });
        return out;
      }
      function hiddenAds() {
        if (!config.ads) { return 0; }
        try { return document.querySelectorAll(config.ads).length; } catch (e) { return 0; }
      }
      var pending = null, last = '';
      function report() {
        if (pending) { return; }
        pending = setTimeout(function () {
          pending = null;
          var message = { page: location.href, title: document.title, videos: videos(), ads: hiddenAds() };
          var key = JSON.stringify(message);
          if (key === last) { return; }
          last = key;
          try { window.webkit.messageHandlers.vtkVideos.postMessage(message); } catch (err) {}
        }, 500);
      }
      ['loadstart', 'loadedmetadata', 'play'].forEach(function (n) { document.addEventListener(n, report, true); });
      new MutationObserver(report).observe(document.documentElement, { childList: true, subtree: true });
      report();

      // ---- picture in picture ----
      function playing() {
        var list = Array.prototype.slice.call(document.querySelectorAll('video'));
        return list.filter(function (v) { return !v.paused && !v.ended; })[0] || list[0] || null;
      }
      window.__vtkPiP = function () {
        var v = playing();
        if (!v) { return false; }
        if (v.webkitSupportsPresentationMode && v.webkitSupportsPresentationMode('picture-in-picture')) {
          v.webkitSetPresentationMode(v.webkitPresentationMode === 'picture-in-picture' ? 'inline' : 'picture-in-picture');
          return true;
        }
        if (v.requestPictureInPicture) { v.requestPictureInPicture(); return true; }
        return false;
      };
      // leaving the app while a video plays: it goes on in its little window, like Safari
      document.addEventListener('visibilitychange', function () {
        if (document.visibilityState !== 'hidden') { return; }
        var v = playing();
        if (v && !v.paused && v.webkitSupportsPresentationMode && v.webkitSupportsPresentationMode('picture-in-picture')) {
          try { v.webkitSetPresentationMode('picture-in-picture'); } catch (e) {}
        }
      });

      // ---- picking a part to hide (main page only) ----
      var picking = false, box = null, target = null;
      function selectorOf(el) {
        var parts = [];
        while (el && el.nodeType === 1 && el !== document.body && el !== document.documentElement && parts.length < 6) {
          if (el.id && /^[A-Za-z][\w-]*$/.test(el.id)) { parts.unshift('#' + el.id); break; }
          var part = el.tagName.toLowerCase();
          var classes = Array.prototype.filter.call(el.classList, function (c) { return /^[A-Za-z][\w-]*$/.test(c); }).slice(0, 2);
          if (classes.length) { part += '.' + classes.join('.'); }
          var parent = el.parentElement;
          if (parent) {
            var same = Array.prototype.filter.call(parent.children, function (c) { return c.tagName === el.tagName; });
            if (same.length > 1) { part += ':nth-of-type(' + (same.indexOf(el) + 1) + ')'; }
          }
          parts.unshift(part);
          el = parent;
        }
        return parts.join(' > ');
      }
      function mark(el) {
        target = el;
        var r = el.getBoundingClientRect();
        box.style.left = r.left + 'px'; box.style.top = r.top + 'px';
        box.style.width = r.width + 'px'; box.style.height = r.height + 'px';
        var name = el.tagName.toLowerCase() + (el.id ? '#' + el.id : '') + (el.classList[0] ? '.' + el.classList[0] : '');
        try { window.webkit.messageHandlers.vtkPick.postMessage({ selector: selectorOf(el), name: name, host: host }); } catch (e) {}
      }
      function pickTouch(e) {
        if (!picking) { return; }
        e.preventDefault();
        e.stopPropagation();
        var t = (e.changedTouches && e.changedTouches[0]) || e;
        var el = document.elementFromPoint(t.clientX, t.clientY);
        if (el && el !== box && el !== document.body && el !== document.documentElement) { mark(el); }
      }
      function stopPick() {
        picking = false;
        if (box) { box.remove(); box = null; }
        target = null;
        document.removeEventListener('touchend', pickTouch, true);
        document.removeEventListener('click', pickClick, true);
      }
      function pickClick(e) { if (picking) { e.preventDefault(); e.stopPropagation(); } }
      window.__vtkPick = {
        start: function () {
          if (picking || window.top !== window) { return; }
          picking = true;
          box = document.createElement('div');
          box.style.cssText = 'position:fixed;z-index:2147483647;pointer-events:none;border:2px solid #0a84ff;' +
            'background:rgba(10,132,255,.18);border-radius:6px;transition:all .12s;left:0;top:0;width:0;height:0';
          document.documentElement.appendChild(box);
          document.addEventListener('touchend', pickTouch, { capture: true, passive: false });
          document.addEventListener('click', pickClick, true);
        },
        parent: function () {
          if (target && target.parentElement && target.parentElement !== document.body) { mark(target.parentElement); }
        },
        cancel: stopPick
      };

      // ---- reader ----
      window.__vtkReader = function () {
        var root = document.querySelector('article') || document.querySelector('[itemprop=articleBody]') || document.querySelector('main');
        if (!root) {
          var best = null, score = 0;
          document.querySelectorAll('div, section').forEach(function (el) {
            var length = 0;
            Array.prototype.forEach.call(el.children, function (c) { if (c.tagName === 'P') { length += c.textContent.length; } });
            if (length > score) { score = length; best = el; }
          });
          root = best || document.body;
        }
        var blocks = [];
        root.querySelectorAll('h1, h2, h3, p, li, blockquote, img, figcaption').forEach(function (el) {
          if (el.closest('nav, aside, footer, form, [aria-hidden=true]')) { return; }
          var tag = el.tagName.toLowerCase();
          if (tag === 'img') {
            var src = el.currentSrc || el.src;
            if (src && /^https?:/i.test(src) && (el.naturalWidth || el.width) >= 200) { blocks.push({ kind: 'img', text: src }); }
            return;
          }
          if (tag === 'p' && el.closest('li, blockquote')) { return; }
          var text = (el.innerText || el.textContent || '').replace(/\s+/g, ' ').trim();
          if (text.length < (tag === 'p' ? 20 : 2)) { return; }
          var kind = /^h/.test(tag) ? 'h' : tag === 'li' ? 'li' : tag === 'blockquote' ? 'quote' : tag === 'figcaption' ? 'caption' : 'p';
          blocks.push({ kind: kind, text: text });
        });
        var h1 = document.querySelector('h1');
        var title = (h1 && h1.innerText.trim()) || document.title;
        if (blocks.length && blocks[0].text === title) { blocks.shift(); }
        return JSON.stringify({ title: title, site: host, blocks: blocks.slice(0, 800) });
      };
    })();
    """#
}

/// The ad blocker: WebKit's content rules (compiled once by WebKit, kept between launches): the ad networks' files
/// are not loaded, and the usual ad boxes are hidden.
nonisolated enum AdRules {
    static let identifier = "vtk-ads-1"

    private static let hosts = [
        "doubleclick.net", "googlesyndication.com", "googleadservices.com", "adservice.google.com",
        "googletagservices.com", "adnxs.com", "adsrvr.org", "amazon-adsystem.com", "taboola.com", "outbrain.com",
        "criteo.com", "criteo.net", "pubmatic.com", "rubiconproject.com", "openx.net", "casalemedia.com",
        "smartadserver.com", "adform.net", "yieldmo.com", "moatads.com", "media.net", "adcolony.com",
        "applovin.com", "popads.net", "popcash.net", "propellerads.com", "exoclick.com", "juicyads.com",
        "trafficjunky.net", "adsterra.com", "hilltopads.net", "mgid.com", "revcontent.com", "zedo.com", "teads.tv",
        "sharethrough.com", "33across.com", "bidswitch.net", "contextweb.com", "adskeeper.com", "onclickads.net",
        "admicro.vn", "eclick.vn", "adtimaserver.vn",
    ]

    /// The usual ad boxes (hidden by the rules, counted by the page script).
    static let selectors = [
        ".adsbygoogle", "ins.adsbygoogle", "[id^='div-gpt-ad']", "[id^='google_ads_iframe']",
        "iframe[src*='doubleclick.net']", "iframe[src*='googlesyndication.com']", ".advertisement",
    ].joined(separator: ", ")

    static var json: String {
        var rules: [[String: Any]] = hosts.map { host in
            let name = host.replacingOccurrences(of: ".", with: "\\.")
            return [
                "trigger": ["url-filter": "^https?://+([^:/]+\\.)?" + name + "[:/]", "load-type": ["third-party"]],
                "action": ["type": "block"],
            ]
        }
        rules.append([
            "trigger": ["url-filter": ".*"],
            "action": ["type": "css-display-none", "selector": selectors],
        ])
        guard let data = try? JSONSerialization.data(withJSONObject: rules) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }
}
