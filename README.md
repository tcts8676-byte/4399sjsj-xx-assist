# 麦芽糖登录器

4399《神将世界》登录启动器，**仅支持 macOS**。

## 目录结构

| 路径 | 说明 |
|------|------|
| `MacHost/` | macOS 版（Swift + WKWebView + Ruffle Flash 模拟器） |
| `auto_test/` | Python 自动化脚本（可独立使用） |
| `icon.ico` | 应用图标源（已转换为 `MacHost/Resources/AppIcon.icns`） |
| `output/accounts.json` | 账号列表种子文件（可选） |

## 构建与运行

需要：macOS 12+、Xcode Command Line Tools（`xcode-select --install`）。

```bash
cd MacHost
./build.sh
open "build/麦芽糖登录器.app"
```

产物：

- `MacHost/build/麦芽糖登录器.app`
- `MacHost/build/麦芽糖登录器-macOS.zip`（及仓库根目录同名 zip）

## 实现说明

- **登录**：4399 ptlogin HTTP + AES 流程（`LoginService.swift` / `CryptoHelper.swift`）
- **游戏渲染**：`WKWebView` 加载 `game.html`
- **Flash**：macOS 无官方 Flash，使用 [Ruffle](https://ruffle.rs) WASM 模拟器，资源内置于
  `MacHost/Resources/ruffle/`，通过自定义 URL 协议 `maiyatang://` 提供，并在页面加载时自动注入
- **Cookie**：登录成功后写入 `WKWebsiteDataStore` 的 cookie store，再跳转 check URL 进入游戏
- **多开**：菜单「文件 → 新开登录（多开）」（⌘N）；每个实例独立 cookie store、日志与窗口标题
- **图标**：`icon.ico` → `AppIcon.icns`（`CFBundleIconFile`）

## 自动挂机（可选）

`auto_test/` 目录可单独运行：

```bash
cd auto_test
pip install -r requirements.txt
python run.py
```

## 注意

- 使用 Ruffle，无需安装 Flash
- `accounts.json` 以明文保存账号密码，请注意本机文件安全
- Ruffle 对部分 AS3 游戏兼容性良好，若遇画面/输入异常请关注 Ruffle 更新
- 本分支（`mac-master`）仅维护 macOS 宿主；Windows 版（C# WinForms + Flash OCX）已移除
