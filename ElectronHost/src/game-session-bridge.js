'use strict';

const http = require('http');
const https = require('https');

const PREFIX = '/www_sjsj/myt/launcher';
const ROUTE = PREFIX + '/session';
const CHAT_ROUTE = PREFIX + '/agent/chat';
const BODY_LIMIT = 64 * 1024;
const RESPONSE_LIMIT = 512 * 1024;
const MAX_ACTIVE_MODEL_CALLS = 3;
let activeModelCalls = 0;
const AGENTS = {
  pk: '你是《神将世界》PK对战专家。根据玩家提供的角色、技能、对手和战况，给出简洁、可执行的策略建议；不确定时明确说明，不虚构游戏数据。',
  quiz: '你是《神将世界》答题专家。优先根据题目和选项给出答案与简短理由；信息不足时说明不确定，不编造题库事实。',
  dungeon: '你是《神将世界》高难度副本专家。根据副本、队伍和战况给出安全、分步骤的通关建议；不确定的机制要标明需要验证。'
};

function reply(res, status, value) {
  if (res.writableEnded || res.destroyed) return;
  const body = Buffer.from(JSON.stringify(value));
  res.writeHead(status, {
    'content-type': 'application/json; charset=utf-8',
    'content-length': body.length,
    'cache-control': 'no-store'
  });
  res.end(body);
}

function modelEndpoint(baseUrl) {
  const value = String(baseUrl || '').replace(/\/+$/, '');
  const full = /\/chat\/completions$/i.test(value) ? value : value + '/chat/completions';
  const u = new URL(full);
  if (u.protocol !== 'https:' && u.protocol !== 'http:') throw new Error('模型地址只支持 HTTP(S)');
  if (u.username || u.password) throw new Error('模型地址不能包含账号密码');
  return u;
}

function callModel(model, messages) {
  return new Promise(function (resolve) {
    let endpoint;
    try { endpoint = modelEndpoint(model.baseUrl); }
    catch (error) { resolve({ status: 400, body: { error: error.message } }); return; }

    const body = Buffer.from(JSON.stringify({
      model: model.model,
      messages: messages,
      temperature: 0.2,
      max_tokens: 700
    }));
    const transport = endpoint.protocol === 'https:' ? https : http;
    const headers = {
      'content-type': 'application/json',
      'content-length': body.length,
      'accept': 'application/json'
    };
    if (model.apiKey) headers.authorization = 'Bearer ' + model.apiKey;

    const request = transport.request(endpoint, { method: 'POST', headers: headers }, function (response) {
      let size = 0;
      const chunks = [];
      response.on('data', function (chunk) {
        size += chunk.length;
        if (size > RESPONSE_LIMIT) {
          request.destroy();
          resolve({ status: 502, body: { error: '模型响应过大' } });
        } else chunks.push(chunk);
      });
      response.on('end', function () {
        if (size > RESPONSE_LIMIT) return;
        let data;
        try { data = JSON.parse(Buffer.concat(chunks).toString('utf8')); }
        catch (_) { resolve({ status: 502, body: { error: '模型返回了无效 JSON' } }); return; }
        if (response.statusCode < 200 || response.statusCode >= 300) {
          resolve({ status: 502, body: { error: '模型服务返回 HTTP ' + response.statusCode } });
          return;
        }
        const answer = data && data.choices && data.choices[0]
          && data.choices[0].message && data.choices[0].message.content;
        if (typeof answer !== 'string') {
          resolve({ status: 502, body: { error: '模型响应中没有答案内容' } });
          return;
        }
        resolve({ status: 200, body: { answer: answer.slice(0, 12000), usage: data.usage || null } });
      });
      response.on('error', function () {
        resolve({ status: 502, body: { error: '读取模型响应失败' } });
      });
    });
    request.setTimeout(25000, function () { request.destroy(new Error('timeout')); });
    request.on('error', function (error) {
      resolve({ status: 502, body: { error: '模型连接失败：' + (error.message || '网络错误') } });
    });
    request.end(body);
  });
}

