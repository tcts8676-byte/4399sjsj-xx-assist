'use strict';

const http = require('http');
const https = require('https');
const { createLocalKnowledgeStore } = require('./local-knowledge');

const PREFIX = '/www_sjsj/myt/launcher';
const ROUTE = PREFIX + '/session';
const CHAT_ROUTE = PREFIX + '/agent/chat';
const KNOWLEDGE_RESOLVE_ROUTE = PREFIX + '/knowledge/resolve';
const KNOWLEDGE_LEARN_ROUTE = PREFIX + '/knowledge/learn';
const BODY_LIMIT = 64 * 1024;
const RESPONSE_LIMIT = 512 * 1024;
const MAX_ACTIVE_MODEL_CALLS = 3;
let activeModelCalls = 0;
const AGENTS = {
  pk: '你是《神将世界》PK对战专家。根据玩家提供的角色、技能、对手和战况，给出简洁、可执行的策略建议；不确定时明确说明，不虚构游戏数据。',
  quiz: '你是《神将世界》答题专家。优先根据题目和选项给出答案与简短理由；信息不足时说明不确定，不编造题库事实。',
  dungeon: '你是《神将世界》高难度副本专家。根据副本、队伍和战况给出安全、分步骤的通关建议；不确定的机制要标明需要验证。'
};
const HIDE_PROMPT = '你是《神将世界》躲猫猫谜题分析助手。根据每日提示词推断可能答案，简洁作答；若线索不足，返回空答案并降低置信度。';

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

function gameOriginAllowed(req) {
  const origin = String(req.headers && req.headers.origin || '');
  return /^https?:\/\/(sjsj-client\.wanwan4399\.com|sjsj\.4399\.com)$/i.test(origin);
}

function getKnowledgeStore(settings) {
  const dir = settings && settings.answerer && String(settings.answerer.vectorStorePath || '').trim();
  if (!dir) throw new Error('向量库目录未配置');
  return createLocalKnowledgeStore(dir);
}

function sessionPayload(port, settings) {
  const selected = settings && Array.isArray(settings.models)
    ? settings.models.find(function (item) { return item.id === settings.activeModelId; })
    : null;
  return {
    ok: true,
    service: 'maiyatang-game-session',
    port: Number(port) || 0,
    agents: { pk: true, quiz: true, dungeon: true },
    answerer: { aiAssist: !!(settings.answerer && settings.answerer.aiAssist) },
    model: selected ? {
      id: selected.id, name: selected.name, provider: selected.provider, model: selected.model
    } : null
  };
}

function parseModelJson(answer) {
  const text = String(answer || '').trim();
  const start = text.indexOf('{');
  const end = text.lastIndexOf('}');
  if (start < 0 || end <= start) return null;
  try { return JSON.parse(text.slice(start, end + 1)); } catch (_) { return null; }
}

function resolveKnowledge(input, settings, modelProvider) {
  const kind = String(input && input.kind || '');
  if (kind !== 'quiz' && kind !== 'hide') {
    return Promise.resolve({ status: 400, body: { ok: false, error: 'kind must be quiz or hide' } });
  }
  const choices = Array.isArray(input.choices)
    ? input.choices.slice(0, 4).map(function (v) { return String(v || '').slice(0, 500); })
    : [];
  const query = kind === 'quiz'
    ? String(input.question || '') + '\n' + choices.join('\n')
    : String(input.clue || input.hint || '');
  if (!query.trim()) return Promise.resolve({ status: 400, body: { ok: false, error: 'question/clue required' } });

  let store;
  try { store = getKnowledgeStore(settings); }
  catch (error) { return Promise.resolve({ status: 500, body: { ok: false, error: error.message } }); }
  const local = store.search(kind, query);
  if (local) {
    return Promise.resolve({ status: 200, body: Object.assign({ ok: true, source: 'local' }, local) });
  }
  if (kind === 'quiz' && !(settings.answerer && settings.answerer.aiAssist)) {
    return Promise.resolve({ status: 200, body: { ok: false, source: 'none', error: 'AI 辅助答题已关闭' } });
  }
  // Resolve credentials only after local search misses and an AI call is needed.
  const model = typeof modelProvider === 'function' ? modelProvider() : modelProvider;
  if (!model || !model.model || !model.baseUrl) {
    return Promise.resolve({ status: 200, body: { ok: false, source: 'none', error: '尚未配置启用模型' } });
  }
  if (activeModelCalls >= MAX_ACTIVE_MODEL_CALLS) {
    return Promise.resolve({ status: 429, body: { ok: false, source: 'ai', error: 'AI 请求繁忙，请稍后重试' } });
  }

  let prompt;
  let system;
  if (kind === 'quiz') {
    system = AGENTS.quiz + ' 必须严格返回 JSON：{"answerIndex":1,"confidence":0.0,"reason":""}。answerIndex 是选项序号 1-4。';
    prompt = JSON.stringify({
      question: String(input.question || '').slice(0, 1500),
      choices: choices
    });
  } else {
    system = HIDE_PROMPT + ' 必须严格返回 JSON：{"answerText":"","confidence":0.0,"reason":""}。';
    prompt = JSON.stringify({
      clue: String(input.clue || input.hint || '').slice(0, 1500),
      type: Number(input.type) || 0,
      serverHintId: Number(input.info) || 0
    });
  }
  activeModelCalls++;
  return callModel(model, [
    { role: 'system', content: system },
    { role: 'user', content: prompt }
  ]).then(function (result) {
    if (result.status !== 200) {
      return { status: 200, body: { ok: false, source: 'ai', error: result.body.error || 'AI 暂不可用' } };
    }
    const parsed = parseModelJson(result.body.answer);
    if (!parsed) return { status: 200, body: { ok: false, source: 'ai', error: 'AI 返回格式无法识别' } };
    if (kind === 'quiz') {
      const answerIndex = Number(parsed.answerIndex);
      if (!Number.isInteger(answerIndex) || answerIndex < 1 || answerIndex > choices.length) {
        return { status: 200, body: { ok: false, source: 'ai', error: 'AI 未给出有效选项' } };
      }
      return {
        status: 200,
        body: {
          ok: true,
          source: 'ai',
          answerIndex: answerIndex,
          answerText: choices[answerIndex - 1],
          confidence: Math.max(0, Math.min(1, Number(parsed.confidence) || 0)),
          reason: String(parsed.reason || '').slice(0, 500)
        }
      };
    }
    const answerText = String(parsed.answerText || '').trim().slice(0, 1000);
    if (!answerText) return { status: 200, body: { ok: false, source: 'ai', error: 'AI 未能推断躲猫猫答案' } };
    return {
      status: 200,
      body: {
        ok: true,
        source: 'ai',
        answerText: answerText,
        confidence: Math.max(0, Math.min(1, Number(parsed.confidence) || 0)),
        reason: String(parsed.reason || '').slice(0, 500)
      }
    };
  }).then(function (result) {
    activeModelCalls = Math.max(0, activeModelCalls - 1);
    return result;
  }, function () {
    activeModelCalls = Math.max(0, activeModelCalls - 1);
    return { status: 502, body: { ok: false, source: 'ai', error: 'AI 服务暂不可用' } };
  });
}

