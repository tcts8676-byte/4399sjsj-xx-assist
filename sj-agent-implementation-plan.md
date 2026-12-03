# 最终方案实现计划：分层 LLM + 本地执行 + RL 战斗策略

> 目标场景：sj 游戏（Flash 客户端 + 自研二进制 TCP FlSocket littleEndian + 服务器权威），单机/多账号组队副本 + PvP。
> 前提条件：已能读取全部内存与协议数据（攻击包、攻击位置、角色技能、角色属性、怪物回包等）；已产出武魂知识库 `wuhun_kb.json`（`武魂知识库.md`）。
> 纯实现计划文档，不含代码。

---

## 0. 目标与范围

**目标**：让模型（agent）在**不破坏实时性、不爆 token** 的前提下，**高层理解局势并驱动游戏打架 + PvP**，单账号可用、多账号可协同。

**非目标**：
- 不在毫秒级控制回路里直接调用云端 LLM。
- 不每秒固定上传两次全量内存。

**核心思想（三层）**：

```
L3  LLM 战略层（慢，事件驱动，秒级）      —— 选目标/选武魂/定战术/多账号协同/处理意外/一次性写技能
L2  本地执行器（快，毫秒级，不调 LLM）    —— 规则/行为树 + RL 战斗策略（瞄准/走位/出手/反应）
L1  状态抽取 + 事件总线 + 动作注入         —— 内存/协议 -> compact 状态；向客户端注入动作
```

**RL 的位置**：L2 执行器有三种可互换实现——
**(a) 纯规则/行为树（先跑通，作兜底）→ (b) 模仿学习预训练 + RL 微调（冲上限）→ (c) 规则兜底 + RL + LLM 战略混合（最终态）**。
RL **只训练战斗执行**，不替代 L3 战略。

---

## 1. 技术选型

| 层 | 选型 | 备注 |
|---|---|---|
| 状态抽取 | 自写 `state_extractor` | 输出 compact JSON；静态数据只发一次 |
| 事件总线 | **ZeroMQ** / **Redis Streams**（小项目可纯内存 + asyncio） | L1→L2→L3 解耦、异步 |
| 动作注入 | 复用已验证的协议构造 / 内存写 / 输入模拟 | 确定性执行；**不破坏服务器权威与协议校验** |
| L2 规则执行器 | 自写 **行为树** + **动作掩码** | 先跑通、作 RL 兜底 fallback |
| RL 框架 | **Stable-Baselines3**（PPO/SAC）；**CleanRL**；**Sample Factory / Ray RLlib**；**SBX / LeanRL** | 单机起步用 SB3 |
| 多智能体/PvP/多账号 | **PettingZoo** + SB3；自博弈 self-play；CTDE | 共享策略 + 可选通信 |
| 环境标准 | **Gymnasium** `Env` | 把游戏封成 env |
| 离线/模仿 | **imitation**（BC/GAIL）；**CORL**（offline RL） | 历史数据预训练 |
| 推理部署 | **ONNX Runtime**；SB3 `export_onnx` | 脱离 Python，本地毫秒推理 |
| L3 编排 | **LangGraph**（状态图+循环+checkpoint）/ 轻量自写状态机 | 慢速规划层，非热路径 |
| L3 模型 | 本地 **Ollama / vLLM / llama.cpp** + 云端强模型 | function calling + JSON schema + prompt caching |
| 知识库 | `wuhun_kb.json` + `武魂知识库.md` | 静态，塞 system/缓存，不占每帧 token |
| 监控/调参 | **TensorBoard / Weights&Biases / Optuna / RL Baselines3 Zoo** | 实验可复现 |

---

## 2. 数据与接口契约（先定死，再写代码）

### 2.1 L1 输出：compact 决策状态（不是原始包）

原始内存/攻击包全收，但**对外只发一小撮字段**；**静态属性/技能定义只在会话开始发一次**；变化时才重发 delta。

```json
{
  "t": 1732,
  "self":  { "hp":0.62,"mp":0.4,"pos":[12,5],"facing":1,
             "cd":{"s1":0,"s2":0.4,"s3":3.1},"state":"normal",
             "stuff":[],"wuhun":["飓风","金刚"] },
  "target":{ "id":91,"hp":0.18,"pos":[14,6],"team":2,"casting":"skill_x","dist":2.1 },
  "enemies":[ {"id":91,"hp":0.18,"pos":[14,6],"dist":2.1,"threat":0.9},
              {"id":73,"hp":0.55,"pos":[10,9],"dist":4.8,"threat":0.3} ],
  "threats":[ {"type":"incoming","skill":"skill_x","eta_ms":220,"from":91} ],
  "ally":   [ ],
  "changed":["target.hp","self.mp"]
}
```

