'use strict';

const http = require('http');
const cryptoAes = require('./crypto-aes');
const logger = require('./logger');

const UA = 'Mozilla/5.0 (Windows NT 10.0; WOW64) AppleWebKit/537.36';

const FRAME_URL =
  'http://ptlogin.4399.com/ptlogin/loginFrame.do?iframeid=stage_login&clientuin=0&clientkey=&pas=0&style=43&app=100&s_url=http%3A%2F%2Fsjsj.4399.com%2Fuin=&aid=100060014&pt_3rd_aid=0&ptredirect=4&havession=0&uinonetype=0&ptlang=2052&low_login_enable=1&partnerid=&pt_3rd_aid=0';

const LOGIN_URL = 'http://ptlogin.4399.com/ptlogin/login.do?v=1';
const REDIRECT_URL = 'http://ptlogin.4399.com/ptlogin/checkKidLoginUserCookie.do';

function delay(ms) {
  return new Promise(function (resolve) { setTimeout(resolve, ms); });
}

function parseSetCookie(str, defaultHost) {
  const parts = str.split(';');
  const nv = parts[0];
  const eq = nv.indexOf('=');
  if (eq <= 0) return null;
  const name = nv.slice(0, eq).trim();
  const value = nv.slice(eq + 1).trim();
  let domain = defaultHost;
  for (let i = 1; i < parts.length; i++) {
    const a = parts[i].trim();
    const k = a.indexOf('=');
    const key = (k >= 0 ? a.slice(0, k) : a).toLowerCase().trim();
    const val = k >= 0 ? a.slice(k + 1).trim() : '';
    if (key === 'domain' && val) domain = val.replace(/^\.+/, '');
  }
  return { name: name, value: value, domain: domain };
}

function request(opts) {
  return new Promise(function (resolve, reject) {
    const req = http.request({
      host: opts.host,
      port: opts.port || 80,
      path: opts.path,
      method: opts.method || 'GET',
      headers: opts.headers || {},
      timeout: opts.timeout || 15000
    }, function (res) {
      const chunks = [];
      res.on('data', function (c) { chunks.push(c); });
      res.on('end', function () {
        resolve({
          status: res.statusCode,
          html: Buffer.concat(chunks).toString('utf8'),
          setCookies: res.headers['set-cookie'] || []
        });
      });
    });
    req.on('timeout', function () { req.destroy(new Error('timeout')); });
    req.on('error', reject);
    if (opts.body) req.write(opts.body);
    req.end();
  });
}

// Port of LoginService.swift: two-step ptlogin flow with an ephemeral cookie jar
// (fresh Map per login — never reuse another account's session).
async function invokePtlogin(username, password) {
  const encPw = cryptoAes.encryptAESForPtlogin(password);
  if (!encPw) {
    return { ok: false, error: 'password encryption failed', cookies: {} };
  }

  const jar = new Map();       // name -> {name,value,domain} (receive order)
  let lastRespCookies = [];

  // Step 1: GET loginFrame.do to initialize cookies for THIS login only
  try {
    const u = new URL(FRAME_URL);
    const r = await request({
      host: u.hostname,
      path: u.pathname + u.search,
      method: 'GET',
      headers: { 'User-Agent': UA },
      timeout: 15000
    });
    for (let i = 0; i < r.setCookies.length; i++) {
      const c = parseSetCookie(r.setCookies[i], u.hostname);
      if (c) jar.set(c.name, c);
    }
  } catch (e) {
    // Swift also ignores frame-init failures and proceeds to login
  }

  await delay(100);

  // Step 2: POST login.do
  const pairs = [
    'loginFrom=uframe',
    'postLoginHandler=default',
    'layoutSelfAdapting=true',
    'externalLogin=qq',
    'displayMode=popup',
    'layout=vertical',
    'bizId=1202000640',
    'appId=kid_sjsj',
    'gameId=',
    'redirectUrl=' + encodeURIComponent(REDIRECT_URL),
    'sessionId=',
    'mainDivId=embed_login_div',
    'includeFcmInfo=false',
    'level=8',
    'regLevel=8',
    'sec=1',
    'password=' + encodeURIComponent(encPw),
    'iframeId=stage_login',
    'username=' + encodeURIComponent(username),
    'autoLogin=on'
  ];
  const body = pairs.join('&');

  let html = '';
  let reqError = null;
  try {
    const u = new URL(LOGIN_URL);
    const r = await request({
      host: u.hostname,
      path: u.pathname + u.search,
      method: 'POST',
      headers: {
        'User-Agent': UA,
        'Referer': 'http://ptlogin.4399.com/ptlogin/loginFrame.do',
        'Content-Type': 'application/x-www-form-urlencoded',
        'Content-Length': Buffer.byteLength(body)
      },
      body: body,
      timeout: 35000
    });
    html = r.html;
    lastRespCookies = [];
    for (let i = 0; i < r.setCookies.length; i++) {
      const c = parseSetCookie(r.setCookies[i], u.hostname);
      if (c) {
        jar.set(c.name, c);
        lastRespCookies.push(c);
      }
    }
  } catch (e) {
    reqError = e;
  }

  if (reqError && !html) {
    return {
      ok: false,
      error: reqError.message === 'timeout' ? 'login timeout' : ('login request failed: ' + reqError.message),
      cookies: {}
    };
  }

  // Collect cookies: jar (both responses, in order), then fill from last response,
  // then prefer Set-Cookie auth values from the last response (most authoritative).
  const cookies = {};
  jar.forEach(function (c) { cookies[c.name] = c.value; });
  for (let i = 0; i < lastRespCookies.length; i++) {
    const c = lastRespCookies[i];
    if (cookies[c.name] === undefined) cookies[c.name] = c.value;
  }
  for (let i = 0; i < lastRespCookies.length; i++) {
    const c = lastRespCookies[i];
    if (c.name === 'Pauth' || c.name === 'Uauth' || c.name === 'Xauth') {
      cookies[c.name] = c.value;
    }
  }

  const hasAuth = cookies.Pauth !== undefined || cookies.Uauth !== undefined || cookies.Xauth !== undefined;
  if (hasAuth) {
    const authNames = ['Pauth', 'Uauth', 'Xauth'].filter(function (n) { return cookies[n] !== undefined; });
    console.log('ptlogin ok user=' + username + ' auth=' + authNames.sort().join(','));
    return { ok: true, error: null, cookies: cookies };
  }

  const dumpPath = logger.tmpFile('ptlogin_fail_' + username + '.html');
  try { require('fs').writeFileSync(dumpPath, html); } catch (e) { /* ignore */ }

  let error = 'no auth cookies';
  if (html.indexOf('点击图片换一张') >= 0) {
    error = '需要验证码（登录受限），请稍后再试';
  } else if (html.indexOf('忘记密码') >= 0 || html.indexOf('验证码') >= 0) {
    error = '账号或密码错误（频繁登录可能触发限制，请稍后再试）';
  }
  console.log('ptlogin fail user=' + username + ': ' + error + ' htmlLen=' + html.length);
  return { ok: false, error: error, cookies: cookies };
}

function invokePtloginAsync(username, password) {
  return invokePtlogin(username, password);
}

module.exports = { invokePtlogin: invokePtloginAsync };
