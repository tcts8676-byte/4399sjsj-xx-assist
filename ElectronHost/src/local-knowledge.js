'use strict';

// Small, dependency-free local vector store. Text is converted to a hashed
// character n-gram vector (suitable for Chinese prompts); server-authoritative
// answers are stored with the vector and never leave this directory.
const fs = require('fs');
const path = require('path');

const FILE_NAME = 'maiyatang-knowledge.json';
const DIMENSIONS = 384;
const MAX_RECORDS = 12000;
const MAX_FILE_BYTES = 24 * 1024 * 1024;

function normalize(value) {
  return String(value || '').normalize('NFKC').toLowerCase()
    .replace(/[\s\p{P}\p{S}]+/gu, '');
}

function textOf(record) {
  if (record.kind === 'quiz') {
    return String(record.question || '') + '\n' + (Array.isArray(record.choices) ? record.choices.join('\n') : '');
  }
  if (record.kind === 'pk_profile') {
    return String(record.profileKey || '') + '\n' + String(record.profileText || '');
  }
  if (record.kind === 'pk_memory') {
    return String(record.profileKey || '') + '\n' + String(record.summary || '');
  }
  if (record.kind === 'soul' || record.kind === 'star_skill') {
    return String(record.name || '') + '\n' + String(record.text || '');
  }
  return String(record.clue || record.hint || '');
}

const KINDS = ['quiz', 'hide', 'pk_profile', 'pk_memory', 'soul', 'star_skill'];
// Game-data kinds are re-imported from cfg.data; replace by stable key, not by text.
const KEYED_KINDS = ['soul', 'star_skill'];

