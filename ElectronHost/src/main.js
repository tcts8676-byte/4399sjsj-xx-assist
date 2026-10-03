'use strict';

const { app, BrowserWindow, Menu, ipcMain } = require('electron');
const path = require('path');
const flash = require('./flash');
const accounts = require('./accounts');
const loginService = require('./login-service');
const { GameWindowManager, GAME_URL, findByWcId } = require('./game-window');
const logger = require('./logger');

const SMOKE = process.env.MAIYATANG_SMOKE === '1';
const LOGIN_SMOKE = process.env.MAIYATANG_LOGIN_SMOKE === '1';

// Set on app quit so window-close handlers don't reopen the login window mid-quit.
let quitting = false;
app.on('before-quit', function () {
  quitting = true;
  logger.flushSync(); // persist buffered log lines before exit
});

// --- Flash PPAPI plugin (must be registered before app 'ready') -------------
const flashPath = flash.resolveFlashPath();
if (flashPath) {
  app.commandLine.appendSwitch('ppapi-flash-path', flashPath);
  const flashVersion = flash.resolveFlashVersion(flashPath);
  if (flashVersion) app.commandLine.appendSwitch('ppapi-flash-version', flashVersion);
  console.log('[maiyatang] flash plugin: ' + flashPath + (flashVersion ? ' (v' + flashVersion + ')' : ''));
} else {
  console.log('[maiyatang] flash plugin NOT FOUND; searched:');
  flash.candidates().forEach(function (p) { console.log('  - ' + p); });
}

// Keep game windows rendering while occluded (parity with WKWebView workaround).
app.commandLine.appendSwitch('disable-renderer-backgrounding');
app.commandLine.appendSwitch('disable-backgrounding-occluded-windows');

const manager = new GameWindowManager();
let loginWin = null;

function delay(ms) {
  return new Promise(function (resolve) { setTimeout(resolve, ms); });
}

// --- Login window -----------------------------------------------------------

function showLoginWindow() {
  if (quitting) return null;
  if (loginWin && !loginWin.isDestroyed()) {
    loginWin.show();
    loginWin.focus();
    return loginWin;
  }
  loginWin = new BrowserWindow({
    width: 840,
    height: 560,
    resizable: false,
    title: '麦芽糖 - 登录',
    backgroundColor: '#0A0E18',
    webPreferences: {
      preload: path.join(__dirname, 'preload-login.js'),
      nodeIntegration: false,
      contextIsolation: true,
      enableRemoteModule: false
    }
  });
  // Swift: login window sits on .floating level with the game windows.
  loginWin.setAlwaysOnTop(true, 'floating');
  loginWin.loadFile(path.join(__dirname, '..', 'renderer', 'login', 'index.html'));
  loginWin.on('closed', function () {
    loginWin = null;
    // Quit only when no game windows remain (multi-open keeps app alive).
    if (manager.isEmpty && !quitting) app.quit();
  });
  return loginWin;
}

function sendWindowCount() {
  if (loginWin && !loginWin.isDestroyed()) {
    loginWin.webContents.send('windows:changed', manager.windows.length);
  }
}

manager.onChange = function () {
  sendWindowCount();
  // When the last game window closes, bring login back so multi-open can continue.
  if (manager.isEmpty && !quitting) showLoginWindow();
};

// Probes reported by game-preload.js (per-frame) → per-window log file.
ipcMain.on('game-probe', function (e, data) {
  const gw = findByWcId(e.sender.id);
  if (gw && data) gw.logProbe(data.tag, data.json);
});

// --- Menu (port of AppDelegate.buildMenu) -----------------------------------

