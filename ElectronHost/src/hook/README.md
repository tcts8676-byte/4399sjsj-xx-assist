# hook/ — Flash 游戏战斗与挂机脚本目录

> 本文件为 AI 助手提供的索引说明，避免重复扫描源码。  
> 所有 `.as` 文件均为 **Flex/AS3 编译型脚本**，由 Flash 客户端加载，**不参与** Electron/Node 构建流程。

---

## 快速索引（按 F 键 → 脚本）

| 快捷键 | 脚本文件 | 说明 |
|--------|----------|------|
| **F1** | `farm/CampaignFarm.as` | 城池征战（10 城 + 3 种 BOSS 轮换，每 30s 扫描） |
| **F2** | `farm/TianMingFarm.as` | 天命兽（BOSS + 3 种日常本，每 30s 扫描） |
| **F3** | `farm/DailyFarm.as` | 日常本挂机（BOSS 本 + 10 种日常本，50ms 战斗驱动） |
| **F4** | `farm/TianMingFarm.as` | 星魂石（2 种日常本 + 天命兽，每 30s 扫描） |
| **F5** | `mythkF5.as` | 神话卡战斗（独立模块） |
| **F9** | `mythkF9.as` | 神话卡战斗（独立模块） |
| — | `farm/AIBattle.as` | AI 自动战斗（被 F3 内部调用） |
| — | `SunCeCombat.as` | **10217 神孙策** 变体战斗控制器（统一引擎 + I 蓄力，见下文） |
| — | `GuanYuCombat.as` | **统一攻击引擎**（任意武魂共用：I 就绪即放 + I 空档期 J 追打） |
| — | `src/util/JChainFilter.as` | J高速连击辅助 v3（**Ctrl+F1 开关·默认关闭**；开启后按住J清CD/跳前摇/首帧结算伤害/取消攻击位移（远程·突进技除外，防人物消失），重击段换轻击动作保留伤害（盒下标≥3全认+实测出招次序第4刀起，覆盖第4/5/6下带控制普攻；四规则：id末位/原始顿帧/盒序/出招次序观察，切武魂自动重置参照），远程后摇处理（清失手锁hasMiss+顿帧上限提至1500ms），约7~13刀/秒；**F1/F2/F3/F4运行期间自动开启**（技能空档期经虚拟按住追打J，见下节），采集/AI托管时自动暂停；新增 `setVirtualHold` 虚拟按住API） |
| — | `src/hook/JChainBridge.as` | F1-F4战斗策略↔J连段静态桥（`hold(true/false)`虚拟按住，甩技能/走门/停止前必须释放） |

---

## 核心模块

### 战斗核心

| 文件 | 角色 |
|------|------|
| `Hook.as` | **主入口**：F 键路由、全局开关、战斗生命周期管理 |
| `FarmFight.as` | **50ms 战斗驱动**：被 F3 调用，管理 CD/J/I 按键序列 |
| `SoulCombatRegistry.as` | **魂类注册表**：`supports()` 恒 true（2026-10-23 放开所有武魂限制）+ `create()` 按魂分流 |
| `SoulCombat.as` | 魂类策略基类接口 |
| `SunCeCombat.as` | 神孙策变体策略（详见下文） |
| `GuanYuCombat.as` | 统一攻击引擎（任意武魂共用） |
| `GuanYuSkillRules.as` | 神关羽技能规则（死代码，夹具单元测试保留） |
| ~~`GuanYuIEnhance.as`~~ | 已删除（2026-10-23 用户要求撤销无双关羽 I 频率/常驻增强；`Hook.as` 接线与探针全部移除） |
| ~~`SunCeIEnhance.as`~~ | 已删除（2026-10-23 用户要求移除神孙策 I 常驻无CD） |

### 扫描 / 寻路

