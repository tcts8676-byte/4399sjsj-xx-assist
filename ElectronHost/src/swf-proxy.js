'use strict';

// 本地资源代理：游戏 session 经 session.setProxy() 指到这里，
// 按资源管理器的「严格本地」策略分流：
//   - *.swf        → 只读本地仓库（flashsource/），缺失回源下载并落库（仍失败才 404）；
//   - 其它一切     → 原样透传到源站（登录接口、动态资源、html/js 全部照旧）；
//   - https CONNECT → 隧道直通；flash.cn（Flash 中心更新/EOL 域）拦截并记录。
//
// 透传部分沿用 mac 分支 cache-proxy.js 的连接策略：网络抖动有限次重试、
// 源站并发闸门（避免登录高峰把源站打超时）、未发送任何字节前才允许重试。

const http = require('http');
const net = require('net');
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const pkAI = require('./pk-ai-bridge');

const TIMEOUT_MS = 10000;
const ATTEMPTS = 3;
const RETRY_DELAYS = [250, 800];
const MAX_CONCURRENT = 8;

const HOP_HEADERS = new Set([
  'connection', 'keep-alive', 'proxy-authenticate', 'proxy-authorization',
  'proxy-connection', 'te', 'trailer', 'transfer-encoding', 'upgrade'
]);

let server = null;
let port = 0;
let resource = null; // resource-manager
let logFn = function () {};

const stats = { swfHit: 0, swfMiss: 0, pass: 0, err: 0, htmlRewrite: 0, hookHit: 0, hookMiss: 0 };

const HOOK_PATH = '/www_sjsj/myt/hook.swf';
const HOOK_FILE = path.join(__dirname, 'hook', 'dist', 'hook.swf');
// Hook.as 的日志落盘：POST /www_sjsj/myt/hook-log → 追加写入 hook-log.txt
const HOOK_LOG_PATH = '/www_sjsj/myt/hook-log';
const HOOK_LOG_FILE = path.join(__dirname, 'hook', 'dist', 'hook-log.txt');
const PATHFIND_PATH = '/www_sjsj/myt/pathfind.json';
const PATHFIND_FILE = path.join(__dirname, 'hook', 'dist', 'pathfind.json');
const GAME_HTML_RE = /\/game\.html$/i;
const EMBED_RE = /resVersion\s*\+\s*"\/Loading_[^"]+\.swf"/;

function hookFile() {
  if (process.env.MYT_HOOK === '0') return null;
  try {
    return fs.statSync(HOOK_FILE).isFile() ? HOOK_FILE : null;
  } catch (e) {
    return null;
  }
}

function rewriteGameHtml(html) {
  if (!EMBED_RE.test(html)) return null;
  return html.replace(EMBED_RE, '"myt/hook.swf"');
}

function log(msg) {
  try { logFn(msg); } catch (e) { /* ignore */ }
}

function isSwfPath(p) {
  return /\.swf$/i.test(String(p || '').split('?')[0]);
}

// 非 4399 域的请求逐条记录（插件的 Flash 更新/EOL 检查会以这种形式暴露）
const QUIET_HOST = /(^|\.)(4399\.com|wanwan4399\.com)$/i;
// flash.cn = 重橙 Flash 中心（更新/EOL 弹窗判定链）：拦截用于抑制「升级 Flash 大厅版」弹窗
const FLASHCN_HOST = /(^|\.)flash\.cn$/i;

