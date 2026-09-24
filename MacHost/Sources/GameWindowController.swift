import Cocoa
import WebKit

final class GameWindowController: NSWindowController, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    private(set) var webView: WKWebView!
    private let username: String
    private let uid: String
    private let cookies: [String: String]
    private let instanceId: Int
    private var gameLoaded = false
    private var logFile: String
    private var consoleLogFile: String
    private var didInitialFocus = false

    private static let documentConsoleBootstrap = """
    (function(){
      var __errCount = 0;
      var __errSame = 0;
      var __lastErr = '';
      function send(level, args){
        try {
          var parts = [];
          for (var i=0;i<args.length;i++){
            try { parts.push(typeof args[i]==='string'?args[i]:JSON.stringify(args[i])); }
            catch(e){ parts.push(String(args[i])); }
          }
          var line = parts.join(' ');
          if (level === 'error') {
            var is1010 = line.indexOf('Error #1010') >= 0 || line.indexOf('accessing field: visible') >= 0;
            if (is1010) {
              __errCount++;
              if (line === __lastErr) {
                __errSame++;
                if (__errSame > 3 && __errSame % 50 !== 0) return;
              } else {
                __lastErr = line;
                __errSame = 0;
              }
              if (__errCount === 1 || __errCount % 50 === 0) {
                line = line + ' [x' + __errCount + ']';
              } else if (__errSame > 3 && __errSame % 50 !== 0) {
                return;
              }
            }
          }
          window.webkit.messageHandlers.console.postMessage(level+': '+line);
        } catch(e){}
      }
      ['log','warn','error','info','debug'].forEach(function(level){
        var orig = console[level];
        console[level] = function(){
          send(level, arguments);
          if (orig) try { orig.apply(console, arguments); } catch(e){}
        };
      });
      window.addEventListener('error', function(e){
        var extra = '';
        try {
          if (e.error && e.error.stack) extra = String(e.error.stack).slice(0,500);
          else if (e.message) extra = String(e.message);
        } catch(e2) {}
        send('error', ['pageerror', e.message, e.filename, e.lineno, extra]);
      });
      window.addEventListener('unhandledrejection', function(e){
        var r = e.reason;
        var extra = '';
        try { extra = (r && (r.stack || r.message)) ? String(r.stack || r.message).slice(0,500) : String(r); } catch(e2) {}
        send('error', ['rejection', extra]);
      });
    })();
    """

    private static let checkURL =
        "http://ptlogin.4399.com/ptlogin/checkKidLoginUserCookie.do"
        + "?appId=kid_sjsj"
        + "&gameUrl=http%3A%2F%2Fsjsj-client.wanwan4399.com%2Fwww_sjsj%2Fgame.html"
        + "&css=&level=8&loginLevel=8&regLevel=8"
        + "&onLineStart=false&show=1&isCrossDomain=1&canBack=true"
        + "&retUrl=http%3A%2F%2Fsjsj-client.wanwan4399.com%2Fwww_sjsj%2Fgame.html"

    init(username: String, uid: String, cookies: [String: String], instanceId: Int = 1) {
        self.username = username
        self.uid = uid
        self.cookies = cookies
        self.instanceId = instanceId
        self.logFile = NSTemporaryDirectory() + "sjsj_mac_\(uid)_\(instanceId).log"
        self.consoleLogFile = NSTemporaryDirectory() + "sjsj_mac_console_\(uid)_\(instanceId).log"

        let config = WKWebViewConfiguration()
        // Isolated cookie/data store so multi-open accounts never clobber each other
        config.websiteDataStore = .nonPersistent()
        config.setURLSchemeHandler(RuffleSchemeHandler(), forURLScheme: "maiyatang")

        let userContent = WKUserContentController()
        let consoleBootstrap = WKUserScript(
            source: Self.documentConsoleBootstrap,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        userContent.addUserScript(consoleBootstrap)
        let ruffleScript = WKUserScript(
            source: RuffleInjector.documentStartJS,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        userContent.addUserScript(ruffleScript)
        let fallbackScript = WKUserScript(
            source: RuffleInjector.fallbackEmbedJS,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: false
        )
        userContent.addUserScript(fallbackScript)
        config.userContentController = userContent

        // Allow media autoplay / Flash-like interaction without extra prompts where possible
        config.mediaTypesRequiringUserActionForPlayback = []

        // Match Flash stage 1000x560 exactly so there are no letterbox bars.
        let contentSize = NSSize(width: 1000, height: 560)
        let wv = WKWebView(frame: NSRect(origin: .zero, size: contentSize), configuration: config)
        wv.autoresizingMask = [.width, .height]
        if #available(macOS 13.3, *) {
            wv.isInspectable = true
        }
        self.webView = wv

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: contentSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "麦芽糖 [\(username)]#\(instanceId)"
        window.backgroundColor = .black
        window.isReleasedWhenClosed = false
        window.contentView = wv
        window.center()

        super.init(window: window)
        wv.navigationDelegate = self
        wv.uiDelegate = self
        userContent.add(self, name: "console")

        log("game window init user=\(username) uid=\(uid) instance=\(instanceId) frame=\(window.frame)")
        DispatchQueue.main.async { [weak self] in
            self?.startCookieFlow()
        }
    }

    // MARK: - Console bridge

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        let body: String
        if let s = message.body as? String {
            body = s
        } else {
            body = String(describing: message.body)
        }
        logConsole(body)
    }

    private func logConsole(_ msg: String) {
        let line = "[\(Date().description)] \(msg)\n"
        if let data = line.data(using: .utf8),
           let fh = FileHandle(forWritingAtPath: consoleLogFile) {
            defer { try? fh.close() }
            _ = try? fh.seekToEnd()
            try? fh.write(contentsOf: data)
        } else {
            try? line.data(using: .utf8)?.write(to: URL(fileURLWithPath: consoleLogFile))
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    // MARK: - Cookie + navigation flow

    private func startCookieFlow() {
        log("injecting cookies for \(username) (uid=\(uid))")
        let store = webView.configuration.websiteDataStore.httpCookieStore

        let cookieDomains = [
            "http://ptlogin.4399.com/",
            "http://4399.com/",
            "http://sjsj.4399.com/"
        ]
        let gameDomains = [
            "http://sjsj-client.wanwan4399.com/",
            "http://ptlogin.4399.com/",
            "http://4399.com/",
            "http://sjsj.4399.com/"
        ]

        let group = DispatchGroup()

        // Pre-set shenjiangshijie_uid first (mirrors Windows/PS flow)
        for d in gameDomains {
            guard let url = URL(string: d) else { continue }
            let c = HTTPCookie(properties: [
                .domain: url.host ?? "",
                .path: "/",
                .name: "shenjiangshijie_uid",
                .value: uid
            ])!
            group.enter()
            store.setCookie(c) { group.leave() }
            log("pre-set shenjiangshijie_uid=\(uid) @ \(url.host ?? d)")
        }

        // Inject ptlogin auth cookies
        for (name, value) in cookies {
            for d in cookieDomains {
                guard let url = URL(string: d) else { continue }
                let c = HTTPCookie(properties: [
                    .domain: url.host ?? "",
                    .path: "/",
                    .name: name,
                    .value: value
                ])!
                group.enter()
                store.setCookie(c) { group.leave() }
                log("cookie: \(name) @ \(url.host ?? d)")
            }
        }

        group.notify(queue: .main) { [weak self] in
            guard let self = self else { return }
            // Small delay so cookie store settles
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                self.log("navigating to check URL")
                if let u = URL(string: Self.checkURL) {
                    self.webView.load(URLRequest(url: u))
                }
            }
        }
    }

    // MARK: - Window lifecycle

    func windowWillClose(_ notification: Notification) {
        livenessTimer?.invalidate()
        livenessTimer = nil
        GameWindowManager.shared.remove(self)
        log("window will close instance=\(instanceId)")
        NotificationCenter.default.post(name: .gameWindowDidClose, object: self)
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        log("nav start: \(webView.url?.absoluteString ?? "?")")
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let url = webView.url?.absoluteString ?? ""
        log("doc: \(url) windowFrame=\(window?.frame.debugDescription ?? "nil") isVisible=\(window?.isVisible ?? false)")

        // Focus only once at startup — multi-open must not steal focus on every nav
        if !didInitialFocus {
            didInitialFocus = true
            DispatchQueue.main.async { [weak self] in
                guard let self, let w = self.window else { return }
                w.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
            }
        }

        if url.contains("game.html") && !gameLoaded {
            gameLoaded = true
            log("game.html detected, wrapping in iframe")

            if let realUid = extractParam(url, name: "uid") {
                log("set shenjiangshijie_uid=\(realUid) from game URL")
                if let gameUrl = URL(string: "http://sjsj-client.wanwan4399.com/") {
                    let c = HTTPCookie(properties: [
                        .domain: gameUrl.host ?? "sjsj-client.wanwan4399.com",
                        .path: "/",
                        .name: "shenjiangshijie_uid",
                        .value: realUid
                    ])!
                    webView.configuration.websiteDataStore.httpCookieStore.setCookie(c) {}
                }
            }
            if let realUser = extractParam(url, name: "username") {
                log("game username=\(realUser)")
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.window?.title = "麦芽糖 [\(realUser)]#\(self.instanceId)"
                }
            }

            // Same as Windows: wrap game.html in a fullscreen iframe so self!=top is true
            let safeUrl = url.replacingOccurrences(of: "&", with: "&amp;")
            let html = """
            <!DOCTYPE html><html><head><meta charset="utf-8"><style>
            *{margin:0!important;padding:0!important;border:0!important;box-sizing:border-box!important}
            html,body{width:100%!important;height:100%!important;overflow:hidden!important;background:#000!important}
            #gf{position:fixed!important;top:0!important;left:0!important;width:100%!important;height:100%!important;border:0!important;margin:0!important;padding:0!important;background:#000!important}
            </style></head><body>
            <iframe id="gf" src="\(safeUrl)" scrolling="no" allowfullscreen="true"
              style="position:fixed!important;top:0!important;left:0!important;width:100%!important;height:100%!important;border:0!important;margin:0!important;padding:0!important"></iframe>
            </body></html>
            """
            log("loading iframe wrapper for \(safeUrl.prefix(180))")
            webView.loadHTMLString(html, baseURL: URL(string: url))

            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                self?.probePageState()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { [weak self] in
                self?.probePageState()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 10.0) { [weak self] in
                self?.probePageState()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 18.0) { [weak self] in
                self?.probePageState()
            }
            // Continuous light probes after load: RAF liveness + visibility
            DispatchQueue.main.asyncAfter(deadline: .now() + 25.0) { [weak self] in
                self?.startLivenessProbes()
            }
            return
        }

        // Wrapper shell or later navigations
        if url.hasPrefix("about:") || url.hasPrefix("data:") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                self?.probePageState()
            }
        }
    }

    private var livenessTimer: Timer?

    private func startLivenessProbes() {
        livenessTimer?.invalidate()
        livenessTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            self?.probeLiveness()
        }
        livenessTimer?.tolerance = 0.5
    }

    private func probeLiveness() {
        let js = """
        (function(){
          try {
            var iframe = document.getElementById('gf');
            var idoc = iframe && iframe.contentDocument;
            var win = idoc ? idoc.defaultView : window;
            var raf = (win && win.__maiyatangRafCount) || 0;
            var rafErrs = (win && win.__maiyatangRafErrs) || 0;
            var players = [];
            try {
              var root = idoc || document;
              var els = root.querySelectorAll('ruffle-player,ruffle-object,ruffle-embed');
              for (var i=0;i<els.length;i++){
                var el = els[i];
                var sr = el.shadowRoot || el;
                var cs = sr.querySelector('canvas');
                players.push({
                  tag: el.tagName,
                  cw: cs ? cs.width : null,
                  ch: cs ? cs.height : null,
                  hasPlayer: !!(el.player || el.__eiHooked)
                });
              }
            } catch(e) { players.push({err:String(e)}); }
            var panic = null;
            try {
              var r = idoc || document;
              var p = r.querySelector('#panic');
              panic = p ? (p.innerText||'').slice(0,120) : null;
            } catch(e) {}
            return JSON.stringify({
              t: Date.now(),
              vis: document.visibilityState,
              hidden: document.hidden,
              raf: raf,
              rafErrs: rafErrs,
              rafWin: win ? (win.__maiyatangRafCount||0) : null,
              players: players,
              panic: panic
            });
          } catch(e) {
            return JSON.stringify({err:String(e)});
          }
        })();
        """
        webView.evaluateJavaScript(js) { [weak self] result, error in
            guard let self else { return }
            if let error {
                self.log("live err: \(error.localizedDescription)")
                return
            }
            let s = (result as? String) ?? String(describing: result)
            self.log("live: \(s)")
        }
    }

    private func probePageState() {
        let js = """
        (function(){
          function rect(el){
            try {
              var r = el.getBoundingClientRect();
              return {w:Math.round(r.width),h:Math.round(r.height),x:Math.round(r.x),y:Math.round(r.y)};
            } catch(e) { return null; }
          }
          function info(sel){
            var els = document.querySelectorAll(sel);
            var out = [];
            for (var i=0;i<els.length && i<3;i++){
              out.push({
                tag: els[i].tagName,
                id: els[i].id||'',
                style: (els[i].getAttribute('style')||'').slice(0,80),
                rect: rect(els[i]),
                display: (function(){try{return getComputedStyle(els[i]).display;}catch(e){return null;}})(),
                vis: (function(){try{return getComputedStyle(els[i]).visibility;}catch(e){return null;}})()
              });
            }
            return out;
          }
          var panic = document.querySelector('#panic');
          var overlay = document.querySelector('#message-overlay');
          return JSON.stringify({
            ready: document.readyState,
            ruffle: typeof window.RufflePlayer,
            newest: !!(window.RufflePlayer && window.RufflePlayer.newest),
            flash: !!document.getElementById('flashContent'),
            flashDisplay: (function(){var e=document.getElementById('flashContent'); return e?getComputedStyle(e).display:null;})(),
            objects: document.querySelectorAll('object,embed').length,
            ruffleTags: document.querySelectorAll('ruffle-player,ruffle-object,ruffle-embed').length,
            players: info('ruffle-player,ruffle-object,ruffle-embed'),
            flashInfo: info('#flashContent,#flashdiv'),
            panic: panic ? (panic.innerText||'').slice(0,300) : null,
            overlay: overlay ? (overlay.innerText||'').slice(0,300) : null,
            resources: (function(){
              try {
                var es = performance.getEntriesByType('resource')||[];
                var out=[];
                for (var i=0;i<es.length;i++){
                  var n=es[i].name||'';
                  out.push({
                    n:n.slice(-140),
                    d:Math.round(es[i].duration),
                    size:es[i].transferSize||0,
                    body:es[i].encodedBodySize||0,
                    status:es[i].responseStatus||0
                  });
                }
                return out.slice(-15);
              } catch(e){ return String(e); }
            })(),
            canvas: (function(){
              try {
                var p = document.querySelector('ruffle-player,ruffle-object,ruffle-embed');
                if(!p) return null;
                var root = p.shadowRoot || p;
                var cs = root.querySelectorAll('canvas');
                var out=[];
                for (var i=0;i<cs.length;i++){
                  var r=cs[i].getBoundingClientRect();
                  out.push({w:Math.round(r.width),h:Math.round(r.height),x:Math.round(r.x),y:Math.round(r.y), cw:cs[i].width, ch:cs[i].height, disp:getComputedStyle(cs[i]).display});
                }
                var panic = root.querySelector('#panic');
                return {count:cs.length, items:out, panic: panic?(panic.innerText||'').slice(0,200):null, html:(root.innerHTML||'').slice(0,300)};
              } catch(e){ return String(e); }
            })(),
            iframe: (function(){
              try {
                var f = document.getElementById('gf');
                if (!f) return null;
                var out = {src: (f.src||'').slice(0,200), rect: rect(f)};
                try {
                  var idoc = f.contentDocument;
                  out.sameOrigin = !!idoc;
                  if (idoc) {
                    out.ready = idoc.readyState;
                    out.ruffleTags = idoc.querySelectorAll('ruffle-player,ruffle-object,ruffle-embed').length;
                    out.flash = !!idoc.getElementById('flashContent');
                    out.body = (idoc.body && idoc.body.innerHTML || '').slice(0,300);
                    var es = idoc.defaultView && idoc.defaultView.performance ? (idoc.defaultView.performance.getEntriesByType('resource')||[]) : [];
                    out.res = [];
                    for (var i=0;i<es.length;i++){
                      var n=es[i].name||'';
                      if (/[.]swf|[.]xml|server|Loading/i.test(n)) out.res.push(n.slice(-120));
                    }
                    out.res = out.res.slice(-12);
                  }
                } catch(e) { out.err = String(e); }
                return out;
              } catch(e) { return String(e); }
            })(),
            net: (window.__maiyatangNet || []).slice(-30),
            bodyHTML: (document.body && document.body.innerHTML || '').slice(0,500)
          });
        })();
        """
        webView.evaluateJavaScript(js) { [weak self] result, error in
            guard let self else { return }
            if let error {
                self.log("probe err: \(error.localizedDescription)")
                return
            }
            let s: String
            if let str = result as? String {
                s = str
            } else {
                s = String(describing: result)
            }
            self.log("probe: \(s)")
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        log("nav fail: \(error.localizedDescription)")
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        log("nav fail provisional: \(error.localizedDescription)")
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(.allow)
    }

    // MARK: - Helpers

    private func extractParam(_ url: String, name: String) -> String? {
        guard let range = url.range(of: "\(name)=") else { return nil }
        var rest = url[range.upperBound...]
        if let amp = rest.firstIndex(of: "&") {
            rest = rest[..<amp]
        }
        return rest.removingPercentEncoding ?? String(rest)
    }

    private func log(_ msg: String) {
        let line = "[\(Date().description)] \(msg)\n"
        if let data = line.data(using: .utf8),
           let fh = FileHandle(forWritingAtPath: logFile) {
            defer { try? fh.close() }
            _ = try? fh.seekToEnd()
            try? fh.write(contentsOf: data)
        } else {
            try? line.data(using: .utf8)?.write(to: URL(fileURLWithPath: logFile))
        }
    }
}

extension Notification.Name {
    static let gameWindowDidClose = Notification.Name("gameWindowDidClose")
}
