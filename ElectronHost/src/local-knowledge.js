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
  return String(record.clue || record.hint || '');
}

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
  if (!record || (record.kind !== 'quiz' && record.kind !== 'hide')) return null;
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
        return r && (r.kind === 'quiz' || r.kind === 'hide')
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
    const threshold = Number(minimumScore) || (kind === 'quiz' ? 0.90 : 0.78);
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
    } else {
      result.type = best.type;
      result.info = best.info;
      result.answerText = best.answerText;
      result.suggestion = best.suggestion || '';
      result.clue = best.clue;
    }
    return result;
  }

  function learn(input) {
    const item = safeRecord(input);
    if (!item) throw new Error('无效的本地知识记录');
    const records = readRecords();
    const fingerprint = normalize(textOf(item));
    let found = -1;
    for (let i = records.length - 1; i >= 0; i--) {
      if (records[i].kind === item.kind && normalize(textOf(records[i])) === fingerprint) {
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
      file: file
    };
  }

  return { search: search, learn: learn, status: status };
}

module.exports = {
  createLocalKnowledgeStore: createLocalKnowledgeStore,
  _internals: { vectorize: vectorize, cosine: cosine, safeRecord: safeRecord, FILE_NAME: FILE_NAME }
};
