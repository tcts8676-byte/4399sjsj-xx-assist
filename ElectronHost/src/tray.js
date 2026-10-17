'use strict';

const { Tray, Menu, nativeImage, screen } = require('electron');
const path = require('path');
const fs = require('fs');

// Tray icon: resources/tray-{16,32}.png（随 app.asar 打包，原生可直读）。
// HiDPI 屏用 32x32，避免 16x16 被放大发虚。
function resolveTrayIcon() {
  const dir = path.join(__dirname, '..', 'resources');
  let scale = 1;
  try { scale = screen.getPrimaryDisplay().scaleFactor; } catch (e) { /* default 1 */ }
  const names = scale >= 1.5 ? ['tray-32.png', 'tray-16.png'] : ['tray-16.png', 'tray-32.png'];
  for (let i = 0; i < names.length; i++) {
    const p = path.join(dir, names[i]);
    try {
      if (fs.existsSync(p)) return p;
    } catch (e) {
      // try next
    }
  }
  return null;
}

// ctx: {
//   getAccounts: () => [{Username, Password, Note}],
//   getOpenCount: (username) => number,     // 该账号已开的游戏窗口数
//   getBusy: (username) => boolean,          // 该账号正在走登录流程
//   onShowLogin: () => void,
//   onLoginAccount: (acc) => void,
//   onQuit: () => void
// }
function buildMenu(ctx) {
  const list = ctx.getAccounts() || [];
  const template = [];

  template.push({ label: '点击账号直接登录', enabled: false });
  if (!list.length) {
    template.push({ label: '（尚未保存账号，请先在登录窗口添加）', enabled: false });
  } else {
    list.forEach(function (acc) {
      const username = String(acc.Username || '');
      const note = String(acc.Note || '').trim();
      let label = note ? (note + '  ' + username) : username;
      const openCount = ctx.getOpenCount(username) || 0;
      if (openCount > 0) label += '  （已开 ' + openCount + '）';
      const busy = ctx.getBusy(username);
      if (busy) label += '  （登录中…）';
      template.push({
        label: label,
        enabled: !busy,
        title: '登录 ' + (note ? (note + ' / ' + username) : username),
        click: function () { ctx.onLoginAccount(acc); }
      });
    });
  }

  template.push({ type: 'separator' });
  template.push({ label: '显示登录窗口', click: function () { ctx.onShowLogin(); } });
  template.push({ label: '退出', click: function () { ctx.onQuit(); } });

  return Menu.buildFromTemplate(template);
}

function createTray(ctx) {
  const iconPath = resolveTrayIcon();
  if (!iconPath) {
    console.log('[maiyatang] tray icon NOT FOUND under resources/ — tray disabled');
    return null;
  }
  const image = nativeImage.createFromPath(iconPath);
  if (image.isEmpty()) {
    console.log('[maiyatang] tray icon is empty: ' + iconPath + ' — tray disabled');
    return null;
  }

  const tray = new Tray(image);
  tray.setToolTip('麦芽糖登录器 — 右击选择账号直接登录');

  // 菜单每次弹出前重建，保证账号增删改与登录状态实时。
  tray.setContextMenu(buildMenu(ctx));
  tray.on('right-click', function () { tray.setContextMenu(buildMenu(ctx)); });

  // 左键 / 双击托盘图标 → 拉回登录窗口。
  tray.on('click', function () { ctx.onShowLogin(); });
  tray.on('double-click', function () { ctx.onShowLogin(); });

  tray.rebuild = function () { tray.setContextMenu(buildMenu(ctx)); };

  tray.balloon = function (title, content) {
    try { tray.displayBalloon({ title: title, content: content }); } catch (e) { /* ignore */ }
  };

  return tray;
}

module.exports = { createTray, resolveTrayIcon };
