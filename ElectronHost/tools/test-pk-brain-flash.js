'use strict';

// node_modules/.bin/electron tools/test-pk-brain-flash.js
// 真实 PPAPI/SWF11：验证 Hook 同步调用 mytPKBrainTick 并拿到返回值（需要 Flex SDK、Java、Flash 插件）。
if (process.type === 'renderer') {
  const { createPKAgentBridge } = require('../src/pk-agent-bridge');
  const bridge = createPKAgentBridge({
    invoke: () => Promise.resolve({ ok: false, error: 'offline' }),
    callResult: () => {}, status: () => {}, log: () => {}, random: () => 0
  });
  window.mytPKBrainTick = text => bridge.tick(text);
} else {
  const { app, BrowserWindow } = require('electron');
  const assert = require('assert');
  const fs = require('fs');
  const os = require('os');
  const path = require('path');
  const http = require('http');
  const { spawnSync } = require('child_process');
  const flash = require('../src/flash');
  const flashJson = require('../src/flash-json');
  const plugin = flash.resolveFlashPath();
  assert(plugin, 'Flash PPAPI plugin not found');
  app.commandLine.appendSwitch('ppapi-flash-path', plugin);
  app.commandLine.appendSwitch('ppapi-flash-version', flash.resolveFlashVersion(plugin));
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'myt-pk-flash-'));
  app.setPath('userData', path.join(root, 'profile'));
  let server, win;
  const delay = ms => new Promise(resolve => setTimeout(resolve, ms));
  async function main() {
    const sdk = process.env.FLEX_SDK || path.join(process.env.USERPROFILE || os.homedir(), 'SDKs', 'flex416');
    const player = process.env.PLAYERGLOBAL || path.join(path.dirname(sdk), 'playerglobal32_0.swc');
    const swf = path.join(root, 'pk-brain.swf');
    const compiled = spawnSync(process.env.MYT_TEST_JAVA || 'java', ['-Dflexlib=' + path.join(sdk, 'frameworks'),
      '-jar', path.join(sdk, 'lib', 'mxmlc.jar'), '-load-config=',
      '-source-path+=' + path.resolve(__dirname, '../src/hook'),
      '-external-library-path+=' + player, '-swf-version=11', '-debug=false', '-optimize=true',
      '-output=' + swf, path.join(__dirname, 'fixtures', 'PKBrainSmoke.as')], { encoding: 'utf8' });
    assert.strictEqual(compiled.status, 0, String(compiled.error || '') + compiled.stdout + compiled.stderr);
    server = http.createServer((req, res) => {
      if (req.url === '/pk-brain.swf') {
        res.writeHead(200, { 'content-type': 'application/x-shockwave-flash' });
        res.end(fs.readFileSync(swf));
      } else if (req.url === '/') {
        res.writeHead(200, { 'content-type': 'text/html' });
        res.end('<!doctype html><object id="fixture" type="application/x-shockwave-flash" data="/pk-brain.swf"'
          + ' width="500" height="120"><param name="allowScriptAccess" value="always"></object>');
      } else { res.writeHead(404); res.end(); }
    });
    await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
    await app.whenReady();
    win = new BrowserWindow({ width: 560, height: 200, webPreferences: {
      plugins: true, nodeIntegration: false, contextIsolation: false, preload: __filename } });
    const wc = win.webContents;
    await win.loadURL('http://127.0.0.1:' + server.address().port + '/');
    const deadline = Date.now() + 20000;
    let ready = false;
    while (Date.now() < deadline) {
      ready = await wc.executeJavaScript('typeof document.getElementById("fixture").mytRunBrainTicks === "function"');
      if (ready) break;
      await delay(100);
    }
    assert(ready, 'Flash fixture did not register callbacks');
    const started = Date.now();
    const ticks = flashJson.parse(await wc.executeJavaScript('document.getElementById("fixture").mytRunBrainTicks(20)'));
    const elapsed = Date.now() - started;
    assert.strictEqual(ticks.length, 20);
    assert(ticks.every(t => t && t.ok === true), 'every tick returned a parsed action: ' + JSON.stringify(ticks));
    assert.deepStrictEqual([ticks[0].attack, ticks[0].moveX], ['wait', 1], 'far enemy: approach');
    assert.strictEqual(ticks[1].attack, 'j', 'close enemy: J');
    console.log('[pk-brain-flash-test] PASS ' + JSON.stringify({ ticks: ticks.length, elapsedMs: elapsed,
      first: ticks[0], second: ticks[1], plugin }));
  }
  main().catch(error => { console.error('[pk-brain-flash-test] FAIL', error); process.exitCode = 1; })
    .finally(async () => {
      if (win && !win.isDestroyed()) win.destroy();
      if (server) await new Promise(resolve => server.close(resolve));
      app.exit(process.exitCode || 0);
    });
}