原则：短键、数值量化（hp→0~1）、排序、截断、只在变化时重发；**武魂/技能静态定义不每帧重传**；enemies 按威胁排序并 cap。

### 2.2 动作空间（L2 执行；RL 也用它）

先做**离散宏动作 + 动作掩码**（非法/冷却中 mask 掉）。例：

```
noop | move_to(x,y) | move_dir(dx,dy) | attack(target_id) | use_skill(id, target_or_pos)
dodge(dir) | interrupt(target_id) | retreat() | switch_target(id) | follow_ally(id)
```

L3 输出**高层子目标**而非每帧微操，例 `set_strategy`, `set_target`, `set_wuhun_loadout`, `coordinate_team`。

> 追求 RL 上限时可用 `MultiDiscrete` / 混合（连续移动向量 + 离散技能）或 **hierarchical RL**（高层子目标 + 低层执行）。

### 2.3 L3 function calling（structured output，限定枚举，禁自由文本动作）

工具：`move_to`、`attack`、`use_skill`、`dodge`、`interrupt`、`retreat`、`noop`、
`set_target`、`set_strategy`、`set_wuhun_loadout`、`coordinate_team`。

### 2.4 奖励（RL）

- 主：伤害输出 +、伤害承受 −、**击杀 +**、**阵亡 −**、**胜/负** terminal（最大权重）。
- shaping：血量/蓝量效率、接近目标、保持安全距离、不浪费技能（CD 空放）、打断成功、保命、多账号协同（团队伤害/救援）。
- 惩罚：无效动作（被 mask 仍发）、超时、自伤。

> 先稀疏（胜负+击杀）+ 少量 shaping，避免被 shaping 带偏；用 reward shaping + **课程学习**（PvE→弱敌→强敌→PvP→多账号）。

---

## 3. 分阶段实施计划

### Phase 0 — 前置与合规（先做，避免白做）

- **合规确认**：自动战斗 + **PvP 打真人** 是否违反该游戏 TOS / 反作弊；**建议在自己私服/单机/PvE 验证**，再评估真人 PvP。技术可行 ≠ 规则允许。
- 准备 **私服 / 可重置环境** 供高频训练与采样（别在真服狂刷）。
- 确认**动作注入**通路（协议构造 / 内存写 / 输入模拟）可靠，且不破坏服务器权威与协议校验。
- 确认**奖励可读**（伤害/击杀/血量/胜负能从内存/协议取到）。
- **验收**：能读状态、能发一个动作、能读到一次奖励信号。

### Phase 1 — L1 状态抽取 + 事件总线 + 动作注入

- 写 `state_extractor`：从内存/协议抽 §2.1 schema；静态数据一次性；**异步、不阻塞**。
- 事件总线（ZeroMQ / Redis Streams / 内存）；**只发变化 + 关键事件**（目标死/被控/掉血阈值/敌人开大/战斗起止）。
- `action_sink`：把 L2 离散动作翻译成你的协议/输入；做**安全 clamp** + **watchdog**。
- **验收**：稳定输出 compact 状态流 + 注入动作；延迟可测；无丢包爆炸。

### Phase 2 — L2 baseline 规则/行为树执行器（先跑通，作 RL 兜底）

- 规则：瞄准最近/最高威胁、技能 CD 就绪就放、低血撤退、被控规避、打断敌方读条、基本 PvP 对策。
- **动作掩码**；不依赖 LLM；毫秒级。
- **验收**：**纯本地、0 token** 能自动打 PvE；有基本 PvP 基线；给后续 RL 当 fallback 和**模仿学习数据源**。

### Phase 3 — 数据采集 + 记录 + 指标

- 录 **replay**：每步 `(obs, action, reward, next_obs, done, info)`；从**规则 bot** 和**人类操作**都采。
- 指标：胜率、场均伤害、存活、技能利用率、动作延迟、token 用量、失败类型。
- **验收**：可复现数据集 + 评测脚本。

### Phase 4 — 封装 Gymnasium 环境（RL 地基）

- `SjCombatEnv(gym.Env)`：`reset/step/render`；`observation_space`（Dict/Box，归一化，可选帧堆叠 k 帧历史或 LSTM）；`action_space`；`action_masks()`；`info`。
- **并行采样**（VecEnv / `AsyncVectorEnv` / Sample Factory）；私服多实例；seed 可复现。
- **验收**：SB3 `check_env` 通过，跑通随机策略收集。

### Phase 5 — RL 强化学习（重点，见 §4）

模仿预训练 → PPO 微调 → 评测 → 自博弈/多智能体 → 导出 ONNX。

### Phase 6 — 部署 RL 执行器（本地毫秒推理 + 兜底）