function norm(v) {
  return String(v || '').trim().replace(/^W\//, '');
}

function etagMatches(clientVal, storedVal) {
  if (!clientVal || !storedVal) return false;
  return String(clientVal).split(',').some(function (t) {
    return norm(t) === norm(storedVal) || t.trim() === '*';
  });
}

function filterHeaders(headers) {
  const out = {};
  Object.keys(headers || {}).forEach(function (k) {
    const lk = k.toLowerCase();
    if (HOP_HEADERS.has(lk) || lk === 'content-length') return;
    out[lk] = headers[k];
  });
  return out;
}

function forwardHeaders(req) {
  const out = {};
  Object.keys(req.headers || {}).forEach(function (k) {
    const lk = k.toLowerCase();
    if (HOP_HEADERS.has(lk)) return;
    out[lk] = req.headers[k];
  });
  return out;
}

// --- 源站透传（带重试 + 并发闸门） ------------------------------------------

let active = 0;
const queue = [];

function acquire() {
  return new Promise(function (resolve) {
    if (active < MAX_CONCURRENT) { active++; resolve(); }
    else queue.push(resolve);
  });
}

function release() {
  const next = queue.shift();
  if (next) next();
  else active--;
}

function delay(ms) {
  return new Promise(function (resolve) { setTimeout(resolve, ms); });
}

function forwardOnce(target, method, headers, body) {
  return new Promise(function (resolve, reject) {
    let u;
    try { u = new URL(target); } catch (e) { return reject(e); }
    const opts = {
      hostname: u.hostname,
      port: u.port || 80,
      path: u.pathname + u.search,
      method: method,
      headers: headers
    };
    let connected = false;
    const req = http.request(opts, function (res) { resolve(res); });
    req.on('socket', function (s) { s.once('connect', function () { connected = true; }); });
    req.setTimeout(TIMEOUT_MS, function () {
      // 连接阶段超时 = 源站不可达，重试无意义；连上之后超时 = 偶发停顿，允许重试
      const err = new Error(connected ? 'origin timeout' : 'connect timeout');
      err.code = connected ? 'ESTALL' : 'ECONNECTTIMEOUT';
      req.destroy(err);
    });
    req.on('error', reject);
    if (body) req.write(body);
    req.end();
  });
}

// 连接阶段的致命错误（连不上/拒绝/超时）重试注定还是失败，
// 白占并发闸门 30+ 秒，会让游戏同时刻的其它请求被拖慢 → 直接快速失败。
const FATAL_CONNECT_CODES = new Set([
  'ETIMEDOUT', 'ECONNECTTIMEOUT', 'ECONNREFUSED', 'EHOSTUNREACH', 'ENETUNREACH', 'EADDRNOTAVAIL'
]);

async function forwardWithRetry(target, req, body) {
  let lastErr = null;
  for (let i = 0; i < ATTEMPTS; i++) {
    if (i > 0) await delay(RETRY_DELAYS[i - 1]);
    try {
      return await forwardOnce(target, req.method, forwardHeaders(req), body);
    } catch (e) {
      lastErr = e;
      if (e && FATAL_CONNECT_CODES.has(e.code)) {
        log('fatal ' + target + ' (' + e.code + '): ' + e.message);
        break;
      }
      log('retry ' + target + ' (' + (i + 1) + '/' + ATTEMPTS + '): ' + e.message);
    }
  }
  throw lastErr;
}

// 未向客户端写过任何字节时才允许重试；POST 等有 body 的请求先整体读入内存。
function passthrough(req, res, target, body) {
  stats.pass++;
  (async function () {
    await acquire();
    try {
      const pres = await forwardWithRetry(target, req, body);
      const h = filterHeaders(pres.headers);
      if (pres.headers['content-length']) h['content-length'] = pres.headers['content-length'];
      res.writeHead(pres.statusCode, h);
      pres.pipe(res);
    } catch (e) {
      stats.err++;
      log('PASS-ERR ' + target + ' ' + e.message);
      try { res.writeHead(502); res.end(); } catch (e2) { /* ignore */ }
    } finally {
      release();
    }
  })();
}

function handlePassthrough(req, res, target) {
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    const chunks = [];
    req.on('data', function (c) { chunks.push(c); });
    req.on('end', function () { passthrough(req, res, target, Buffer.concat(chunks)); });
    req.on('error', function () { passthrough(req, res, target, null); });
    return;
  }
  passthrough(req, res, target, null);
}

// --- 严格本地 SWF ------------------------------------------------------------

