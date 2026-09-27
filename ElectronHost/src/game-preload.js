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
    setInterval(function () {
      send('live', evalJS(probes.gameLivenessJS));
    }, 5000);
  });
}
