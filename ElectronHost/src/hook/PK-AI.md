# F6 校场PK

## 使用

重新加载游戏页面加载新 Hook 后按 **F6** 开启，再按一次停止。长按只触发一次。

当前功能在客户端本地运行，**无需启动 Python 或 AI 服务**，使用当前出战武魂。

开启后自动循环，**不会因为一场结束而停止**，直到再次按 F6 或窗口失焦。

## 自动流程

1. 打开 PK 房间列表 `RoomControl.openAllPkRoomListPanel(1, 2)` 并 `setRoomType(2)`。
   - `CompeteChannelDataControl.ALL_COMPETE_CHANNEL[0][1] == 2`
   - `MODE_NAME[1] == "初级频道"` → **副本（房间类型）编号 2 = 1V1 初级频道**
2. `requestCreatRoom(2, "<名字>的房间", "")`（协议 28672）建房，房主入座。
3. 检查 `CompeteModule.isPKOpen` 与 `CompeteChannelDataControl.checkCanEnter/curSoulCanEnter`，
   通过后 `requestStartMatch()`（协议 28696）开始匹配；90 秒超时自动取消并重建。
4. 匹配成功 → Loading → 进入 PK 战斗。
5. 战斗结束弹出结算面板时，监听 `Global.g_LocalEvents` 的 `EVALUATE_PANEL_OPEN`，
   1.5 秒后调用 `CompeteViewControl.hideCompeteEvaluate()` 关闭，
   再过 2 秒发 `CompeteModule.requestLeave()`（协议 28711）离开竞技场；
   `staticCFG.isPkMode` 由 `g_mapID/10000 == 5` 推导，换图后自动回到大厅继续第 3 步。
   - 结算面板兜底：显示列表扫描发现 `ui.compete::CompeteEvaluatePanel` 可见超 1.5 秒也会关。
   - 卡死兜底：战斗中 20 秒无可打目标（阵亡 45 秒）主动发 28711；10 秒未换图改发
     `requestLeaveRoom`（28684），最多 6 次后停止并提示手动退出。
6. 建房 30 秒未确认会复位 `stateData.isInRoom` 后重试。

## 战斗

1. 锁定最近的存活敌方玩家，**保持同一目标直到其死亡**才重新索敌。
2. **任意角度攻击**：不再绕到敌人身后，按我与敌人的相对方位选择朝向，
   把敌人摆在 J 普攻命中矩形的中心（`distance = x + rangeX/2`，`yOffset = y + rangeY/2`），
   追进 `X_TOLERANCE/Y_TOLERANCE = 12` 内再出手；没有命中矩形配置时用 45 的默认间距。
3. 已装备技能冷却完成且基本释放条件满足时优先按技能键；多个技能轮换检查，
   蓄力技能按配置长按后松开。释放技能会重置普攻连击计数。
4. 无可用技能时连按 **J**，满 4 次后停 140ms 重新检查技能（状态栏显示 `J 普攻 n/4`）。
5. 场景加载期间、己方阵亡等待结算期间松开按键；不修改角色坐标。

## 遮罩处理

战斗/大厅循环每 700ms 扫描一次显示列表，隐藏包含“返回神将世界 / 神将世界哦”文字的
最上层显示对象（即“点击这里 返回神将世界哦！！”引导遮罩），并写入日志一条
`[一键PK] 已隐藏引导遮罩`。

## 文件与构建

- `mythkF9.as`：本地一键校场PK控制器（进频道 / 建房 / 匹配 / 战斗 / 循环）。
- `Hook.as`：F6 快捷键、统一状态栏及 F12 分类帮助（F6 归入“功能操作”，面板内不再提示 F12）。
- `dist/hook.swf`：客户端实际加载的构建产物。

从 ElectronHost 目录重新编译和验证：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File src/hook/build.ps1
node tools/test-hook.js
```