async function handleSwf(req, res, target) {
  let hit = null;
  try {
    hit = await resource.serveSwf(target);
  } catch (e) {
    stats.err++;
    log('SWF ERR ' + target + ' ' + e.message);
  }

  if (!hit) {
    // 本地缺失 → 回源兜底（下载并落库），游戏立刻可用，下次直接本地命中
    try {
      hit = await resource.fetchMissingSwf(target);
      if (hit) stats.swfFallback = (stats.swfFallback || 0) + 1;
    } catch (e) {
      stats.err++;
      log('SWF FALLBACK ERR ' + target + ' ' + e.message);
    }
  }

  try {
    resource.observe(target, !!hit);
  } catch (e) { /* 记账失败不影响加载 */ }

  if (!hit) {
    stats.swfMiss++;
    log('SWF MISS ' + target);
    const body = Buffer.from('404 swf not in local store', 'utf8');
    res.writeHead(404, {
      'content-type': 'text/plain; charset=utf-8',
      'content-length': body.length,
      'cache-control': 'no-store'
    });
    res.end(body);
    return;
  }

  if (etagMatches(req.headers['if-none-match'], hit.headers.etag)) {
    res.writeHead(304, { etag: hit.headers.etag, 'last-modified': hit.headers['last-modified'] });
    res.end();
    return;
  }

  stats.swfHit++;
  log('SWF HIT ' + target + ' ' + hit.body.length + 'B');
  const h = Object.assign({}, hit.headers);
  h['content-length'] = hit.body.length;
  res.writeHead(200, h);
  res.end(hit.body);
}

// --- 本地 hook SWF（F7 属性面板） ---------------------------------------------

let hookCache = { mtimeMs: 0, body: null };

function handleHook(req, res) {
  const file = hookFile();
  if (!file) {
    stats.hookMiss++;
    res.writeHead(404, { 'content-type': 'text/plain', 'cache-control': 'no-store' });
    res.end('hook not built');
    return;
  }
  try {
    const st = fs.statSync(file);
    if (!hookCache.body || st.mtimeMs !== hookCache.mtimeMs) {
      hookCache = { mtimeMs: st.mtimeMs, body: fs.readFileSync(file) };
    }
    stats.hookHit++;
    res.writeHead(200, {
      'content-type': 'application/x-shockwave-flash',
      'content-length': hookCache.body.length,
      'cache-control': 'no-cache'
    });
    if (req.method === 'HEAD') res.end();
    else res.end(hookCache.body);
  } catch (e) {
    stats.err++;
    log('HOOK ERR ' + e.message);
    try { res.writeHead(500); res.end(); } catch (e2) { /* ignore */ }
  }
}

// 每个实例的代理端口不同 → 日志按端口分文件，多开互不干扰（hook-log-<port>.txt）
function hookLogPath() {
  return port ? HOOK_LOG_FILE.replace(/\.txt$/, '-' + port + '.txt') : HOOK_LOG_FILE;
}

// Hook.as 把面板日志 POST 过来，追加写进 hook-log-<port>.txt，方便离线排查
function handleHookLog(req, res) {
  if (req.method !== 'POST') {
    res.writeHead(405, { 'content-type': 'text/plain' });
    res.end('POST only');
    return;
  }
  const chunks = [];
  req.on('data', function (c) { chunks.push(c); });
  req.on('end', function () {
    try {
      const body = Buffer.concat(chunks);
      if (body.length && body.length <= 65536) {
        const lp = hookLogPath();
        // Hook 启动时发 ###CLEAR### 标记 → 清空上一次运行的日志，再写入本次内容
        if (body.slice(0, 11).toString('utf8') === '###CLEAR###') {
          const nl = body.indexOf(10); // 第一个 \n
          fs.writeFileSync(lp, nl >= 0 ? body.slice(nl + 1) : Buffer.alloc(0));
        } else {
          fs.appendFileSync(lp, body);
        }
      }
      res.writeHead(204);
      res.end();
    } catch (e) {
      try { res.writeHead(500); res.end(); } catch (e2) { /* ignore */ }
    }
  });
  req.on('error', function () { /* ignore */ });
}

