'use strict';
// 独立刷图入口：ptlogin → 打开游戏 → 自动选服/进游戏 → 开脚本 → 轮询 hook 日志
// 点击用 sendInputEvent（webContents 内容坐标 1000x560），不依赖屏幕坐标
const { app } = require('electron');
const path = require('path');
const fs = require('fs');

const flash = require('./src/flash');
const flashPath = flash.resolveFlashPath();
if (flashPath) {
  app.commandLine.appendSwitch('ppapi-flash-path', flashPath);
  const flashVersion = flash.resolveFlashVersion(flashPath);
  if (flashVersion) app.commandLine.appendSwitch('ppapi-flash-version', flashVersion);
  app.commandLine.appendSwitch('allow-file-access-from-files');
  app.commandLine.appendSwitch('allow-running-insecure-content');
  console.log('[test-farm] flash plugin: ' + flashPath + (flashVersion ? ' (v' + flashVersion + ')' : ''));
} else {
  console.log('[test-farm] flash plugin NOT FOUND');
}

const loginService = require('./src/login-service');
const resourceManager = require('./src/resource-manager');
const swfProxy = require('./src/swf-proxy');
const { GameWindowManager } = require('./src/game-window');
const logger = require('./src/logger');

const USERNAME = '40019230082810';
const PASSWORD = '18261487135Wei';

function delay(ms) { return new Promise(r => setTimeout(r, ms)); }

async function clickAt(gw, x, y) {
  const wc = gw.win.webContents;
  wc.sendInputEvent({ type: 'mouseMove', x, y });
  await delay(200);
  wc.sendInputEvent({ type: 'mouseDown', x, y, button: 'left', clickCount: 1 });
  await delay(80);
  wc.sendInputEvent({ type: 'mouseUp', x, y, button: 'left', clickCount: 1 });
  console.log('[test-farm] click ' + x + ',' + y);
}

async function pressCtrlF2(gw) {
  const wc = gw.win.webContents;
  wc.sendInputEvent({ type: 'keyDown', keyCode: 'Control', modifiers: ['control'] });
  await delay(60);
  wc.sendInputEvent({ type: 'keyDown', keyCode: 'F2', modifiers: ['control'] });
  await delay(60);
  wc.sendInputEvent({ type: 'keyUp', keyCode: 'F2', modifiers: ['control'] });
  await delay(60);
  wc.sendInputEvent({ type: 'keyUp', keyCode: 'Control', modifiers: [] });
  console.log('[test-farm] sent Ctrl+F2');
}

const manager = new GameWindowManager();

app.whenReady().then(async () => {
  console.log('[test-farm] init resource manager...');
  try {
    await resourceManager.init({
      userData: app.getPath('userData'),
      log: m => logger.append('test-login.log', m)
    });
  } catch (e) {
    console.log('[test-farm] resource init failed: ' + e.message);
  }

  let proxyPort = 0;
  try {
    proxyPort = await swfProxy.start({
      resource: resourceManager,
      log: m => logger.append('test-login.log', m)
    });
  } catch (e) {
    console.log('[test-farm] proxy failed: ' + e.message);
    swfProxy.stop();
  }
  const hookLogFile = path.join(__dirname, 'src', 'hook', 'dist', 'hook-log-' + proxyPort + '.txt');
  console.log('[test-farm] proxy port=' + proxyPort + ' hookLog=' + hookLogFile);

  console.log('[test-farm] ptlogin user=' + USERNAME);
  let result;
  try {
    result = await loginService.invokePtlogin(USERNAME, PASSWORD);
  } catch (e) {
    console.log('[test-farm] ptlogin threw: ' + e.message);
    app.quit();
    return;
  }
  console.log('[test-farm] ptlogin ok=' + result.ok +
    (result.needCaptcha ? ' needCaptcha=true' : '') +
    (result.error ? ' error=' + result.error : ''));
  if (!result.ok) {
    await delay(2000);
    app.quit();
    return;
  }

  const gw = manager.open({ username: USERNAME, uid: USERNAME, cookies: result.cookies });
  console.log('[test-farm] game window opened, log=' + gw.logFile);

  function dumpRect() {
    try {
      const b = gw.win.getBounds();
      console.log('[test-farm] WINDOW_RECT ' + JSON.stringify(b));
    } catch (e) {}
  }
  setInterval(dumpRect, 15000);

  async function shot(name) {
    try {
      const img = await gw.win.webContents.capturePage();
      const f = path.join(require('os').tmpdir(), name);
      require('fs').writeFileSync(f, img.toPNG());
      console.log('[test-farm] screenshot -> ' + f);
    } catch (e) {
      console.log('[test-farm] screenshot failed: ' + e.message);
    }
  }

  console.log('[test-farm] waiting 35s for Flash load...');
  await delay(35000);
  await shot('tf-1-loaded.png');

  // 若有断线重连弹窗，先点确定（内容坐标 ≈ 500,411；点空处无害）
  await clickAt(gw, 500, 411);
  await delay(2000);

  // 选服界面：1周年1服已默认选中 → 点 GO (634,501)
  await clickAt(gw, 634, 501);
  await delay(6000);
  await shot('tf-2-after-go.png');

  // 可能又弹断线重连 → 再点确定
  await clickAt(gw, 500, 411);
  await delay(1500);

  // 角色选择 → 进入游戏（右下区域扫点，空点无害）
  await clickAt(gw, 700, 430);
  await delay(4000);
  await shot('tf-3-enter1.png');
  await clickAt(gw, 760, 450);
  await delay(4000);
  await shot('tf-4-enter2.png');
  await clickAt(gw, 620, 430);
  await delay(10000);
  await shot('tf-5-ingame.png');

  // 开启天命副本脚本
  await pressCtrlF2(gw);
  await delay(8000);
  await shot('tf-6-script.png');

  // 轮询 hook 日志，确认脚本活动
  for (let i = 0; i < 6; i++) {
    try {
      if (fs.existsSync(hookLogFile)) {
        const txt = fs.readFileSync(hookLogFile, 'utf8');
        const lines = txt.trim().split(/\r?\n/);
        console.log('[test-farm] hook-log lines=' + lines.length);
        lines.slice(-6).forEach(l => console.log('[test-farm]   ' + l));
      } else {
        console.log('[test-farm] hook-log not found yet');
      }
    } catch (e) {
      console.log('[test-farm] hook-log read err: ' + e.message);
    }
    await delay(10000);
  }

  console.log('[test-farm] game log: ' + gw.logFile);
  console.log('[test-farm] keeping window open');
});

app.on('window-all-closed', () => {});