function dispatchKnowledge(input, options) {
  input = input && typeof input === 'object' ? input : {};
  const settings = options.getSettings();
  if (String(input.action || '') === 'learn') {
    try {
      const store = getKnowledgeStore(settings);
      const record = input.record && typeof input.record === 'object' ? input.record : input;
      return Promise.resolve(Object.assign({ ok: true }, store.learn(record)));
    } catch (error) {
      return Promise.resolve({ ok: false, error: error.message || 'knowledge record rejected' });
    }
  }
  return resolveKnowledge(input, settings, options.getModel).then(function (result) {
    return result.body;
  }).catch(function () {
    return { ok: false, error: '知识检索服务失败' };
  });
}

function handle(req, res, pathname, options) {
  if (pathname.indexOf(PREFIX + '/') !== 0) return false;
  if (pathname === ROUTE) {
    if (req.method !== 'GET') {
      reply(res, 405, { error: 'GET only' });
      return true;
    }
    reply(res, 200, sessionPayload(options.port, options.getSettings()));
    return true;
  }
  if (pathname !== CHAT_ROUTE && pathname !== KNOWLEDGE_RESOLVE_ROUTE && pathname !== KNOWLEDGE_LEARN_ROUTE) {
    reply(res, 404, { error: 'unknown launcher route' });
    return true;
  }
  if (req.method !== 'POST') {
    reply(res, 405, { error: 'POST only' });
    return true;
  }
  if (!gameOriginAllowed(req)) {
    reply(res, 403, { error: 'game origin required' });
    return true;
  }
  readBody(req, res, function (input) {
    if (pathname === KNOWLEDGE_LEARN_ROUTE) {
      input.action = 'learn';
      dispatchKnowledge(input, options).then(function (result) {
        reply(res, result.ok ? 200 : 400, result);
      });
      return;
    }
    if (pathname === KNOWLEDGE_RESOLVE_ROUTE) {
      dispatchKnowledge(input, options).then(function (result) {
        reply(res, result.ok ? 200 : 503, result);
      });
      return;
    }

    const agent = String(input && input.agent || '');
    if (!Object.prototype.hasOwnProperty.call(AGENTS, agent)) {
      reply(res, 400, { error: 'unknown agent' });
      return;
    }
    const model = options.getModel();
    if (!model || !model.model || !model.baseUrl) {
      reply(res, 503, { error: '请先在设置中选择一个 AI 模型' });
      return;
    }
    if (activeModelCalls >= MAX_ACTIVE_MODEL_CALLS) {
      reply(res, 429, { error: 'AI 请求繁忙，请稍后重试' });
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

module.exports = {
  PREFIX: PREFIX,
  ROUTE: ROUTE,
  CHAT_ROUTE: CHAT_ROUTE,
  KNOWLEDGE_RESOLVE_ROUTE: KNOWLEDGE_RESOLVE_ROUTE,
  KNOWLEDGE_LEARN_ROUTE: KNOWLEDGE_LEARN_ROUTE,
  sessionPayload: sessionPayload,
  dispatchKnowledge: dispatchKnowledge,
  handle: handle
};