// 寻路配置：Hook 每次切图(793)拉取一次；mtime 缓存，改完 JSON 下一张图直接生效（不用重启）
let pfCache = { mtimeMs: 0, body: null };
function handlePathfind(req, res) {
  try {
    const st = fs.statSync(PATHFIND_FILE);
    if (!pfCache.body || st.mtimeMs !== pfCache.mtimeMs) {
      pfCache = { mtimeMs: st.mtimeMs, body: fs.readFileSync(PATHFIND_FILE) };
    }
    res.writeHead(200, {
      'content-type': 'application/json; charset=utf-8',
      'content-length': pfCache.body.length,
      'cache-control': 'no-cache'
    });
    if (req.method === 'HEAD') res.end();
    else res.end(pfCache.body);
  } catch (e) {
    res.writeHead(404, { 'content-type': 'application/json', 'cache-control': 'no-cache' });
    res.end('{"default":{},"maps":{}}');
  }
}

// --- game.html 改写（把主 SWF embed 换成本地 hook.swf） ------------------------

function decodeBody(body, encoding) {
  const enc = String(encoding || '').toLowerCase();
  try {
    if (enc === 'gzip') return zlib.gunzipSync(body);
    if (enc === 'deflate') return zlib.inflateSync(body);
    if (enc === 'br') return zlib.brotliDecompressSync(body);
  } catch (e) { /* 解不动就按原样返回 */ }
  return body;
}

async function handleGameHtml(req, res, target) {
  if (req.method !== 'GET') {
    handlePassthrough(req, res, target);
    return;
  }
  stats.pass++;
  (async function () {
    await acquire();
    try {
      const headers = forwardHeaders(req);
      delete headers['if-none-match'];
      delete headers['if-modified-since'];
      const pres = await forwardWithRetry(target, { method: 'GET', headers: headers }, null);
      const chunks = [];
      await new Promise(function (resolve, reject) {
        pres.on('data', function (c) { chunks.push(c); });
        pres.on('end', resolve);
        pres.on('error', reject);
      });
      const raw = Buffer.concat(chunks);

      if (pres.statusCode !== 200) {
        const h0 = filterHeaders(pres.headers);
        if (pres.headers['content-length']) h0['content-length'] = pres.headers['content-length'];
        res.writeHead(pres.statusCode, h0);
        res.end(raw);
        return;
      }

      const ctype = String(pres.headers['content-type'] || '');
      if (ctype && !/html/i.test(ctype)) {
        const h1 = filterHeaders(pres.headers);
        h1['content-length'] = raw.length;
        res.writeHead(200, h1);
        res.end(raw);
        return;
      }

      let body = decodeBody(raw, pres.headers['content-encoding']);
      let rewritten = false;
      if (hookFile()) {
        const out = rewriteGameHtml(body.toString('utf8'));
        if (out !== null) {
          body = Buffer.from(out, 'utf8');
          rewritten = true;
          stats.htmlRewrite++;
          log('HTML REWRITE ' + target + ' -> ' + HOOK_PATH);
        }
      }
      res.writeHead(200, {
        'content-type': ctype || 'text/html; charset=utf-8',
        'content-length': body.length,
        'cache-control': 'no-store'
      });
      res.end(body);
    } catch (e) {
      stats.err++;
      log('HTML-ERR ' + target + ' ' + e.message);
      try { res.writeHead(502); res.end(); } catch (e2) { /* ignore */ }
    } finally {
      release();
    }
  })();
}

// --- 入口 --------------------------------------------------------------------