function buildMenu() {
  const isMac = process.platform === 'darwin';
  const template = [];

  template.push({
    label: app.name,
    submenu: [
      { label: '关于 ' + app.name, role: 'about' },
      { type: 'separator' },
      { label: '隐藏 ' + app.name, role: 'hide', accelerator: 'Cmd+H' },
      { label: '隐藏其他', role: 'hideOthers', accelerator: 'Cmd+Alt+H' },
      { type: 'separator' },
      { label: '退出', role: 'quit', accelerator: 'Cmd+Q' }
    ]
  });

  template.push({
    label: '文件',
    submenu: [
      {
        label: '新开登录（多开）',
        accelerator: 'CmdOrCtrl+N',
        click: function () { showLoginWindow(); }
      },
      { type: 'separator' },
      { label: '关闭当前窗口', role: 'close', accelerator: 'Cmd+W' }
    ]
  });

  template.push({
    label: '编辑',
    submenu: [
      { label: '撤销', role: 'undo', accelerator: 'Cmd+Z' },
      { type: 'separator' },
      { label: '剪切', role: 'cut', accelerator: 'Cmd+X' },
      { label: '拷贝', role: 'copy', accelerator: 'Cmd+C' },
      { label: '粘贴', role: 'paste', accelerator: 'Cmd+V' },
      { label: '全选', role: 'selectAll', accelerator: 'Cmd+A' }
    ]
  });

  const windowMenu = {
    label: '窗口',
    submenu: [
      { label: '最小化', role: 'minimize', accelerator: 'Cmd+M' },
      { label: '缩放', role: 'zoom' }
    ]
  };
  if (isMac) {
    windowMenu.submenu.push({ type: 'separator' });
    windowMenu.submenu.push({ label: '前置全部窗口', role: 'front' });
  }
  template.push(windowMenu);

  Menu.setApplicationMenu(Menu.buildFromTemplate(template));
}

// --- IPC --------------------------------------------------------------------

ipcMain.handle('accounts:get', function () {
  return accounts.load();
});

ipcMain.handle('accounts:add', function (e, acc) {
  const list = accounts.load();
  const username = String(acc && acc.username || '').trim();
  const password = String(acc && acc.password || '');
  const note = String(acc && acc.note || '').trim();
  let found = -1;
  for (let i = 0; i < list.length; i++) {
    if (list[i].Username === username) { found = i; break; }
  }
  if (found >= 0) {
    list[found].Password = password;
    list[found].Note = note;
  } else {
    list.push({ Username: username, Password: password, Note: note });
  }
  accounts.save(list);
  return list;
});

ipcMain.handle('accounts:delete', function (e, index) {
  const list = accounts.load();
  if (typeof index === 'number' && index >= 0 && index < list.length) {
    list.splice(index, 1);
    accounts.save(list);
  }
  return list;
});

ipcMain.handle('windows:count', function () {
  return manager.windows.length;
});

ipcMain.handle('flash:status', function () {
  return { path: flashPath, candidates: flash.candidates() };
});

ipcMain.handle('login:do', async function (e, args) {
  const username = String(args && args.username || '').trim();
  const password = String(args && args.password || '');
  if (!username || !password) {
    return { ok: false, error: '账号或密码不能为空', count: manager.windows.length, flash: !!flashPath };
  }
  const result = await loginService.invokePtlogin(username, password, args && args.captcha);
  if (result.ok) {
    manager.open({ username: username, uid: username, cookies: result.cookies });
  }
  return {
    ok: result.ok,
    error: result.error || null,
    count: manager.windows.length,
    flash: !!flashPath,
    needCaptcha: !!result.needCaptcha,
    captchaId: result.captchaId || null,
    image: result.image || null
  };
});

// "换一张" in the captcha dialog: re-fetch the image for the pending challenge.
ipcMain.handle('login:captcha-refresh', async function (e, username) {
  return loginService.refreshCaptcha(username || null);
});

// --- Smoke test (MAIYATANG_SMOKE=1): load game page, screenshot, exit -------

