# 小熊酱登录器（ElectronHost）

## 主控版设置

登录页右上角的「设置」包含：

- **基础设置**：当前深色金色配色、小清新薄荷绿配色。PK、答题、高难副本 Agent 不提供单独开关，默认常开。
- **答题器设置**：AI 辅助答题开关、向量库目录选择。
- **AI 模型**：日日新 SenseNova、OpenAI、DeepSeek 预设和 OpenAI Chat Completions 兼容的自定义 API 地址；支持保存多个配置并指定当前启用模型。调用 AI 时，题目/战况文本会发送给所选模型服务商；登录密码和 Cookie 不会发送。
- API Key 不回传到渲染进程；优先由 Electron safeStorage 加密，Electron 11 Windows 环境使用当前 Windows 用户 DPAPI 加密。

设置保存在当前 Windows 用户的 `settings.json`。向量库默认路径为程序目录下的 `data/vector-db`；若程序安装目录不可写，则自动回退到用户数据目录下的 `vector-db`。本地知识向量文件为 `maiyatang-knowledge.json`，使用中文字符 n-gram 特征向量做本地相似检索。

## 游戏会话与 Agent 接口

登录器复用游戏窗口已有的本地资源代理端口：启动时由系统分配空闲端口，监听地址固定为 `127.0.0.1`，不对局域网开放。所有游戏窗口通过各自 Electron session 的代理设置访问它；若旧游戏窗口仍缓存失效端口，Agent 请求和连接状态会回退到受控的 Electron IPC。

- `GET /www_sjsj/myt/launcher/session`：读取当前会话的 Agent 能力、启用模型基本信息和动态端口；不返回 API Key。
- `POST /www_sjsj/myt/launcher/agent/chat`：OpenAI 兼容模型调用入口。JSON 支持 `{"agent":"pk|quiz|dungeon","prompt":"..."}` 或 `messages` 数组。仅接受游戏站点 Origin；答题 Agent 还要求「AI 辅助答题」开启。服务端限制请求体、消息量、模型响应大小及并发数。
- `POST /www_sjsj/myt/launcher/knowledge/resolve` / `knowledge/learn`：游戏端按题目/提示先检索本地向量库；未命中时用当前模型分析；服务端正确答案回传后写入本地库。

Agent 类型：`pk`（PK 专家）、`quiz`（答题专家）、`dungeon`（高难副本专家），默认常开。「其他」Sheet 可单独测试煮酒和躲猫猫；诊断行显示本地命中/AI 回答/提交/判题/写库状态与题数进度。煮酒答题在提交后用服务端下发的正确选项学习；躲猫猫在服务端状态确认完成后保存提示词与服务器任务答案。

排查答题链路可查看 `%TEMP%\maiyatang_ai_daily.log`（主控收到请求、向量库命中/未命中、模型调用耗时/结果、学习写库确认）以及 `src/hook/dist/hook-log.txt`（游戏侧请求/回调和答题阶段）。日志只记题目 ID、请求 ID、来源、选项序号和错误摘要，不记录题目正文或 API Key。

## 验证

运行 `node tools/test-settings.js`、`node tools/test-knowledge.js` 检查设置/模型代理、本地向量检索与学习；`electron tools/test-daily-automation.js` 可验证副本全选控件、底部按钮和游戏到主控板的会话连接。
