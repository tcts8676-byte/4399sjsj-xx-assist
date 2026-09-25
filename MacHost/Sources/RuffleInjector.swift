import Cocoa
import WebKit

enum RuffleInjector {
    static let publicPath = "maiyatang://ruffle/"

    /// documentStart: never document.write (breaks WKWebView parser / readyState).
    static let documentStartJS = """
    (function() {
      if (window.__maiyatangRuffle) return;
      window.__maiyatangRuffle = true;
      // RAF liveness counter + keep-alive (runs in every frame).
      // If a frame callback throws before rescheduling, the browser loop dies;
      // catch and reschedule so rendering survives AS3/Ruffle glitches.
      try {
        window.__maiyatangRafCount = 0;
        window.__maiyatangRafErrs = 0;
        var __raf = window.requestAnimationFrame.bind(window);
        window.requestAnimationFrame = function(cb) {
          return __raf(function(ts) {
            try { window.__maiyatangRafCount++; } catch(e) {}
            try {
              return cb(ts);
            } catch (e) {
              try { window.__maiyatangRafErrs++; } catch(e2) {}
              try {
                console.error('[maiyatang-raf] frame error', e && (e.stack || e.message || e));
              } catch(e3) {}
              // Keep the loop alive
              try { return window.requestAnimationFrame(cb); } catch(e4) { return 0; }
            }
          });
        };
      } catch(e) {}
      try {
        window.RufflePlayer = window.RufflePlayer || {};
        window.RufflePlayer.config = Object.assign(
          {},
          window.RufflePlayer.config || {},
          {
            publicPath: "maiyatang://ruffle/",
            preferredRenderer: "wgpu-webgl",
            unmuteOverlay: "hidden",
            autoplay: "on",
            allowScriptAccess: "always",
            upgradeToHttps: false,
            logLevel: "warn",
            quality: "high",
            scale: "showAll",
            deviceFontRenderer: "canvas",
            defaultFonts: {
              sans: ["PingFang SC", "Hiragino Sans GB", "Heiti SC"],
              serif: ["Songti SC"],
              typewriter: ["STFangsong", "Kaiti SC"]
            },
            socketProxy: [
            {host:"109.244.57.33",port:15001,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=15001"},
            {host:"109.244.57.33",port:15002,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=15002"},
            {host:"109.244.57.33",port:15003,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=15003"},
            {host:"109.244.57.33",port:15004,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=15004"},
            {host:"109.244.57.33",port:15005,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=15005"},
            {host:"109.244.57.33",port:15006,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=15006"},
            {host:"109.244.57.33",port:15007,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=15007"},
            {host:"109.244.57.33",port:15008,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=15008"},
            {host:"109.244.57.33",port:15009,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=15009"},
            {host:"109.244.57.33",port:15010,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=15010"},
            {host:"109.244.57.33",port:15011,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=15011"},
            {host:"109.244.57.33",port:15012,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=15012"},
            {host:"109.244.57.33",port:15013,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=15013"},
            {host:"109.244.57.33",port:15014,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=15014"},
            {host:"109.244.57.33",port:15015,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=15015"},
            {host:"109.244.57.33",port:15016,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=15016"},
            {host:"109.244.57.33",port:16001,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=16001"},
            {host:"109.244.57.33",port:16002,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=16002"},
            {host:"109.244.57.33",port:16003,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=16003"},
            {host:"109.244.57.33",port:16004,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=16004"},
            {host:"109.244.57.33",port:16005,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=16005"},
            {host:"109.244.57.33",port:16006,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=16006"},
            {host:"109.244.57.33",port:16007,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=16007"},
            {host:"109.244.57.33",port:16008,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=16008"},
            {host:"109.244.57.33",port:16009,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=16009"},
            {host:"109.244.57.33",port:16010,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=16010"},
            {host:"109.244.57.33",port:16011,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=16011"},
            {host:"109.244.57.33",port:16012,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=16012"},
            {host:"109.244.57.33",port:16013,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=16013"},
            {host:"109.244.57.33",port:16014,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=16014"},
            {host:"109.244.57.33",port:16015,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=16015"},
            {host:"109.244.57.33",port:16016,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=16016"},
            {host:"109.244.57.33",port:17101,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=17101"},
            {host:"109.244.57.33",port:17102,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=17102"},
            {host:"109.244.57.33",port:17103,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=17103"},
            {host:"109.244.57.33",port:17104,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=17104"},
            {host:"109.244.57.33",port:17105,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=17105"},
            {host:"109.244.57.33",port:17106,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.33&p=17106"},
            {host:"109.244.57.38",port:15001,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=15001"},
            {host:"109.244.57.38",port:15002,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=15002"},
            {host:"109.244.57.38",port:15003,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=15003"},
            {host:"109.244.57.38",port:15004,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=15004"},
            {host:"109.244.57.38",port:15005,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=15005"},
            {host:"109.244.57.38",port:15006,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=15006"},
            {host:"109.244.57.38",port:15007,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=15007"},
            {host:"109.244.57.38",port:15008,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=15008"},
            {host:"109.244.57.38",port:15009,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=15009"},
            {host:"109.244.57.38",port:15010,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=15010"},
            {host:"109.244.57.38",port:15011,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=15011"},
            {host:"109.244.57.38",port:15012,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=15012"},
            {host:"109.244.57.38",port:15013,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=15013"},
            {host:"109.244.57.38",port:15014,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=15014"},
            {host:"109.244.57.38",port:15015,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=15015"},
            {host:"109.244.57.38",port:15016,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=15016"},
            {host:"109.244.57.38",port:16001,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=16001"},
            {host:"109.244.57.38",port:16002,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=16002"},
            {host:"109.244.57.38",port:16003,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=16003"},
            {host:"109.244.57.38",port:16004,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=16004"},
            {host:"109.244.57.38",port:16005,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=16005"},
            {host:"109.244.57.38",port:16006,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=16006"},
            {host:"109.244.57.38",port:16007,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=16007"},
            {host:"109.244.57.38",port:16008,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=16008"},
            {host:"109.244.57.38",port:16009,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=16009"},
            {host:"109.244.57.38",port:16010,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=16010"},
            {host:"109.244.57.38",port:16011,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=16011"},
            {host:"109.244.57.38",port:16012,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=16012"},
            {host:"109.244.57.38",port:16013,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=16013"},
            {host:"109.244.57.38",port:16014,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=16014"},
            {host:"109.244.57.38",port:16015,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=16015"},
            {host:"109.244.57.38",port:16016,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=16016"},
            {host:"109.244.57.38",port:17101,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=17101"},
            {host:"109.244.57.38",port:17102,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=17102"},
            {host:"109.244.57.38",port:17103,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=17103"},
            {host:"109.244.57.38",port:17104,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=17104"},
            {host:"109.244.57.38",port:17105,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=17105"},
            {host:"109.244.57.38",port:17106,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.38&p=17106"},
            {host:"109.244.57.41",port:15001,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=15001"},
            {host:"109.244.57.41",port:15002,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=15002"},
            {host:"109.244.57.41",port:15003,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=15003"},
            {host:"109.244.57.41",port:15004,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=15004"},
            {host:"109.244.57.41",port:15005,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=15005"},
            {host:"109.244.57.41",port:15006,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=15006"},
            {host:"109.244.57.41",port:15007,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=15007"},
            {host:"109.244.57.41",port:15008,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=15008"},
            {host:"109.244.57.41",port:15009,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=15009"},
            {host:"109.244.57.41",port:15010,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=15010"},
            {host:"109.244.57.41",port:15011,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=15011"},
            {host:"109.244.57.41",port:15012,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=15012"},
            {host:"109.244.57.41",port:15013,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=15013"},
            {host:"109.244.57.41",port:15014,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=15014"},
            {host:"109.244.57.41",port:15015,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=15015"},
            {host:"109.244.57.41",port:15016,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=15016"},
            {host:"109.244.57.41",port:16001,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=16001"},
            {host:"109.244.57.41",port:16002,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=16002"},
            {host:"109.244.57.41",port:16003,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=16003"},
            {host:"109.244.57.41",port:16004,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=16004"},
            {host:"109.244.57.41",port:16005,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=16005"},
            {host:"109.244.57.41",port:16006,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=16006"},
            {host:"109.244.57.41",port:16007,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=16007"},
            {host:"109.244.57.41",port:16008,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=16008"},
            {host:"109.244.57.41",port:16009,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=16009"},
            {host:"109.244.57.41",port:16010,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=16010"},
            {host:"109.244.57.41",port:16011,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=16011"},
            {host:"109.244.57.41",port:16012,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=16012"},
            {host:"109.244.57.41",port:16013,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=16013"},
            {host:"109.244.57.41",port:16014,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=16014"},
            {host:"109.244.57.41",port:16015,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=16015"},
            {host:"109.244.57.41",port:16016,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=16016"},
            {host:"109.244.57.41",port:17101,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=17101"},
            {host:"109.244.57.41",port:17102,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=17102"},
            {host:"109.244.57.41",port:17103,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=17103"},
            {host:"109.244.57.41",port:17104,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=17104"},
            {host:"109.244.57.41",port:17105,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=17105"},
            {host:"109.244.57.41",port:17106,proxyUrl:"ws://127.0.0.1:18765/?h=109.244.57.41&p=17106"},
            {host:"115.182.52.226",port:15001,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=15001"},
            {host:"115.182.52.226",port:15002,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=15002"},
            {host:"115.182.52.226",port:15003,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=15003"},
            {host:"115.182.52.226",port:15004,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=15004"},
            {host:"115.182.52.226",port:15005,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=15005"},
            {host:"115.182.52.226",port:15006,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=15006"},
            {host:"115.182.52.226",port:15007,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=15007"},
            {host:"115.182.52.226",port:15008,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=15008"},
            {host:"115.182.52.226",port:15009,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=15009"},
            {host:"115.182.52.226",port:15010,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=15010"},
            {host:"115.182.52.226",port:15011,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=15011"},
            {host:"115.182.52.226",port:15012,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=15012"},
            {host:"115.182.52.226",port:15013,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=15013"},
            {host:"115.182.52.226",port:15014,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=15014"},
            {host:"115.182.52.226",port:15015,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=15015"},
            {host:"115.182.52.226",port:15016,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=15016"},
            {host:"115.182.52.226",port:16001,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=16001"},
            {host:"115.182.52.226",port:16002,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=16002"},
            {host:"115.182.52.226",port:16003,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=16003"},
            {host:"115.182.52.226",port:16004,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=16004"},
            {host:"115.182.52.226",port:16005,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=16005"},
            {host:"115.182.52.226",port:16006,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=16006"},
            {host:"115.182.52.226",port:16007,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=16007"},
            {host:"115.182.52.226",port:16008,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=16008"},
            {host:"115.182.52.226",port:16009,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=16009"},
            {host:"115.182.52.226",port:16010,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=16010"},
            {host:"115.182.52.226",port:16011,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=16011"},
            {host:"115.182.52.226",port:16012,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=16012"},
            {host:"115.182.52.226",port:16013,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=16013"},
            {host:"115.182.52.226",port:16014,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=16014"},
            {host:"115.182.52.226",port:16015,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=16015"},
            {host:"115.182.52.226",port:16016,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=16016"},
            {host:"115.182.52.226",port:17101,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=17101"},
            {host:"115.182.52.226",port:17102,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=17102"},
            {host:"115.182.52.226",port:17103,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=17103"},
            {host:"115.182.52.226",port:17104,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=17104"},
            {host:"115.182.52.226",port:17105,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=17105"},
            {host:"115.182.52.226",port:17106,proxyUrl:"ws://127.0.0.1:18765/?h=115.182.52.226&p=17106"},
            {host:"119.91.13.17",port:15001,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=15001"},
            {host:"119.91.13.17",port:15002,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=15002"},
            {host:"119.91.13.17",port:15003,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=15003"},
            {host:"119.91.13.17",port:15004,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=15004"},
            {host:"119.91.13.17",port:15005,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=15005"},
            {host:"119.91.13.17",port:15006,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=15006"},
            {host:"119.91.13.17",port:15007,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=15007"},
            {host:"119.91.13.17",port:15008,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=15008"},
            {host:"119.91.13.17",port:15009,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=15009"},
            {host:"119.91.13.17",port:15010,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=15010"},
            {host:"119.91.13.17",port:15011,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=15011"},
            {host:"119.91.13.17",port:15012,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=15012"},
            {host:"119.91.13.17",port:15013,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=15013"},
            {host:"119.91.13.17",port:15014,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=15014"},
            {host:"119.91.13.17",port:15015,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=15015"},
            {host:"119.91.13.17",port:15016,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=15016"},
            {host:"119.91.13.17",port:16001,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=16001"},
            {host:"119.91.13.17",port:16002,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=16002"},
            {host:"119.91.13.17",port:16003,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=16003"},
            {host:"119.91.13.17",port:16004,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=16004"},
            {host:"119.91.13.17",port:16005,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=16005"},
            {host:"119.91.13.17",port:16006,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=16006"},
            {host:"119.91.13.17",port:16007,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=16007"},
            {host:"119.91.13.17",port:16008,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=16008"},
            {host:"119.91.13.17",port:16009,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=16009"},
            {host:"119.91.13.17",port:16010,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=16010"},
            {host:"119.91.13.17",port:16011,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=16011"},
            {host:"119.91.13.17",port:16012,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=16012"},
            {host:"119.91.13.17",port:16013,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=16013"},
            {host:"119.91.13.17",port:16014,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=16014"},
            {host:"119.91.13.17",port:16015,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=16015"},
            {host:"119.91.13.17",port:16016,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=16016"},
            {host:"119.91.13.17",port:17101,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=17101"},
            {host:"119.91.13.17",port:17102,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=17102"},
            {host:"119.91.13.17",port:17103,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=17103"},
            {host:"119.91.13.17",port:17104,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=17104"},
            {host:"119.91.13.17",port:17105,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=17105"},
            {host:"119.91.13.17",port:17106,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.17&p=17106"},
            {host:"119.91.13.60",port:15001,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=15001"},
            {host:"119.91.13.60",port:15002,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=15002"},
            {host:"119.91.13.60",port:15003,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=15003"},
            {host:"119.91.13.60",port:15004,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=15004"},
            {host:"119.91.13.60",port:15005,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=15005"},
            {host:"119.91.13.60",port:15006,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=15006"},
            {host:"119.91.13.60",port:15007,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=15007"},
            {host:"119.91.13.60",port:15008,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=15008"},
            {host:"119.91.13.60",port:15009,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=15009"},
            {host:"119.91.13.60",port:15010,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=15010"},
            {host:"119.91.13.60",port:15011,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=15011"},
            {host:"119.91.13.60",port:15012,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=15012"},
            {host:"119.91.13.60",port:15013,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=15013"},
            {host:"119.91.13.60",port:15014,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=15014"},
            {host:"119.91.13.60",port:15015,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=15015"},
            {host:"119.91.13.60",port:15016,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=15016"},
            {host:"119.91.13.60",port:16001,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=16001"},
            {host:"119.91.13.60",port:16002,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=16002"},
            {host:"119.91.13.60",port:16003,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=16003"},
            {host:"119.91.13.60",port:16004,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=16004"},
            {host:"119.91.13.60",port:16005,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=16005"},
            {host:"119.91.13.60",port:16006,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=16006"},
            {host:"119.91.13.60",port:16007,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=16007"},
            {host:"119.91.13.60",port:16008,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=16008"},
            {host:"119.91.13.60",port:16009,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=16009"},
            {host:"119.91.13.60",port:16010,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=16010"},
            {host:"119.91.13.60",port:16011,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=16011"},
            {host:"119.91.13.60",port:16012,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=16012"},
            {host:"119.91.13.60",port:16013,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=16013"},
            {host:"119.91.13.60",port:16014,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=16014"},
            {host:"119.91.13.60",port:16015,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=16015"},
            {host:"119.91.13.60",port:16016,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=16016"},
            {host:"119.91.13.60",port:17101,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=17101"},
            {host:"119.91.13.60",port:17102,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=17102"},
            {host:"119.91.13.60",port:17103,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=17103"},
            {host:"119.91.13.60",port:17104,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=17104"},
            {host:"119.91.13.60",port:17105,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=17105"},
            {host:"119.91.13.60",port:17106,proxyUrl:"ws://127.0.0.1:18765/?h=119.91.13.60&p=17106"},
            {host:"sj-chat1.wanwan4399.com",port:15001,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=15001"},
            {host:"sj-chat1.wanwan4399.com",port:15002,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=15002"},
            {host:"sj-chat1.wanwan4399.com",port:15003,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=15003"},
            {host:"sj-chat1.wanwan4399.com",port:15004,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=15004"},
            {host:"sj-chat1.wanwan4399.com",port:15005,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=15005"},
            {host:"sj-chat1.wanwan4399.com",port:15006,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=15006"},
            {host:"sj-chat1.wanwan4399.com",port:15007,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=15007"},
            {host:"sj-chat1.wanwan4399.com",port:15008,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=15008"},
            {host:"sj-chat1.wanwan4399.com",port:15009,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=15009"},
            {host:"sj-chat1.wanwan4399.com",port:15010,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=15010"},
            {host:"sj-chat1.wanwan4399.com",port:15011,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=15011"},
            {host:"sj-chat1.wanwan4399.com",port:15012,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=15012"},
            {host:"sj-chat1.wanwan4399.com",port:15013,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=15013"},
            {host:"sj-chat1.wanwan4399.com",port:15014,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=15014"},
            {host:"sj-chat1.wanwan4399.com",port:15015,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=15015"},
            {host:"sj-chat1.wanwan4399.com",port:15016,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=15016"},
            {host:"sj-chat1.wanwan4399.com",port:16001,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=16001"},
            {host:"sj-chat1.wanwan4399.com",port:16002,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=16002"},
            {host:"sj-chat1.wanwan4399.com",port:16003,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=16003"},
            {host:"sj-chat1.wanwan4399.com",port:16004,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=16004"},
            {host:"sj-chat1.wanwan4399.com",port:16005,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=16005"},
            {host:"sj-chat1.wanwan4399.com",port:16006,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=16006"},
            {host:"sj-chat1.wanwan4399.com",port:16007,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=16007"},
            {host:"sj-chat1.wanwan4399.com",port:16008,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=16008"},
            {host:"sj-chat1.wanwan4399.com",port:16009,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=16009"},
            {host:"sj-chat1.wanwan4399.com",port:16010,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=16010"},
            {host:"sj-chat1.wanwan4399.com",port:16011,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=16011"},
            {host:"sj-chat1.wanwan4399.com",port:16012,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=16012"},
            {host:"sj-chat1.wanwan4399.com",port:16013,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=16013"},
            {host:"sj-chat1.wanwan4399.com",port:16014,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=16014"},
            {host:"sj-chat1.wanwan4399.com",port:16015,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=16015"},
            {host:"sj-chat1.wanwan4399.com",port:16016,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=16016"},
            {host:"sj-chat1.wanwan4399.com",port:17101,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=17101"},
            {host:"sj-chat1.wanwan4399.com",port:17102,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=17102"},
            {host:"sj-chat1.wanwan4399.com",port:17103,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=17103"},
            {host:"sj-chat1.wanwan4399.com",port:17104,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=17104"},
            {host:"sj-chat1.wanwan4399.com",port:17105,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=17105"},
            {host:"sj-chat1.wanwan4399.com",port:17106,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat1.wanwan4399.com&p=17106"},
            {host:"sj-chat2.wanwan4399.com",port:15001,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=15001"},
            {host:"sj-chat2.wanwan4399.com",port:15002,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=15002"},
            {host:"sj-chat2.wanwan4399.com",port:15003,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=15003"},
            {host:"sj-chat2.wanwan4399.com",port:15004,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=15004"},
            {host:"sj-chat2.wanwan4399.com",port:15005,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=15005"},
            {host:"sj-chat2.wanwan4399.com",port:15006,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=15006"},
            {host:"sj-chat2.wanwan4399.com",port:15007,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=15007"},
            {host:"sj-chat2.wanwan4399.com",port:15008,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=15008"},
            {host:"sj-chat2.wanwan4399.com",port:15009,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=15009"},
            {host:"sj-chat2.wanwan4399.com",port:15010,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=15010"},
            {host:"sj-chat2.wanwan4399.com",port:15011,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=15011"},
            {host:"sj-chat2.wanwan4399.com",port:15012,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=15012"},
            {host:"sj-chat2.wanwan4399.com",port:15013,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=15013"},
            {host:"sj-chat2.wanwan4399.com",port:15014,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=15014"},
            {host:"sj-chat2.wanwan4399.com",port:15015,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=15015"},
            {host:"sj-chat2.wanwan4399.com",port:15016,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=15016"},
            {host:"sj-chat2.wanwan4399.com",port:16001,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=16001"},
            {host:"sj-chat2.wanwan4399.com",port:16002,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=16002"},
            {host:"sj-chat2.wanwan4399.com",port:16003,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=16003"},
            {host:"sj-chat2.wanwan4399.com",port:16004,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=16004"},
            {host:"sj-chat2.wanwan4399.com",port:16005,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=16005"},
            {host:"sj-chat2.wanwan4399.com",port:16006,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=16006"},
            {host:"sj-chat2.wanwan4399.com",port:16007,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=16007"},
            {host:"sj-chat2.wanwan4399.com",port:16008,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=16008"},
            {host:"sj-chat2.wanwan4399.com",port:16009,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=16009"},
            {host:"sj-chat2.wanwan4399.com",port:16010,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=16010"},
            {host:"sj-chat2.wanwan4399.com",port:16011,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=16011"},
            {host:"sj-chat2.wanwan4399.com",port:16012,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=16012"},
            {host:"sj-chat2.wanwan4399.com",port:16013,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=16013"},
            {host:"sj-chat2.wanwan4399.com",port:16014,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=16014"},
            {host:"sj-chat2.wanwan4399.com",port:16015,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=16015"},
            {host:"sj-chat2.wanwan4399.com",port:16016,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=16016"},
            {host:"sj-chat2.wanwan4399.com",port:17101,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=17101"},
            {host:"sj-chat2.wanwan4399.com",port:17102,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=17102"},
            {host:"sj-chat2.wanwan4399.com",port:17103,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=17103"},
            {host:"sj-chat2.wanwan4399.com",port:17104,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=17104"},
            {host:"sj-chat2.wanwan4399.com",port:17105,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=17105"},
            {host:"sj-chat2.wanwan4399.com",port:17106,proxyUrl:"ws://127.0.0.1:18765/?h=sj-chat2.wanwan4399.com&p=17106"},
            {host:"sj-gs1.wanwan4399.com",port:15001,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=15001"},
            {host:"sj-gs1.wanwan4399.com",port:15002,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=15002"},
            {host:"sj-gs1.wanwan4399.com",port:15003,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=15003"},
            {host:"sj-gs1.wanwan4399.com",port:15004,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=15004"},
            {host:"sj-gs1.wanwan4399.com",port:15005,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=15005"},
            {host:"sj-gs1.wanwan4399.com",port:15006,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=15006"},
            {host:"sj-gs1.wanwan4399.com",port:15007,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=15007"},
            {host:"sj-gs1.wanwan4399.com",port:15008,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=15008"},
            {host:"sj-gs1.wanwan4399.com",port:15009,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=15009"},
            {host:"sj-gs1.wanwan4399.com",port:15010,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=15010"},
            {host:"sj-gs1.wanwan4399.com",port:15011,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=15011"},
            {host:"sj-gs1.wanwan4399.com",port:15012,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=15012"},
            {host:"sj-gs1.wanwan4399.com",port:15013,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=15013"},
            {host:"sj-gs1.wanwan4399.com",port:15014,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=15014"},
            {host:"sj-gs1.wanwan4399.com",port:15015,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=15015"},
            {host:"sj-gs1.wanwan4399.com",port:15016,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=15016"},
            {host:"sj-gs1.wanwan4399.com",port:16001,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=16001"},
            {host:"sj-gs1.wanwan4399.com",port:16002,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=16002"},
            {host:"sj-gs1.wanwan4399.com",port:16003,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=16003"},
            {host:"sj-gs1.wanwan4399.com",port:16004,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=16004"},
            {host:"sj-gs1.wanwan4399.com",port:16005,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=16005"},
            {host:"sj-gs1.wanwan4399.com",port:16006,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=16006"},
            {host:"sj-gs1.wanwan4399.com",port:16007,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=16007"},
            {host:"sj-gs1.wanwan4399.com",port:16008,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=16008"},
            {host:"sj-gs1.wanwan4399.com",port:16009,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=16009"},
            {host:"sj-gs1.wanwan4399.com",port:16010,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=16010"},
            {host:"sj-gs1.wanwan4399.com",port:16011,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=16011"},
            {host:"sj-gs1.wanwan4399.com",port:16012,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=16012"},
            {host:"sj-gs1.wanwan4399.com",port:16013,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=16013"},
            {host:"sj-gs1.wanwan4399.com",port:16014,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=16014"},
            {host:"sj-gs1.wanwan4399.com",port:16015,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=16015"},
            {host:"sj-gs1.wanwan4399.com",port:16016,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=16016"},
            {host:"sj-gs1.wanwan4399.com",port:17101,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=17101"},
            {host:"sj-gs1.wanwan4399.com",port:17102,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=17102"},
            {host:"sj-gs1.wanwan4399.com",port:17103,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=17103"},
            {host:"sj-gs1.wanwan4399.com",port:17104,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=17104"},
            {host:"sj-gs1.wanwan4399.com",port:17105,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=17105"},
            {host:"sj-gs1.wanwan4399.com",port:17106,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs1.wanwan4399.com&p=17106"},
            {host:"sj-gs2.wanwan4399.com",port:15001,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=15001"},
            {host:"sj-gs2.wanwan4399.com",port:15002,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=15002"},
            {host:"sj-gs2.wanwan4399.com",port:15003,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=15003"},
            {host:"sj-gs2.wanwan4399.com",port:15004,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=15004"},
            {host:"sj-gs2.wanwan4399.com",port:15005,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=15005"},
            {host:"sj-gs2.wanwan4399.com",port:15006,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=15006"},
            {host:"sj-gs2.wanwan4399.com",port:15007,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=15007"},
            {host:"sj-gs2.wanwan4399.com",port:15008,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=15008"},
            {host:"sj-gs2.wanwan4399.com",port:15009,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=15009"},
            {host:"sj-gs2.wanwan4399.com",port:15010,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=15010"},
            {host:"sj-gs2.wanwan4399.com",port:15011,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=15011"},
            {host:"sj-gs2.wanwan4399.com",port:15012,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=15012"},
            {host:"sj-gs2.wanwan4399.com",port:15013,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=15013"},
            {host:"sj-gs2.wanwan4399.com",port:15014,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=15014"},
            {host:"sj-gs2.wanwan4399.com",port:15015,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=15015"},
            {host:"sj-gs2.wanwan4399.com",port:15016,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=15016"},
            {host:"sj-gs2.wanwan4399.com",port:16001,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=16001"},
            {host:"sj-gs2.wanwan4399.com",port:16002,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=16002"},
            {host:"sj-gs2.wanwan4399.com",port:16003,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=16003"},
            {host:"sj-gs2.wanwan4399.com",port:16004,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=16004"},
            {host:"sj-gs2.wanwan4399.com",port:16005,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=16005"},
            {host:"sj-gs2.wanwan4399.com",port:16006,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=16006"},
            {host:"sj-gs2.wanwan4399.com",port:16007,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=16007"},
            {host:"sj-gs2.wanwan4399.com",port:16008,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=16008"},
            {host:"sj-gs2.wanwan4399.com",port:16009,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=16009"},
            {host:"sj-gs2.wanwan4399.com",port:16010,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=16010"},
            {host:"sj-gs2.wanwan4399.com",port:16011,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=16011"},
            {host:"sj-gs2.wanwan4399.com",port:16012,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=16012"},
            {host:"sj-gs2.wanwan4399.com",port:16013,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=16013"},
            {host:"sj-gs2.wanwan4399.com",port:16014,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=16014"},
            {host:"sj-gs2.wanwan4399.com",port:16015,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=16015"},
            {host:"sj-gs2.wanwan4399.com",port:16016,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=16016"},
            {host:"sj-gs2.wanwan4399.com",port:17101,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=17101"},
            {host:"sj-gs2.wanwan4399.com",port:17102,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=17102"},
            {host:"sj-gs2.wanwan4399.com",port:17103,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=17103"},
            {host:"sj-gs2.wanwan4399.com",port:17104,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=17104"},
            {host:"sj-gs2.wanwan4399.com",port:17105,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=17105"},
            {host:"sj-gs2.wanwan4399.com",port:17106,proxyUrl:"ws://127.0.0.1:18765/?h=sj-gs2.wanwan4399.com&p=17106"},
            {host:"sj-login1.wanwan4399.com",port:15001,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=15001"},
            {host:"sj-login1.wanwan4399.com",port:15002,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=15002"},
            {host:"sj-login1.wanwan4399.com",port:15003,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=15003"},
            {host:"sj-login1.wanwan4399.com",port:15004,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=15004"},
            {host:"sj-login1.wanwan4399.com",port:15005,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=15005"},
            {host:"sj-login1.wanwan4399.com",port:15006,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=15006"},
            {host:"sj-login1.wanwan4399.com",port:15007,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=15007"},
            {host:"sj-login1.wanwan4399.com",port:15008,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=15008"},
            {host:"sj-login1.wanwan4399.com",port:15009,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=15009"},
            {host:"sj-login1.wanwan4399.com",port:15010,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=15010"},
            {host:"sj-login1.wanwan4399.com",port:15011,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=15011"},
            {host:"sj-login1.wanwan4399.com",port:15012,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=15012"},
            {host:"sj-login1.wanwan4399.com",port:15013,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=15013"},
            {host:"sj-login1.wanwan4399.com",port:15014,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=15014"},
            {host:"sj-login1.wanwan4399.com",port:15015,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=15015"},
            {host:"sj-login1.wanwan4399.com",port:15016,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=15016"},
            {host:"sj-login1.wanwan4399.com",port:16001,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=16001"},
            {host:"sj-login1.wanwan4399.com",port:16002,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=16002"},
            {host:"sj-login1.wanwan4399.com",port:16003,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=16003"},
            {host:"sj-login1.wanwan4399.com",port:16004,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=16004"},
            {host:"sj-login1.wanwan4399.com",port:16005,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=16005"},
            {host:"sj-login1.wanwan4399.com",port:16006,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=16006"},
            {host:"sj-login1.wanwan4399.com",port:16007,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=16007"},
            {host:"sj-login1.wanwan4399.com",port:16008,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=16008"},
            {host:"sj-login1.wanwan4399.com",port:16009,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=16009"},
            {host:"sj-login1.wanwan4399.com",port:16010,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=16010"},
            {host:"sj-login1.wanwan4399.com",port:16011,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=16011"},
            {host:"sj-login1.wanwan4399.com",port:16012,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=16012"},
            {host:"sj-login1.wanwan4399.com",port:16013,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=16013"},
            {host:"sj-login1.wanwan4399.com",port:16014,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=16014"},
            {host:"sj-login1.wanwan4399.com",port:16015,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=16015"},
            {host:"sj-login1.wanwan4399.com",port:16016,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=16016"},
            {host:"sj-login1.wanwan4399.com",port:17101,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=17101"},
            {host:"sj-login1.wanwan4399.com",port:17102,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=17102"},
            {host:"sj-login1.wanwan4399.com",port:17103,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=17103"},
            {host:"sj-login1.wanwan4399.com",port:17104,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=17104"},
            {host:"sj-login1.wanwan4399.com",port:17105,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=17105"},
            {host:"sj-login1.wanwan4399.com",port:17106,proxyUrl:"ws://127.0.0.1:18765/?h=sj-login1.wanwan4399.com&p=17106"}
            ],
          }
        );
      } catch (e) {}
      try {
        if (!window.__maiyatangEI) {
          window.__maiyatangEI = true;
          try {
            Object.defineProperty(window, "external", {
              value: { addFavorite: function(){}, navigateToURL: function(u){ try { location.href = u; } catch(e){} } },
              configurable: true
            });
          } catch (e) {}
          try {
            var __origEval = window.eval;
            window.eval = function(code) {
              try { console.log('[maiyatang-eval] ' + String(code).slice(0,500)); } catch(e) {}
              return __origEval.apply(this, arguments);
            };
          } catch (e) {}
          try {
            var __OrigFunction = window.Function;
            window.Function = new Proxy(__OrigFunction, {
              construct: function(target, args) {
                var body = args[0];
                if (typeof body === 'string' && body.indexOf('return (') === 0) {
                  try { console.log('[maiyatang-ei] ' + body.slice(0,500)); } catch(e) {}
                  var wrapped = body;
                  try {
                    var m = body.match(/^return \\((.+)\\)\\(\\.\\.\\.arguments\\);$/);
                    if (m) {
                      var expr = m[1];
                      var tag = expr.replace(/"/g,'').slice(0,80);
                      // Preserve method receiver: window.location.search.substring needs this=search string
                      var dotted = expr.match(/^(.+)\\.([A-Za-z_$][\\w$]*)$/);
                      if (dotted && dotted[1].indexOf('=') < 0) {
                        wrapped = 'try{var __o=(' + dotted[1] + ');var __r=__o[' + JSON.stringify(dotted[2]) + '].apply(__o,arguments);console.log("[maiyatang-ei-ret] ' + tag + '(' + '" + String(Array.prototype.slice.call(arguments)).slice(0,200) + "' + ') => " + __r);return __r;}catch(e){console.log("[maiyatang-ei-err] ' + tag + ' " + e);return null;}';
                      } else {
                        wrapped = 'try{var __fn=('+expr+');var __r=__fn.apply(this,arguments);console.log("[maiyatang-ei-ret] '+tag+'(' + '" + String(Array.prototype.slice.call(arguments)).slice(0,200) + "' + ') => "+__r);return __r;}catch(e){console.log("[maiyatang-ei-err] '+tag+' "+e);return null;}';
                      }
                    }
                  } catch(e) {}
                  return new target(wrapped);
                }
                return Reflect.construct(target, args);
              },
              apply: function(target, thisArg, callArgs) {
                return target.apply(thisArg, callArgs);
              }
            });
          } catch (e) { try { console.log('[maiyatang-ei-hook-fail] ' + e); } catch(e2) {} }
          try {
            window.__maiyatangEIHooks = [];
            var __origAddEventListener = EventTarget.prototype.addEventListener;
          } catch(e) {}
        }
      } catch (e) {}
      function attach() {
        try {
          if (!document.documentElement) return false;
          var s = document.createElement('script');
          s.src = 'maiyatang://ruffle/ruffle.js';
          s.async = false;
          s.setAttribute('data-maiyatang-ruffle', '1');
          document.documentElement.appendChild(s);
          return true;
        } catch (e) { return false; }
      }
      if (!attach()) {
        var n = 0;
        var t = setInterval(function() {
          n++;
          if (attach() || n > 50) clearInterval(t);
        }, 20);
      }
      try {
        // Network logger for Ruffle/fetch/XHR
        window.__maiyatangNet = [];
        function __logNet(kind, url, extra) {
          try {
            var e = {k: kind, u: String(url).slice(0, 300), t: Date.now()};
            if (extra) for (var k in extra) e[k] = extra[k];
            window.__maiyatangNet.push(e);
            if (window.__maiyatangNet.length > 200) window.__maiyatangNet.shift();
            console.log('[maiyatang-net] ' + kind + ' ' + e.u + (extra ? ' ' + JSON.stringify(extra) : ''));
          } catch (err) {}
        }
        var __origFetch = window.fetch;
        if (__origFetch) {
          window.fetch = function() {
            var url = arguments[0];
            try { __logNet('fetch', url && url.url ? url.url : url); } catch (e) {}
            return __origFetch.apply(this, arguments).then(function(res) {
              try { __logNet('fetch-ok', res.url || url, {status: res.status}); } catch (e) {}
              return res;
            }, function(err) {
              var eu = url;
              try { eu = (url && url.url) ? url.url : url; } catch (e2) {}
              try { __logNet('fetch-err', eu, {err: String(err)}); } catch (e) {}
              throw err;
            });
          };
        }
        var XHR = window.XMLHttpRequest;
        if (XHR) {
          var open = XHR.prototype.open;
          var send = XHR.prototype.send;
          XHR.prototype.open = function(m, u) {
            this.__mu = u;
            this.__mm = m;
            return open.apply(this, arguments);
          };
          XHR.prototype.send = function() {
            var self = this;
            __logNet('xhr', (self.__mm || '') + ' ' + self.__mu);
            this.addEventListener('loadend', function() {
              __logNet('xhr-end', self.__mu, {status: self.status});
            });
            return send.apply(this, arguments);
          };
        }
        try {
          var po = new PerformanceObserver(function(list) {
            var es = list.getEntries();
            for (var i = 0; i < es.length; i++) {
              var e = es[i];
              __logNet('perf', e.name, {
                d: Math.round(e.duration),
                size: e.transferSize || 0,
                body: e.encodedBodySize || 0,
                status: e.responseStatus || 0
              });
            }
          });
          po.observe({type: 'resource', buffered: true});
        } catch (e) {}
      } catch (e) {}
      try {
        var css = document.createElement('style');
        css.id = 'maiyatang-ruffle-css';
        css.textContent = [
          '#flashdiv,#flashContent,#flashImage{display:block!important;visibility:visible!important;opacity:1!important;}',
          '#flashContent{width:1000px!important;height:560px!important;margin:0!important;left:0!important;top:0!important;}',
          'ruffle-player,ruffle-object,ruffle-embed{display:block!important;width:1000px!important;height:560px!important;margin:0!important;visibility:visible!important;opacity:1!important;}',
          'ruffle-player>*,ruffle-object>*,ruffle-embed>*{width:100%!important;height:100%!important;}',
          'object,embed{width:1000px;height:560px;}',
          'html,body{width:100%!important;height:100%!important;margin:0!important;padding:0!important;text-align:left!important;}',
          'body{background:#000!important;overflow:hidden!important;}',
          'ruffle-player #panic,ruffle-object #panic,ruffle-embed #panic{z-index:99999;}'
        ].join('\\n');
        (document.head || document.documentElement).appendChild(css);
      } catch (e) {}
    })();
    """

