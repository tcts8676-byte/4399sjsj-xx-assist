'use strict';

const { app } = require('electron');
const fs = require('fs');
const path = require('path');

// Port of AccountsStore.swift: same JSON schema {Username, Password, Note}.

function userDataFile() {
  try {
    const dir = app.getPath('userData');
    fs.mkdirSync(dir, { recursive: true });
    return path.join(dir, 'accounts.json');
  } catch (e) {
    return null;
  }
}

function seedFile() {
  // dev: ElectronHost/resources/accounts.json
  // packaged: app.asar/resources/accounts.json (same relative path via __dirname)
  const cands = [
    path.join(__dirname, '..', 'resources', 'accounts.json')
  ];
  if (process.resourcesPath) {
    cands.push(path.join(process.resourcesPath, 'accounts.json'));
    cands.push(path.join(process.resourcesPath, 'app.asar', 'resources', 'accounts.json'));
  }
  for (let i = 0; i < cands.length; i++) {
    try {
      if (fs.existsSync(cands[i])) return cands[i];
    } catch (e) {
      // keep looking
    }
  }
  return null;
}

function load() {
  const files = [];
  const u = userDataFile();
  if (u) files.push(u);
  const s = seedFile();
  if (s && files.indexOf(s) < 0) files.push(s);

  for (let i = 0; i < files.length; i++) {
    try {
      if (!fs.existsSync(files[i])) continue;
      const raw = fs.readFileSync(files[i], 'utf8');
      const arr = JSON.parse(raw);
      if (Array.isArray(arr) && arr.length > 0) return arr;
    } catch (e) {
      // try next candidate
    }
  }
  return [];
}

function save(accounts) {
  const u = userDataFile();
  if (!u) return false;
  try {
    fs.writeFileSync(u, JSON.stringify(accounts, null, 2));
    return true;
  } catch (e) {
    console.log('save accounts failed: ' + e.message);
    return false;
  }
}

module.exports = { load, save };