| 文件 | 角色 |
|------|------|
| `DungeonScan.as` | 副本扫描核心 |
| `DungeonScanCache.as` | 扫描结果缓存（TTL） |
| `StarSoulDungeon.as` | 星魂副本 |
| `DailyDungeonPlan.as` | 日常本计划 + `BLOCKED_PASSES=[182522]` F3黑名单与 `isBlocked(passId)`（2026-10-23 放开副本限制后唯一保留的排除项，神孙策4本跳过已删） |
| `DailyCombatRules.as` | 日常本战斗规则 |
| `DailyCombatControl.as` | 日常本战斗控制 |
| `DailySettlement.as` | 日常结算 |

### 支撑模块

| 文件 | 角色 |
|------|------|
| `BattleTargets.as` | 战斗目标选择 |
| `FlyingTrapDodge.as` | **整屏飞行陷阱逃逸**（F1-F4 共用，2026-10-23）：只躲"在飞(speedX/speedY≠0)且判定带跨度≥0.8屏宽(768px)/高(432px)"的敌方击倒弹；逃逸超时记放弃名单+冷却，状态串"躲避陷阱/飞行道具"，日志前缀 `[陷阱逃逸]`；站桩挪位整套已删除 |
| `FrameRateControl.as` | 帧率控制（避免检测） |
| `HeartProtocolObserver.as` | 心跳协议观测 |
| `LocalBattleLink.as` | 本地战斗链接 |
| `farm/BootLoader.as` | 引导加载器 |
| `farm/HudPanel.as` | 悬浮面板 UI |
| `farm/ManualCapture.as` | 手动截屏 |
| `farm/ProtoBridge.as` | 协议桥 |
| `farm/Support.as` | 公共支撑 |
| `farm/FriendshipTree.as` | 友谊树 |

---

## SoulCombatRegistry — 魂类注册

```actionscript
// SoulCombatRegistry.as（2026-10-23 放开所有武魂限制）
supports(soulID) 恒返回 true
create(soulID, resolve, log) = soulID==10217 ? new SunCeCombat : new GuanYuCombat
```

- **任意出战武魂**都执行统一攻击逻辑（I 就绪即按 I，空档期追着锁定目标高频 J）；神孙策在此基础上仅多"前3次 I 蓄力"。

---

## F1-F4 统一攻击逻辑（2026-10-23 用户口径）

四个挂机脚本运行期间各自自动开启 Ctrl+F1 的 J 连段能力，并由战斗策略（`GuanYuCombat` 主引擎 / `SunCeCombat` 神孙策变体）驱动统一攻击流程。

### 统一流程（两策略一致）

```
held状态机(蓄力/SunCe按键验证) → 整屏陷阱逃逸(FlyingTrapDodge) → I就绪(target门控) →
传送门(serverPortal匹配||无目标，立即走，不等I CD) → 无目标等待 → J阶段(hold+approach/goTo)
```

- **I 就绪即按 I**：CD=0、蓝够且有屏内目标立即按 `gAttack_2Code`；空房不甩 I（不把领域丢在空房间）。
- **I 空档期高频 J**：`JChainBridge.hold(true)` 追着锁定/最近目标高频 J 连击（60-140ms/刀），**无距离门槛**；被障碍物挡住同样用 J（`blockedOnRoute` 优先锁定挡路者）；Boss 优先锁 `MonBossType=1` 的最近 Boss。
- **出手保护窗 `J_CAST_SUPPRESS_MS=900ms`**：I 出手后 900ms 内不按 J——连发的 J 按键会 `killSkillAct` 顶掉技能动作，也会清掉 `curSkillID` 的 CD/读条。
- **L 技能已从引擎删除**（GuanYu/SunCe 均不放 L/U）；每拍先 `hold(false)`，所有提前返回分支保持释放，只有 J 阶段重新 `hold(true)`；`reset()/suspend()` 一律 `clear()`。

### J连段自动开（F1/F2/F3/F4 一致）

