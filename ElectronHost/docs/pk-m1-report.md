# M1 实施报告（可观测 / 可评测 / 可回放）

> 分支：`pk/261203-M1`　日期：2026-12-03
> 依据：`pk-agent-development-plan.md` 的 M1（W1~W4）

## 1. 完成情况

| 任务 | 内容 | 状态 | 证据 |
|---|---|---|---|
| W1-1 回放录制 | 每 100ms 记录紧凑观测 + 动作 + 意图，50 行一批走 IPC；结算写元数据 | ✅ | `src/pk-replay.js`、`src/pk-agent-bridge.js`、`src/main.js` |
| W1-2 归档与清理 | `index.jsonl` 摘要；默认保留 30 天 / 500MB；目录不可写回退用户数据；文件名清洗 | ✅ | `pk-replay.js` `prune/status`，`tools/test-pk-replay.js` |
| W1-3 回放统计 | 胜率、场均输出/承伤、时长、闪避、指令及时率/过期率、延迟、token、对位分布 | ✅ | `tools/pk-replay-stats.js` |
| W1-4 可复现 | 按 `matchKey` 派生种子（`brain.setSeed`）；回放动作可回放校验 | ✅（见偏差 1） | `src/pk-brain.js` `makeRandom/setSeed` |
| W1-5 紧凑观测 v1 | 约 283B（目标 <400B）；字段/单位/网格/弹道规则固定 | ✅ | `src/pk-obs.js`、`docs/pk-obs-schema-v1.md`、`tools/test-pk-obs.js` |
| W2-1 掩码规范 | 移动/J/KJ/技能 1~6 判定与原因码 | ✅ | `docs/pk-mask-spec.md` |
| W2-2 JS 实现 | 桥在注入前校验，越权降级为等待并计数；执行器保留独立校验 | ✅ | `src/pk-mask.js`、`src/pk-agent-bridge.js` |
| W2-3 Python 镜像 | BC/RL 用同构掩码 | ✅ | `tools/pk_mask.py` |
| W2-4 一致性 | 8 组真实规则大脑场景 + JS/Python 逐位比对 | ✅ | `tools/test-pk-mask.js` |
| W3-1 评测 CLI | `stats` / `policy`（动作合规率、分布、意图覆盖、观测体积） | ✅（见偏差 2） | `tools/pk-eval.js` |
| W3-2 指标口径 | 定义与来源 | ✅ | `docs/pk-metrics.md` |
| W3-3 对手回放 | 回放动作合法性/分布评测 | ✅（见偏差 2） | `pk-eval.js policy` |
| W3-4 基线报告 | 模板与门槛 | ⏳ 待真服 20 局 | `docs/pk-baseline.md` |
| W4-1 配置项 | `pk.commander`/`pk.replay`/`pk.policyMode`，默认值与非法值回退；保存其他设置不覆盖 | ✅ | `src/settings-store.js`、`tools/test-settings.js` |
| W4-2 自适应频率 | 实测延迟 EMA 分档；连续过期降档；配置可强制 | ✅ | `src/pk-agent-bridge.js` |
| W4-3 事件触发 | 敌方开大 / 掉血 ≥15% / 敌方残血 / 被控，受最小间隔限制 | ✅ | 同上 |
| W4-4 延迟实测 | 现有 probe 可直接用，结果填入基线表 | ✅ | `tools/probe-pk-command.js` |

## 2. 与计划的偏差（已实现，含义不同）

1. **W1-4 确定性重放**：回放只存紧凑观测（不存原始观测），因此不做“从观测重算大脑动作”。
   实现为：每场按 `matchKey` 派生随机种子保证规则抖动可复现；回放动作本身用于回放与合规校验。
   若后续需要逐拍重算，可在 P1 增加“原始观测采样”开关。
2. **W3-3 对手回放**：M1 的评测是“回放动作合规率/分布/意图覆盖”，不是“用对手回放打对抗”。
   胜负对比依赖动力学模拟（P1-2 方案 C），计划里已标注。

## 3. 验收测试（全部通过）

| 命令 | 结果 |
|---|---|
| `node tools/test-pk-obs.js` | compact 283B、features 40 维、字段/网格/弹道断言通过 |
| `node tools/test-pk-mask.js` | 8 组大脑场景 100% 落在掩码内；JS/Python 逐位一致 |
| `node tools/test-pk-replay.js` | 900 行 = 221KB（<500KB）；索引/统计/读取/清洗/清理/异常输入通过 |
| `node tools/test-pk-tools.js` | stats/verify/policy 三个 CLI 通过；篡改动作能被查出 |
| `node tools/test-pk-brain.js` | 原有用例 + 回放批次/结算元数据/自适应/事件触发通过 |
| `node tools/test-settings.js` | PK 默认值、非法值回退、保存不覆盖通过 |
| `node tools/test-knowledge.js` / `test-daily-agent-bridge.js` / `test-hook.js` | 回归通过 |
| `electron tools/test-pk-brain-flash.js` | 20 拍同步往返 15ms，动作正确 |
| `npm run test:pk` | 一键跑完上面 5 个 PK 离线用例 |

## 4. 怎么用

```powershell
# 一次性回归
npm run test:pk

# 打完 20 局后看汇总（胜率/伤害/指令及时率/token）
node tools/pk-replay-stats.js

# 校验回放里的动作是否都合法
node tools/pk-replay-stats.js --verify

# 看某一场
node tools/pk-replay-stats.js --match <matchKey>

# 单场动作分布与合规率
node tools/pk-eval.js policy --file data/pk-replay/<日期>/<matchKey>.jsonl

# 实测模型延迟（会真实计费）
node tools/probe-pk-command.js 20
```

配置在 `settings.json` 的 `pk` 段（设置页暂未暴露）：

```json
"pk": {
  "commander": { "enabled": true, "rateMode": "auto", "eventMinIntervalMs": 250 },
  "replay": { "enabled": true },
  "policyMode": "rule"
}
```

## 5. 变更文件

- 新增：`src/pk-obs.js`、`src/pk-mask.js`、`src/pk-replay.js`、`tools/test-pk-obs.js`、
  `tools/test-pk-mask.js`、`tools/test-pk-replay.js`、`tools/test-pk-tools.js`、
  `tools/pk-replay-stats.js`、`tools/pk-eval.js`、`docs/pk-obs-schema-v1.md`、
  `docs/pk-mask-spec.md`、`docs/pk-metrics.md`、`docs/pk-baseline.md`、`maiyatang-ai/pk_mask.py`
- 修改：`src/pk-brain.js`（种子）、`src/pk-agent-bridge.js`（回放/掩码/自适应/事件）、
  `src/game-session-bridge.js`（下发 PK 配置）、`src/settings-store.js`（pk 配置）、
  `src/main.js`（回放 IPC/清理）、`src/game-preload.js`（回放通道）、`package.json`（`test:pk`）、
  `README.md`、`.gitignore`

## 6. 未完成 / 下一步

- **基线实测**：需要你用当前版本跑 20 局真服，然后 `node tools/pk-replay-stats.js` 填 `docs/pk-baseline.md`。
  这是 G1 决策门的输入：及时率 >80%、过期率 <10%、费用 ≤0.1 元/局，达标才进入 M2（BC + 模拟环境）。
- 设置页 UI 暂未暴露 PK 配置；需要时再加。
- 回放只存紧凑观测；P1 需要训练原始特征时再评估采样开关。
