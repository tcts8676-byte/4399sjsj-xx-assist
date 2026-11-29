# 小熊酱登录器（ElectronHost）

## 主控版设置

登录页右上角的「设置」包含：

- **基础设置**：当前深色金色配色、小清新薄荷绿配色；PK 专家、答题专家、高难副本专家开关。
- **答题器设置**：AI 辅助答题开关、向量库目录选择。
- **AI 模型**：日日新 SenseNova、OpenAI、DeepSeek 预设和 OpenAI Chat Completions 兼容的自定义 API 地址；支持保存多个配置并指定当前启用模型。调用 AI 时，题目/战况文本会发送给所选模型服务商；登录密码和 Cookie 不会发送。
- API Key 不回传到渲染进程；优先由 Electron safeStorage 加密，Electron 11 Windows 环境使用当前 Windows 用户 DPAPI 加密。

设置保存在当前 Windows 用户的 `settings.json`。向量库默认路径为程序目录下的 `data/vector-db`；若程序安装目录不可写，则自动回退到用户数据目录下的 `vector-db`。当前只保存目录并准备好默认路径，尚未实现向量索引/导入流程。

## 游戏会话与 Agent 接口

登录器复用游戏窗口已有的本地资源代理端口：启动时由系统分配空闲端口，监听地址固定为 `127.0.0.1`，不对局域网开放。所有游戏窗口通过各自 Electron session 的代理设置访问它。

- `GET /www_sjsj/myt/launcher/session`：读取当前会话的 Agent 开关、启用模型基本信息和动态端口；不返回 API Key。
- `POST /www_sjsj/myt/launcher/agent/chat`：OpenAI 兼容模型调用入口。JSON 支持 `{"agent":"pk|quiz|dungeon","prompt":"..."}` 或 `messages` 数组。仅接受游戏站点 Origin；答题 Agent 还要求「AI 辅助答题」开启。服务端限制请求体、消息量、模型响应大小及并发数。

Agent 类型：`pk`（PK 专家）、`quiz`（答题专家）、`dungeon`（高难副本专家）。游戏侧脚本可在后续接入上述本地同源路径。题库向量检索和现有答题器调用链尚未实现，向量库设置当前仅保存目录。

## 验证

运行 `node tools/test-settings.js` 可检查设置校验/加密、模型调用代理、游戏会话接口及动态代理端口路由。
