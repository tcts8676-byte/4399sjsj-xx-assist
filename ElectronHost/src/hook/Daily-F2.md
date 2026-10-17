# 日常副本：F3 离线规则 / Ctrl+F3 活动大厅 · 试炼塔

在主城、退出队伍后按 **F3** 启动离线规则刷日常，再次按 F3 停止；长按不会反复切换。F2 为天命兽功能，和 F3 副本功能互斥。F12 查看分类帮助。

按 **Ctrl+F3** 启动活动大厅 / 试炼塔副本流程，同样用 Ctrl+F3 停止；战斗由本地 Python 策略辅助。F3 与 Ctrl+F3 互斥，切换时先停掉原模式并松开按键。

**F9 手动采集**：登录后默认关闭，不启动采集定时器。按 F9 开始记录手动刷图和任务操作，再按 F9 停止；重新打开窗口仍默认关闭。开启后战斗每250ms采集结构化状态及真实键盘动作，主城记录任务进度和控件点击，经本地TCP `/observe` 存入 `E:/labubu/game/maiyatang-ai/demonstrations.sqlite3`。运行本 Hook 的自动功能时暂停采集，只有本窗口先前手动开启过 F9 且尚未关闭时才会恢复。停止后仅继续发送已经采集的待保存记录，不显示顶部学习状态条。当前任务点击只留档，尚未接入任务执行策略。使用与训练说明见 `maiyatang-ai/README.md`。

## 范围与次数

范围与创建队伍界面（`SelectPassPanel`）一致，按 `SelectPassRender` 每行 3 个、从 1 开始编号定位；来自 `AdventureModel.getTeamListByType`（顺序即界面显示顺序）：

- 组队分类 4（活动）：全部副本。
- 组队分类 6（其他）：仅灵武秘境。
- 组队分类 3（试炼塔）：第 **1、2、3、5** 项（兵贵神速、秣马厉兵、剑冢、堕落树妖），前三个只用非 GP 次数，堕落树妖不限难度。
- 分类名与序号、每项 id/名称写入 `[日常扫描]` 日志，便于和界面逐项对照。

扫描结果在一次登录内缓存（令牌取 `adventureList` 引用），同次登录不重复扫描；再次启动只复用缓存并重置已用次数。客户端重新加载配置后引用变化会自动重新扫描。

次数上限按 `countList` 或共享 `limitGroup` 计算：基础次数 +（假期时的额外次数）+（GP 身份且非 nonGP 副本时的 GP 额外次数）。共享次数组按 `passIdArr` 汇总已用次数，同组副本共用额度。

所有筛选到的副本都把**战斗次数全部打完**（不再对单个副本设置“只打一次”），明确指定的无限次副本也打完一次上限后结束。

## 战斗追怪

### Ctrl+F3 本地 Python 策略

启动器自动启动或复用本地Python服务，也可在 `E:/labubu/game/maiyatang-ai` 独立运行 `python server.py`。AS 约每200ms将客户端的武魂、资源、技能、怪物、当前位置周围碰撞网格及敌方弹道经持久TCP `127.0.0.1:8767` 的 `/act` 路由发送，不使用图像识别。Python 选择战术并进行局部绕障碍/威胁判断；同向移动续租，换向/到期按帧松键。切图、停止及死亡会取消请求和释放按键。服务不可用时回退以下原战斗逻辑。

首次无训练权重时使用启发式基线；本地标注与训练命令见 `maiyatang-ai/README.md`。`[本地AI] heuristic` / `numpy-mlp` 可区分实际使用的策略来源。接入和编译成功不代表已经通过实战生存率验证。

### 目标识别（两种模式共用）

目标来自游戏真实的 `HitTestCampManage` 阵营地图：敌对阵营（含玩家形态敌人）加中立可破坏物，不再只读 `g_monsterList`。这修正了兵贵神速、秣马厉兵里刷不到怪的问题。

选择逻辑是最近存活敌人优先；当网格路径被堵住或障碍在路线上时，改为攻击那个可破坏物。障碍与地图格子同格，用 `MapGridControl.checkCanMove` 判定。

### 原战斗逻辑（Ctrl+F3 回退路径）

Ctrl+F3 每次战斗 tick 选择最近的存活敌人，距离超过 180 或纵向偏差超过 70 时主动追怪，技能冷却期间也会接近远处目标；进入攻击范围后复用 F2 的技能蓄力、冷却走位和传送门移动逻辑。I 技能冷却中近距离使用普攻，卡住时用攻击键脱困，蓄力时不触发脱困。28724 推送的门优先前往；扫描门有怪时先清怪，并过滤隐藏门。

Ctrl+F3 只复用 F2 的副本内战斗逻辑（追怪、蓄力施法、走位、传送门移动、AI 开始）。不引入 F2 的能量检查、活力果、武魂升级等维护逻辑。脚本停止后立即关闭统一状态栏。

