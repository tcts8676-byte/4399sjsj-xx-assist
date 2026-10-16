'use strict';

const { app, BrowserWindow, Menu, ipcMain, dialog, shell } = require('electron');
const path = require('path');
const os = require('os');
const flash = require('./flash');
const accounts = require('./accounts');
const loginService = require('./login-service');
const { GameWindowManager, GAME_URL, findByWcId } = require('./game-window');
const logger = require('./logger');
const resourceManager = require('./resource-manager');
const swfProxy = require('./swf-proxy');
const localLearning = require('./local-learning');

// Smoke modes: env var (mac legacy) or CLI flag (`electron . --smoke`), so the
// same commands work in cmd/PowerShell without cross-env.
const SMOKE = process.env.MAIYATANG_SMOKE === '1' || process.argv.indexOf('--smoke') >= 0;
const LOGIN_SMOKE = process.env.MAIYATANG_LOGIN_SMOKE === '1' || process.argv.indexOf('--login-smoke') >= 0;
// 严格本地 SWF 加载的总开关（冒烟测试走原始网络路径，保持 E2E 语义）
const NO_LOCAL_SWF = process.env.MAIYATANG_NO_LOCAL_SWF === '1' || SMOKE || LOGIN_SMOKE;
const PROXY_LOG = logger.tmpFile('sjsj_proxy.log');
const RES_LOG = logger.tmpFile('sjsj_res.log');

// Windows: stable app id so taskbar pinning / jump lists group our windows.
if (process.platform === 'win32') app.setAppUserModelId('com.maiyatang.sjsj');


