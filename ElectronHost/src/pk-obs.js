'use strict';

// 校场 PK 紧凑观测 v1（L1 对外格式）。
//
// 原始观测（Hook 的 pkObservation）字段多、约 1.4KB；回放、评测和后续 BC 策略
// 只需要其中会影响决策的部分。这里把它压成固定字段、短键、整数量化的结构，
// 约 300 字节，并且保留动作掩码需要的信息（技能命中方式/可达距离、局部可走性）。
//
// 字段（顺序固定，改动必须升 SCHEMA）：
//   v   版本（2：增加 ar 攻击就绪；修正 40 维截断）
//   mk  场次 key
//   t   游戏内毫秒
//   r   第几局
//   me  [hp%, mp%, x, y, 朝向, 动作ID, 高度, 硬直]
//   en  [dx, dy, hp%, 朝向, 动作ID, 高度, 硬直, 技能ID, 技能范围X, 技能范围Y]
//   rd  可用技能 [[槽位, 命中方式, 可达距离, Y容差], ...]
//   hz  最近飞行道具 [[dx, dy, 预计命中毫秒, 范围Y], ...]（按距离取前 4）
//   g   局部可走性 {c:[格宽,格高], r:5 行 × 5 列，'1'=阻挡}
//   k   [J 距离, KJ 距离]
//   c   是否允许追踪（1/0）
//   ar  攻击是否就绪（1/0，来源为 Hook 的下一次可攻击时间）
const SCHEMA = 2;
const GRID_RADIUS = 2;
const HAZARD_LIMIT = 4;

function num(value, fallback) {
  const n = Number(value);
  return Number.isFinite(n) ? n : fallback;
}

function pct(value, max) {
  const m = num(max, 0);
  if (m <= 0) return 0;
  return Math.max(0, Math.min(100, Math.round(num(value, 0) / m * 100)));
}

function skillReach(skill) {
  const method = num(skill && skill.hitTestMethod, 0);
  if (method === 2) return Math.max(0, Math.round(num(skill.rangeR, 0)));
  return Math.max(0, Math.round(Math.abs(num(skill && skill.x, 0)) + num(skill && skill.rangeX, 0)));
}

function skillY(skill) {
  const method = num(skill && skill.hitTestMethod, 0);
  if (method === 1) return Math.max(12, Math.round(Math.abs(num(skill.rangeY, 0)) / 2 - 5));
  return Math.round(Math.abs(num(skill && skill.rangeY, 0)));
}

function gridWindow(raw, meX, meY) {
  const grid = raw && raw.grid;
  const cw = num(grid && grid.cellWidth, 0), ch = num(grid && grid.cellHeight, 0);
  if (!grid || !grid.available || !Array.isArray(grid.rows) || cw <= 0 || ch <= 0) {
    return { c: [1, 1], r: ['00000', '00000', '00000', '00000', '00000'] };
  }
  const cx = Math.floor(num(meX, 0) / cw) - num(grid.originX, 0);
  const cy = Math.floor(num(meY, 0) / ch) - num(grid.originY, 0);
  const rows = [];
  for (let gy = -GRID_RADIUS; gy <= GRID_RADIUS; gy++) {
    let row = '';
    for (let gx = -GRID_RADIUS; gx <= GRID_RADIUS; gx++) {
      const source = grid.rows[cy + gy];
      const cell = typeof source === 'string' ? source.charAt(cx + gx) : '';
      row += cell === '1' ? '1' : '0';
    }
    rows.push(row);
  }
  return { c: [Math.round(cw), Math.round(ch)], r: rows };
}

function hazardsOf(raw, meX, meY) {
  const list = Array.isArray(raw && raw.hazards) ? raw.hazards : [];
  const out = [];
  for (let i = 0; i < list.length && out.length < HAZARD_LIMIT; i++) {
    const h = list[i];
    if (!h) continue;
    const dx = Math.round(num(h.x, 0) - num(meX, 0));
    const dy = Math.round(num(h.y, 0) - num(meY, 0));
    const vx = num(h.vx, 0);
    // 速度单位是每帧像素，30fps 下 33ms/帧；迎面飞来时估算命中时间。
    const eta = vx !== 0 && (dx > 0) === (vx < 0)
      ? Math.max(0, Math.min(3000, Math.round(-dx / vx * 33))) : 9999;
    out.push([dx, dy, eta, Math.round(Math.abs(num(h.rangeY, 0)))]);
  }
  out.sort(function (a, b) { return Math.abs(a[0]) + Math.abs(a[1]) - (Math.abs(b[0]) + Math.abs(b[1])); });
  return out.slice(0, HAZARD_LIMIT);
}