### F3 离线规则执行

目标识别与过图、攻击打法都复用 F2：怪用 `tmNearestMonster()`（阵营地图），攻击走 `tmSkillTick()`，过图走 `tmMoveTowardPortal()`。服务端 28724 推门立刻前往；主动扫描到的门等清完怪再走，不打怪时不会乱跑。

技能读真实 `SkillData.coolTime` 与 `consumeType`/`consumeMP`，进范围判定用 `SkillHitTestControl.skillHitTest`，按命中链逐条试算。

- 按住时间：蓄力技能（type 4）持 `hitDelay + 120ms`；带 `isKeepDelayBuff` 的技能长按到引擎状态结束；type 10 持 `prepareTime + hitDelay + 120ms`；其余短按 130ms。
- 技能冷却或资源不足时按 F2 的 J 普攻贴近，再按 `g_shootList` 敌方弹道方向侧移避让。
- 位置卡住 1.5 秒按攻击键脱困（不用跳跃），蓄力中不触发。
- 障碍不打普通攻击，用 I 技能打掉。

### 传送门

服务端 28724 推送的门优先通行；主动扫描到的门遇到怪时先清怪，避免反复扫同一个门。45 秒未切图则清除该门重新扫描。传送门模式只在无目标或走 28724 门时进入。

## 副本筛选

范围是白名单，不是排除列表：只打上面「范围与次数」里列出的副本，其它活动大厅和试炼塔副本一律不进入，不做名称排除匹配。

无次数限制（仅消耗活力）的副本仍加入列表，但 `dailyQuota` 不给它们次数上限，完成后立即结束本轮，不会无限循环。每次进本前会再核对一次等级、时间、GP、活力和客户端进入条件，不满足就跳过并记录原因。

## 日志与测试

日志沿用启动器代理的落盘机制：

`ElectronHost/src/hook/dist/hook-log-<代理端口>.txt`

重点搜索：

- `[日常发现]`、`[日常次数]`：真实副本、类型、普通/GP次数及共享组，以及是否只打一次。
- `[日常阶段]`、`[日常进本]`、`[日常副本结束]`：阶段及副本进度。
- `[日常追怪]`：目标识别、追怪/攻击/走位/传送门模式。
- `[离线日常]`：F3 的状态、目标、距离、传送门与清门日志。
- `[日常I技能]`：F3 的技能释放、保持时长、避让与脱困。
- `[目标扫描]`：阵营地图读取失败。
- `[日常奖励]`、`[日常奖励弹窗]`：副本翻牌及奖励告知弹窗关闭。
- `[日常请求]`、`[日常回包]`、`[日常弹窗]`、`[日常异常]`：请求/响应、提示及异常。
- `[日常汇总]`：副本失败原因。

副本进场等待上限 30 秒，战斗上限 10 分钟，结算上限 90 秒，退出等待上限 20 秒。死亡不复活，退出并跳过当前副本；超时和异常记录在汇总。日志沿用原有 `[日常...]` 前缀。

实机测试时先核对 `[日常次数]` 与活动大厅、组队界面一致，尤其确认前三试炼塔未消耗 GP 额外次数。出现异常请提供出问题副本名称和该实例完整日志。

## 源码依据

源仓库 `E:/labubu/game/sj-source`：

- `sj_include/scripts/scripts/data/Adventure/AdventureModel.as`：组队分类列表、普通、GP、周末、共享次数上限。
- `main/scripts/scripts/control/room/RoomControl.as`：进入条件、GP次数显示及进本请求。
- `sj_include/scripts/scripts/data/passData/LimitGroupData.as`：共享次数组的 maxCnt、gpExtra、holidayExtra、passIdArr。
- `main/scripts/scripts/control/skill/HitTestCampManage.as`：敌对/中立阵营地图，目标与命中共用。
- `main/scripts/scripts/control/skill/SkillHitTestControl.as`：`skillHitTest` 命中判定。
- `main/scripts/scripts/control/skill/SkillActControl.as`：type → act 分派（蓄力、循环、延迟）。
- `sj_include/scripts/scripts/data/skill/SkillData.as`：`coolTime`、`consumeType`、`hitTestMethod`、`hitDelay`、`prepareTime`、`isKeepDelayBuff`、`accumulateSkillAuto`。
- `main/scripts/scripts/control/KeyControl.as`：真实按键状态与 `gAttack_2Code`。
- `main/scripts/scripts/control/player/me/KeyMoveMeControl.as`、`control.map.MapGridControl.as`：转向与格子移动判定。
- `main/scripts/scripts/net/protocol/pass/CallbackReceiver.as`：服务器副本完成次数。

构建使用同目录 `build.ps1` 中的 Flex SDK 配置；产物为 `dist/hook.swf`。编译和代理集成检查不等于服务器实机验证。