// Set on app quit so window-close handlers don't reopen the login window mid-quit.
let quitting = false;
app.on('before-quit', function () {
  quitting = true;
  swfProxy.stop();
  resourceManager.saveSync();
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

// 资源更新进度 → 登录窗（右上角「更新资源文件」的状态行）
function sendResProgress(p) {
  if (loginWin && !loginWin.isDestroyed()) {
    loginWin.webContents.send('res:progress', p);
  }
}
resourceManager.onProgress = sendResProgress;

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

// --- Menu (Windows 版；⌘/Cmd 分支仅为在 mac 上调试保留) ---------------------

function showAbout() {
  dialog.showMessageBox({
    type: 'info',
    title: '关于 ' + app.name,
    message: app.name + ' ' + app.getVersion(),
    detail: [
      '4399《神将世界》登录启动器',
      'Electron ' + process.versions.electron + '（Chromium ' + process.versions.chrome + '）',
      'Node ' + process.versions.node + ' / ' + process.arch + ' / ' + process.platform,
      'Flash: ' + (flashPath || '未找到'),
      '',
      '搜索路径:',
      '  ' + flash.candidates().join('\n  ')
    ].join('\n'),
    buttons: ['确定']
  });
}

function buildMenu() {
  const isMac = process.platform === 'darwin';
  const template = [];

  if (isMac) {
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
  }

  template.push({
    label: '文件',
    submenu: [
      {
        label: '新开登录（多开）',
        accelerator: 'CmdOrCtrl+N',
        click: function () { showLoginWindow(); }
      },
      { type: 'separator' },
      { label: '关闭当前窗口', role: 'close', accelerator: 'CmdOrCtrl+W' },
      { type: 'separator' },
      { label: '退出', role: 'quit', accelerator: isMac ? 'Cmd+Q' : null }
    ]
  });

  template.push({
    label: '编辑',
    submenu: [
      { label: '撤销', role: 'undo', accelerator: 'CmdOrCtrl+Z' },
      { type: 'separator' },
      { label: '剪切', role: 'cut', accelerator: 'CmdOrCtrl+X' },
      { label: '拷贝', role: 'copy', accelerator: 'CmdOrCtrl+C' },
      { label: '粘贴', role: 'paste', accelerator: 'CmdOrCtrl+V' },
      { label: '全选', role: 'selectAll', accelerator: 'CmdOrCtrl+A' }
    ]
  });

  const windowMenu = {
    label: '窗口',
    submenu: [
      { label: '最小化', role: 'minimize' },
      { label: '缩放', role: 'zoom' }
    ]
  };
  if (isMac) {
    windowMenu.submenu.push({ type: 'separator' });
    windowMenu.submenu.push({ label: '前置全部窗口', role: 'front' });
  }
  template.push(windowMenu);

  template.push({
    label: '帮助',
    submenu: [
      { label: '关于 ' + app.name, click: showAbout },
      {
        label: '查看日志目录',
        click: function () {
          shell.openPath(os.tmpdir()); // 探针日志 sjsj_win_*.log 都在这里
        }
      }
    ]
  });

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

// 修改指定下标的账号（保持原顺序；账号名可改，改名不产生新条目）
ipcMain.handle('accounts:update', function (e, args) {
  const list = accounts.load();
  const index = args && args.index;
  if (typeof index === 'number' && index >= 0 && index < list.length) {
    list[index] = {
      Username: String(args.username || '').trim(),
      Password: String(args.password || ''),
      Note: String(args.note || '').trim()
    };
    accounts.save(list);
  }
  return list;
});

// 上下移动排序（delta = -1 / +1），落盘后顺序即下次启动顺序
ipcMain.handle('accounts:move', function (e, args) {
  const list = accounts.load();
  const index = args && args.index;
  const delta = args && args.delta;
  if (typeof index === 'number' && typeof delta === 'number' && delta !== 0
    && index >= 0 && index < list.length && index + delta >= 0 && index + delta < list.length) {
    const item = list.splice(index, 1)[0];
    list.splice(index + delta, 0, item);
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

// --- 本地 SWF 资源 -----------------------------------------------------------

ipcMain.handle('res:status', function () {
  const st = resourceManager.status();
  st.proxyPort = swfProxy.getPort();
  st.proxyEnabled = !!swfProxy.getPort();
  return st;
});

// 手动「更新资源文件」：刷新文件列表 + 逐条校验 + 补全下载
ipcMain.handle('res:update', function () {
  return resourceManager.refresh({ reason: 'manual' });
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
    const shot = path.join(os.tmpdir(), 'maiyatang_smoke.png');
    require('fs').writeFileSync(shot, img.toPNG());
    console.log('[smoke] screenshot -> ' + shot);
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

  // Click the title screen 开始 button (content coords; screenshots are 1x on Windows)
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
    const shot = path.join(os.tmpdir(), 'maiyatang_login_smoke.png');
    require('fs').writeFileSync(shot, img.toPNG());
    console.log('[login-smoke] screenshot -> ' + shot);
  } catch (e) {
    console.log('[login-smoke] capture failed: ' + e.message);
  }
  console.log('[login-smoke] log: ' + gw.logFile);
  await delay(500);
  app.quit();
}

// --- Lifecycle --------------------------------------------------------------

app.whenReady().then(async function () {
  // 本地 SWF 仓库 + 严格本地代理：必须在任何游戏窗口 setProxy 之前就绪。
  try {
    await resourceManager.init({
      userData: app.getPath('userData'),
      log: function (m) { logger.append(RES_LOG, m); }
    });
  } catch (e) {
    console.log('[maiyatang] resource manager init failed: ' + e.message);
  }

  if (!NO_LOCAL_SWF) {
    try {
      await swfProxy.start({
        resource: resourceManager,
        log: function (m) { logger.append(PROXY_LOG, m); }
      });
    } catch (e) {
      console.log('[maiyatang] swf proxy failed to start: ' + e.message);
      swfProxy.stop();
    }
  }

  buildMenu();
  showLoginWindow();
  if (!SMOKE && !LOGIN_SMOKE && process.env.MAIYATANG_LEARNING !== '0') {
    localLearning.ensureStarted({
      log: function (m) { console.log(m); },
      logFile: logger.tmpFile('maiyatang_local_learning.log')
    }).catch(function (e) { console.log('[后台学习] ' + e.message); });
  }

  // 每周四第一次启动 → 刷新一次文件列表（后台跑，进度推给登录窗）
  if (swfProxy.getPort()) {
    resourceManager.maybeWeeklyRefresh().catch(function (e) {
      console.log('[maiyatang] thursday refresh failed: ' + e.message);
    });
  }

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
  // 与 macOS 版一致：退出只由 loginWin 'closed' + manager.onChange 的显式逻辑
  // 决定（最后一个游戏窗关闭 → 重新弹出登录窗；登录窗关闭且无游戏窗 → quit）。
  // 若在这里直接 app.quit()，会和「重新弹出登录窗」竞争，打断多开流程。
});
