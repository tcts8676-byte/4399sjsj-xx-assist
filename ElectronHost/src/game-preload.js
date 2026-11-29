'use strict';

// Game-window preload (Electron 11 has no webContents.mainFrame API, so probes
// are driven from inside each frame via preload + nodeIntegrationInSubFrames).
//
// contextIsolation is OFF for game windows (same trust model as the Swift build,
// which injected scripts into the page): the SWF exports like GetLogoutTip() are
// expandos that only exist in the page's own world.
//
// Frames:
//   - wrapper frame (data:)      → top-level probe + 底部功能菜单（sheet 页）
//   - game.html iframe frame     → page-state probes + 直接调用 SWF 的 ExternalInterface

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

// ---------------------------------------------------------------------------
// 窗口底部功能菜单（sheet 页）
// 点击按钮 → IPC → 主进程 → game.html frame → SWF 的 mytCommand(cmd)。
// 不再模拟按键，因此不依赖 Flash 插件的键盘焦点；按钮文案/高亮由 SWF 的
// mytState() 定时刷新（启动后显示"停止 X"，未启动显示"启动 X"）。
// ---------------------------------------------------------------------------

// 一级 sheet + 刷材料下的子 sheet
const SHEETS = [
  {
    id: 'basic', label: '基础'
    // 自定义控件面板，见 basicPanelHtml()：左侧出战武魂属性 + 普工连击/帧率60 勾选
  },
  {
    id: 'farm', label: '刷材料',
    subs: [
      { id: 'daily', label: '日常' },   // 自定义控件面板，见 dailyPanelHtml()
      { id: 'star', label: '星魂' },   // 自定义控件面板，见 starPanelHtml()
      { id: 'tm', label: '天命兽' },   // 自定义控件面板，见 tmPanelHtml()
      { id: 'lotus', label: '轮回莲台' },
      { id: 'campaign', label: '城池', items: ['campaign'] },
      { id: 'capture', label: '魂器捕捉' }   // 自定义控件面板，见 catchPanelHtml()
    ]
  },
  {
    id: 'pk', label: 'PK',
    items: ['pk']
  }
];

// 按钮定义：label=未启动文案；onText=启动后文案；state=对应 mytState() 的键。
// 基础页(普工连击/帧率60)与魂器捕捉已是自定义面板，不走通用按钮；只保留通用 `.mbtn`。
const BTN = {
  daily:      { label: '刷日常',  state: 'daily' },
  campaign:   { label: '城池征战', state: 'campaign' },
  pk:         { label: '校场PK',  state: 'pk' }
};

function btnHtml(cmd) {
  const b = BTN[cmd] || { label: cmd };
  return '<button type="button" class="mbtn" data-cmd="' + cmd + '">' + b.label + '</button>';
}

// 日常子页（2026-11-29 重做）：副本多选 + 功能勾选 + 一键日常。
// 副本列表由 SWF 经 mytState 的 dailydungeons 键推送（id|名称~…）动态填充。
// 日常可刷副本（ID + 中文名）。源码中名称多来自运行时配置，这里按 DailyDungeonPlan
// 的 PASSES / LAST_PASSES 固定下来；选中项通过 opts 传给 SWF 做 jobs() 过滤。
const DAILY_DUNGEONS = [
  // 122902(动动停)/217942(极速大作战)/217922(勇斗树妖) 属于同一组"神君营"，
  // 合并为一个勾选项；value 里的逗号展开成三个 ID 传给 SWF。
  ['122902,217942,217922', '神君营副本'],
  ['700003', '兵贵神速'], ['710003', '秣马厉兵'], ['730002', '剑冢'],
  ['181082', '灵武秘境'], ['280032', '堕落树妖（简单）'], ['290092', '天命神鹿'],
  ['290042', '天命鲮龙'], ['290094', '每日副本 290094'], ['290142', '天命巨蟒']
];

const DAILY_FEATS = [
  ['gift', '城池赠心'], ['1', '魂力品质'], ['2', '技能灵炼'], ['3', '煮酒答题'],
  ['4', '研习心法'], ['5', '卧龙塔'], ['6', '过关斩将'], ['7', '躲猫猫'], ['8', '领日常奖']
];

