# 麦芽糖登录器

4399《神将世界》登录启动器，**仅支持 Windows（x64）**。

## 目录结构

| 路径 | 说明 |
|------|------|
| `ElectronHost/` | **主实现**：Electron 11（Chromium 87）+ 真实 PPAPI Flash 插件 |
| `launcher.ps1` | 启动入口（优先打包版，其次开发树；`auto_test/` 也调用它） |
| `auto_test/` | Python 自动化脚本（可独立使用） |
| `icon.ico` | 应用图标（打包成 exe 图标） |
| `output/accounts.json` | 账号列表种子文件（可选） |

macOS 宿主（`MacHost/` Swift + WKWebView + Ruffle、`build.sh`、`AppIcon.icns`、
PPAPI `.plugin` 包）已从本分支移除，需要时见 `mac-master` 分支。

## 构建与运行

需要：Windows 10+ x64、Node.js 16+（本仓库用 Node 20 / npm 10 验证）。

```powershell
cd ElectronHost
npm install          # .npmrc 已固定 arch=x64（勿删）
.\build.ps1          # 或 npm run dist
.\build\麦芽糖登录器-win32-x64\麦芽糖登录器.exe
```

产物：

- `ElectronHost\build\麦芽糖登录器-win32-x64\`（含 `resources\flash\pepflashplayer.dll`）
- `ElectronHost\build\麦芽糖登录器-Chromium87-Windows.zip`（及仓库根目录同名 zip）

开发树直接跑：

```powershell
cd ElectronHost
npm start
```

### 冒烟测试

```powershell
cd ElectronHost
npm run smoke          # 加载游戏页 32 秒后截图
npm run login-smoke    # 真实账号端到端：ptlogin→cookie→进服→点「开始」→截图
# 打包版：
$env:MAIYATANG_SMOKE=1; ".\build\麦芽糖登录器-win32-x64\麦芽糖登录器.exe"
```

`smoke` 截图写入 `%TEMP%\maiyatang_smoke.png`，`login-smoke` 写入
`%TEMP%\maiyatang_login_smoke.png`（使用 `accounts.json` 第一个账号）。
探针日志见 `%TEMP%\sjsj_win_<uid>_<n>.log`
（`probe[top]`/`probe[game]`/`probe[live]`，`alive:true` 表示 SWF 的
`GetLogoutTip` 已注册且 ExternalInterface 正常）；菜单「帮助 → 查看日志目录」
可直接打开该目录。

## 实现说明

- **内核**：Electron 11.5.0 = Chromium 87.0.4280.141（最后一个原生支持 Flash 的 Chromium）
- **Flash**：真实 Adobe Flash Player **32.0.0.371**（PPAPI / `pepflashplayer.dll`，**x64**），
  位于 `ElectronHost/resources/flash/`（含 `manifest.json`），打包时经 `--extra-resource`
  进入 `resources\flash\`；主进程通过 `ppapi-flash-path`/`ppapi-flash-version` 注册
- **插件版本须为 371**：32.0.0.445 起带 2021-01-12 EOL 时间炸弹，465 版会拒绝播放
  （画面显示"Flash 图标 + 蓝色 i"占位），371（2020-05）无此检查
- **登录**：4399 ptlogin HTTP + AES 流程，`src/login-service.js` / `src/crypto-aes.js`
- **验证码**：4399 风控要求验证码时（响应含 `inputCaptcha` + `captcha.do` 图片），
  登录窗弹出验证码对话框——图片取自 `captcha.do`（保留会话 cookie），用户手动输入后
  携带 `sessionId`+`inputCaptcha` 重试，支持「换一张」（`&xx=` 防缓存，同官方页面
  `UniLoginChangPIC`）；错误提示取自响应内 `__errorCallback('...')` 的真实文案
- **游戏加载**：`game.html` 包在 `data:` 全屏 iframe 中（SWF 要求 `self != top`）；
  探针由 `game-preload.js` 注入各 frame（`nodeIntegrationInSubFrames`），日志写到
  `%TEMP%\sjsj_win_*.log`，窗口标题 `麦芽糖 [备注]`（账号未保存备注时为
  `麦芽糖 [暂未保存]`）
- **窗口**：游戏窗内容区固定 1000x560（`setContentSize`，与 Swift `contentRect` 对等），
  右下角逐窗级联；登录窗置顶（`setAlwaysOnTop`）
- **Cookie**：ptlogin 验证通过后用 `ses.cookies.set` 注入，再跳转 check URL 进入游戏
- **退出**：`logout_tip.js` 的 `onbeforeunload` 在游戏内返回提示语会阻止关闭，Electron
  侧用 `will-prevent-unload` 忽略阻止（与 Swift 宿主"直接关窗"行为对等）；
  `window-all-closed` 不直接退出，退出只由「登录窗关闭且无游戏窗」或菜单退出决定
- **多开**：菜单「文件 → 新开登录（多开）」（`Ctrl+N`）；最后一个游戏窗关闭时自动
  重新弹出登录窗
- **Windows 细节**：`app.setAppUserModelId('com.maiyatang.sjsj')`（任务栏固定/分组）、
  菜单为 Windows 风格（`Ctrl` 快捷键、「帮助 → 关于/查看日志目录」）

## 自动挂机（可选）

`auto_test/` 目录可单独运行：

```powershell
cd auto_test
pip install -r requirements.txt
python run.py
```

## 注意

- **必须 x64**：PPAPI Flash 插件只有 64 位（进程内加载不能混架构），
  `.npmrc` 的 `arch=x64` 与 `build.ps1` 的 `$Arch = 'x64'` 不要改
- Flash 插件来源与 mac 版同一批 Adobe 官方 32.0.0.371；本机未安装/不需要系统级 Flash
- `accounts.json` 以明文保存账号密码，请注意本机文件安全
- 本分支（`win-master`）仅维护 Windows 宿主；macOS 版见 `mac-master`
