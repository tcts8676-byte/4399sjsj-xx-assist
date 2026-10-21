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
入口判定 → I 技能（3 秒蓄力，连放 3 次后瞬发）→ CD 清屏 → J 回复（血量 <85% 或 CD 空转时）→ 循环
```

### 关键机制

| 机制 | 说明 |
|------|------|
| **入口 I 技能** | 检测到 `mapID` 变化时设置 `_entryCastPending = true`，下一个节拍直接施放 I（无需等 CD/J 空转） |
| **I 蓄力** | 前 3 次 I 施放后等待 3 秒蓄力，第 4 次起瞬发 |
| **CD 清屏** | I 之后施放 CD，清屏后重置所有状态 |
| **J 回复** | 血量 <85% 时施放 J；或 CD 空转（连续 N 次无目标）时施放 J |
| **入口强制** | 进入新房间时，即使 CD 还在冷却，只要 I 就绪且资源足够就立即施放 I |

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