// 原始观测（Hook 的 pkObservation）→ 紧凑观测 v1。
function compact(raw) {
  raw = raw && typeof raw === 'object' ? raw : {};
  const me = raw.me && typeof raw.me === 'object' ? raw.me : {};
  const enemy = raw.enemy && typeof raw.enemy === 'object' ? raw.enemy : {};
  const mx = num(me.x, 0), my = num(me.y, 0);
  const ex = num(enemy.x, 0), ey = num(enemy.y, 0);
  const dx = Number.isFinite(Number(raw.relative && raw.relative.dx)) ? num(raw.relative.dx, 0) : ex - mx;
  const dy = Number.isFinite(Number(raw.relative && raw.relative.dy)) ? num(raw.relative.dy, 0) : ey - my;
  const ready = (Array.isArray(raw.readySkills) ? raw.readySkills : [])
    .filter(function (s) { return s && Number(s.slot) >= 1 && Number(s.slot) <= 6; })
    .map(function (s) {
      return [Math.round(num(s.slot, 0)), Math.round(num(s.hitTestMethod, 0)), skillReach(s), skillY(s)];
    })
    .sort(function (a, b) { return a[0] - b[0]; });
  return {
    v: SCHEMA,
    mk: String(raw.matchKey || ''),
    t: Math.round(num(raw.now, 0)),
    r: Math.round(num(raw.round, 0)),
    me: [pct(me.hp, me.maxHp), pct(me.mp, me.maxMp), Math.round(mx), Math.round(my),
      Math.round(num(me.face, 0)), Math.round(num(me.act, 0)), Math.round(num(me.height, 0)),
      me.stiff ? 1 : 0],
    en: [Math.round(dx), Math.round(dy), pct(enemy.hp, enemy.maxHp), Math.round(num(enemy.face, 0)),
      Math.round(num(enemy.act, 0)), Math.round(num(enemy.height, 0)), enemy.stiff ? 1 : 0,
      Math.round(num(enemy.skill, 0)), Math.round(num(enemy.skillRangeX, 0)), Math.round(num(enemy.skillRangeY, 0))],
    rd: ready,
    hz: hazardsOf(raw, mx, my),
    g: gridWindow(raw, mx, my),
    k: [Math.round(num(raw.jRange, 45)), Math.round(num(raw.kjRange, 120))],
    c: raw.canTrack === false ? 0 : 1,
    ar: raw.attackReady === false ? 0 : 1
  };
}

function isCompact(value) {
  // v1 回放仍然可读：缺少 ar 时按“攻击就绪”处理。
  return !!value && typeof value === 'object' && (value.v === SCHEMA || value.v === 1)
    && Array.isArray(value.me) && Array.isArray(value.en) && Array.isArray(value.rd);
}

// 供日志/状态栏使用的简短描述。
function describe(c) {
  if (!isCompact(c)) return '无观测';
  return 't=' + c.t + ' 血' + c.me[0] + '% 敌血' + c.en[2] + '% dx=' + c.en[0] + ' dy=' + c.en[1]
    + ' 敌方技能=' + (c.en[7] || '-') + ' 可用=' + c.rd.map(function (s) { return s[0]; }).join(',');
}

// 供 BC/RL 用的定长特征（v2，43 维）。归一化并裁剪到 [-2, 2]。
// v2：补上攻击就绪，并保留全部 5 个网格方向（v1 因截断丢了两个）。
const FEATURE_SIZE = 43;
const FEATURE_VERSION = 2;
function features(c) {
  const out = [];
  if (!isCompact(c)) return new Array(FEATURE_SIZE).fill(0);
  const ax = Math.abs(c.en[0]), ay = Math.abs(c.en[1]);
  out.push(c.me[0] / 50 - 1, c.me[1] / 50 - 1, c.en[2] / 50 - 1);
  out.push(c.me[0] / 50 - 1 - (c.en[2] / 50 - 1));
  out.push(Math.min(ax, 600) / 300 - 1, Math.min(ay, 150) / 75 - 1, Math.min(Math.hypot(ax, ay), 600) / 300 - 1);
  out.push(c.me[7] ? 1 : -1, c.en[7] ? 1 : -1, c.en[6] ? 1 : -1);
  out.push(c.me[6] < 0 ? 1 : -1, c.en[5] < 0 ? 1 : -1);
  out.push(c.c ? 1 : -1, Math.min(ax, 400) <= c.k[0] ? 1 : -1,
    Math.min(ax, 400) <= c.k[1] ? 1 : -1, c.ar === 0 ? -1 : 1);
  const bySlot = function (slot) { return c.rd.find(function (s) { return s[0] === slot; }) || null; };
  for (let slot = 1; slot <= 6; slot++) {
    const s = bySlot(slot);
    out.push(s ? 1 : -1);
    out.push(s ? Math.min(s[2], 600) / 300 - 1 : 0);
    out.push(s ? Math.min(s[3], 120) / 60 - 1 : 0);
  }
  const near = c.hz[0];
  out.push(near ? 1 : -1);
  out.push(near ? Math.max(-2, Math.min(2, 1 - near[2] / 600)) : 0);
  out.push(near ? Math.sign(near[0]) : 0, near ? Math.sign(near[1]) : 0);
  // 局部可走性：中心四向 + 中心格，共 5 维。
  const rows = c.g && Array.isArray(c.g.r) ? c.g.r : [];
  const cell = function (gx, gy) {
    const row = rows[2 + gy];
    return row && row.charAt(2 + gx) === '1' ? -1 : 1;
  };
  out.push(cell(0, -1), cell(0, 1), cell(-1, 0), cell(1, 0), cell(0, 0));
  while (out.length < FEATURE_SIZE) out.push(0);
  return out.slice(0, FEATURE_SIZE).map(function (v) { return Math.max(-2, Math.min(2, v)); });
}

module.exports = {
  SCHEMA: SCHEMA,
  FEATURE_SIZE: FEATURE_SIZE,
  FEATURE_VERSION: FEATURE_VERSION,
  compact: compact,
  isCompact: isCompact,
  describe: describe,
  features: features
};