async function runSmoke() {
  console.log('[smoke] flashPath=' + flashPath);
  const gw = manager.open({
    username: 'smoke',
    uid: '0',
    cookies: {},
    startUrl: GAME_URL
  });
  await delay(32000);
  try {
    const img = await gw.win.webContents.capturePage();
    require('fs').writeFileSync('/tmp/maiyatang_smoke.png', img.toPNG());
    console.log('[smoke] screenshot -> /tmp/maiyatang_smoke.png');
  } catch (e) {
    console.log('[smoke] capture failed: ' + e.message);
  }
  console.log('[smoke] log: ' + gw.logFile);
  console.log('[smoke] console: ' + gw.consoleLogFile);
  await delay(500);
  app.quit();
}

// --- Login smoke (MAIYATANG_LOGIN_SMOKE=1): real ptlogin E2E -----------------
// Uses the first account from accounts.json: ptlogin HTTP+AES → cookies →
// check URL → game window → screenshot → exit.

async function runLoginSmoke() {
  const list = accounts.load();
  if (!list.length) {
    console.log('[login-smoke] no accounts available');
    app.quit();
    return;
  }
  const acc = list[0];
  console.log('[login-smoke] user=' + acc.Username + ' flash=' + !!flashPath);
  let result;
  try {
    result = await loginService.invokePtlogin(acc.Username, acc.Password);
  } catch (e) {
    console.log('[login-smoke] ptlogin threw: ' + e.message);
    app.quit();
    return;
  }
  console.log('[login-smoke] ptlogin ok=' + result.ok +
    (result.needCaptcha ? ' needCaptcha=true' : '') +
    (result.error ? ' error=' + result.error : ''));
  if (result.needCaptcha) {
    console.log('[login-smoke] captcha required — manual entry needed, quitting');
  }
  if (!result.ok) {
    await delay(500);
    app.quit();
    return;
  }
  const gw = manager.open({ username: acc.Username, uid: acc.Username, cookies: result.cookies });
  await delay(32000);

  // Click the title screen 开始 button (content coords; Retina screenshot is 2x)
  const btn = { x: 502, y: 467 };
  console.log('[login-smoke] click 开始 @ ' + btn.x + ',' + btn.y);
  try {
    gw.win.webContents.sendInputEvent({ type: 'mouseMove', x: btn.x, y: btn.y });
    await delay(300);
    gw.win.webContents.sendInputEvent({ type: 'mouseDown', x: btn.x, y: btn.y, button: 'left', clickCount: 1 });
    await delay(90);
    gw.win.webContents.sendInputEvent({ type: 'mouseUp', x: btn.x, y: btn.y, button: 'left', clickCount: 1 });
  } catch (e) {
    console.log('[login-smoke] click failed: ' + e.message);
  }

  await delay(15000);
  try {
    const img = await gw.win.webContents.capturePage();
    require('fs').writeFileSync('/tmp/maiyatang_login_smoke.png', img.toPNG());
    console.log('[login-smoke] screenshot -> /tmp/maiyatang_login_smoke.png');
  } catch (e) {
    console.log('[login-smoke] capture failed: ' + e.message);
  }
  console.log('[login-smoke] log: ' + gw.logFile);
  await delay(500);
  app.quit();
}

// --- Lifecycle --------------------------------------------------------------

app.whenReady().then(function () {
  buildMenu();
  showLoginWindow();
  if (SMOKE) {
    // Smoke mode: hide the login window, drive the game window directly.
    if (loginWin && !loginWin.isDestroyed()) loginWin.hide();
    runSmoke();
  } else if (LOGIN_SMOKE) {
    if (loginWin && !loginWin.isDestroyed()) loginWin.hide();
    runLoginSmoke();
  }
});

app.on('activate', function () {
  if (!loginWin && manager.isEmpty) showLoginWindow();
});

app.on('window-all-closed', function () {
  // Explicit quit logic lives in loginWin 'closed' + manager.onChange;
  // do nothing here on macOS to mirror the Swift multi-open lifecycle.
  if (process.platform !== 'darwin') app.quit();
});