function dailyPanelHtml() {
  const dungs = DAILY_DUNGEONS.map(function (d) {
    return '<label class="tmchk"><input type="checkbox" value="' + d[0] + '" />' + d[1] + '</label>';
  }).join('');
  const feats = DAILY_FEATS.map(function (f) {
    return '<label class="tmchk"><input type="checkbox" id="df_' + f[0] + '" value="' + f[0] + '" />' + f[1] + '</label>';
  }).join('');
  return '<div class="dailywrap">'
    + '<div class="dailyrow"><span class="tmhint">副本</span>'
    + '<div id="dailydungs" class="dailylist">' + dungs + '</div>'
    + '<span class="tmhint">不选=全部</span></div>'
    + '<div class="dailyrow dailyfeats" id="dailyfeats">' + feats + '</div>'
    + '<div class="dailyrow"><div id="dailylog" class="tmlog">未运行</div>'
    + '<button type="button" class="tmbtn" id="dailystart">一键日常</button></div>'
    + '</div>';
}

// 天命兽子页：左→右依次是 多选组 / 指定副本 / 次数 / 日志 / 开始关闭。
// （用户要求"从右向左"的顺序，即开始按钮在最右）
function tmPanelHtml() {
  return '<div class="tmrow">'
    + '<label class="tmchk"><input type="checkbox" id="tmfruit" checked />吃活力果</label>'
    + '<label class="tmchk"><input type="checkbox" id="tmsoul" checked />武魂升级</label>'
    + '<label class="tmchk tmdisabled"><input type="checkbox" id="tmdual" disabled />双武魂刷</label>'
    + '<select id="tmdung" class="tmctl"><option value="0">全部</option></select>'
    + '<input id="tmcount" class="tmctl" type="number" min="0" value="0" />'
    + '<span class="tmhint">0=无限</span>'
    + '<div id="tmlog" class="tmlog">未运行</div>'
    + '<button type="button" class="tmbtn" id="tmstart">开始</button>'
    + '</div>';
}

// 星魂子页：布局与天命兽相同，但只需要「吃活力果 + 刷副本次数」两个标记。
// 名称/顺序与游戏 STONE_LIMIT_NAME 一致：["无","地","水","火","风","暗","电","冰","土",...] → [1..7]
const STAR_STONES = [
  { k: '地', c: '#b25f14' },
  { k: '水', c: '#2f6fd0' },
  { k: '火', c: '#d63a2f' },
  { k: '风', c: '#2f9e44' },
  { k: '暗', c: '#7048e8' },
  { k: '电', c: '#b8900f' },
  { k: '冰', c: '#2f8fd0' }
];

function starPanelHtml() {
  let stones = '';
  for (let i = 0; i < STAR_STONES.length; i++) {
    stones += '<span class="stone" id="stone' + (i + 1)
      + '" style="color:' + STAR_STONES[i].c + '">' + STAR_STONES[i].k + ' -</span>';
  }
  return '<div class="tmrow">'
    + '<label class="tmchk"><input type="checkbox" id="starfruit" checked />吃活力果</label>'
    + '<span class="tmhint">刷副本次数</span>'
    + '<input id="starcount" class="tmctl" type="number" min="0" value="0" />'
    + '<span class="tmhint">0=无限</span>'
    + '<div id="starlog" class="tmlog">未运行</div>'
    + '<button type="button" class="tmbtn" id="starstart">开始</button>'
    + '</div>'
    + '<div class="tmrow stonerow">'
    + '<span class="tmhint">星魂石</span>' + stones
    + '<span class="tmhint" id="stondiag" style="color:#c00"></span>'
    + '</div>';
}

function lotusPanelHtml() {
  // 统一用天命兽的 tmrow/tmlog 样式（用户要求所有功能运行日志同一套 UI）
  return '<div class="tmrow">'
    + '<div id="lotuslog" class="tmlog">未运行</div>'
    + '<button type="button" class="tmbtn" id="lotusstart">开始</button>'
    + '</div>';
}

