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
| — | `SunCeCombat.as` | **10217 神孙策** 专属战斗控制器（见下文） |
| — | `GuanYuCombat.as` | **10501 神关羽** 专属战斗控制器 |
| — | `src/util/JChainFilter.as` | J高速连击辅助 v3（**Ctrl+F1 开关·默认关闭**；开启后按住J清CD/跳前摇/首帧结算伤害/取消攻击位移（远程·突进技除外，防人物消失），重击段换轻击动作保留伤害（盒下标≥3全认+实测出招次序第4刀起，覆盖第4/5/6下带控制普攻；四规则：id末位/原始顿帧/盒序/出招次序观察，切武魂自动重置参照），远程后摇处理（清失手锁hasMiss+顿帧上限提至1500ms），约7~13刀/秒，挂机自动暂停） |

---

## 核心模块

### 战斗核心

| 文件 | 角色 |
|------|------|
| `Hook.as` | **主入口**：F 键路由、全局开关、战斗生命周期管理 |
| `FarmFight.as` | **50ms 战斗驱动**：被 F3 调用，管理 CD/J/I 按键序列 |
| `SoulCombatRegistry.as` | **魂类注册表**：`supports(soulID)` + `factory(soulID)` |
| `SoulCombat.as` | 魂类策略基类接口 |
| `SunCeCombat.as` | 神孙策策略（详见下文） |
| `GuanYuCombat.as` | 神关羽策略 |
| `GuanYuSkillRules.as` | 神关羽技能规则 |
| `GuanYuIEnhance.as` | 无双关羽 I 常驻增强（斩杀段清CD+频率探针，I本体保留CD，无需F3） |
| `SunCeIEnhance.as` | 神孙策 I 常驻增强（进图即清CD，无需F3） |

### 扫描 / 寻路

| 文件 | 角色 |
|------|------|
| `DungeonScan.as` | 副本扫描核心 |
| `DungeonScanCache.as` | 扫描结果缓存（TTL） |
| `StarSoulDungeon.as` | 星魂副本 |
| `DailyDungeonPlan.as` | 日常本计划 + `isSupported(soulID)` |
| `DailyCombatRules.as` | 日常本战斗规则 |
| `DailyCombatControl.as` | 日常本战斗控制 |
| `DailySettlement.as` | 日常结算 |

### 支撑模块

