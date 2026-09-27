'use strict';

const fs = require('fs');
const path = require('path');

// Locate the Pepper Flash (PPAPI) plugin used to give Chromium 87 a real Flash player.
// Search order:
//   1. MAIYATANG_FLASH_PATH env override
//   2. <app resources>/flash/pepflashplayer.plugin  (packaged via --extra-resource)
//   3. ElectronHost/resources/flash/pepflashplayer.plugin (dev tree)
function candidates() {
  const list = [];
  if (process.env.MAIYATANG_FLASH_PATH) {
    list.push(process.env.MAIYATANG_FLASH_PATH);
  }
  if (process.resourcesPath) {
    list.push(path.join(process.resourcesPath, 'flash', 'pepflashplayer.plugin'));
  }
  list.push(path.join(__dirname, '..', 'resources', 'flash', 'pepflashplayer.plugin'));
  const out = [];
  for (let i = 0; i < list.length; i++) {
    if (list[i] && out.indexOf(list[i]) < 0) out.push(list[i]);
  }
  return out;
}

function resolveFlashPath() {
  const list = candidates();
  for (let i = 0; i < list.length; i++) {
    try {
      // Windows/Linux plugins are single files; on macOS the plugin is a
      // .plugin bundle directory (Contents/MacOS/PepperFlashPlayer inside).
      if (fs.existsSync(list[i])) return list[i];
    } catch (e) {
      // keep looking
    }
  }
  return null;
}

// Version from manifest.json shipped next to the plugin (used for the
// ppapi-flash-version switch).
function resolveFlashVersion(flashPath) {
  if (!flashPath) return null;
  try {
    const dir = flashPath.endsWith('.plugin') && !fs.statSync(flashPath).isDirectory()
      ? path.dirname(flashPath)
      : flashPath;
    const manifest = path.join(path.dirname(dir), 'manifest.json');
    const alt = path.join(dir, 'manifest.json');
    const file = fs.existsSync(manifest) ? manifest : (fs.existsSync(alt) ? alt : null);
    if (!file) return null;
    const json = JSON.parse(fs.readFileSync(file, 'utf8'));
    return json.version || null;
  } catch (e) {
    return null;
  }
}

module.exports = { resolveFlashPath, resolveFlashVersion, candidates };