// 基础子页：左侧绿色=当前出战武魂 + 属性，右侧红色=普工连击/帧率60 勾选（勾选即开启）。
function basicPanelHtml() {
  return '<div class="basicwrap">'
    + '<div class="basicleft">'
    + '<div class="soultitle" id="soultitle">出战武魂：-</div>'
    + '<div class="soulinfo" id="soulinfo">未进入游戏</div>'
    + '<div class="soultitle" id="curpass">当前副本ID：-</div>'
    + '</div>'
    + '<div class="basicright">'
    + '<label class="tmchk"><input type="checkbox" id="jchainchk" />普工连击</label>'
    + '<label class="tmchk"><input type="checkbox" id="fpschk" />帧率60</label>'
    + '</div>'
    + '</div>';
}

// 魂器捕捉子页：下拉列出全部"魂器裂魂"武魂（不再自动选魂）+ 开始/关闭 + 日志。
function catchPanelHtml() {
  return '<div class="tmrow">'
    + '<select id="catchsoul" class="tmctl"><option value="0" disabled selected>请选择武魂</option></select>'
    + '<span class="tmhint">指定武魂</span>'
    + '<div id="catchlog" class="tmlog">未运行</div>'
    + '<button type="button" class="tmbtn" id="catchstart">开始</button>'
    + '</div>';
}

// 统一的发送：简单命令传字符串，带配置的传对象
function sendMenuCmd(data) {
  const gf = document.getElementById('gf');
  try { window.__mytMenuLast = (typeof data === 'string' ? data : data.cmd); } catch (e) { /* 诊断用 */ }
  try { if (gf) gf.contentWindow.postMessage({ mytCommand: data }, '*'); } catch (e) { /* ignore */ }
  try { ipcRenderer.send('game-menu-command', data); } catch (e) { /* ignore */ }
}

// 菜单条上方的临时提示（"请选择武魂"等），3 秒后自动消失。
// 只在 wrapper 帧有 body/菜单条；game 帧不调用（避免误用）。
let __mytHintTimer = null;
function notify(msg) {
  try {
    let el = document.getElementById('mythint');
    if (!el) {
      el = document.createElement('div');
      el.id = 'mythint';
      document.body.appendChild(el);
    }
    el.textContent = String(msg);
    el.style.display = 'block';
    if (__mytHintTimer) clearTimeout(__mytHintTimer);
    __mytHintTimer = setTimeout(function () { el.style.display = 'none'; }, 3000);
  } catch (e) { /* ignore */ }
}