| 文件 | 角色 |
|------|------|
| `BattleTargets.as` | 战斗目标选择 |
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
// SoulCombatRegistry.as
TYPES = {"10501": GuanYuCombat, "10217": SunCeCombat}
```

- `supports(soulID)` → 检查 soulID 是否在 `TYPES` 中
- `factory(soulID)` → 创建对应策略实例
- **未注册的魂类** → `supports()` 返回 `false` → 脚本拒绝启动

> ⚠️ **重要**：F1/F2/F3/F4 现在都检查 `supports()`，未注册的魂类无法启动脚本。

---

## SunCeCombat — 神孙策 (10217) 策略

### 战斗流程

```
入口判定 → I 技能（3 秒蓄力，连放 3 次后瞬发；I 组 CD 每拍清零、无限释放）→ CD 清屏 → J 回复（血量 <85% 或蓝量不足时）→ 循环
```

### 关键机制

| 机制 | 说明 |
|------|------|
| **入口 I 技能** | 检测到 `mapID` 变化时设置 `_entryCastPending = true`，下一个节拍直接施放 I（无需等 CD/J 空转） |
| **I 无 CD 无限释放** | `getIState` 读取前把 I 组全部技能的客户端 `coolTime` 清零（进本直接加载，常量 `SunCeCombat.CLEAR_CD`）。CD 在客户端只是 `SkillData.coolTime` 字段，唯一拦截点是 `isSkillAlowToCast`（`SkillMeActControl.as:841`）；清零后整组永远就绪，实际频率由蓄力按住时长、350ms 节拍与蓝量自然限制。若实测"有动作无伤害"（服务端独立校验 CD），把 `CLEAR_CD` 改回 `false` 重编译即可回退 |
| **I 蓄力** | 前 3 次 I 施放后等待 3 秒蓄力，第 4 次起瞬发 |
| **CD 清屏** | I 之后施放 CD，清屏后重置所有状态 |
| **J 回复** | 血量 <85% 时施放 J；或 CD 空转（连续 N 次无目标）时施放 J |
| **入口强制** | 进入新房间时，即使 CD 还在冷却，只要 I 就绪且资源足够就立即施放 I |

### I 技能常驻增强（进图直接生效，无需 F3）

**神孙策（`SunCeIEnhance.as`）**：出战 10217 且存活时，每 100ms 清零 I 键技能组（含蓄力段/效果段）的客户端 CD——I（蓄力拳）可连续释放，蓄力时长节奏不受影响。日志 `[神孙策I] 进图增强生效`。

**无双关羽（`GuanYuIEnhance.as`）**：出战 10501 且存活时，**I 本体（武圣之境）保留 10 秒 CD**，只清零 I 技能链后续段（`nextSkill` 指向的斩杀/特效段，如 216604052）的客户端 CD——领域开启期间手动连按 I 可追加斩杀段（引擎链路节流 `nextSkillCtrlTime` 内的连按会映射到链路段）。

> **领域"持续斩杀"频率结论（2026-10-22 静态排查）**：武圣之境的范围持续攻击**由服务器按自身节拍结算，客户端无法上调**。排查证据：① 客户端 50+ 个 Buff 类无一实现周期性攻击周围（仅 BuffChangeHPMPConstant 按 `interval` 改自身 HP/MP）；② 技能 act 命中测试是一次性的（`StateSkillRelease.checkHitTest` 的 `m_isHitTested` 置位后不再触发）；③ Buff 配置的 `eventList`（周期事件的天然载体）客户端完全不解析（`BuffData` 无此字段，全仓脚零引用），属服务端配置；④ 客户端唯一周期性伤害源是弹道按帧命中（`bulletHitTestNowFrame`），领域不是弹道；⑤ 伤害结果由服务端批量下发（36865 `playerAttackPlayer`/`playerAttackMonster` 带 finalHP）。探针 `[无双关羽I配置]`/`[无双关羽I状态]` 保留用于实证复核（若快照中出现自有弹道则为弹道驱动，可另行提速）。

**F3 挂机路径（`GuanYuCombat.as`，常量 `CLEAR_I_CD=false`）**：无双关羽 I 本体在挂机中同样保留 CD（`CLEAR_I_CD=false`，仅开关保留供回退/实验）。神孙策挂机路径的清 CD 见 `SunCeCombat.CLEAR_CD`。

> 机制说明：客户端 CD 只是 `SkillData.coolTime` 字段，唯一拦截点是 `isSkillAlowToCast`（`SkillMeActControl.as:841`）的 `coolTime>0` 判定；清零该字段即可无视 CD 施放。玩家→怪物伤害链路为客户端本地命中检测→上报→服务器结算（`battle-buff-context.txt` 结论 1），故客户端调度的节拍（技能链节流 / buff interval / 弹道按帧）可上调；服务器调度的节拍不可改。

### 入场检测

```actionscript
// SunCeCombat.as:78
if (me != null && _map != int(me["mapID"]) && _cd == 0 && _jCd == 0 && _jNeed == 0 && !bool(me["skillCDinUse"])) {
    _map = int(me["mapID"]);
    ...
    _entryCastPending = true;  // ← 标记：进入新房间，下次立即施放 I
    return "MAP:" + _map + " ENTRY_I";
}
```

### 入场施放

```actionscript
// SunCeCombat.as:115
if (_entryCastPending && iCastNow) {  // iCastNow = iReady && iAffordable
    _entryCastPending = false;
    _busy = _casting = false;
    _cd = _jCd = _jNeed = 0;
    castI();
    ...
    return "ENTRY_I";
}
```

---

## farm/ 目录 — 挂机脚本

### 脚本入口对照

| F 键 | 入口函数 | 启动函数 | 扫描间隔 | 目标数量 |
|------|----------|----------|----------|----------|
| F1 | `toggleCampaign()` | `startCampaign()` | 30s | 10 城 + 3 BOSS |
| F2 | `toggleTM()` | `startTM()` | 30s | 1 BOSS + 3 日常 |
| F3 | `toggleDaily()` | `startDaily()` | 30s | 1 BOSS + 10 日常 |
| F4 | `toggleXS()` | `startXS()` | 30s | 2 日常 + 1 天命兽 |

### 魂类检查模式

所有 F 键脚本在启动前检查魂类是否已注册：

```actionscript
// 示例：CampaignFarm.as
var _soulID:String = String(Hook.shared.me.SoulID);
if (!SoulCombatRegistry.supports(_soulID)) {
    Hook.uiToast("当前魂类未注册，无法启动");
    return;
}
```

运行时切换魂类也会自动停止脚本：

```actionscript
// 示例：CampaignFarm.as - zcTick()
var _soulID:String = String(Hook.shared.me.SoulID);
if (!SoulCombatRegistry.supports(_soulID)) {
    zcStop();
    Hook.uiToast("魂类已切换，自动停止");
    return;
}
```

---

## 目录结构

```
hook/
├── Hook.as                    # 主入口
├── FarmFight.as               # 50ms 战斗驱动
├── SoulCombatRegistry.as      # 魂类注册表
├── SoulCombat.as              # 策略基类
├── SunCeCombat.as             # 神孙策
├── GuanYuCombat.as            # 神关羽
├── GuanYuSkillRules.as        # 神关羽技能规则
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
2. **魂类检查**：F1/F2/F3/F4 均检查 `SoulCombatRegistry.supports()`，未注册的魂类无法启动
3. **运行时切换**：脚本运行中切换魂类会自动停止（`tick` 函数顶部检查）
4. **入口 I 技能**：神孙策进入新房间时，只要 I 就绪且资源足够就立即施放（不等待 CD/J 空转）
5. **入口检测条件**：`mapID` 变化 + CD/J 不在冷却 + 玩家未使用 CD
