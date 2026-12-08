import Foundation

/// What the page script is told (and told again when it changes, `update`).
nonisolated struct ScriptConfig: Encodable, Sendable {
    /// The buttons under a video, in the app's language.
    nonisolated struct Labels: Encodable, Sendable {
        var pip: String
        var download: String
        var player: String
    }

    /// How far a double tap on a video jumps, in seconds.
    var seek: Int
    /// The speed videos play at.
    var speed: Double
    var labels: Labels

    var json: String {
        guard let data = try? JSONEncoder().encode(self) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }
}

/// The script put in every page and frame of Trình duyệt, before the page's own scripts:
/// - on a video: two taps on its left half jump back, on its right half forward (shown on it); held while it plays,
///   it plays at 2x with a "2×" label, back to its speed when let go; every video plays at the speed picked. In the
///   page and in a player's own full screen (element full screen); not in iOS's native full screen player.
/// - under each video, its buttons: picture in picture, download, the app's own player (`vtkAction`). A video's
///   source is its own file or HLS playlist, or (a blob video) the playlist the page's player fetched.
nonisolated enum BrowserScript {
    static let actionHandler = "vtkAction"

    static func source(_ config: ScriptConfig) -> String {
        code.replacingOccurrences(of: "__CONFIG__", with: config.json)
    }

    /// YouTube's video ads (with the ad blocker on): they come from the same servers as the videos, so no rule can
    /// block them; like Brave or Cốc Cốc, the player is never told about them: the ad slots are taken out of the
    /// player's data (the page's first data, and each video's data fetched later), the ad boxes of the pages are
    /// hidden, and an ad that still starts is skipped (muted, to its end, its Skip button pressed).
    static let youtube = #"""
    (function () {
      if (window.__vtkYouTube || !/(^|\.)youtube(-nocookie)?\.com$/.test(location.hostname)) { return; }
      window.__vtkYouTube = true;

      // ---- the ads taken out of the player's data ----
      var keys = ['adPlacements', 'adSlots', 'playerAds', 'adBreakHeartbeatParams'];
      function strip(o) {
        if (o && typeof o === 'object') { keys.forEach(function (k) { if (k in o) { delete o[k]; } }); }
      }
      function prune(o) {
        try {
          if (!o || typeof o !== 'object') { return o; }
          strip(o);
          strip(o.playerResponse);
          if (Array.isArray(o)) { o.forEach(function (x) { if (x) { strip(x.playerResponse); } }); }
        } catch (e) {}
        return o;
      }
      var parse0 = JSON.parse;
      JSON.parse = function () { return prune(parse0.apply(this, arguments)); };
      var json0 = Response.prototype.json;
      Response.prototype.json = function () { return json0.apply(this, arguments).then(prune); };
      var initial;
      try {
        Object.defineProperty(window, 'ytInitialPlayerResponse', {
          configurable: true,
          get: function () { return initial; },
          set: function (v) { initial = prune(v); }
        });
      } catch (e) {}

      // ---- the ad boxes of the pages ----
      var style = document.createElement('style');
      style.textContent = [
        'ytd-ad-slot-renderer', 'ytm-ad-slot-renderer', 'ad-slot-renderer', 'ytd-promoted-sparkles-web-renderer',
        'ytm-promoted-sparkles-web-renderer', 'ytm-promoted-video-renderer', 'ytm-companion-ad-renderer',
        'ytd-display-ad-renderer', 'ytd-in-feed-ad-layout-renderer', 'ytd-banner-promo-renderer',
        'ytm-mealbar-promo-renderer', '#player-ads', '#masthead-ad', '.ytp-ad-overlay-container',
        '.ytp-ad-module .ytp-ad-overlay-slot', 'ytd-engagement-panel-section-list-renderer[target-id="engagement-panel-ads"]'
      ].join(', ') + ' { display: none !important; }';
      (document.head || document.documentElement).appendChild(style);

      // ---- an ad that still starts: skipped ----
      var inAd = false, mutedBefore = false;
      setInterval(function () {
        if (document.visibilityState !== 'visible') { return; }
        var player = document.querySelector('.html5-video-player');
        if (!player) { return; }
        var video = player.querySelector('video');
        var ad = player.classList.contains('ad-showing') || player.classList.contains('ad-interrupting');
        var skip = document.querySelector('.ytp-ad-skip-button, .ytp-ad-skip-button-modern, .ytp-skip-ad-button, ' +
          '.ytp-ad-skip-button-container button, button.ytp-ad-skip-button-modern');
        if (skip) { try { skip.click(); } catch (e) {} }
        if (!video) { return; }
        if (ad) {
          if (!inAd) { inAd = true; mutedBefore = video.muted; }
          video.muted = true;
          if (isFinite(video.duration) && video.duration > 0 && video.currentTime < video.duration - 0.2) {
            video.currentTime = video.duration - 0.1;
          }
          if (video.playbackRate < 16) { video.playbackRate = 16; }
        } else if (inAd) {
          inAd = false;
          video.muted = mutedBefore;
          video.playbackRate = video.defaultPlaybackRate || 1;
        }
      }, 250);
    })();
    """#

    /// The pages already open take the new settings at once.
    static func update(_ config: ScriptConfig) -> String {
        "window.__vtkConfig && window.__vtkConfig(\(config.json));"
    }

    private static let code = #"""
    (function () {
      if (window.__vtk) { return; }
      window.__vtk = true;
      var config = __CONFIG__;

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
        document.querySelectorAll('video').forEach(applySpeed);
        bars.forEach(function (bar) { bar.host.remove(); });
        bars = new Map();
        place();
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
      function onBar(e) { return e.target && e.target.__vtkBar; }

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
        if (onBar(e)) { return; }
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
        if (onBar(e)) { return; }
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

      // ---- the HLS playlists the page's player fetches (the first of a folder: the main one) ----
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

      /// What the app can play or download for a video: its own http file or playlist, else the newest playlist.
      function sourceOf(v) {
        var list = [v.currentSrc, v.src];
        v.querySelectorAll('source').forEach(function (s) { list.push(s.src); });
        for (var i = 0; i < list.length; i++) {
          var s = list[i];
          if (s && /^https?:/i.test(s) && !/\.mpd(\?|#|$)/i.test(s)) { return s; }
        }
        return streams.length ? streams[streams.length - 1] : '';
      }

      // ---- picture in picture ----
      function canPip(v) { return !!(v.webkitSupportsPresentationMode || v.requestPictureInPicture); }
      function pip(v) {
        if (v.webkitSupportsPresentationMode && v.webkitSupportsPresentationMode('picture-in-picture')) {
          v.webkitSetPresentationMode(v.webkitPresentationMode === 'picture-in-picture' ? 'inline' : 'picture-in-picture');
        } else if (v.requestPictureInPicture) {
          v.requestPictureInPicture();
        }
      }
      // leaving the app while a video plays: it goes on in its little window, like Safari
      document.addEventListener('visibilitychange', function () {
        if (document.visibilityState !== 'hidden') { return; }
        document.querySelectorAll('video').forEach(function (v) {
          if (!v.paused && !v.ended && v.webkitSupportsPresentationMode && v.webkitSupportsPresentationMode('picture-in-picture')) {
            try { v.webkitSetPresentationMode('picture-in-picture'); } catch (e) {}
          }
        });
      });

      // ---- the buttons under each video ----
      var bars = new Map();
      function act(v, kind) {
        if (kind === 'pip') { pip(v); return; }
        var url = sourceOf(v);
        if (kind === 'player') { try { v.pause(); } catch (e) {} }
        try {
          window.webkit.messageHandlers.vtkAction.postMessage({
            action: kind, url: url, page: location.href, title: document.title,
            time: v.currentTime || 0, duration: isFinite(v.duration) ? v.duration : 0,
            stream: /\.m3u8(\?|#|$)/i.test(url)
          });
        } catch (e) {}
      }
      // Liquid Glass drawn in the page (a page cannot hold the system's glass): a blurred, brighter backdrop, a
      // light edge on top, a soft shadow; dark in the dark appearance. Two icons in a capsule (picture in picture,
      // the app's player), download in its own circle, like the bar under a video in other browsers.
      var icons = {
        pip: '<svg viewBox="0 0 24 24"><rect x="3" y="5" width="18" height="14" rx="3"/>' +
          '<rect x="12" y="11.5" width="7" height="5.5" rx="1.4" class="f"/></svg>',
        player: '<svg viewBox="0 0 24 24"><path d="M14 4h6v6M10 20H4v-6M20 4l-6.5 6.5M4 20l6.5-6.5"/></svg>',
        download: '<svg viewBox="0 0 24 24"><path d="M12 4v11M7 10.5l5 5 5-5M5 20h14"/></svg>'
      };
      var glassCSS =
        ':host{all:initial}' +
        '.row{display:flex;gap:8px;align-items:center}' +
        '.g{display:flex;align-items:center;gap:2px;padding:3px;border-radius:999px;' +
        'background:rgba(255,255,255,.32);-webkit-backdrop-filter:blur(18px) saturate(180%);backdrop-filter:blur(18px) saturate(180%);' +
        'box-shadow:inset 0 1px 0 rgba(255,255,255,.75),inset 0 -1px 0 rgba(255,255,255,.18),0 0 0 .5px rgba(0,0,0,.14),0 6px 18px rgba(0,0,0,.18)}' +
        '.g:empty{display:none}' +
        'button{all:unset;box-sizing:border-box;width:38px;height:38px;border-radius:999px;display:grid;place-items:center;' +
        'color:#1c1c1e;-webkit-tap-highlight-color:transparent;transition:transform .15s,background-color .15s}' +
        'button:active{transform:scale(.88);background-color:rgba(255,255,255,.45)}' +
        'svg{width:21px;height:21px;fill:none;stroke:currentColor;stroke-width:1.9;stroke-linecap:round;stroke-linejoin:round}' +
        'svg .f{fill:currentColor;stroke:none}' +
        '@media (prefers-color-scheme: dark){' +
        '.g{background:rgba(40,40,44,.38);box-shadow:inset 0 1px 0 rgba(255,255,255,.28),inset 0 -1px 0 rgba(255,255,255,.08),0 0 0 .5px rgba(0,0,0,.4),0 6px 18px rgba(0,0,0,.4)}' +
        'button{color:#fff}button:active{background-color:rgba(255,255,255,.18)}}';
      function makeBar(v) {
        var host = document.createElement('div');
        host.__vtkBar = true;
        host.style.cssText = 'position:fixed;z-index:2147483646;display:none;left:0;top:0';
        var root = host.attachShadow({ mode: 'closed' });
        root.innerHTML = '<style>' + glassCSS + '</style><div class="row"><div class="g"></div><div class="g"></div></div>';
        var groups = root.querySelectorAll('.g');
        function add(group, kind) {
          var b = document.createElement('button');
          b.innerHTML = icons[kind];
          b.setAttribute('aria-label', config.labels[kind]);
          b.title = config.labels[kind];
          b.addEventListener('click', function (e) { e.preventDefault(); e.stopPropagation(); act(v, kind); });
          group.appendChild(b);
          return b;
        }
        return { host: host, pip: add(groups[0], 'pip'), player: add(groups[0], 'player'),
                 download: add(groups[1], 'download') };
      }
      function place() {
        var full = document.fullscreenElement || document.webkitFullscreenElement;
        bars.forEach(function (bar, v) { if (!v.isConnected) { bar.host.remove(); bars.delete(v); } });
        document.querySelectorAll('video').forEach(function (v) {
          var r = v.getBoundingClientRect();
          var bar = bars.get(v);
          if (r.width < 160 || r.height < 90 || r.bottom < 0 || r.top > innerHeight) {
            if (bar) { bar.host.style.display = 'none'; }
            return;
          }
          if (!bar) { bar = makeBar(v); bars.set(v, bar); }
          var parent = full && full.contains(v) ? full : document.documentElement;
          if (bar.host.parentNode !== parent) { parent.appendChild(bar.host); }
          var source = sourceOf(v);
          bar.download.style.display = source ? '' : 'none';
          bar.download.parentNode.style.display = source ? '' : 'none';
          bar.player.style.display = source ? '' : 'none';
          bar.pip.style.display = canPip(v) ? '' : 'none';
          bar.pip.parentNode.style.display = source || canPip(v) ? '' : 'none';
          bar.host.style.display = 'block';
          var w = bar.host.offsetWidth, h = bar.host.offsetHeight;
          var inside = full || r.bottom + h + 12 > innerHeight;
          bar.host.style.top = (inside ? r.top + 8 : r.bottom + 6) + 'px';
          bar.host.style.left = Math.max(8, Math.min(innerWidth - w - 8, r.right - w - 8)) + 'px';
        });
      }
      var placing = false;
      function placeSoon() {
        if (placing) { return; }
        placing = true;
        requestAnimationFrame(function () { placing = false; place(); });
      }
      window.addEventListener('scroll', placeSoon, { capture: true, passive: true });
      window.addEventListener('resize', placeSoon);
      document.addEventListener('fullscreenchange', placeSoon);
      document.addEventListener('webkitfullscreenchange', placeSoon);
      setInterval(function () { if (document.visibilityState === 'visible') { place(); } }, 1000);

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

    /// The usual ad boxes, hidden.
    private static let selectors = [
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
