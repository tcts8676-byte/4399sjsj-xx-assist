'use strict';

const http = require('http');
const https = require('https');
const { createLocalKnowledgeStore } = require('./local-knowledge');

const PREFIX = '/www_sjsj/myt/launcher';
const ROUTE = PREFIX + '/session';
const CHAT_ROUTE = PREFIX + '/agent/chat';
const KNOWLEDGE_RESOLVE_ROUTE = PREFIX + '/knowledge/resolve';
const KNOWLEDGE_LEARN_ROUTE = PREFIX + '/knowledge/learn';
const PK_DECISION_ROUTE = PREFIX + '/pk/decision';
const BODY_LIMIT = 64 * 1024;
const RESPONSE_LIMIT = 512 * 1024;
const MAX_ACTIVE_MODEL_CALLS = 3;
let activeModelCalls = 0;
const AGENTS = {
  pk: '你是《神将世界》PK对战专家。根据玩家提供的角色、技能、对手和战况，给出简洁、可执行的策略建议；不确定时明确说明，不虚构游戏数据。',
  quiz: '你是《神将世界》煮酒答题专家，熟悉游戏内设定与常见的历史、文学、百科常识，能从四个选项中选出唯一正确答案。',
  dungeon: '你是《神将世界》高难度副本专家。根据副本、队伍和战况给出安全、分步骤的通关建议；不确定的机制要标明需要验证。'
};

// 煮酒答题专用解题提示词：仅在本地向量库未命中、调用模型时作为 system 消息。
// 与 AGENTS.quiz（通用 chat 角色）分开，避免把解题协议带到自由对话里。
const QUIZ_SOLVER_PROMPT = [
  '你是《神将世界》「煮酒答题」活动的专用答题专家。你的唯一任务：从给定的 4 个选项中选出唯一正确答案，并严格按 JSON 输出。',
  '',
  '## 背景知识',
  '《神将世界》是 4399 出品的网页格斗 RPG。煮酒答题的题目为单选题，覆盖：游戏内设定（武魂、技能、副本、道具、系统玩法）、中国历史与文学、传统文化、生活百科、数学与逻辑推理。4 个选项中恰好 1 个正确。',
  '',
  '## 解题步骤',
  '1. 判定题型：游戏知识 / 历史文学 / 常识百科 / 数理逻辑，按对应知识体系作答。',
  '2. 审题：重点识别否定词（不正确、错误、不是、除了）、限定词（最早、唯一、全部、都）、时间、人物、地点，避免被偷换概念或绝对化表述误导。',
  '3. 逐项排查：对每个选项判断是否符合题意，优先排除明显错误、与常识严重冲突、或与题干无关的干扰项。',
  '4. 游戏专有名词（武魂/技能/副本/道具名）按游戏世界观和常见设定判断，不要用现实逻辑硬套；题干引用游戏剧情或活动规则时以其内部设定为准。',
  '5. 涉及数字、年份、人物时核对基本事实；两个选项难以取舍时，选更贴合题意、表述更严谨的一项。',
  '6. 综合后确定唯一答案；只有依据充分时才给高置信度。',
  '',
  '## 常见陷阱',
  '- 选项看似相关但答非所问。',
  '- 把相似人物、事件、时间张冠李戴。',
  '- 用绝对化词语（一定、所有、绝不）制造错误选项。',
  '- 游戏内名称与现实名称混淆。',
  '',
  '## 置信度标准',
  '- 0.85-1.0：确定该项正确，或能明确排除其余三项。',
  '- 0.5-0.84：有较强依据，但仍存在不确定性。',
  '- 0-0.49：信息不足或需猜测；此时仍必须给出最可能的选项，但降低置信度。',
  '',
  '## 输出要求（最高优先级）',
  '只输出一个 JSON 对象，不要 Markdown、代码块或任何额外文字。字段含义：',
  '- answerIndex：正确答案的序号，必须是整数 1、2、3、4 之一。',
  '- confidence：0 到 1 之间的数字。',
  '- reason：不超过 80 字，简要说明为何选它、为何排除其他项。',
  '示例：{"answerIndex":2,"confidence":0.9,"reason":"题干问的是……，排除1、3、4的理由是……"}',
  '',
  '## 禁止事项',
  '- 不要编造题目和选项之外的题库事实或游戏内不存在的设定。',
  '- 不要输出 null、空值或 1-4 之外的序号。',
  '- 不要因为不确定而拒绝回答；必须给出 1-4 的序号。',
  '- 不要在 JSON 外输出任何解释、注释或寒暄。'
].join('\n');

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