function buildMenuBar() {
  const bar = document.getElementById('menubar');
  if (!bar || bar.childElementCount > 0) return;   // 幂等：重复注入不叠加
  const gf = document.getElementById('gf');

  const farm = SHEETS[1];
  const subTabs = farm.subs.map(function (s, i) {
    return '<button type="button" class="msub' + (i === 0 ? ' on' : '') + '" data-sub="' + s.id + '">' + s.label + '</button>';
  }).join('');
  const subPanes = farm.subs.map(function (s, i) {
    const inner = s.id === 'tm' ? tmPanelHtml()
      : (s.id === 'star' ? starPanelHtml()
      : (s.id === 'lotus' ? lotusPanelHtml()
      : (s.id === 'daily' ? dailyPanelHtml()
      : (s.id === 'capture' ? catchPanelHtml() : s.items.map(btnHtml).join('')))));
    return '<div class="msubpane' + (i === 0 ? ' on' : '') + '" data-subpane="' + s.id + '">'
      + inner + '</div>';
  }).join('');

  bar.innerHTML =
    '<div id="mtabs">' + SHEETS.map(function (s, i) {
      return '<button type="button" class="mtab' + (i === 0 ? ' on' : '') + '" data-sheet="' + s.id + '">' + s.label + '</button>';
    }).join('') + '</div>'
    + '<div id="mpanes">'
    + '<div class="mpane on" data-pane="basic">' + basicPanelHtml() + '</div>'
    + '<div class="mpane" data-pane="farm">'
    + '<div id="msubs">' + subTabs + '</div><div id="msubpanes">' + subPanes + '</div>'
    + '</div>'
    + '<div class="mpane" data-pane="pk">' + SHEETS[2].items.map(btnHtml).join('') + '</div>'
    + '</div>';

  bar.addEventListener('click', function (ev) {
    const t = ev.target;
    if (!t || !t.classList) return;
    if (t.classList.contains('mtab')) {
      const tabs = bar.querySelectorAll('.mtab');
      for (let i = 0; i < tabs.length; i++) tabs[i].classList.toggle('on', tabs[i] === t);
      const panes = bar.querySelectorAll('.mpane');
      for (let i = 0; i < panes.length; i++) {
        panes[i].classList.toggle('on', panes[i].getAttribute('data-pane') === t.getAttribute('data-sheet'));
      }
      return;
    }
    if (t.classList.contains('msub')) {
      const subs = bar.querySelectorAll('.msub');
      for (let i = 0; i < subs.length; i++) subs[i].classList.toggle('on', subs[i] === t);
      const panes = bar.querySelectorAll('.msubpane');
      for (let i = 0; i < panes.length; i++) {
        panes[i].classList.toggle('on', panes[i].getAttribute('data-subpane') === t.getAttribute('data-sub'));
      }
      // 魂器捕捉子页：切过来时刷新"指定武魂"下拉（捕捉面板数据可能刚同步）
      if (t.getAttribute('data-sub') === 'capture') requestCatchSouls();
      return;
    }
    if (t.id === 'dailystart') {
      const ids = [].map.call(document.querySelectorAll('#dailydungs input:checked'), function (e) { return e.value; });
      const feats = [].map.call(document.querySelectorAll('#dailyfeats input:checked'), function (e) { return e.value; });
      sendMenuCmd({ cmd: 'daily_config', opts: 'pass=' + ids.join(',') + ';feat=' + feats.join(',') });
      return;
    }
    if (t.id === 'tmstart') {
      const val = function (id) { const e = document.getElementById(id); return e ? e.value : ''; };
      const checked = function (id) { const e = document.getElementById(id); return !!(e && e.checked); };
      const opts = 'count=' + (val('tmcount') || '0')
        + ';dungeon=' + (val('tmdung') || '0')
        + ';fruit=' + (checked('tmfruit') ? '1' : '0')
        + ';soul=' + (checked('tmsoul') ? '1' : '0');
      sendMenuCmd({ cmd: 'tm_config', opts: opts });
      return;
    }
    if (t.id === 'starstart') {
      const val = function (id) { const e = document.getElementById(id); return e ? e.value : ''; };
      const checked = function (id) { const e = document.getElementById(id); return !!(e && e.checked); };
      const opts = 'count=' + (val('starcount') || '0')
        + ';fruit=' + (checked('starfruit') ? '1' : '0');
      sendMenuCmd({ cmd: 'star_config', opts: opts });
      return;
    }
    if (t.id === 'lotusstart') {
      sendMenuCmd('lotus');
      return;
    }
    if (t.id === 'catchstart') {
      const val = function (id) { const e = document.getElementById(id); return e ? e.value : ''; };
      const soul = String(val('catchsoul') || '0');
      if (soul === '0') {
        notify('请先选择要捕捉的武魂');
        return;
      }
      sendMenuCmd({ cmd: 'catch_config', opts: 'soul=' + soul });
      return;
    }
    if (t.classList.contains('mbtn')) {
      sendMenuCmd(t.getAttribute('data-cmd'));
    }
  });

  // 基础页勾选（普工连击/帧率60）→ 勾选即开启、取消即关闭
  bar.addEventListener('change', function (ev) {
    const t = ev.target;
    if (!t || !t.id) return;
    if (t.id === 'jchainchk') { sendMenuCmd('jchain'); return; }
    if (t.id === 'fpschk') { sendMenuCmd('fps'); return; }
  });
}

// 天命兽副本列表（SWF 推送过来），等下拉框出现后填入
let tmDungeonData = '';
function populateTMDungeons() {
  const sel = document.getElementById('tmdung');
  if (!sel || !tmDungeonData || sel.options.length > 1) return;
  tmDungeonData.split(',').forEach(function (pair) {
    const kv = pair.split('|');
    if (kv.length !== 2) return;
    const op = document.createElement('option');
    op.value = kv[0];
    op.textContent = kv[1];
    sel.appendChild(op);
  });
}