| 环节 | 实现 |
|------|------|
| **自动开启** | F1=`_zcJChainAuto`（`toggleCampaign`）、F2/F4=`_tmJChainAuto`（`toggleTM`）、F3=`_jChainAuto`（`toggleDaily`）：启动时若 J连段未开则自动 `toggleEnabled()` |
| **恢复原状** | `zcStop`/`tmStop`/`dailyStop` 及内联停止分支：`if (_xxxJChainAuto && _jChain && _jChain.isEnabled) _jChain.toggleEnabled()`（仅我们开的才关）+ `JChainBridge.clear()` 兜底 |
| **暂停放行** | `Hook.jChainPaused()` 只剩 采集/PK/AI托管——F1/F2/F3/F4 运行均不再暂停 J连段 |
| **虚拟按住** | `JChainFilter.setVirtualHold(on)`：等同玩家物理按住攻击键（不写 `_phys`，物理键手感不受影响） |
| **静态桥** | `JChainBridge.hold(on)` / `clear()` / `holding`：战斗策略经它驱动 J连段（Hook 启动时注入 `filter`），状态变化才写 filter |
| **Boss优先** | `BattleTargets.nearestBoss(targets)`：视野内有 `MonBossType=1` 的 Boss 时两策略都锁定最近 Boss，I 与 J 追打都围着它打 |

### 陷阱逃逸规则（`FlyingTrapDodge`，F1-F4 共用）

- 只躲**同时满足**两个口径的敌方击倒弹（`hurtAction ∈ {8,9,12}`）：①**在飞**（`speedX/speedY ≠ 0`）；②**整屏体量**（判定带跨度 `|rangeX|` 或 `|rangeY|`（圆形按 `rangeR*2`）≥ 0.8 屏宽 768px / 屏高 432px）。
- 原地落点/静态陷阱、小型弹一律**不躲**；站桩挪位（`STANDSTILL_MS/STEP_MS/STEP_FAIL_MAX/_sawTrap/_step*`）已整套删除。
- 危险矩形并入 180ms 剩余弹道预判 + 34px 边距；逃逸点取最近且不被墙挡的边；1500ms 逃不出去记入放弃名单（本图内不再尝试）+ 3000ms 冷却，打 `[陷阱逃逸] 逃逸超时放弃` 日志。
- GuanYu 用 `goTo` 走位、SunCe 用 `moveToPortal` 走位；I-cast 前先闪避，状态串"躲避陷阱/飞行道具"。

### 状态串

- GuanYu：`J连段追打 目标=… J高频连击中` / `追进目标=… 追进中`；SunCe：`追打目标=… J连段中 CD(ms)=… I累计=…`；I 就绪即按：`I就绪即放 技能=…`。
- 自动开启日志：`[F1城池] ... J连段已随F1自动开启` 等；`[J连段] 已开启（Ctrl+F1）` 为开关时的同一条日志。

---

## SunCeCombat — 神孙策 (10217) 策略

### 战斗流程

```
held状态机(蓄力/吞键验证) → 整屏陷阱逃逸 → I就绪(组CD=0、蓝够、有屏内目标) →
传送门(serverPortal匹配||无目标，立即走) → 无目标等待 → I空档期J追打(hold+approach)
```

### 关键机制

| 机制 | 说明 |
|------|------|
| **I 蓄力** | 前 3 次 I 施放按住 3 秒蓄力（`CHARGE_THRESHOLD=3`），之后瞬发；被游戏吞键（`VERIFY_MS=80` 后 `coolTime` 仍为 0）立即松开重按，蓄力计数回退 |
| **I 自然 CD** | `CLEAR_CD=false`：`getIState` 不清零 I 组 `coolTime`，按自然客户端 CD 走（唯一拦截点 `isSkillAlowToCast`，`SkillMeActControl.as:841`）。如需恢复无CD，把常量改 `true` 重编译 |
| **I 目标门控** | 与统一逻辑一致：空房不甩 I，有屏内目标才释放 |
| **传送门不等 I CD** | 2026-10-23：服务器推开的门或无目标时立即走门，不再有"等CD传送"分支 |
| **J 追打** | I 空档期（CD中/蓝量不足）`hold(true)` 追着锁定目标高频 J；蓄力期间不移动、不走门、不用 J 打断 |

### I 技能常驻增强（已全部撤销）