function readBody(req, res, callback) {
  let size = 0;
  const chunks = [];
  req.on('data', function (chunk) {
    size += chunk.length;
    if (size <= BODY_LIMIT) chunks.push(chunk);
  });
  req.on('error', function () { reply(res, 400, { error: '请求读取失败' }); });
  req.on('end', function () {
    if (size > BODY_LIMIT) return reply(res, 413, { error: '请求内容过大' });
    let value;
    try { value = JSON.parse(Buffer.concat(chunks).toString('utf8')); }
    catch (_) { return reply(res, 400, { error: '无效 JSON' }); }
    callback(value);
  });
}

function handle(req, res, pathname, options) {
  if (pathname.indexOf(PREFIX + '/') !== 0) return false;
  if (pathname === ROUTE) {
    if (req.method !== 'GET') {
      reply(res, 405, { error: 'GET only' });
      return true;
    }
    const settings = options.getSettings();
    const model = options.getModel();
    reply(res, 200, {
      ok: true,
      service: 'maiyatang-game-session',
      port: options.port,
      agents: settings.agents,
      answerer: { aiAssist: !!settings.answerer.aiAssist },
      model: model ? { id: model.id, name: model.name, provider: model.provider, model: model.model } : null
    });
    return true;
  }
  if (pathname !== CHAT_ROUTE) {
    reply(res, 404, { error: 'unknown launcher route' });
    return true;
  }
  if (req.method !== 'POST') {
    reply(res, 405, { error: 'POST only' });
    return true;
  }
  const origin = String(req.headers && req.headers.origin || '');
  if (!/^https?:\/\/(sjsj-client\.wanwan4399\.com|sjsj\.4399\.com)$/i.test(origin)) {
    reply(res, 403, { error: 'game origin required' });
    return true;
  }
  if (activeModelCalls >= MAX_ACTIVE_MODEL_CALLS) {
    reply(res, 429, { error: 'AI 请求繁忙，请稍后重试' });
    return true;
  }

  readBody(req, res, function (input) {
    const agent = String(input && input.agent || '');
    if (!Object.prototype.hasOwnProperty.call(AGENTS, agent)) {
      reply(res, 400, { error: 'unknown agent' });
      return;
    }
    const settings = options.getSettings();
    const enabled = settings.agents && settings.agents[agent];
    if (!enabled || (agent === 'quiz' && !(settings.answerer && settings.answerer.aiAssist))) {
      reply(res, 403, { error: '该 Agent 尚未在设置中启用' });
      return;
    }
    const model = options.getModel();
    if (!model || !model.model || !model.baseUrl) {
      reply(res, 503, { error: '请先在设置中选择一个 AI 模型' });
      return;
    }
    const source = Array.isArray(input.messages) ? input.messages
      : (input.prompt ? [{ role: 'user', content: input.prompt }] : []);
    if (!source.length || source.length > 20) {
      reply(res, 400, { error: 'messages 数量必须为 1-20 条' });
      return;
    }
    const messages = [{ role: 'system', content: AGENTS[agent] }];
    let chars = 0;
    for (let i = 0; i < source.length; i++) {
      const item = source[i] || {};
      const role = item.role === 'assistant' ? 'assistant' : 'user';
      const content = String(item.content || '').slice(0, 4000);
      chars += content.length;
      if (!content || chars > 16000) {
        reply(res, 400, { error: '消息内容为空或超出限制' });
        return;
      }
      messages.push({ role: role, content: content });
    }
    activeModelCalls++;
    callModel(model, messages).then(function (result) {
      if (result.status === 200) {
        reply(res, 200, { ok: true, agent: agent, model: model.name, answer: result.body.answer });
      } else {
        reply(res, result.status, result.body);
      }
    }).catch(function () {
      reply(res, 502, { error: 'AI 服务暂不可用' });
    }).then(function () {
      activeModelCalls = Math.max(0, activeModelCalls - 1);
    });
  });
  return true;
}

module.exports = { PREFIX: PREFIX, ROUTE: ROUTE, CHAT_ROUTE: CHAT_ROUTE, handle: handle };