// 日常副本多选列表（SWF 推送过来）：格式 id|名称~id|名称~…
let dailyDungeonData = '';
function populateDailyDungeons() {
  const box = document.getElementById('dailydungs');
  if (!box || !dailyDungeonData || box.childElementCount > 0) return;
  const checked = {};
  [].forEach.call(box.querySelectorAll('input:checked'), function (e) { checked[e.value] = true; });
  box.innerHTML = '';
  dailyDungeonData.split('~').forEach(function (pair) {
    const kv = pair.split('|');
    if (kv.length !== 2) return;
    const label = document.createElement('label');
    label.className = 'tmchk';
    const cb = document.createElement('input');
    cb.type = 'checkbox';
    cb.value = kv[0];
    cb.checked = !!checked[kv[0]];
    label.appendChild(cb);
    label.appendChild(document.createTextNode(kv[1]));
    box.appendChild(label);
  });
}

// 魂器捕捉武魂列表（SWF 推送过来），等下拉框出现后填入
let catchSoulData = '';
let catchReqCount = 0;
function populateCatchSouls() {
  const sel = document.getElementById('catchsoul');
  if (!sel || !catchSoulData || sel.options.length > 1) return;
  catchSoulData.split(',').forEach(function (pair) {
    const kv = pair.split('|');
    if (kv.length !== 2) return;
    const op = document.createElement('option');
    op.value = kv[0];
    op.textContent = kv[1];
    sel.appendChild(op);
  });
}

function requestCatchSouls() {
  catchReqCount++;
  try { ipcRenderer.send('game-menu-catchsouls-request'); } catch (e) { /* ignore */ }
}

// SWF 侧返回 "key=1|key=0|..."，兼容旧的 JSON 格式
function parseMenuState(json) {
  const text = String(json || '');
  if (text.charAt(0) === '{') {
    try { return JSON.parse(text); } catch (e) { return {}; }
  }
  const o = {};
  text.split('|').forEach(function (p) {
    const eq = p.indexOf('=');
    if (eq < 1) return;
    const k = p.slice(0, eq);
    const v = p.slice(eq + 1);
    if (v === '1' || v === 'true') o[k] = true;
    else if (v === '0' || v === 'false') o[k] = false;
    else if (/^-?\d+(\.\d+)?$/.test(v)) o[k] = Number(v);
    else o[k] = v;
  });
  return o;
}