> **三项 I 改动均已撤销（2026-10-23 用户要求）**：
> 1. **神孙策常驻无CD**：`SunCeIEnhance.as` 及其 `Hook.as` 接线已删除。
> 2. **神孙策 F3 无CD**：`SunCeCombat.CLEAR_CD` 改回 `false`，F3 走自然 CD。
> 3. **无双关羽 I 常驻增强**：`GuanYuIEnhance.as` 连同 `Hook.as` 三处接线（字段/实例化/tick）与全部探针（`[无双关羽I配置]`/`[无双关羽I状态]`/`[无双关羽I]`）一并删除；此前的残影频率/驱动实验也已撤回，代码库中不再有该模块。
>
> **另（2026-10-23 用户要求"除FPS外的常驻修改全部删除"）：常驻技能探测器 `SkillProbe.as` 整模块删除**——它在每次进图/换武魂时用 `castSkillFromServer` 主动释放武圣之境 I（"即使当前武魂不是关羽也挂 buff"的可行性实验），是"无双关羽进图后自动释放 I 技能"的真正根因（不依赖 F3、空房也放），连同所有 `[技能探测]` dump 日志一并移除。Hook 启动后除 **FPS 自动设 60（F10 循环 30/60/120/180）** 外不再有任何主动修改游戏的行为；快捷键/挂机脚本只在按键启动后才工作。

**无双关羽进图不再自动甩 I**（2026-10-23 用户反馈修复）：`GuanYuCombat` 的 I 释放加了屏内目标门槛——空房进图直接走门/等待（状态"前往下一关"/"等待怪物或下一关传送门"），不把武圣之境领域丢在空房间里；有怪（含 Boss）时仍按自然 CD 续放 I（F3 核心输出手段，早于昨天即有）。

> **领域残影频率：改动已全部撤回（2026-10-23）**——曾实现实验性的"残影弹续命 + `bulletHitTestNow` 直击"提速，用户要求撤回，相关代码（`REALM_HURT_UP`/`PULSE_MS` 等）已从模块移除，本模块不再干预弹道。机制结论存档（日后如需重做可直接取用）：
> - **残影载体**：领域释放后客户端无技能 act/无技能链（21660405 `nextSkill` 为空、斩杀段 216604052 不在客户端任何技能表），持续攻击载体是**领域残影弹道**（`sendPlayerID==我` 的活弹道，快照可见 `自有弹道=12,14…`）；每段命中由客户端时钟驱动，上报走 `sendPlayerID==我` 通道（`SkillActControl.onBulletHitTest:171`）→ 伤害客户端结算。弹道模板改不得（`getShootSkillData` 返回 `clone()`，缓存恒为原值，`DataSkillControl:1037/1016`）。
> - **`m_hitTimes` 段数配额**：总段数在弹道构造时定死 `lifecycle/hitSpace`（`SkillActBullet:49`），每命中一次 `--`，打满即不再命中（`:189-196`）——**改小 `hitSpace` 只会提前打完配额**（实测 1-2 秒后哑火）。
> - **绕配额直击点**：`SkillHitTestControl.bulletHitTestNow(弹道)`（`:173`）公开、无冷却、不查 `m_hitTimes`，命中+`sendBulletHitTestNowMsg` 上报一条龙（`:261`）——可将残影频率改为任意我方节拍。

**F3 挂机路径**：I 本体在挂机中走自然客户端 CD（2026-10-23 撤销无CD后两条路径一致；`CLEAR_I_CD` 常量已随统一引擎重构删除）。

> 机制说明：客户端 CD 只是 `SkillData.coolTime` 字段，唯一拦截点是 `isSkillAlowToCast`（`SkillMeActControl.as:841`）的 `coolTime>0` 判定；清零该字段即可无视 CD 施放。玩家→怪物伤害链路为客户端本地命中检测→上报→服务器结算（`battle-buff-context.txt` 结论 1），故客户端调度的节拍（技能链节流 / buff interval / 弹道按帧）可上调；服务器调度的节拍不可改。

