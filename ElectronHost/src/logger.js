'use strict';

const fs = require('fs');
const os = require('os');
const path = require('path');

function tmpFile(name) {
  return path.join(os.tmpdir(), name);
}

function append(file, msg) {
  const line = '[' + new Date().toString() + '] ' + msg + '\n';
  try {
    fs.appendFileSync(file, line);
  } catch (e) {
    // ignore logging failures
  }
}

module.exports = { tmpFile, append };
