'use strict';

// 游戏页（preload）里的校场 PK 桥：
//   - request(id, text)：Hook 的 plan/adjust/finish/act 请求，异步转主进程（模型 + 知识库），
//     结果经 callResult 回写 SWF。plan 请求一到就先装上本地启发式方案，模型方案回来再替换。
//   - tick(text)：Hook 每 100ms 同步调用一次，由本地战术大脑立即返回动作，不经过 IPC/模型。
//   - 实时指挥：tick 内每 500ms 把紧凑战况异步发给模型（同时最多 1 个在途），
//     拿回几秒内有效的战术意图交给大脑。有效期从发出的那一帧算起，回包时已过期、
//     战况超过 3 秒或已换场则丢弃。
// 依赖全部注入，node 下可测（tools/test-pk-brain.js）。
const flashJson = require('./flash-json');
const pkBrain = require('./pk-brain');

const COMMAND_INTERVAL_MS = 500;
const COMMAND_STALE_MS = 3000;
const COMMAND_BACKOFF_MS = 3000;
const COMMAND_MAX_FAILURES = 3;

function createPKAgentBridge(deps) {
  const brain = pkBrain.createBrain({ random: deps.random });
  const matches = Object.create(null); // matchKey -> { profile, profileKey, enemySoulId, adjusting }
  let lastMatchKey = '';
  const nowMs = typeof deps.now === 'function' ? deps.now : Date.now;
  // 实时指挥只在模型方案已就绪（说明模型可用）后开启；连续失败 3 次后退避 3 秒。
  const command = { enabled: false, inFlight: false, nextAt: 0, seq: 0, failures: 0,
    sent: 0, applied: 0, stale: 0, failed: 0, totalMs: 0, promptTokens: 0, completionTokens: 0, cachedTokens: 0 };

  function log(text) { try { if (deps.log) deps.log(text); } catch (_) { /* ignore */ } }
  function status(value) { try { if (deps.status) deps.status(value); } catch (_) { /* ignore */ } }

  function remember(payload) {
    const key = String(payload.matchKey || '');
    if (!key) return null;
    if (key !== lastMatchKey) {
      // 只保留当前一场，避免长时间挂机累积。
      Object.keys(matches).forEach(function (k) { if (k !== key) delete matches[k]; });
      lastMatchKey = key;
    }
    if (!matches[key]) matches[key] = { profile: null, profileKey: '', enemySoulId: '', adjusting: false, matchup: '' };
    const m = matches[key];
    if (payload.profile && typeof payload.profile === 'object') m.profile = payload.profile;
    if (payload.profileKey) m.profileKey = String(payload.profileKey);
    if (payload.enemySoulId) m.enemySoulId = String(payload.enemySoulId);
    return m;
  }

  function invoke(payload) {
    // 同步发出 IPC（指挥按 500ms 节奏计时），异常也统一转成失败结果。
    let sent;
    try { sent = Promise.resolve(deps.invoke(payload)); }
    catch (error) { sent = Promise.reject(error); }
    return sent.then(function (result) {
      if (!result || typeof result.ok !== 'boolean') throw new Error('非主控板 PK 响应');
      return result;
    }).catch(function () {
      if (!deps.fetch) throw new Error('主控板不可用');
      return deps.fetch(payload).then(function (value) {
        if (!value || typeof value.ok !== 'boolean') throw new Error('非主控板 PK 响应');
        return value;
      });
    }).catch(function (error) {
      return { ok: false, error: String(error && error.message || error) };
    });
  }

  function request(requestId, payloadText) {
    let payload;
    try { payload = flashJson.parse(String(payloadText || '{}')); }
    catch (_) { payload = {}; }
    payload = payload && typeof payload === 'object' ? payload : {};
    payload.kind = 'pk';
    payload.requestId = String(requestId || '');
    const action = String(payload.action || '');
    const match = remember(payload);
    if (action === 'plan' && match) {
      brain.setPlan(payload.matchKey, pkBrain.heuristicPlan(match.profile, null, null), 'heuristic-local');
      command.enabled = false;
    }
    if (action === 'finish' && payload.matchKey) {
      const stats = brain.summary(payload.matchKey);
      stats.enemySoul = match ? match.enemySoulId : '';
      payload.stats = stats;
      stats.commands = commandStats();
      payload.summary = String(payload.summary || '') + ';enemySoul=' + stats.enemySoul + ';style=' + stats.style
        + ';dealt=' + stats.dealt + ';taken=' + stats.taken + ';dodges=' + stats.dodges
        + ';hp=' + stats.hpRatio + ';enemyHp=' + stats.enemyHpRatio;
    }
    return invoke(payload).then(function (result) {
      if (result.ok && result.plan && (action === 'plan' || action === 'adjust') && payload.matchKey) {
        brain.setPlan(payload.matchKey, result.plan, result.source || 'ai');
        if (match && result.matchup) match.matchup = String(result.matchup.mySoul) + ' vs ' + String(result.matchup.enemySoul);
        // 启发式方案说明模型不可用，不开实时指挥，免得每秒两次撞失败。
        if (action === 'plan') command.enabled = deps.commander !== false && result.source !== 'heuristic';
        log('[PK大脑] ' + action + ' 方案=' + (result.source || 'ai') + ' 风格=' + result.plan.style
          + (result.matchup ? ' 对位=' + result.matchup.mySoul + '→' + result.matchup.enemySoul : ''));
      }
      status({
        kind: 'pk', requestId: payload.requestId, action: action,
        phase: String(result.phase || ''), attack: String(result.action && result.action.attack || ''),
        source: String(result.source || ''), style: String(result.plan && result.plan.style || ''),
        matchup: result.matchup ? String(result.matchup.mySoul) + '→' + String(result.matchup.enemySoul) : '',
        ok: !!result.ok, error: String(result.error || result.warning || '').slice(0, 100)
      });
      if (action !== 'adjust') {
        deps.callResult(payload.requestId, flashJson.stringify(result, flashJson.isEncoded(payloadText)));
      }
      return result;
    });
  }

  function commandStats() {
    return {
      sent: command.sent, applied: command.applied, stale: command.stale, failed: command.failed,
      avgMs: command.applied ? Math.round(command.totalMs / command.applied) : 0,
      promptTokens: command.promptTokens, completionTokens: command.completionTokens,
      cachedTokens: command.cachedTokens
    };
  }

  function slotsText(match, obs) {
    const slots = match && match.profile && Array.isArray(match.profile.slots) ? match.profile.slots : [];
    const parts = slots.filter(function (e) { return e && Array.isArray(e.skills) && e.skills.length; })
      .map(function (e) {
        const sk = e.skills[0];
        return e.slot + String(sk.name || '') + '(CD' + Math.round(Number(sk.coolTime) / 100) / 10 + 's)';
      });
    if (parts.length) return parts.join(' ');
    return (obs.readySkills || []).map(function (sk) { return sk.slot + String(sk.name || ''); }).join(' ');
  }

  function maybeCommand(obs, match) {
    const wall = nowMs();
    if (!command.enabled || command.inFlight || wall < command.nextAt || !match || !brain.currentPlan()) return;
    command.inFlight = true;
    command.nextAt = wall + COMMAND_INTERVAL_MS;
    command.seq++;
    command.sent++;
    const matchKey = String(obs.matchKey || '');
    const sentGameTime = Number(obs.now) || 0;
    const payload = {
      kind: 'pk', action: 'command', requestId: matchKey + '-cmd-' + command.seq, matchKey: matchKey,
      profileKey: match.profileKey, matchup: match.matchup, slotsText: slotsText(match, obs),
      plan: brain.currentPlan(), stateText: brain.describe(obs)
    };
    invoke(payload).then(function (result) {
      command.inFlight = false;
      if (!result.ok || !result.intent) {
        command.failed++;
        if (++command.failures >= COMMAND_MAX_FAILURES) {
          command.failures = 0;
          command.nextAt = nowMs() + COMMAND_BACKOFF_MS;
          log('[PK指挥] 连续失败，暂停 3 秒：' + String(result.error || '').slice(0, 60));
        }
        return;
      }
      command.failures = 0;
      const usage = result.usage || {};
      command.promptTokens += Number(usage.prompt_tokens) || 0;
      command.completionTokens += Number(usage.completion_tokens) || 0;
      command.cachedTokens += Number(usage.prompt_cache_hit_tokens
        || (usage.prompt_tokens_details && usage.prompt_tokens_details.cached_tokens)) || 0;
      // 换场或战况已过去太久：这条指挥按旧局面做的，丢弃。
      if (brain.matchKey() !== matchKey || brain.lastNow() - sentGameTime > COMMAND_STALE_MS) {
        command.stale++;
        return;
      }
      const intent = brain.setIntent(matchKey, result.intent, sentGameTime);
      if (!intent) { command.stale++; return; }
      command.applied++;
      command.totalMs += Number(result.elapsedMs) || 0;
      status({ kind: 'pk', requestId: payload.requestId, action: 'command', phase: 'command', ok: true,
        source: 'ai', style: intent.mode, matchup: match.matchup,
        error: intent.why + ' ' + (Number(result.elapsedMs) || 0) + 'ms' });
    }, function () {
      command.inFlight = false;
      command.failed++;
    });
  }

  // 同步返回：Hook 用 ExternalInterface.call 的返回值，不需要回调。
  function tick(payloadText) {
    const encoded = flashJson.isEncoded(payloadText);
    let obs;
    try { obs = flashJson.parse(String(payloadText || '{}')); }
    catch (_) { return flashJson.stringify({ ok: false, error: 'invalid observation' }, encoded); }
    let act;
    try { act = brain.step(obs); }
    catch (error) { return flashJson.stringify({ ok: false, error: String(error.message || error) }, encoded); }
    const match = matches[String(obs && obs.matchKey || '')];
    try { maybeCommand(obs, match); } catch (_) { command.inFlight = false; }
    // 实时指挥在跑时不再做 15 秒一次的中场调整，两者职责重复。
    const due = match && !match.adjusting && !command.enabled ? brain.adjustDue(obs.matchKey) : null;
    if (due) {
      match.adjusting = true;
      log('[PK大脑] 战况吃亏，请模型调整：输出' + due.windowDealt + ' 承伤' + due.windowTaken);
      request(String(obs.matchKey) + '-adjust-' + due.adjustments, flashJson.stringify({
        action: 'adjust', matchKey: obs.matchKey, profileKey: match.profileKey, profile: match.profile,
        enemySoulId: match.enemySoulId, plan: brain.currentPlan(), summary: due
      }, false)).then(function () { match.adjusting = false; }, function () { match.adjusting = false; });
    }
    return flashJson.stringify({ ok: true, action: act }, encoded);
  }

  return { request: request, tick: tick, brain: brain, commandStats: commandStats };
}

module.exports = { createPKAgentBridge: createPKAgentBridge };