---

## farm/ 目录 — 挂机脚本

### 脚本入口对照

| F 键 | 入口函数 | 启动函数 | 扫描间隔 | 目标数量 |
|------|----------|----------|----------|----------|
| F1 | `toggleCampaign()` | `startCampaign()` | 30s | 10 城 + 3 BOSS |
| F2 | `toggleTM()` | `startTM()` | 30s | 1 BOSS + 3 日常 |
| F3 | `toggleDaily()` | `startDaily()` | 30s | 1 BOSS + 10 日常 |
| F4 | `toggleXS()` | `startXS()` | 30s | 2 日常 + 1 天命兽 |

### 武魂检查（2026-10-23 已放开）

所有 F 键脚本**不再检查/限制出战武魂**：`SoulCombatRegistry.supports()` 恒 true，任意武魂都执行统一攻击逻辑（神孙策仅多蓄力特性）；运行中切换武魂也不再自动停止脚本。副本限制仅 F3 保留 `DailyDungeonPlan.BLOCKED_PASSES=[182522]` 黑名单。

J 连段随脚本自动开启/恢复（F1=`_zcJChainAuto`、F2/F4=`_tmJChainAuto`、F3=`_jChainAuto`，详见上文"F1-F4 统一攻击逻辑"）。

---

## 目录结构

```
hook/
├── Hook.as                    # 主入口
├── FarmFight.as               # 50ms 战斗驱动
├── SoulCombatRegistry.as      # 魂类注册表（supports恒true/create分流）
├── SoulCombat.as              # 策略基类
├── SunCeCombat.as             # 神孙策（统一引擎变体）
├── GuanYuCombat.as            # 统一攻击引擎
├── GuanYuSkillRules.as        # 神关羽技能规则（死代码，夹具测试保留）
├── FlyingTrapDodge.as         # 整屏飞行陷阱逃逸（F1-F4共用）
├── JChainBridge.as            # 战斗策略↔J连段静态桥
├── DailyDungeonPlan.as        # 日常本计划
├── DailyCombatRules.as        # 日常本规则
├── DailyCombatControl.as      # 日常本控制
├── DailySettlement.as         # 日常结算
├── DungeonScan.as             # 副本扫描
├── DungeonScanCache.as        # 扫描缓存
├── StarSoulDungeon.as         # 星魂副本
├── BattleTargets.as           # 战斗目标
├── FrameRateControl.as        # 帧率控制
├── HeartProtocolObserver.as   # 心跳观测
├── LocalBattleLink.as         # 本地链接
├── mythkF5.as                 # F5 神话卡
├── mythkF9.as                 # F9 神话卡
├── COMBAT.md                  # 战斗策略文档
├── README.md                  # ← 本文件
└── farm/
    ├── CampaignFarm.as        # F1 城池征战
    ├── TianMingFarm.as        # F2/F4 天命兽/星魂石
    ├── DailyFarm.as           # F3 日常本
    ├── DailySettlement.as     # 日常结算
    ├── AIBattle.as            # AI 自动战斗
    ├── BootLoader.as          # 引导加载
    ├── HudPanel.as            # 悬浮面板
    ├── ManualCapture.as       # 手动截屏
    ├── ProtoBridge.as         # 协议桥
    ├── Support.as             # 公共支撑
    └── FriendshipTree.as      # 友谊树
```

---

## 重要约定

1. **所有 AS 文件不参与构建**：`package.json` 中 `build` 仅包含 `npm install`、`npm run backend`、`npm run client`，不涉及 hook 目录
2. **魂类放开**：F1/F2/F3/F4 不再检查/限制武魂（2026-10-23），任意武魂走统一攻击逻辑；神孙策仅多 I 蓄力
3. **副本限制**：仅 F3 有 `DailyDungeonPlan.BLOCKED_PASSES=[182522]` 黑名单；F1/F2/F4 无副本限制
4. **I 目标门控**：空房不甩 I（进图直接走门/等待）；有屏内目标时按自然 CD 续放