function applyMenuState(s) {
  const buttons = document.querySelectorAll('#menubar .mbtn');
  for (let i = 0; i < buttons.length; i++) {
    const b = buttons[i];
    const def = BTN[b.getAttribute('data-cmd')];
    if (!def || !def.state) continue;
    const on = !!s[def.state];
    b.classList.toggle('on', on);
    let text;
    if (def.text) text = def.text(s);
    else if (on && def.onText) text = def.onText;
    else if (on) text = '停止' + def.label;
    else text = def.label;
    b.textContent = text;
  }

  // 日常面板：副本多选列表 + 功能勾选 + 一键日常按钮
  if (typeof s.dailydungeons === 'string' && s.dailydungeons) {
    dailyDungeonData = s.dailydungeons;
    populateDailyDungeons();
  }
  const dailyStart = document.getElementById('dailystart');
  if (dailyStart) {
    const running = !!s.dailyrunning;
    dailyStart.textContent = running ? '停止日常' : '一键日常';
    dailyStart.classList.toggle('on', running);
  }
  const dailyLog = document.getElementById('dailylog');
  if (dailyLog) {
    dailyLog.textContent = (s.dailyrunning ? '运行中' : '未运行')
      + (s.dailystage ? ' | 阶段 ' + s.dailystage : '');
  }

  // 天命兽面板：开始/关闭按钮 + 副本次数日志
  const start = document.getElementById('tmstart');
  if (start) {
    const running = !!s.tmrunning;
    start.textContent = running ? '关闭' : '开始';
    start.classList.toggle('on', running);
  }
  const logEl = document.getElementById('tmlog');
  if (logEl) {
    const rounds = Number(s.tmrounds) || 0;
    const max = Number(s.tmmax) || 0;
    const clears = Number(s.tmclears) || 0;
    const dungeon = String(s.tmdungeon || '');
    logEl.textContent = (s.tmrunning ? '运行中' : '未运行')
      + ' | 已刷 ' + rounds + (max > 0 ? '/' + max : '') + ' 次'
      + (dungeon ? ' | ' + dungeon + ' ' + clears + '/10' : '');
  }

  const lotusStart = document.getElementById('lotusstart');
  if (lotusStart) {
    const running = !!s.lotusrunning;
    lotusStart.textContent = running ? '关闭' : '开始';
    lotusStart.classList.toggle('on', running);
  }
  const lotusLog = document.getElementById('lotuslog');
  if (lotusLog) {
    const floor = Number(s.lotusfloor) || 0;
    lotusLog.textContent = String(s.lotusstatus || '未运行')
      + ' | ' + (floor > 0 ? '第' + floor + '/220层' : '220层挑战')
      + ' | 连续失败 ' + (Number(s.lotusfails) || 0) + '/10';
  }

  // 星魂面板：开始/关闭按钮 + 副本次数日志（布局与天命兽相同）
  const starStart = document.getElementById('starstart');
  if (starStart) {
    const running = !!s.starrunning;
    starStart.textContent = running ? '关闭' : '开始';
    starStart.classList.toggle('on', running);
  }
  const starLog = document.getElementById('starlog');
  if (starLog) {
    const rounds = Number(s.starrounds) || 0;
    const max = Number(s.starmax) || 0;
    starLog.textContent = (s.starrunning ? '运行中' : '未运行')
      + ' | 已刷 ' + rounds + (max > 0 ? '/' + max : '') + ' 次';
  }
  // 7 种星魂石数量（地水火风暗电冰），SWF 每次 mytState 实时带回来
  const stones = String(s.stones || '').split(',');
  let anyStone = false;
  for (let i = 0; i < STAR_STONES.length; i++) {
    const el = document.getElementById('stone' + (i + 1));
    if (!el) continue;
    const n = stones.length > i ? stones[i] : '';
    if (n !== '' && !isNaN(Number(n))) anyStone = true;
    el.textContent = STAR_STONES[i].k + ' '
      + (n !== '' && !isNaN(Number(n)) ? Number(n).toLocaleString() : '-');
  }
  // 星魂石全部读不到时附上 SWF 诊断（cls:null / inst:null / noMethod / err:...），便于排查
  const sd = document.getElementById('stondiag');
  if (sd) sd.textContent = anyStone ? '' : (' [' + String(s.stondiag || 'no-data') + ']');

  // 基础页：普工连击 / 帧率60 勾选（勾选=开启）
  const jc = document.getElementById('jchainchk');
  if (jc) jc.checked = !!s.jchain;
  const fp = document.getElementById('fpschk');
  if (fp) fp.checked = Number(s.fps) >= 60;
  // 基础页：当前出战武魂 + 属性
  const soulTitle = document.getElementById('soultitle');
  if (soulTitle) soulTitle.textContent = '出战武魂：' + String(s.soulname || '-');
  const soulInfo = document.getElementById('soulinfo');
  if (soulInfo) soulInfo.textContent = String(s.soulinfo || '未进入游戏');
  const curPass = document.getElementById('curpass');
  if (curPass) {
    const pid = Number(s.curpass) || 0;
    curPass.textContent = '当前副本ID：' + (pid > 0 ? pid : '-');
  }

  // 魂器捕捉面板：开始/关闭按钮 + 捕获日志
  const catchStart = document.getElementById('catchstart');
  if (catchStart) {
    const running = !!s.capture;
    catchStart.textContent = running ? '关闭' : '开始';
    catchStart.classList.toggle('on', running);
  }
  // 武魂列表经 mytState 的 catchsouls 键投递（~ 替代 |），填进下拉框
  const cs = String(s.catchsouls || '');
  if (cs && cs.indexOf('~') >= 0) {
    const sel = document.getElementById('catchsoul');
    if (sel && sel.options.length <= 1) {
      catchSoulData = cs.split('~').join('|');
      populateCatchSouls();
    }
  }
  const catchLog = document.getElementById('catchlog');
  if (catchLog) {
    const rounds = Number(s.catchrounds) || 0;
    let txt = (s.capture ? '运行中' : '未运行')
      + ' | 已捕获 ' + rounds + ' 次';
    // 武魂下拉为空时附上 SWF 诊断（ctrl:null / cfg:noCfg / n=0 等 + 调用次数），便于排查
    const diag = String(s.catchdiag || '');
    const calls = Number(s.catchcalls) || 0;
    const sel = document.getElementById('catchsoul');
    if (sel && sel.options.length <= 1 && (diag || calls > 0 || catchReqCount > 0)) {
      txt += ' [' + diag + ' calls=' + calls + ' req=' + catchReqCount + ']';
    }
    catchLog.textContent = txt;
  }
}

