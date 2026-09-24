# 麦芽糖登录器

4399《神将世界》登录启动器，支持 **Windows** 与 **macOS**。

## 目录结构

| 路径 | 说明 |
|------|------|
| `SjsjHost/` | Windows 版（C# WinForms + IE WebBrowser + Flash OCX） |
| `MacHost/` | macOS 版（Swift + WKWebView + Ruffle Flash 模拟器） |
| `auto_test/` | Python 自动化脚本（与登录器左侧菜单已无关，可独立使用） |
| `Flash32_34_0_0_380.ocx` | Windows Flash ActiveX（仅 Windows 需要） |
| `启动游戏.bat` | Windows 启动脚本 |

## Windows 构建

```powershell
cd SjsjHost
dotnet build -c Release
# 运行
.\bin\Release\net8.0-windows\SjsjHost.exe
# 或使用
..\启动游戏.bat
```

## macOS 构建与运行

需要：macOS 12+、Xcode Command Line Tools（`xcode-select --install`）。

```bash
cd MacHost
./build.sh
open "build/麦芽糖登录器.app"
```

### macOS 实现说明

- **登录**：与 Windows 相同的 4399 ptlogin HTTP + AES 流程（`LoginService.swift` / `CryptoHelper.swift`）
- **游戏渲染**：`WKWebView` 加载 `game.html`
- **Flash**：macOS 无官方 Flash，使用 [Ruffle](https://ruffle.rs) WASM 模拟器，资源内置于
  `MacHost/Resources/ruffle/`，通过自定义 URL 协议 `maiyatang://` 提供，并在页面加载时自动注入
- **Cookie**：登录成功后写入 `WKWebsiteDataStore` 的 cookie store，再跳转 check URL 进入游戏

## 左侧菜单（自动挂机）

原 Windows 登录器右侧「自动挂机」侧边栏（调用 `auto_test/run_script.py` 的 Python 脚本菜单）
**已删除**。`auto_test/` 目录保留，可单独运行：

```bash
cd auto_test
pip install -r requirements.txt
python run.py
```

## 注意

- Windows 仍依赖 IE 内核 + Flash OCX 注册；macOS 使用 Ruffle，无需安装 Flash
- `accounts.json` 以明文保存账号密码，请注意本机文件安全
- Ruffle 对部分 AS3 游戏兼容性良好，若遇画面/输入异常请关注 Ruffle 更新
