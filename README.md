# 麦芽糖登录器

4399《神将世界》登录启动器，**仅支持 macOS**。

## 目录结构

| 路径 | 说明 |
|------|------|
| `ElectronHost/` | **当前主实现**：Electron 11（Chromium 87）+ 真实 PPAPI Flash 插件 |
| `MacHost/` | 旧实现（Swift + WKWebView + Ruffle），保留作参考 |
| `auto_test/` | Python 自动化脚本（可独立使用） |
| `icon.ico` | 应用图标源（已转换为 `AppIcon.icns`） |
| `output/accounts.json` | 账号列表种子文件（可选） |

## 构建与运行

需要：macOS 12+、Node.js 16+、**Rosetta 2**（插件与 Electron 均为 x86_64，arm64 机器执行
`softwareupdate --install-rosetta`）。

```bash
cd ElectronHost
npm install          # .npmrc 已固定 arch=x64（勿删）
./build.sh
open "build/麦芽糖登录器-darwin-x64/麦芽糖登录器.app"
```

产物：

- `ElectronHost/build/麦芽糖登录器-darwin-x64/麦芽糖登录器.app`（ad-hoc 签名）
- `ElectronHost/build/麦芽糖登录器-Chromium87-macOS.zip`（及仓库根目录同名 zip）

### 冒烟测试

```bash
cd ElectronHost
MAIYATANG_SMOKE=1 npx electron .        # 开发树直接跑
MAIYATANG_LOGIN_SMOKE=1 npx electron .  # 真实账号端到端：ptlogin→cookie→进服→点「开始」→截图
MAIYATANG_SMOKE=1 "./build/麦芽糖登录器-darwin-x64/麦芽糖登录器.app/Contents/MacOS/麦芽糖登录器"  # 打包版
```

`SMOKE` 32 秒后截图写入 `/tmp/maiyatang_smoke.png`；`LOGIN_SMOKE` 使用
`accounts.json` 第一个账号，截图写入 `/tmp/maiyatang_login_smoke.png`。
探针日志见 `/var/folders/.../T/sjsj_mac_<uid>_<n>.log`
（`probe[top]`/`probe[game]`/`probe[live]`，`alive:true` 表示 SWF 的
`GetLogoutTip` 已注册且 ExternalInterface 正常）。

## 实现说明

- **内核**：Electron 11.5.0 = Chromium 87.0.4280.141（最后一个原生支持 Flash 的 Chromium）
- **Flash**：真实 Adobe Flash Player **32.0.0.371**（PPAPI / `pepflashplayer.plugin`，x86_64），
  位于 `ElectronHost/resources/flash/`（含 `manifest.json`），打包时经 `--extra-resource`
  进入 `Contents/Resources/flash/`；主进程通过 `ppapi-flash-path`/`ppapi-flash-version` 注册
- **插件版本须为 371**：32.0.0.445 起带 2021-01-12 EOL 时间炸弹，465 版会拒绝播放
  （画面显示"Flash 图标 + 蓝色 i"占位），371（2020-05）无此检查
- **登录**：4399 ptlogin HTTP + AES 流程，由 Swift 版移植为 `src/login-service.js` /
  `src/crypto-aes.js`
- **验证码**：4399 风控要求验证码时（响应含 `inputCaptcha` + `captcha.do` 图片），
  登录窗弹出验证码对话框——图片取自 `captcha.do`（保留会话 cookie），用户手动输入后
  携带 `sessionId`+`inputCaptcha` 重试，支持「换一张」（`&xx=` 防缓存，同官方页面
  `UniLoginChangPIC`）；错误提示取自响应内 `__errorCallback('...')` 的真实文案
- **游戏加载**：`game.html` 包在 `data:` 全屏 iframe 中（SWF 要求 `self != top`）；
  探针由 `game-preload.js` 注入各 frame（`nodeIntegrationInSubFrames`），日志格式与
  Swift 版一致（`sjsj_mac_...log`、窗口标题 `麦芽糖 [备注]`，账号未保存备注时为
  `麦芽糖 [暂未保存]`）
- **Cookie**：ptlogin 验证通过后用 `ses.cookies.set` 注入，再跳转 check URL 进入游戏
- **退出**：`logout_tip.js` 的 `onbeforeunload` 在游戏内返回提示语会阻止关闭，Electron
  侧用 `will-prevent-unload` 忽略阻止（与 Swift 宿主"直接关窗"行为对等）
- **多开**：菜单「文件 → 新开登录（多开）」（⌘N）

## 自动挂机（可选）

`auto_test/` 目录可单独运行：

```bash
cd auto_test
pip install -r requirements.txt
python run.py
```

## 注意

- **需要 Rosetta 2**：macOS PPAPI Flash 插件只有 x86_64 版本，Electron 固定 x64 构建
  （`.npmrc` 的 `arch=x64` 与 `build.sh` 的 `ARCH="x64"` 不要改）
- Flash 插件来源：Wayback Machine 保存的 Adobe 官方
  `install_flash_player_osx_ppapi.dmg`（32.0.0.371）；本机未安装/不需要系统级 Flash
- `accounts.json` 以明文保存账号密码，请注意本机文件安全
- 本分支（`mac-master`）仅维护 macOS 宿主；Windows 版（C# WinForms + Flash OCX）已移除