- 导出 **ONNX**；`onnxruntime` 本地推理，脱离训练环境。
- 三层兜底：**RL 输出 + 规则 fallback + 动作掩码 + 安全 clamp + watchdog（异常退安全动作）**。
- **验收**：在线推理毫秒级、稳定、可一键人工接管/暂停。

### Phase 7 — L3 LLM 战略层（接在 L2 之上）

- **事件驱动**触发，不 2Hz；只给 compact 摘要；function calling；**prompt caching**；静态武魂 KB 缓存。
- **本地小模型 + 云端强模型分级**。
- LangGraph/状态机编排；**checkpoint**；错误重试；fallback（LLM 超时→沿用上一条指令/退规则）。
- **多账号协同**：L3 总指挥分配目标/武魂/站位；多 agent（每号一个执行器 + 共享战略）。
- **验收**：LLM 慢一拍不卡死；本地执行器不阻塞；token 大幅下降。

### Phase 8 — 整体联调 + 性能/token 优化 + 监控 + 回归

- 压测延迟/吞吐；token 预算；A/B（规则 vs RL vs RL+LLM）；回归测试；日志可追溯；**可人工随时 pause/override**。

---

## 4. RL 强化学习方案（详细）

### 4.1 环境 `SjCombatEnv`

- **reset**：重置到标准战斗开局（私服可脚本化重置）。
- **step(action)**：注入动作 → 推进若干 tick → 读状态 → 算 reward → 判 `terminated/truncated`（一方死/胜负/超时）→ `(obs, reward, terminated, truncated, info)`。
- **观测 `obs`**：归一化向量或 Dict（§2.1 子集 + 冷却 + 状态 + 位置/距离 + 威胁 + 目标 + ally）；**帧堆叠 k=3~4** 或 **RecurrentPPO(LSTM)** 处理时序；**action_masks**。
- **动作**：§2.2；离散宏动作 + 掩码（先离散稳；要上限再混合/分层）。
- **奖励**：§2.4。
- **并行**：多实例采样；私服多房间。

### 4.2 算法选择

| 场景 | 推荐 | 说明 |
|---|---|---|
| 默认起步 | **PPO**（SB3） | on-policy、稳、支持离散+连续+VecEnv+掩码，超参不敏感 |
| 连续动作为主 | **SAC / TD3** | 连续移动/瞄准 |
| 样本效率 | **RecurrentPPO / QRDQN / C51** | 部分可观测 / 分布式价值 |
| PvP / 多账号 | **PettingZoo + self-play**；共享策略；可选通信 | 对手=自己历史版本；联赛(league)训练 |
| 有历史数据 | **模仿 BC 预训练 + RL 微调**；**offline RL(CORL)** | 冷启动快，降低探索风险 |
| 分层 | **hierarchical RL** | L3/LLM 给子目标，低层执行 |

### 4.3 训练流水线（建议顺序）

```
(1) 数据采集        规则bot + 人类 replay -> 数据集
(2) 模仿预训练 BC   让策略先学会"基本会打"（冷启动）
(3) PPO 微调        在 env 上在线 RL 提升上限
(4) 课程学习        PvE弱敌 -> PvE强敌 -> PvP -> 多账号协同；难度递增
(5) 自博弈 self-play PvP：对手=自己的历史checkpoint；联赛防过拟合
(6) 多智能体        PettingZoo；共享策略；多账号协同
(7) 评测/回归       固定评测集；胜率/伤害/存活；与规则bot & 人类对比
(8) 导出部署        ONNX；本地推理；规则fallback；上线A/B
```

### 4.4 关键工程细节

- **奖励稀疏**：先胜负+击杀，少 shaping；记录 reward 曲线；归一化/裁剪 reward。
- **探索**：熵正则、随机初始、课程；防过拟合对手（联赛 + 对手随机化 + 域随机化）。
- **动作掩码**：屏蔽冷却/非法动作，加速收敛、避免无效输出。
- **可复现**：seed、固定评测环境、checkpoint、W&B/TensorBoard、Optuna 调参（RL Baselines3 Zoo 现成）。
- **安全上线**：掩码 + clamp + watchdog + fallback + 限速 + **人工可随时接管/暂停**；**不让 RL 绕过服务器权威/协议校验**。
- **评估指标**：对规则bot胜率、对人胜率（小样本仅参考）、场均伤害、存活时长、技能利用率、动作延迟、**推理毫秒**。

### 4.5 RL + 规则 + LLM 混合（最终态）

- **规则**：安全兜底、非法过滤、紧急反应（被控/将死）。
- **RL 执行器**：毫秒级战斗微操（L2）。
- **LLM 战略**：高层目标/战术/武魂/多账号协同（L3），给 RL 设**子目标 + 策略开关**（如 `focus_fire`、`kite`、`retreat_at_hp<0.2`），RL reward 可加“遵循战略”项。

