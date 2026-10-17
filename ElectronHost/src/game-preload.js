'use strict';

// Game-window preload (Electron 11 has no webContents.mainFrame API, so probes
// are driven from inside each frame via preload + nodeIntegrationInSubFrames).
//
// contextIsolation is OFF for game windows (same trust model as the Swift build,
// which injected scripts into the page): the SWF exports like GetLogoutTip() are
// expandos that only exist in the page's own world.
//
// Frames:
//   - wrapper frame (data:)      → top-level probe + Flash plugin status
//   - game.html iframe frame     → page-state probes + SWF liveness calls

const { ipcRenderer } = require('electron');
const probes = require('./probes');

function send(tag, json) {
  try {
    ipcRenderer.send('game-probe', { tag: tag, json: String(json).slice(0, 4000) });
  } catch (e) { /* ignore */ }
}

function evalJS(js) {
  try {
    // eslint-disable-next-line no-eval
    const r = eval(js);
    return typeof r === 'string' ? r : JSON.stringify(r);
  } catch (e) {
    return JSON.stringify({ evalErr: String(e) });
  }
}

const loc = String(location.href || '');
const timers = [];

function later(ms, fn) { timers.push(setTimeout(fn, ms)); }

// Order matters: the wrapper's data: URL contains the iframe src (with "game.html"
// in it), so the data: check must come first.
if (loc.indexOf('data:') === 0) {
  // --- wrapper (top) frame ---
  [2000, 6000, 12000].forEach(function (ms) {
    later(ms, function () { send('top', evalJS(probes.topProbeJS)); });
  });
} else if (loc.indexOf('http') === 0) {
  // --- any http(s) frame (game.html, later navigations, ...) ---
  [2000, 5000, 10000, 18000, 30000].forEach(function (ms) {
    later(ms, function () { send('game', evalJS(probes.gameProbeJS)); });
  });
  later(12000, function () {
    send('live', evalJS(probes.gameLivenessJS));
    // Adaptive liveness check:
    // - First 30s (6 ticks): every 5s while game loads (dense)
    // - After that: every 2 minutes (sparse, reduces CPU for multi-instance)
    // - Stop after 10 minutes (game is stable)
    let ticks = 0;
    (function loop() {
      ticks++;
      if (ticks > 11) return;  // ~10 minutes total, then stop
      const wait = ticks <= 6 ? 5000 : 120000;
      const t = setTimeout(function () {
        send('live', evalJS(probes.gameLivenessJS));
        loop();
      }, wait);
      timers.push(t);
    })();
  });
}

// Frame going away (navigation/close): drop pending probes so they don't fire
// into a destroyed document.
window.addEventListener('pagehide', function () {
  for (let i = 0; i < timers.length; i++) clearTimeout(timers[i]);
  timers.length = 0;
});