function hashToken(token) {
  let h = 2166136261;
  for (let i = 0; i < token.length; i++) {
    h ^= token.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return h >>> 0;
}

function vectorize(value) {
  const text = normalize(value);
  const counts = Object.create(null);
  const chars = Array.from(text);
  const add = function (token, weight) {
    if (!token) return;
    const h = hashToken(token);
    const index = h % DIMENSIONS;
    const sign = (h & 0x80000000) ? -1 : 1;
    counts[index] = (counts[index] || 0) + sign * weight;
  };
  for (let i = 0; i < chars.length; i++) {
    add(chars[i], 0.45);
    if (i + 1 < chars.length) add(chars[i] + chars[i + 1], 1);
    if (i + 2 < chars.length) add(chars[i] + chars[i + 1] + chars[i + 2], 0.4);
  }
  const vector = new Array(DIMENSIONS);
  let normSq = 0;
  for (let i = 0; i < DIMENSIONS; i++) {
    vector[i] = counts[i] || 0;
    normSq += vector[i] * vector[i];
  }
  const norm = Math.sqrt(normSq) || 1;
  for (let i = 0; i < vector.length; i++) vector[i] /= norm;
  return vector;
}

function cosine(a, b) {
  if (!Array.isArray(a) || !Array.isArray(b) || a.length !== DIMENSIONS || b.length !== DIMENSIONS) return 0;
  let score = 0;
  for (let i = 0; i < DIMENSIONS; i++) score += Number(a[i]) * Number(b[i]);
  return score;
}

function safeRecord(record) {
  if (!record || !KINDS.includes(record.kind)) return null;
  const text = textOf(record).trim();
  if (!text) return null;
  if (record.kind === 'quiz') {
    const answerIndex = Number(record.answerIndex);
    if (!Number.isInteger(answerIndex) || answerIndex < 1 || answerIndex > 4) return null;
    const choices = Array.isArray(record.choices)
      ? record.choices.slice(0, 4).map(function (v) { return String(v || '').slice(0, 500); })
      : [];
    return {
      kind: 'quiz',
      questionId: Number(record.questionId) || 0,
      question: String(record.question || '').slice(0, 1500),
      choices: choices,
      answerIndex: answerIndex,
      answerText: String(record.answerText || choices[answerIndex - 1] || '').slice(0, 500),
      learnedAt: Number(record.learnedAt) || Date.now(),
      vector: vectorize(String(record.question || '') + '\n' + choices.join('\n'))
    };
  }
  if (record.kind === 'pk_profile') {
    const profileText = String(record.profileText || '').slice(0, 12000);
    const profile = record.profile && typeof record.profile === 'object' ? record.profile : {};
    const rawPlan = record.plan && typeof record.plan === 'object' ? record.plan : {};
    const available = Object.create(null);
    const profileSlots = Array.isArray(profile.slots) ? profile.slots : [];
    profileSlots.forEach(function (entry) {
      const slot = Number(entry && entry.slot);
      if (Number.isInteger(slot) && slot >= 1 && slot <= 6
        && entry && Array.isArray(entry.skills) && entry.skills.length) available[slot] = true;
    });
    const prioritySlots = [];
    (Array.isArray(rawPlan.prioritySlots) ? rawPlan.prioritySlots : []).forEach(function (value) {
      const slot = Number(value);
      if (Number.isInteger(slot) && slot >= 1 && slot <= 6
        && (!profileSlots.length || available[slot]) && prioritySlots.indexOf(slot) < 0) {
        prioritySlots.push(slot);
      }
    });
    const plan = {
      prioritySlots: prioritySlots,
      normalHitsBeforeSkill: Math.max(1, Math.min(5, Number(rawPlan.normalHitsBeforeSkill) || 2)),
      kjRange: Math.max(60, Math.min(220, Number(rawPlan.kjRange) || 120)),
      notes: String(rawPlan.notes || '').slice(0, 240)
    };
    return {
      kind: 'pk_profile',
      profileKey: String(record.profileKey || '').slice(0, 180),
      profileText: profileText,
      profile: profile,
      plan: plan,
      learnedAt: Number(record.learnedAt) || Date.now(),
      vector: vectorize(String(record.profileKey || '') + '\n' + profileText)
    };
  }
  if (record.kind === 'pk_memory') {
    const summary = String(record.summary || '').slice(0, 3000);
    return {
      kind: 'pk_memory',
      profileKey: String(record.profileKey || '').slice(0, 180),
      outcome: String(record.outcome || 'unknown').slice(0, 20),
      summary: summary,
      actions: Array.isArray(record.actions) ? record.actions.slice(0, 80).map(function (action) {
        action = action && typeof action === 'object' ? action : {};
        return {
          attack: ['j', 'kj', 'skill', 'wait'].indexOf(String(action.attack)) >= 0
            ? String(action.attack) : 'wait',
          slot: Math.max(0, Math.min(6, Number(action.slot) || 0)),
          dx: Math.max(-1, Math.min(1, Number(action.dx) || 0)),
          dy: Math.max(-1, Math.min(1, Number(action.dy) || 0))
        };
      }) : [],
      learnedAt: Number(record.learnedAt) || Date.now(),
      vector: vectorize(String(record.profileKey || '') + '\n' + summary)
    };
  }
  if (record.kind === 'soul' || record.kind === 'star_skill') {
    const key = String(record.key || '').slice(0, 60);
    if (!key) return null;
    const name = String(record.name || '').slice(0, 60);
    const body = String(record.text || '').slice(0, 8000);
    // Char n-gram vectors of an 1-2k char document drown short queries; index the
    // name and skill names only (full text is still stored and returned).
    const skillNames = Array.isArray(record.skills)
      ? record.skills.map(function (s) { return String(s && s.name || ''); }).join(' ') : '';
    const indexText = record.kind === 'soul' ? name + ' ' + name + ' ' + skillNames
      : name + ' ' + name + ' ' + body.split('\n').slice(1, 2).join(' ');
    const item = {
      kind: record.kind,
      key: key,
      name: name,
      text: body,
      learnedAt: Number(record.learnedAt) || Date.now(),
      vector: vectorize(indexText)
    };
    if (record.kind === 'soul') {
      item.soulId = String(record.soulId || '').slice(0, 20);
      item.aliasIds = Array.isArray(record.aliasIds)
        ? record.aliasIds.slice(0, 100).map(function (v) { return String(v).slice(0, 20); }) : [];
      item.nation = String(record.nation || '').slice(0, 10);
      item.weapon = String(record.weapon || '').slice(0, 40);
      item.skills = Array.isArray(record.skills) ? record.skills.slice(0, 40) : [];
    } else {
      item.group = String(record.group || '').slice(0, 20);
    }
    return item;
  }
  return {
    kind: 'hide',
    clue: String(record.clue || record.hint || '').slice(0, 1500),
    type: Number(record.type) || 0,
    info: Number(record.info) || 0,
    answerText: String(record.answerText || '').slice(0, 1000),
    suggestion: String(record.suggestion || '').slice(0, 1000),
    source: String(record.source || 'observed').slice(0, 30),
    learnedAt: Number(record.learnedAt) || Date.now(),
    vector: vectorize(String(record.clue || record.hint || ''))
  };
}

function createLocalKnowledgeStore(directory) {
  const file = path.join(String(directory || ''), FILE_NAME);

  function readRecords() {
    try {
      const stat = fs.statSync(file);
      if (stat.size > MAX_FILE_BYTES) return [];
      const data = JSON.parse(fs.readFileSync(file, 'utf8'));
      if (!data || data.version !== 1 || !Array.isArray(data.records)) return [];
      return data.records.filter(function (r) {
        return r && KINDS.includes(r.kind)
          && Array.isArray(r.vector) && r.vector.length === DIMENSIONS;
      });
    } catch (_) {
      return [];
    }
  }

function writeRecords(records) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  let rows = records.slice(-MAX_RECORDS);
  let value = { version: 1, updatedAt: Date.now(), records: rows };
  let serialized = JSON.stringify(value);
  while (rows.length > 0 && Buffer.byteLength(serialized, 'utf8') > MAX_FILE_BYTES) {
    rows = rows.slice(1);
    value = { version: 1, updatedAt: Date.now(), records: rows };
    serialized = JSON.stringify(value);
  }
  const temp = file + '.tmp';
  fs.writeFileSync(temp, serialized, { encoding: 'utf8', mode: 0o600 });
    fs.renameSync(temp, file);
    return value.records.length;
  }

  function search(kind, query, minimumScore) {
    const needle = vectorize(query);
    const threshold = Number(minimumScore) || (kind === 'quiz' ? 0.90
      : (kind === 'pk_profile' ? 0.995 : 0.78));
    let best = null;
    let bestScore = -1;
    const records = readRecords();
    for (let i = 0; i < records.length; i++) {
      const row = records[i];
      if (row.kind !== kind) continue;
      const score = cosine(needle, row.vector);
      if (score > bestScore) { best = row; bestScore = score; }
    }
    if (!best || bestScore < threshold) return null;
    const result = {
      kind: best.kind,
      score: Math.round(bestScore * 1000) / 1000,
      learnedAt: best.learnedAt,
      source: 'local'
    };
    if (kind === 'quiz') {
      result.answerIndex = best.answerIndex;
      result.answerText = best.answerText;
      result.question = best.question;
      result.choices = best.choices;
    } else if (kind === 'hide') {
      result.type = best.type;
      result.info = best.info;
      result.answerText = best.answerText;
      result.suggestion = best.suggestion || '';
      result.clue = best.clue;
    } else if (kind === 'pk_profile') {
      result.profileKey = best.profileKey;
      result.profile = best.profile;
      result.plan = best.plan;
      result.profileText = best.profileText;
    } else if (kind === 'pk_memory') {
      result.profileKey = best.profileKey;
      result.outcome = best.outcome;
      result.summary = best.summary;
      result.actions = best.actions;
    } else if (KEYED_KINDS.includes(kind)) {
      Object.assign(result, gameRecord(best));
    }
    return result;
  }

  function gameRecord(row) {
    const out = { kind: row.kind, key: row.key, name: row.name, text: row.text };
    if (row.kind === 'soul') {
      out.soulId = row.soulId;
      out.aliasIds = row.aliasIds;
      out.nation = row.nation;
      out.weapon = row.weapon;
      out.skills = row.skills;
    } else {
      out.group = row.group;
    }
    return out;
  }

  // Exact lookup by in-game soulID (variant/skin IDs resolve through aliasIds).
  function getSoul(soulId) {
    const wanted = String(soulId || '');
    if (!wanted) return null;
    const records = readRecords();
    for (let i = 0; i < records.length; i++) {
      const r = records[i];
      if (r.kind === 'soul' && (r.soulId === wanted || (r.aliasIds || []).indexOf(wanted) >= 0)) {
        return gameRecord(r);
      }
    }
    return null;
  }

  // Bulk upsert for re-imports: one read/write instead of one per record.
  function learnMany(inputs) {
    const records = readRecords();
    const keyed = Object.create(null);
    records.forEach(function (r, i) {
      if (KEYED_KINDS.includes(r.kind)) keyed[r.kind + '|' + r.key] = i;
    });
    let added = 0;
    let replaced = 0;
    let rejected = 0;
    (Array.isArray(inputs) ? inputs : []).forEach(function (input) {
      const item = safeRecord(input);
      if (!item || !KEYED_KINDS.includes(item.kind)) { rejected++; return; }
      const id = item.kind + '|' + item.key;
      if (keyed[id] !== undefined) { records[keyed[id]] = item; replaced++; }
      else { keyed[id] = records.length; records.push(item); added++; }
    });
    return { count: writeRecords(records), added: added, replaced: replaced, rejected: rejected };
  }

  function learn(input) {
    const item = safeRecord(input);
    if (!item) throw new Error('无效的本地知识记录');
    const records = readRecords();
    const fingerprint = normalize(textOf(item));
    const keyed = KEYED_KINDS.includes(item.kind);
    let found = -1;
    for (let i = records.length - 1; i >= 0; i--) {
      if (records[i].kind === item.kind && (keyed ? records[i].key === item.key
        : normalize(textOf(records[i])) === fingerprint)) {
        found = i;
        break;
      }
    }
    if (found >= 0) records[found] = item;
    else records.push(item);
    return { count: writeRecords(records), kind: item.kind };
  }

  function status() {
    const records = readRecords();
    return {
      count: records.length,
      quizCount: records.filter(function (r) { return r.kind === 'quiz'; }).length,
      hideCount: records.filter(function (r) { return r.kind === 'hide'; }).length,
      pkProfileCount: records.filter(function (r) { return r.kind === 'pk_profile'; }).length,
      pkMemoryCount: records.filter(function (r) { return r.kind === 'pk_memory'; }).length,
      soulCount: records.filter(function (r) { return r.kind === 'soul'; }).length,
      starSkillCount: records.filter(function (r) { return r.kind === 'star_skill'; }).length,
      file: file
    };
  }

  function recentPKMemories(profileKey, limit) {
    const wanted = String(profileKey || '');
    const max = Math.max(0, Math.min(20, Number(limit) || 5));
    return readRecords().filter(function (r) {
      return r.kind === 'pk_memory' && r.profileKey === wanted;
    }).sort(function (a, b) {
      return Number(b.learnedAt) - Number(a.learnedAt);
    }).slice(0, max).map(function (r) {
      return { outcome: r.outcome, summary: r.summary, actions: r.actions, learnedAt: r.learnedAt };
    });
  }

  return { search: search, learn: learn, learnMany: learnMany, status: status,
    recentPKMemories: recentPKMemories, getSoul: getSoul };
}

module.exports = {
  createLocalKnowledgeStore: createLocalKnowledgeStore,
  _internals: { vectorize: vectorize, cosine: cosine, safeRecord: safeRecord, FILE_NAME: FILE_NAME }
};