> 已在协议层 + 全量内存，比纯像素方案（Cradle）干净；**RL 训练数据来自能读到的真实状态/奖励**。

---

## 5. 多账号组队副本 + PvP 扩展

- **单账号执行器先稳定**，再扩多账号。
- **PettingZoo 多智能体**：每号一个 agent；共享/独立策略；**CTDE**（训练时全局信息、执行时局部）。
- **L3 LLM 总指挥**：分配目标/武魂出战/站位/焦点火力；多 agent 通信。
- **武魂出战**：用 `wuhun_kb.json` + 局势，LLM 决策每号带哪些武魂（攻击向/防御向/橙优先），或训一个“出战配置”策略。
- **PvP**：自博弈 + 对手建模 + 读对手技能/冷却；防过拟合。

---

## 6. 性能与 token 优化（落地清单）

- **事件驱动 + delta**，**不固定 2Hz 全量**。
- compact schema、短键、量化、排序、cap 列表；**静态数据只发一次/缓存**。
- **异步 + 双缓冲 + 三线程（抽取/决策/执行）**；LLM 算时用旧指令继续跑。
- **本地小模型快循环 + 大模型战略**；**prompt caching**；**batch 合并**；**限速**。
- RL **ONNX 本地推理**；规则兜底；不阻塞热路径。

---

## 7. 建议目录结构（在 `sj-source/` 下新目录）

```
sj_agent/
  l1_extract/      state_extractor.py  event_bus.py  schema.py
  l1_act/          action_sink.py      protocol_builder.py
  l2_exec/         rule_policy.py      behavior_tree.py  safety.py
  rl/              env_sj_combat.py    reward.py       obs.py       action.py
                   train_bc.py         train_ppo.py    selfplay.py  eval.py  export_onnx.py
                   models/  checkpoints/
  l3_planner/      orchestrator.py     tools.py(function schema)  prompts.py  memory.py
  kb/              wuhun_kb.json       武魂知识库.md
  data/            replay/  datasets/  logs/
  configs/         env.yaml  reward.yaml  train.yaml
```

---

## 8. 里程碑（建议）

| 周次 | 交付 | 验收 |
|---|---|---|
| W0 | 合规确认 + 私服 + 动作/奖励通路 | 读状态/发动作/读奖励 |
| W1 | L1 抽取 + 总线 + 动作注入 | 稳定 compact 流 |
| W2 | 规则 L2 自动战斗 + PvP 基线 | 纯本地跑通 |
| W3 | 采集 replay + 指标 + Gymnasium env | check_env 通过 |
| W4 | BC 预训练 + PPO 跑通 + 第一个 RL | 胜率超规则基线 |
| W5 | 课程 + self-play + 多智能体 | PvP/多账号提升 |
| W6 | ONNX 部署 + 兜底 + 安全 | 毫秒推理、可接管 |
| W7 | L3 LLM 战略 + 多账号协同 + 武魂出战 | 降 token、不卡、整体胜率↑ |
| W8 | 联调 + 性能/token + 监控 + 回归 | 达标交付 |

---

## 9. 风险与缓解

| 风险 | 缓解 |
|---|---|
| LLM 延迟/成本 | 移出热路径；本地小模型；caching；事件驱动；降频 |
| RL 不收敛/被 shaping 带偏 | 简单 reward 起步；课程；自博弈联赛；评测集；保留规则兜底 |
| 服务器权威/反作弊 | 不破坏协议校验；动作限速；**不做越权注入**；私服训练 |
| PvP 打真人合规 | **确认 TOS**；先私服/PvE；人工可暂停 |
| 实时不稳 | 异步；watchdog；clamp；fallback；不阻塞 |
| token 爆炸 | compact+delta+mask+cache+静态一次 |

---

## 10. 立即可开工的最小闭环（MVP）

1. `state_extractor` 输出 §2.1 compact 状态（1 个战斗场景）。
2. `action_sink` 支持 `noop/move/attack/use_skill`。
3. 规则 L2 跑通**自动打一只怪**。
4. 封 `SjCombatEnv`，`SB3.PPO` 在该 env 上**训出胜率超规则基线**。
5. 加 L3 LLM **一次性设目标/战术**（事件驱动），本地执行不阻塞。

跑通这 5 步，整套“分层 LLM + 本地执行 + RL”就闭环；再按 §3 扩多账号 / PvP。

---

## 11. 合规提示（短）

自动战斗 + **PvP 打真人**，不少在线游戏的服务条款会禁止（botting / cheating），对其他玩家也不公平。技术可行 ≠ 规则允许。建议先在**自己私服 / 单机 / 纯 PvE** 验证；做对抗真人 PvP 前确认该游戏 TOS 和反作弊。这不影响上述技术方案本身。