    /// documentEnd: ensure a visible Ruffle player is running and sized.
    static let fallbackEmbedJS = """
    (function() {
      var tries = 0;
      var maxTries = 80;
      var started = false;
      function log(m) {
        try { console.log('[maiyatang] ' + m); } catch (e) {}
      }
      if (document.getElementById('gf')) {
        log('iframe shell detected, skip fallback embed');
        return;
      }
      function pageBase() {
        var b = document.baseURI || location.href;
        return b.replace(/[^\\/]*$/, '');
      }
      function newest() {
        try {
          if (window.RufflePlayer && typeof window.RufflePlayer.newest === 'function') {
            return window.RufflePlayer.newest();
          }
        } catch (e) {}
        return null;
      }
      function discoverSwf() {
        var swf = null;
        try {
          if (typeof resVersion !== 'undefined') {
            swf = resVersion + '/Loading_2_379_0_143824.swf';
          }
        } catch (e) {}
        if (!swf) {
          var scripts = document.scripts;
          for (var i = 0; i < scripts.length; i++) {
            var t = scripts[i].textContent || '';
            var m = t.match(/embedSWF\\(\\s*[\"']([^\"']+\\.swf)[\"']/);
            if (m) { swf = m[1]; break; }
          }
        }
        if (!swf) swf = '2026091817/Loading_2_379_0_143824.swf';
        return new URL(swf, pageBase() || location.href).href;
      }
      function forcePolyfill() {
        var r = newest();
        if (!r) return;
        try { if (typeof r.pluginPolyfill === 'function') r.pluginPolyfill(); } catch (e) {}
        try { if (typeof r.polyfill === 'function') r.polyfill(); } catch (e) {}
      }
      function loadInto(player, url) {
        var opts = {
          url: url,
          autoplay: 'on',
          unmuteOverlay: 'hidden',
          allowScriptAccess: 'always',
          backgroundColor: '#000000',
          quality: 'high',
          scale: 'showAll'
        };
        if (typeof player.ruffle === 'function') {
          var api = player.ruffle();
          if (api && typeof api.load === 'function') return api.load(opts);
        }
        if (typeof player.load === 'function') return player.load(opts);
        return null;
      }
      function playerEls() {
        return document.querySelectorAll('ruffle-player, ruffle-object, ruffle-embed');
      }
      function stagePx() {
        var w = Math.max(1, Math.round(window.innerWidth || document.documentElement.clientWidth || 1000));
        var h = Math.max(1, Math.round(window.innerHeight || document.documentElement.clientHeight || 560));
        return { w: w, h: h };
      }
      function ensureVisible() {
        var px = stagePx();
        var nodes = playerEls();
        for (var i = 0; i < nodes.length; i++) {
          var el = nodes[i];
          try {
            el.style.setProperty('display', 'block', 'important');
            el.style.setProperty('width', px.w + 'px', 'important');
            el.style.setProperty('height', px.h + 'px', 'important');
            el.style.setProperty('margin', '0', 'important');
            el.style.setProperty('visibility', 'visible', 'important');
            el.style.setProperty('opacity', '1', 'important');
            var p = el.parentElement;
            var depth = 0;
            while (p && depth < 8) {
              p.style.setProperty('display', 'block', 'important');
              p.style.setProperty('visibility', 'visible', 'important');
              p.style.setProperty('opacity', '1', 'important');
              p.style.setProperty('overflow', 'hidden', 'important');
              p.style.setProperty('margin', '0', 'important');
              if (p.id === 'flashContent' || p.id === 'flashdiv') {
                p.style.setProperty('width', px.w + 'px', 'important');
                p.style.setProperty('height', px.h + 'px', 'important');
              }
              if (p.tagName && p.tagName.toLowerCase() === 'body') {
                p.style.setProperty('width', '100%', 'important');
                p.style.setProperty('height', '100%', 'important');
              }
              p = p.parentElement;
              depth++;
            }
          } catch (e) {}
        }
        var fc = document.getElementById('flashContent');
        if (fc) {
          fc.style.setProperty('display', 'block', 'important');
          fc.style.setProperty('width', px.w + 'px', 'important');
          fc.style.setProperty('height', px.h + 'px', 'important');
          fc.style.setProperty('margin', '0', 'important');
        }
      }
      try {
        window.addEventListener('resize', function(){ ensureVisible(); });
      } catch (e) {}
      function snapshot() {
        var nodes = playerEls();
        var rects = [];
        for (var i = 0; i < nodes.length && i < 3; i++) {
          var r = nodes[i].getBoundingClientRect();
          rects.push({
            tag: nodes[i].tagName,
            w: Math.round(r.width),
            h: Math.round(r.height),
            x: Math.round(r.x),
            y: Math.round(r.y)
          });
        }
        var panic = document.querySelector('#panic, [class*=panic]');
        var overlay = document.querySelector('#message-overlay');
        return {
          t: tries,
          ready: document.readyState,
          players: nodes.length,
          objects: document.querySelectorAll('object, embed').length,
          flash: !!document.getElementById('flashContent'),
          rects: rects,
          panic: panic ? (panic.innerText || '').slice(0, 200) : null,
          overlay: overlay ? (overlay.innerText || '').slice(0, 200) : null,
          canvas: (function(){
            try {
              var p = document.querySelector('ruffle-player,ruffle-object,ruffle-embed');
              if (!p) return null;
              var root = p.shadowRoot || p;
              var cs = root.querySelectorAll('canvas');
              var out = [];
              for (var i = 0; i < cs.length; i++) {
                var r = cs[i].getBoundingClientRect();
                out.push({w: Math.round(r.width), h: Math.round(r.height), cw: cs[i].width, ch: cs[i].height});
              }
              var p2 = root.querySelector('#panic');
              return {n: cs.length, items: out, panic: p2 ? (p2.innerText || '').slice(0, 160) : null};
            } catch (e) { return String(e); }
          })(),
          resources: (function(){
            try {
              var es = performance.getEntriesByType('resource') || [];
              var out = [];
              for (var i = 0; i < es.length; i++) {
                var n = es[i].name || '';
                if (/[.]swf|[.]xml|Loading|config/i.test(n)) out.push({n: n.slice(-100), d: Math.round(es[i].duration), size: es[i].transferSize || 0});
              }
              return out.slice(-10);
            } catch (e) { return String(e); }
          })(),
          bodyHTML: (document.body && document.body.innerHTML || '').slice(0, 400)
        };
      }
      function embed() {
        tries++;
        forcePolyfill();
        ensureVisible();
        var r = newest();
        var nodes = playerEls();
        if (nodes.length > 0 && !started) {
          started = true;
          try {
            var el = nodes[0];
            if (!el.__eiHooked) {
              el.__eiHooked = true;
              var proto = Object.getPrototypeOf(el);
              var d = Object.getOwnPropertyDescriptor(proto, 'callExternalInterface') ||
                      Object.getOwnPropertyDescriptor(el, 'callExternalInterface');
              // Also hook via defineProperty on instance
              var orig = el.callExternalInterface ? el.callExternalInterface.bind(el) : null;
              try {
                Object.defineProperty(el, 'callExternalInterface', {
                  value: function(name, args) {
                    try { log('EI call ' + name + ' ' + JSON.stringify(args).slice(0,300)); } catch(e) {}
                    if (orig) return orig(name, args);
                    try {
                      var fn = window[name];
                      if (typeof fn === 'function') return fn.apply(window, args);
                      log('EI missing fn ' + name);
                      return null;
                    } catch(e) { log('EI err ' + e); return null; }
                  },
                  configurable: true
                });
              } catch(e) { log('EI hook fail ' + e); }
              // Proxy window to catch ExternalInterface.call target lookup
              try {
                window.__eiCalls = [];
                var origEval = window.eval;
              } catch(e) {}
            }
          } catch(e) { log('hookouter ' + e); }
          log('player present ' + JSON.stringify(snapshot()));
          var again = setInterval(function() {
            ensureVisible();
            tries++;
            if (tries % 10 === 0) log('tick ' + JSON.stringify(snapshot()));
            if (tries > 60) clearInterval(again);
          }, 500);
          return;
        }
        if (nodes.length > 0) return;
        if (!r || typeof r.createPlayer !== 'function') {
          if (tries <= 8 || tries % 8 === 0) log('wait ' + JSON.stringify(snapshot()));
          if (tries < maxTries) setTimeout(embed, 250);
          else log('give up ' + JSON.stringify(snapshot()));
          return;
        }
        var flash = document.getElementById('flashContent') || document.getElementById('flashdiv') || document.body;
        var abs = discoverSwf();
        log('force embed ' + abs);
        var px0 = stagePx();
        flash.style.setProperty('display', 'block', 'important');
        if (flash !== document.body) {
          flash.style.setProperty('width', px0.w + 'px', 'important');
          flash.style.setProperty('height', px0.h + 'px', 'important');
        }
        flash.style.setProperty('margin', '0', 'important');
        var player = r.createPlayer();
        player.style.width = px0.w + 'px';
        player.style.height = px0.h + 'px';
        player.style.margin = '0';
        player.style.display = 'block';
        if (flash === document.body) {
          flash.appendChild(player);
        } else {
          flash.innerHTML = '';
          flash.appendChild(player);
        }
        started = true;
        var p = loadInto(player, abs);
        if (p && typeof p.then === 'function') {
          p.then(function(){ log('load started ' + JSON.stringify(snapshot())); })
           .catch(function(err){ log('load error: ' + err); started = false; setTimeout(embed, 800); });
        } else {
          log('load invoked ' + JSON.stringify(snapshot()));
        }
        setInterval(function(){ ensureVisible(); }, 500);
      }
      log('fallback armed publicPath=' +
        ((window.RufflePlayer && window.RufflePlayer.config && window.RufflePlayer.config.publicPath) || 'none') +
        ' ready=' + document.readyState);
      if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', function(){ setTimeout(embed, 400); });
      } else {
        setTimeout(embed, 400);
      }
      window.addEventListener('load', function(){ setTimeout(embed, 300); });
    })();
    """
}