function handleRequest(req, res) {
  // 显式代理下 Chromium 发绝对形式 URL；非绝对形式按 Host 补全。
  let target = req.url || '';
  if (!/^https?:\/\//i.test(target)) {
    target = 'http://' + (req.headers.host || '') + target;
  }
  let u;
  try { u = new URL(target); } catch (e) {
    res.writeHead(400); res.end(); return;
  }

  if (u.protocol !== 'http:') {
    handlePassthrough(req, res, target); // https 正常走 CONNECT，不会到这里
    return;
  }

  // 目标指回代理自身（Host 头被误用）→ 拒绝，防自环
  if (port && Number(u.port) === port && /^(127\.0\.0\.1|localhost)$/i.test(u.hostname)) {
    res.writeHead(400); res.end();
    return;
  }

  if (u.pathname === HOOK_PATH) {
    handleHook(req, res);
    return;
  }

  if (u.pathname === HOOK_LOG_PATH) {
    handleHookLog(req, res);
    return;
  }

  if (u.pathname === PATHFIND_PATH) {
    handlePathfind(req, res);
    return;
  }

  if (u.pathname === pkAI.PREFIX || u.pathname.indexOf(pkAI.PREFIX + '/') === 0) {
    pkAI.handle(req, res, u.pathname);
    return;
  }

  if (GAME_HTML_RE.test(u.pathname)) {
    handleGameHtml(req, res, target);
    return;
  }

  // flash.cn = 重橙 Flash 中心（fpUpdate/flashupdate 检查）：必须放行，
  // 插件检查失败(502)时会弹「当前版本已不再支持，请升级至最新的Flash大厅版」遮罩。
  if (!QUIET_HOST.test(u.hostname)) log('REQ ' + target);

  // 只有游戏域 /www_sjsj/ 下的 SWF 走严格本地；其余一律透传。
  if (isSwfPath(u.pathname) && resource.isLocalSwf && resource.isLocalSwf(target)) {
    handleSwf(req, res, target);
    return;
  }
  handlePassthrough(req, res, target);
}

function handleConnect(req, socket, head) {
  const idx = req.url.lastIndexOf(':');
  const hostPart = idx > 0 ? req.url.slice(0, idx) : req.url;
  const p = idx > 0 ? parseInt(req.url.slice(idx + 1), 10) : 443;
  if (!QUIET_HOST.test(hostPart)) log('CONNECT ' + hostPart + ':' + p);
  // flash.cn 的 HTTPS 检查放行（同上：拦截会导致 EOL 弹窗遮罩）
  const up = net.connect(p, hostPart, function () {
    socket.write('HTTP/1.1 200 Connection Established\r\n\r\n');
    if (head) up.write(head);
    up.pipe(socket);
    socket.pipe(up);
  });
  up.on('error', function () { socket.destroy(); });
  socket.on('error', function () { up.destroy(); });
}

function start(opts) {
  opts = opts || {};
  resource = opts.resource;
  logFn = opts.log || logFn;
  if (!resource) return Promise.reject(new Error('resource manager missing'));
  if (server) return Promise.resolve(port);

  return new Promise(function (resolve, reject) {
    server = http.createServer(handleRequest);
    server.on('connect', handleConnect);
    server.on('clientError', function (err, socket) {
      try { socket.end('HTTP/1.1 400 Bad Request\r\n\r\n'); } catch (e) { /* ignore */ }
    });
    server.once('error', reject);
    server.listen(0, '127.0.0.1', function () {
      port = server.address().port;
      log('swf proxy listening on 127.0.0.1:' + port + ' (strict local swf)');
      resolve(port);
    });
  });
}

function stop() {
  log('swf proxy stop; stats=' + JSON.stringify(stats));
  if (server) {
    try { server.close(); } catch (e) { /* ignore */ }
    server = null;
    port = 0;
  }
}

module.exports = {
  start: start,
  stop: stop,
  getPort: function () { return port; },
  getStats: function () { return Object.assign({}, stats); },
  _internals: {
    rewriteGameHtml: rewriteGameHtml,
    HOOK_PATH: HOOK_PATH,
    HOOK_FILE: HOOK_FILE
  }
};
