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

const stats = { swfHit: 0, swfMiss: 0, pass: 0, err: 0 };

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

  if (FLASHCN_HOST.test(u.hostname)) {
    log('BLOCKED REQ ' + target);
    res.writeHead(502, { 'content-type': 'text/plain' });
    res.end('blocked');
    return;
  }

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
  if (FLASHCN_HOST.test(hostPart)) {
    log('BLOCKED CONNECT ' + hostPart + ':' + p);
    socket.write('HTTP/1.1 502 Blocked\r\nConnection: close\r\n\r\n');
    socket.destroy();
    return;
  }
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
  getStats: function () { return Object.assign({}, stats); }
};
