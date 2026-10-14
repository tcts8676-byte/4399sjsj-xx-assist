# F2 一键日常

在主城、退出队伍后按 **F2** 启动；再次按 F2 停止。长按不会反复切换。Ctrl+F2 仍为天命兽功能，和日常互斥。

## 流程

1. 请求服务器副本完成次数（5376 / 5377），打开活动大厅。
2. 从当前活动大厅配置读取副本，依次挑战至账号可用上限。按 GP 身份及周末配置计算；活力型无限次数副本只挑战一次。
3. 从组队分类 3 读取试炼塔副本，只用非 GP 次数。共享次数组统一计数，不因切换副本或难度重复计算。
4. 等待评价、翻牌、确认及奖励告知弹窗处理完，再退出队伍、继续下一轮。
5. 打开日常并刷新任务列表；每次操作后重新请求服务器进度。
6. 依次领取今日、本周达到活跃度且尚未领取的奖励，检查服务器领取标记，并关闭领取弹窗。

## 日常任务处理

- 排除主要奖励为钞能力、竞技经验的任务。
- 排除煮酒盛宴、实际宝箱任务（同时兼容实体宝箱、实绩宝箱字样）。
- 已接入：副本任务、消耗活力、武魂品质材料使用、技能灵炼、武魂升级/消耗能量、神秘商人购物、可确认答案的躲猫猫。
- 神秘商人选择未购买商品中可负担、银两价格最低的一件；材料任务使用现有材料，缺少材料记录原因。
- 躲猫猫从当日 `CatchCatData.info` 读取目标。物品型使用正常采集协议，副本型只有目标能映射到真实副本时才进入；未核实的重楼/征战条件跳过。
- 煮酒答题正确选项由 9007 回包中的 `answerIndex` 提供，揭晓期数据不能用作提前答题答案；当前版本跳过。
- 运行时出现未匹配到已核实操作协议的任务，会记录完整任务 ID、描述、`goType/goParam` 并跳过，不将打开入口视为完成。

## 日志与测试

日志沿用启动器代理的落盘机制：

`ElectronHost/src/hook/dist/hook-log-<代理端口>.txt`

重点搜索：

- `[日常发现]`、`[日常次数]`：真实副本、普通/GP次数及共享组。
- `[日常阶段]`、`[日常进本]`、`[日常副本结束]`：阶段及副本进度。
- `[日常奖励]`、`[日常奖励弹窗]`、`[日常领奖成功]`：翻牌、关闭、领取确认。
- `[日常任务配置]`、`[日常任务结果]`：任务描述、路由与服务器进度。
- `[日常请求]`、`[日常回包]`、`[日常弹窗]`、`[日常异常]`：请求/响应、提示及异常。
- `[日常汇总]`：所有任务结果及副本失败原因。

副本进场等待上限 30 秒，战斗上限 10 分钟，结算上限 90 秒，退出等待上限 20 秒。进本失败或未检测到奖励时不重复该副本；死亡退出；卡在奖励/退出流程时停止并记录位置。操作后未完成的任务不会在日志中标记为成功。

实机测试时先核对 `[日常次数]` 与活动大厅、组队界面一致，尤其确认试炼塔 GP 部分已扣除。出现异常请提供出问题副本/任务名称和该实例完整日志。

## 源码依据

源仓库 `E:/labubu/game/sj-source`：

- `main/scripts/scripts/func/sportGameThird/ui/SportGameActivityPanel.as`：活动大厅入口和当前活动列表。
- `main/scripts/scripts/func/sportGameThird/data/SportGameActivityConfigData.as`：开放日期过滤及副本映射。
- `main/scripts/scripts/newFunc/teamHall/TeamHallControl.as`：组队分类（3=试炼塔）。
- `main/scripts/scripts/control/room/RoomControl.as`：进入条件、GP次数显示及进本请求。
- `sj_include/scripts/scripts/data/Adventure/AdventureModel.as`：普通、GP、周末、共享次数上限。
- `main/scripts/scripts/net/protocol/pass/CallbackReceiver.as`：服务器副本完成次数。
- `main/scripts/scripts/ui/achieve/PanelActivity.as`、`sj_include/scripts/scripts/data/medal/MedalModel.as`：任务进度及今日/本周领奖数据。
- `main/scripts/scripts/control/catchCat/CatchCatData.as`、`main/scripts/scripts/net/protocol/catchCat/Send.as`：躲猫猫目标及接取、采集、领奖。
- `main/scripts/scripts/newFunc/bonFire/BonFireCallback.as`：答题正确选项回包。

构建使用同目录 `build.ps1` 中的 Flex SDK 配置；产物为 `dist/hook.swf`。编译和代理集成检查不等于服务器实机验证。
