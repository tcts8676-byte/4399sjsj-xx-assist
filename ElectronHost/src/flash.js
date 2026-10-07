'use strict';

const fs = require('fs');
const path = require('path');

// Locate the Pepper Flash (PPAPI) plugin used to give Chromium 87 a real Flash player.
// Windows ships a single ia32 pepflashplayer.dll next to manifest.json (see the
// manifest for the exact version; Adobe only ever released a 32-bit PPAPI build
// for Windows), so Electron is packaged as ia32 as well (see .npmrc / build.ps1).
// Search order:
//   1. MAIYATANG_FLASH_PATH env override
//   2. <app resources>/flash/<plugin file>  (packaged via --extra-resource)
//   3. ElectronHost/resources/flash/<plugin file> (dev tree)
const PLUGIN_FILE = process.platform === 'win32' ? 'pepflashplayer.dll'
  : process.platform === 'linux' ? 'pepflashplayer.so'
    : 'pepflashplayer.plugin';

function candidates() {
  const list = [];
  if (process.env.MAIYATANG_FLASH_PATH) {
    list.push(process.env.MAIYATANG_FLASH_PATH);
  }
  if (process.resourcesPath) {
    list.push(path.join(process.resourcesPath, 'flash', PLUGIN_FILE));
  }
  list.push(path.join(__dirname, '..', 'resources', 'flash', PLUGIN_FILE));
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
    const dir = fs.existsSync(flashPath) && fs.statSync(flashPath).isDirectory()
      ? flashPath
      : path.dirname(flashPath);
    const manifest = path.join(dir, 'manifest.json');
    const alt = path.join(path.dirname(dir), 'manifest.json');
    const file = fs.existsSync(manifest) ? manifest : (fs.existsSync(alt) ? alt : null);
    if (!file) return null;
    const json = JSON.parse(fs.readFileSync(file, 'utf8'));
    return json.version || null;
  } catch (e) {
    return null;
  }
}

module.exports = { resolveFlashPath, resolveFlashVersion, candidates };