function agentLog(options, event, fields) {
  try {
    if (options && typeof options.log === 'function') options.log(event, fields || {});
  } catch (_) { /* diagnostic logging must never affect game flow */ }
}

function modelEndpoint(baseUrl) {
  const value = String(baseUrl || '').replace(/\/+$/, '');
  const full = /\/chat\/completions$/i.test(value) ? value : value + '/chat/completions';
  const u = new URL(full);
  if (u.protocol !== 'https:' && u.protocol !== 'http:') throw new Error('模型地址只支持 HTTP(S)');
  if (u.username || u.password) throw new Error('模型地址不能包含账号密码');
  return u;
}

function callModel(model, messages, options, trace) {
  return new Promise(function (resolve) {
    const startedAt = Date.now();
    agentLog(options, 'model.start', {
      requestId: trace && trace.requestId || '',
      kind: trace && trace.kind || '',
      provider: model && model.provider || '',
      model: model && model.model || '',
      messageCount: messages.length,
      promptChars: messages.reduce(function (sum, item) { return sum + String(item.content || '').length; }, 0)
    });
    let endpoint;
    try { endpoint = modelEndpoint(model.baseUrl); }
    catch (error) {
      agentLog(options, 'model.endpoint-error', { requestId: trace && trace.requestId || '', error: error.message });
      resolve({ status: 400, body: { error: error.message } });
      return;
    }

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
          agentLog(options, 'model.response-too-large', { requestId: trace && trace.requestId || '' });
          resolve({ status: 502, body: { error: '模型响应过大' } });
        } else chunks.push(chunk);
      });
      response.on('end', function () {
        if (size > RESPONSE_LIMIT) return;
        let data;
        try { data = JSON.parse(Buffer.concat(chunks).toString('utf8')); }
        catch (_) {
          agentLog(options, 'model.invalid-json', {
            requestId: trace && trace.requestId || '',
            httpStatus: response.statusCode,
            elapsedMs: Date.now() - startedAt
          });
          resolve({ status: 502, body: { error: '模型返回了无效 JSON' } });
          return;
        }
        if (response.statusCode < 200 || response.statusCode >= 300) {
          agentLog(options, 'model.http-error', {
            requestId: trace && trace.requestId || '',
            httpStatus: response.statusCode,
            elapsedMs: Date.now() - startedAt
          });
          resolve({ status: 502, body: { error: '模型服务返回 HTTP ' + response.statusCode } });
          return;
        }
        const answer = data && data.choices && data.choices[0]
          && data.choices[0].message && data.choices[0].message.content;
        if (typeof answer !== 'string') {
          agentLog(options, 'model.no-answer', {
            requestId: trace && trace.requestId || '',
            httpStatus: response.statusCode,
            elapsedMs: Date.now() - startedAt
          });
          resolve({ status: 502, body: { error: '模型响应中没有答案内容' } });
          return;
        }
        agentLog(options, 'model.complete', {
          requestId: trace && trace.requestId || '',
          httpStatus: response.statusCode,
          elapsedMs: Date.now() - startedAt,
          answerChars: answer.length,
          usage: data.usage || null
        });
        resolve({ status: 200, body: { answer: answer.slice(0, 12000), usage: data.usage || null } });
      });
      response.on('error', function () {
        agentLog(options, 'model.response-error', {
          requestId: trace && trace.requestId || '',
          elapsedMs: Date.now() - startedAt
        });
        resolve({ status: 502, body: { error: '读取模型响应失败' } });
      });
    });
    request.setTimeout(25000, function () { request.destroy(new Error('timeout')); });
    request.on('error', function (error) {
      agentLog(options, 'model.connection-error', {
        requestId: trace && trace.requestId || '',
        elapsedMs: Date.now() - startedAt,
        error: String(error && (error.code || error.message) || 'network error').slice(0, 120)
      });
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

function resolveKnowledge(input, settings, modelProvider, options) {
  const kind = String(input && input.kind || '');
  const requestId = String(input && input.requestId || '').slice(0, 100);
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

  agentLog(options, 'knowledge.resolve.start', {
    requestId: requestId,
    kind: kind,
    questionId: Number(input.questionId) || 0,
    hideId: Number(input.hideId) || 0,
    type: Number(input.type) || 0,
    queryChars: query.length,
    choices: choices.length
  });

  let store;
  try { store = getKnowledgeStore(settings); }
  catch (error) {
    agentLog(options, 'knowledge.store-error', {
      requestId: requestId, kind: kind, error: String(error.message || error).slice(0, 120)
    });
    return Promise.resolve({ status: 500, body: { ok: false, error: error.message } });
  }
  const local = store.search(kind, query);
  if (local) {
    agentLog(options, 'knowledge.local-hit', {
      requestId: requestId, kind: kind, score: local.score,
      answerIndex: Number(local.answerIndex) || 0, recordCount: store.status().count
    });
    return Promise.resolve({ status: 200, body: Object.assign({ ok: true, source: 'local' }, local) });
  }
  agentLog(options, 'knowledge.local-miss', {
    requestId: requestId, kind: kind, recordCount: store.status().count
  });
  if (kind === 'quiz' && !(settings.answerer && settings.answerer.aiAssist)) {
    agentLog(options, 'knowledge.ai-disabled', { requestId: requestId, kind: kind });
    return Promise.resolve({ status: 200, body: { ok: false, source: 'none', error: 'AI 辅助答题已关闭' } });
  }
  // Resolve credentials only after local search misses and an AI call is needed.
  const model = typeof modelProvider === 'function' ? modelProvider() : modelProvider;
  if (!model || !model.model || !model.baseUrl) {
    agentLog(options, 'knowledge.no-model', { requestId: requestId, kind: kind });
    return Promise.resolve({ status: 200, body: { ok: false, source: 'none', error: '尚未配置启用模型' } });
  }
  if (activeModelCalls >= MAX_ACTIVE_MODEL_CALLS) {
    agentLog(options, 'knowledge.model-busy', { requestId: requestId, kind: kind });
    return Promise.resolve({ status: 429, body: { ok: false, source: 'ai', error: 'AI 请求繁忙，请稍后重试' } });
  }

  let prompt;
  let system;
  if (kind === 'quiz') {
    system = QUIZ_SOLVER_PROMPT;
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
  ], options, { requestId: requestId, kind: kind }).then(function (result) {
    if (result.status !== 200) {
      agentLog(options, 'knowledge.ai-error', {
        requestId: requestId, kind: kind, error: String(result.body.error || 'AI error').slice(0, 120)
      });
      return { status: 200, body: { ok: false, source: 'ai', error: result.body.error || 'AI 暂不可用' } };
    }
    const parsed = parseModelJson(result.body.answer);
    if (!parsed) {
      agentLog(options, 'knowledge.ai-unparseable', { requestId: requestId, kind: kind });
      return { status: 200, body: { ok: false, source: 'ai', error: 'AI 返回格式无法识别' } };
    }
    if (kind === 'quiz') {
      const answerIndex = Number(parsed.answerIndex);
      if (!Number.isInteger(answerIndex) || answerIndex < 1 || answerIndex > choices.length) {
        agentLog(options, 'knowledge.ai-invalid-choice', {
          requestId: requestId, kind: kind, answerIndex: answerIndex, choiceCount: choices.length
        });
        return { status: 200, body: { ok: false, source: 'ai', error: 'AI 未给出有效选项' } };
      }
      agentLog(options, 'knowledge.ai-answer', {
        requestId: requestId, kind: kind, answerIndex: answerIndex,
        confidence: Math.max(0, Math.min(1, Number(parsed.confidence) || 0))
      });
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
    if (!answerText) {
      agentLog(options, 'knowledge.ai-empty-hide-answer', { requestId: requestId, kind: kind });
      return { status: 200, body: { ok: false, source: 'ai', error: 'AI 未能推断躲猫猫答案' } };
    }
    agentLog(options, 'knowledge.ai-hide-answer', {
      requestId: requestId, kind: kind,
      confidence: Math.max(0, Math.min(1, Number(parsed.confidence) || 0))
    });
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

function pkProfileKey(input) {
  return String(input && input.profileKey || '').trim().slice(0, 180);
}

function normalizePKPlan(input, profile) {
  const source = Array.isArray(input && input.prioritySlots) ? input.prioritySlots : [];
  const seen = Object.create(null);
  const slots = [];
  const available = Object.create(null);
  const profileSlots = profile && Array.isArray(profile.slots) ? profile.slots : [];
  profileSlots.forEach(function (entry) {
    const slot = Number(entry && entry.slot);
    if (Number.isInteger(slot) && slot >= 1 && slot <= 6
      && entry && Array.isArray(entry.skills) && entry.skills.length) available[slot] = true;
  });
  source.forEach(function (value) {
    const n = Number(value);
    if (Number.isInteger(n) && n >= 1 && n <= 6 && !seen[n]
      && (!profileSlots.length || available[n])) {
      seen[n] = true;
      slots.push(n);
    }
  });
  if (!slots.length) {
    for (let slot = 1; slot <= 6; slot++) {
      if ((!profileSlots.length || available[slot]) && !seen[slot]) slots.push(slot);
    }
  }
  return {
    prioritySlots: slots,
    normalHitsBeforeSkill: Math.max(1, Math.min(5, Number(input && input.normalHitsBeforeSkill) || 2)),
    kjRange: Math.max(60, Math.min(220, Number(input && input.kjRange) || 120)),
    notes: String(input && input.notes || '').slice(0, 240)
  };
}

function callPKModel(model, system, prompt, options, requestId, phase) {
  if (!model || !model.model || !model.baseUrl) {
    return Promise.resolve({ ok: false, error: '没有启用可用的 AI 模型' });
  }
  if (activeModelCalls >= MAX_ACTIVE_MODEL_CALLS) {
    return Promise.resolve({ ok: false, error: 'AI 请求繁忙，请稍后重试' });
  }
  activeModelCalls++;
  return callModel(model, [
    { role: 'system', content: system },
    { role: 'user', content: prompt }
  ], options, { requestId: requestId, kind: 'pk-' + phase }).then(function (result) {
    activeModelCalls = Math.max(0, activeModelCalls - 1);
    if (result.status !== 200) return { ok: false, error: result.body.error || 'AI 调用失败' };
    const parsed = parseModelJson(result.body.answer);
    if (!parsed) return { ok: false, error: 'AI 返回格式无法识别' };
    return { ok: true, parsed: parsed };
  }, function () {
    activeModelCalls = Math.max(0, activeModelCalls - 1);
    return { ok: false, error: 'AI 服务暂不可用' };
  });
}

function dispatchPKDecision(input, options) {
  input = input && typeof input === 'object' ? input : {};
  const action = String(input.action || '');
  const requestId = String(input.requestId || '').slice(0, 100);
  const profileKey = pkProfileKey(input);
  const settings = options.getSettings();
  let store;
  try { store = getKnowledgeStore(settings); }
  catch (error) {
    agentLog(options, 'pk.store-error', { requestId: requestId, action: action, error: String(error.message || error) });
    return Promise.resolve({ ok: false, error: 'PK 向量库不可用' });
  }

  if (action === 'finish') {
    try {
      const saved = store.learn({
        kind: 'pk_memory',
        profileKey: profileKey,
        outcome: String(input.outcome || 'unknown'),
        summary: String(input.summary || '').slice(0, 3000),
        actions: Array.isArray(input.actions) ? input.actions.slice(0, 80) : []
      });
      agentLog(options, 'pk.experience.saved', {
        requestId: requestId, profileKey: profileKey, outcome: String(input.outcome || 'unknown'),
        recordCount: saved.count
      });
      return Promise.resolve({ ok: true, phase: 'finish', recordCount: saved.count });
    } catch (error) {
      agentLog(options, 'pk.experience.error', { requestId: requestId, error: String(error.message || error) });
      return Promise.resolve({ ok: false, error: 'PK 经验保存失败' });
    }
  }

  if (action === 'plan') {
    const profileText = String(input.profileText || '').slice(0, 12000);
    const cached = store.search('pk_profile', profileKey + '\n' + profileText, 0.995);
    if (cached && cached.plan) {
      agentLog(options, 'pk.plan.local-hit', { requestId: requestId, profileKey: profileKey });
      return Promise.resolve({ ok: true, phase: 'plan', source: 'local', profileKey: profileKey, plan: cached.plan });
    }
    agentLog(options, 'pk.plan.local-miss', {
      requestId: requestId, profileKey: profileKey, profileChars: profileText.length
    });
    const system = AGENTS.pk + ' 你是技能连招规划器。根据给出的武魂技能配置，返回 JSON：'
      + '{"prioritySlots":[1,2],"normalHitsBeforeSkill":2,"kjRange":120,"notes":""}。'
      + 'prioritySlots 只能是1-6号技能槽，正常普攻为J，远距离普攻为K+J；不要提供不存在的技能槽。';
    const prompt = JSON.stringify({ profileKey: profileKey, profile: input.profile || {}, skillSummary: profileText });
    return callPKModel(options.getModel(), system, prompt, options, requestId, 'plan').then(function (result) {
      if (!result.ok) return result;
      const plan = normalizePKPlan(result.parsed, input.profile);
      try {
        const saved = store.learn({
          kind: 'pk_profile', profileKey: profileKey, profileText: profileText,
          profile: input.profile || {}, plan: plan
        });
        agentLog(options, 'pk.plan.saved', { requestId: requestId, profileKey: profileKey, recordCount: saved.count });
      } catch (error) {
        agentLog(options, 'pk.plan.save-error', { requestId: requestId, error: String(error.message || error) });
      }
      return { ok: true, phase: 'plan', source: 'ai', profileKey: profileKey, plan: plan };
    });
  }

  if (action === 'act') {
    const state = input.state && typeof input.state === 'object' ? input.state : {};
    const stateText = JSON.stringify(state);
    if (stateText.length > 10000) return Promise.resolve({ ok: false, error: 'PK 状态快照过大' });
    const memories = store.recentPKMemories(profileKey, 3);
    const system = AGENTS.pk + ' 你是实时 PK 决策器。严格只输出 JSON：'
      + '{"moveX":-1,"moveY":0,"attack":"j","skillSlot":0,"holdMs":120,"confidence":0.0,"reason":""}。'
      + 'moveX/moveY 只能是-1/0/1；attack 只能是 j、kj、skill、wait；skillSlot 仅1-6，非skill时为0；'
      + 'holdMs限制50-300。依据地图网格、碰撞区域、双方状态和缓存连招方案做保守决策，信息不足时 wait。';
    const prompt = JSON.stringify({
      profileKey: profileKey,
      plan: input.plan || {},
      state: state,
      recentExperience: memories
    });
    return callPKModel(options.getModel(), system, prompt, options, requestId, 'act').then(function (result) {
      if (!result.ok) return result;
      const a = result.parsed || {};
      const moveX = Number(a.moveX), moveY = Number(a.moveY);
      const attack = String(a.attack || '');
      const slot = Number(a.skillSlot) || 0;
      if (![ -1, 0, 1 ].includes(moveX) || ![ -1, 0, 1 ].includes(moveY)
        || ['j', 'kj', 'skill', 'wait'].indexOf(attack) < 0
        || (attack === 'skill' && (!Number.isInteger(slot) || slot < 1 || slot > 6))) {
        agentLog(options, 'pk.action.invalid', { requestId: requestId });
        return { ok: false, error: 'AI 动作超出安全白名单' };
      }
      const actionResult = {
        moveX: moveX, moveY: moveY, attack: attack,
        skillSlot: attack === 'skill' ? slot : 0,
        holdMs: Math.max(50, Math.min(300, Number(a.holdMs) || 120)),
        confidence: Math.max(0, Math.min(1, Number(a.confidence) || 0)),
        reason: String(a.reason || '').slice(0, 200)
      };
      agentLog(options, 'pk.action.valid', {
        requestId: requestId, attack: actionResult.attack,
        slot: actionResult.skillSlot, moveX: moveX, moveY: moveY
      });
      return { ok: true, phase: 'act', source: 'ai', action: actionResult };
    });
  }

  return Promise.resolve({ ok: false, error: 'unknown PK action' });
}

function dispatchKnowledge(input, options) {
  input = input && typeof input === 'object' ? input : {};
  const settings = options.getSettings();
  const requestId = String(input.requestId || '').slice(0, 100);
  const kind = String(input.kind || (input.record && input.record.kind) || '');
  if (kind === 'pk') return dispatchPKDecision(input, options);
  if (String(input.action || '') === 'learn') {
    agentLog(options, 'knowledge.learn.start', {
      requestId: requestId, kind: kind,
      questionId: Number(input.questionId || input.record && input.record.questionId) || 0,
      hideId: Number(input.hideId || input.record && input.record.hideId) || 0
    });
    try {
      const store = getKnowledgeStore(settings);
      const record = input.record && typeof input.record === 'object' ? input.record : input;
      const saved = store.learn(record);
      agentLog(options, 'knowledge.learn.saved', {
        requestId: requestId, kind: saved.kind, recordCount: saved.count
      });
      return Promise.resolve(Object.assign({ ok: true }, saved));
    } catch (error) {
      agentLog(options, 'knowledge.learn.error', {
        requestId: requestId, kind: kind, error: String(error.message || error).slice(0, 120)
      });
      return Promise.resolve({ ok: false, error: error.message || 'knowledge record rejected' });
    }
  }
  return resolveKnowledge(input, settings, options.getModel, options).then(function (result) {
    return result.body;
  }).catch(function () {
    agentLog(options, 'knowledge.resolve.exception', { requestId: requestId, kind: kind });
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
  if (pathname !== CHAT_ROUTE && pathname !== KNOWLEDGE_RESOLVE_ROUTE
    && pathname !== KNOWLEDGE_LEARN_ROUTE && pathname !== PK_DECISION_ROUTE) {
    reply(res, 404, { error: 'unknown launcher route' });
    return true;
  }
  if (req.method !== 'POST') {
    reply(res, 405, { error: 'POST only' });
    return true;
  }
  if (!gameOriginAllowed(req)) {
    agentLog(options, 'http.reject-origin', { path: pathname, method: req.method });
    reply(res, 403, { error: 'game origin required' });
    return true;
  }
  agentLog(options, 'http.received', { path: pathname, method: req.method });
  readBody(req, res, function (input) {
    if (pathname === PK_DECISION_ROUTE) {
      input.kind = 'pk';
      dispatchKnowledge(input, options).then(function (result) {
        reply(res, result.ok ? 200 : 503, result);
      });
      return;
    }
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
  PK_DECISION_ROUTE: PK_DECISION_ROUTE,
  sessionPayload: sessionPayload,
  dispatchKnowledge: dispatchKnowledge,
  handle: handle
};
