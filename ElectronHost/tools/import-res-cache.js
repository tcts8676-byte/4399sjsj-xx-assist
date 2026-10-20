'use strict';

// 一次性迁移：把旧 cache-proxy 的 res-cache（sha1(url).body/.json）里的 SWF
// 导入 flashsource/ 真实路径布局，并生成 swf-manifest.json。
//
//   node tools/import-res-cache.js [cacheDir] [outDir]
//
// 默认 cacheDir = ~/Library/Application Support/小熊酱登录器/res-cache
// 默认 outDir   = <repo>/ElectronHost/flashsource
// 导入结果不入库（.gitignore 已忽略 flashsource/），仅用于本地/打包预置。

const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const seed = require('../src/swf-seed');

const ORIGIN = 'http://sjsj-client.wanwan4399.com';
const GAME_VER_RE = /flashvars\.version\s*=\s*"([^"]+)"/;
const RES_VER_RE = /resVersion\s*=\s*'([^']+)'/;

function keyToRel(key) {
  return key.replace(/^\/www_sjsj\//, '');
}

function isSafeRel(rel) {
  return !!rel && !/(^|\/)\.\.(\/|$)/.test(rel) && !path.isAbsolute(rel);
}

function readCache(cacheDir) {
  const names = fs.readdirSync(cacheDir).filter(function (n) { return n.endsWith('.json'); });
  const swfs = [];       // {pathname, rel, rv, bodyFile, meta}
  const gameHtmls = [];  // [{bodyFile, encoding}] —— 有很多份缓存，取版本号最匹配的

  for (let i = 0; i < names.length; i++) {
    let meta;
    try {
      meta = JSON.parse(fs.readFileSync(path.join(cacheDir, names[i]), 'utf8'));
    } catch (e) { continue; }
    if (!meta || typeof meta.url !== 'string' || meta.status !== 200) continue;

    let u;
    try { u = new URL(meta.url); } catch (e) { continue; }
    const pathname = u.pathname;

    if (pathname === '/www_sjsj/game.html') {
      const bodyFile = path.join(cacheDir, names[i].replace(/\.json$/, '.body'));
      if (fs.existsSync(bodyFile)) {
        gameHtmls.push({ bodyFile: bodyFile, encoding: (meta.headers || {})['content-encoding'] });
      }
      continue;
    }

    const m = /^\/www_sjsj\/(\d{8,})\/(.+)$/i.exec(pathname);
    if (!m) continue;
    const rel = m[2];
    if (!/\.swf$/i.test(rel.split('?')[0]) || !isSafeRel(rel)) continue;

    swfs.push({
      pathname: pathname,
      rel: rel,
      rv: m[1],
      bodyFile: path.join(cacheDir, names[i].replace(/\.json$/, '.body')),
      meta: meta
    });
  }
  return { swfs: swfs, gameHtmls: gameHtmls };
}

function parseGameHtml(file, encoding) {
  let buf = fs.readFileSync(file);
  try {
    if (encoding === 'gzip') buf = zlib.gunzipSync(buf);
    else if (encoding === 'deflate') buf = zlib.inflateSync(buf);
  } catch (e) { /* 已是明文 */ }
  const text = buf.toString('utf8');
  const rv = RES_VER_RE.exec(text);
  const gv = GAME_VER_RE.exec(text);
  return { resVersion: rv ? rv[1] : null, gameVersion: gv ? gv[1] : null };
}

function main() {
  const cacheDir = process.argv[2] || path.join(
    require('os').homedir(), 'Library', 'Application Support', '小熊酱登录器', 'res-cache');
  const outDir = process.argv[3] || path.join(__dirname, '..', 'flashsource');
  if (!fs.existsSync(cacheDir)) throw new Error('cache 不存在: ' + cacheDir);

  const { swfs, gameHtmls } = readCache(cacheDir);

  // SWF 实际存在的最大版本号：game.html 缓存有多份，选 resVersion 与之匹配的那份
  const maxRv = swfs.map(function (s) { return s.rv; }).sort().pop() || null;
  let info = { resVersion: null, gameVersion: null };
  for (let i = 0; i < gameHtmls.length; i++) {
    let p;
    try { p = parseGameHtml(gameHtmls[i].bodyFile, gameHtmls[i].encoding); } catch (e) { continue; }
    if (!p.resVersion) continue;
    if (!info.resVersion || p.resVersion === maxRv || p.resVersion > info.resVersion) info = p;
    if (info.resVersion === maxRv) break;
  }

  // 同一 rel 在多个版本目录下出现 → 取当前 resVersion（其次取最大版本号）
  const byRel = new Map();
  for (let i = 0; i < swfs.length; i++) {
    const s = swfs[i];
    if (!fs.existsSync(s.bodyFile)) continue;
    const cur = byRel.get(s.rel);
    const better = !cur
      || (info.resVersion && s.rv === info.resVersion)
      || (!info.resVersion && s.rv > cur.rv)
      || (info.resVersion && cur.rv !== info.resVersion && s.rv > cur.rv);
    if (better) byRel.set(s.rel, s);
  }

  fs.mkdirSync(outDir, { recursive: true });
  let copied = 0, bytes = 0;
  byRel.forEach(function (s) {
    const dest = path.join(outDir, s.rel);
    fs.mkdirSync(path.dirname(dest), { recursive: true });
    fs.copyFileSync(s.bodyFile, dest);
    copied++;
    bytes += fs.statSync(dest).size;
  });

  // manifest 条目：种子给 v 标记，缓存给 url/etag/size/rv
  const entries = {};
  const now = Date.now();
  const seedByKey = new Map();
  for (let i = 0; i < seed.length; i++) seedByKey.set(seed[i].p, !!seed[i].v);

  function makeEntry(hasV, s) {
    const h = (s && s.meta.headers) || {};
    return {
      v: !!hasV,
      state: s ? 'ok' : 'unknown',
      observed: false,
      lastSeen: 0,
      lastOk: s ? (s.meta.storedAt || now) : 0,
      url: s ? s.meta.url : null,
      rv: s ? s.rv : null,
      etag: h.etag || null,
      lastModified: h['last-modified'] || null,
      size: s ? (s.meta.size || 0) : 0
    };
  }

  const relToS = byRel;
  seedByKey.forEach(function (v, key) {
    const rel = keyToRel(key);
    entries[key] = makeEntry(v, relToS.get(rel) || null);
  });
  byRel.forEach(function (s, rel) {
    const key = '/www_sjsj/' + rel;
    if (!entries[key]) entries[key] = makeEntry(false, s); // 缓存里有、种子里没有
  });

  const resVersion = info.resVersion || (Array.from(byRel.values()).map(function (s) { return s.rv; }).sort().pop() || null);
  const manifest = {
    origin: ORIGIN,
    host: new URL(ORIGIN).hostname,
    resVersion: resVersion,
    gameVersion: info.gameVersion,
    seeded: true,
    entries: entries,
    retired: {},
    lastRefresh: {
      at: now, reason: 'import', ok: true,
      total: Object.keys(entries).length,
      downloaded: copied, upToDate: 0,
      missing: Object.keys(entries).length - copied, failed: 0,
      resVersion: resVersion
    },
    lastThursday: null
  };

  const manifestFile = path.join(outDir, 'swf-manifest.json');
  fs.writeFileSync(manifestFile, JSON.stringify(manifest, null, 1));

  console.log('cache : ' + cacheDir);
  console.log('out   : ' + outDir);
  console.log('swf   : ' + swfs.length + ' 条记录 → ' + copied + ' 个文件（' + (bytes / 1048576).toFixed(1) + ' MB）');
  console.log('seed  : ' + seed.length + ' 个 key，条目总数 ' + Object.keys(entries).length);
  console.log('resVersion=' + resVersion + ' gameVersion=' + (info.gameVersion || '-'));
  console.log('manifest -> ' + manifestFile);
}

main();