// Order matters: the wrapper's data: URL contains the iframe src (with "game.html"
// in it), so the data: check must come first.
if (loc.indexOf('data:') === 0) {
  // --- wrapper (top) frame ---
  // preload 跑在 DOM 解析之前，等 menu 容器就位再填按钮。
  function initMenu() {
    buildMenuBar();
    populateTMDungeons();
    populateCatchSouls();
    // 菜单建好后主动向 game frame 要一次副本列表（hookReady 可能早于这里）
    try { ipcRenderer.send('game-menu-tmdungeons-request'); } catch (e) { /* ignore */ }
    // 魂器捕捉武魂列表同样在菜单建好后要一次；若 SWF/游戏还没就绪，
    // 结果为空，持续重试直到非空（不设上限，进入游戏后必能取到）。
    requestCatchSouls();
    const catchRetry = setInterval(function () {
      const sel = document.getElementById('catchsoul');
      if (sel && sel.options.length > 1) { clearInterval(catchRetry); return; }
      requestCatchSouls();
    }, 5000);
  }
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', initMenu);
  } else {
    initMenu();
  }
  ipcRenderer.on('game-menu-tmdungeons', function (e, text) {
    tmDungeonData = String(text || '');
    populateTMDungeons();
  });
  ipcRenderer.on('game-menu-catchsouls', function (e, text) {
    catchSoulData = String(text || '');
    populateCatchSouls();
  });
  ipcRenderer.on('game-menu-state', function (e, json) {
    try { applyMenuState(parseMenuState(json)); } catch (err) { /* ignore */ }
  });
  // SWF 提示（"请先进入游戏"等）显示在菜单条上方，3 秒后自动消失
  ipcRenderer.on('game-menu-notify', function (e, msg) {
    notify(msg);
  });
  [2000, 6000, 12000].forEach(function (ms) {
    later(ms, function () { send('top', evalJS(probes.topProbeJS)); });
  });
} else if (loc.indexOf('http') === 0) {
  // --- any http(s) frame (game.html, later navigations, ...) ---
  // SWF 用 ExternalInterface.addCallback 把 mytCommand/mytState 挂在承载它的
  // object 元素上。用 id 优先、querySelector 兜底找到它。
  function swfEl() {
    return document.getElementById('Loading')
      || document.getElementById('myt_hook')
      || document.querySelector('object,embed');
  }
  function diag(msg) {
    try { window.__mytDiag = (window.__mytDiag || '') + msg + '; '; } catch (e) { /* ignore */ }
    ipcRenderer.send('game-probe', { tag: 'menu-diag', json: String(msg).slice(0, 4000) });
  }
  function callSwf(method, arg) {
    const el = swfEl();
    if (!el) { if (method === 'mytCommand') diag(method + ': swfEl=null'); return null; }
    if (typeof el[method] !== 'function') {
      if (method === 'mytCommand' || method === 'mytCatchSouls' || method === 'mytTMDungeons') {
        diag(method + ': not a function on ' + el.tagName + '#' + el.id
          + ' (available=' + (window.__mytSwfReady ? 'yes' : 'no') + ')');
      }
      return null;
    }
    // 无参回调（mytState/mytTMDungeons）不能多传 undefined，否则 ExternalInterface 抛
    // "An invalid exception was thrown"
    try { return (arg === undefined) ? el[method]() : el[method](arg); }
    catch (e) {
      if (method === 'mytCommand' || method === 'mytTMDungeons') diag(method + ': threw ' + String(e));
      return null;   // mytState 在 SWF 忙时会偶发失败，静默跳过即可
    }
  }
  function runCmd(data, from) {
    let cmd, opts;
    if (data && typeof data === 'object') { cmd = String(data.cmd || ''); opts = String(data.opts || ''); }
    else { cmd = String(data || ''); opts = ''; }
    diag('cmd=' + cmd + ' from=' + from);
    if (cmd === 'daily_config') callSwf('mytDailyStart', opts);
    else if (cmd === 'tm_config') callSwf('mytTMStart', opts);
    else if (cmd === 'star_config') callSwf('mytStarStart', opts);
    else if (cmd === 'catch_config') callSwf('mytCatchStart', opts);
    else callSwf('mytCommand', cmd);
  }

  // SWF 侧提示（如"请先进入游戏"）→ 主进程 → wrapper 显示在菜单条上方
  window.mytNotify = function (msg) {
    ipcRenderer.send('game-menu-notify', String(msg));
  };

  // SWF 侧 ExternalInterface.call("mytHookReady") 会落到这个全局函数。
  window.mytHookReady = function () {
    window.__mytSwfReady = true;
    const el = swfEl();
    diag('hookReady swfEl=' + (el ? el.tagName + '#' + el.id : 'null')
      + ' cb: cmd=' + (el && typeof el.mytCommand)
      + ' state=' + (el && typeof el.mytState)
      + ' tmstart=' + (el && typeof el.mytTMStart)
      + ' tmdung=' + (el && typeof el.mytTMDungeons));
    // 副本列表推给 wrapper 填"指定副本"下拉框
    const dlist = callSwf('mytTMDungeons');
    diag('mytTMDungeons len=' + String(dlist || '').length + ' head=' + String(dlist || '').slice(0, 40));
    ipcRenderer.send('game-menu-tmdungeons', String(dlist || ''));
    // 魂器捕捉武魂列表（不再自动选魂，下拉框需列出全部裂魂武魂）
    const clist = callSwf('mytCatchSouls');
    diag('mytCatchSouls len=' + String(clist || '').length + ' head=' + String(clist || '').slice(0, 40));
    ipcRenderer.send('game-menu-catchsouls', String(clist || ''));
    ipcRenderer.send('game-menu-state', String(callSwf('mytState') || ''));
  };

  // wrapper 直接 postMessage 过来的命令（不依赖 webContents.send 到子 frame）
  window.addEventListener('message', function (ev) {
    const d = ev.data;
    if (!d || typeof d !== 'object' || !d.mytCommand) return;
    runCmd(d.mytCommand, 'postMessage');
  });

  ipcRenderer.on('game-menu-command', function (e, data) {
    runCmd(data, 'ipc');
  });
  ipcRenderer.on('game-menu-tmdungeons-request', function () {
    const dlist = callSwf('mytTMDungeons');
    diag('dungeons-request len=' + String(dlist || '').length);
    ipcRenderer.send('game-menu-tmdungeons', String(dlist || ''));
  });
  ipcRenderer.on('game-menu-catchsouls-request', function () {
    const clist = callSwf('mytCatchSouls');
    diag('catchsouls-request len=' + String(clist || '').length);
    ipcRenderer.send('game-menu-catchsouls', String(clist || ''));
  });

  // 定时把 SWF 状态推给 wrapper（按钮文案/高亮）。SWF 还没加载完时 callSwf
  // 返回 null，跳过即可，下一拍自然补上。
  later(1500, function () {
    const t = setInterval(function () {
      const s = callSwf('mytState');
      if (s) ipcRenderer.send('game-menu-state', String(s));
    }, 800);
    timers.push(t);
  });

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
