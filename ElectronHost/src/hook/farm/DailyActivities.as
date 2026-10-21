// 日常活动状态机：副本完成后依次执行魂力品质提升、技能灵炼、煮酒答题、研习心法、
// 躲猫猫、过关斩将（普通+精英）、卧龙塔扫荡、领取奖励。
// 所有活动均为可选，失败时跳过并继续下一个活动。
// 状态: 1=魂力品质 2=技能灵炼 3=煮酒答题 4=研习心法 5=躲猫猫
//       6=过关斩将普通 7=过关斩将精英 8=卧龙塔 9=领取奖励 10=完成

private var _dailyActState:int = 0;
private var _dailyActTimer:int = -1;
private var _dailyActSince:int = 0;
private var _dailyActSub:int = 0;
private var _dailyActData:Object = {};

// 安全获取实例：模块未加载时返回null而非抛异常。
private function dailySafeInstance(name:String):*
{
    var cls:* = def(name);
    if (!cls) return null;
    return cls["getInstance"]();
}

// 安全获取item数量
private function dailyItemCount(itemId:int):int
{
    var bc:* = def("control.data.DataBackpackControl");
    if (bc)
    {
        var inst:* = bc["getInstance"]();
        if (inst && "getCountBySubType" in inst)
            return int(inst["getCountBySubType"](itemId));
    }
    return 0;
}

// 副本全部完成后调用，停止副本定时器并启动日常活动定时器。
private function dailyActStart():void
{
    if (_dailyTimer >= 0) clearInterval(_dailyTimer);
    _dailyTimer = -1;
    _dailyActState = 1;
    _dailyActSub = 0;
    _dailyActSince = getTimer();
    _dailyActData = {};
    _dailyState = "ACT";
    _dailyActTimer = setInterval(dailyActTick, 200);
    logLine("[日常活动] 副本完成，开始执行日常活动");
    hudUpdate();
}

// 200ms 轮询，根据当前状态执行对应活动。
private function dailyActTick():void
{
    if (!_dailyOn || _dailyState != "ACT") return;
    try
    {
        switch (_dailyActState)
        {
            case 1: dailyActSoulQuality(); break;
            case 2: dailyActSkillRefine(); break;
            case 3: // 煮酒答题暂时跳过（需要新版桃源村入口） logLine("[日常活动] 煮酒答题暂时跳过"); dailyActNext(); break;
            case 4: dailyActMentalMethod(); break;
            case 5: // 躲猫猫暂时跳过（战魂交互逻辑待完善） logLine("[日常活动] 躲猫猫暂时跳过"); dailyActNext(); break;
            case 6: dailyActConquer(1); break;
            case 7: dailyActConquer(2); break;
            case 8: dailyActWolongTower(); break;
            case 9: dailyActClaimRewards(); break;
            default: dailyActDone(); break;
        }
    }
    catch (err:Error)
    {
        logLine("[日常活动异常] " + err.toString() + " stack=" + err.getStackTrace());
        _dailyActState = 10;
    }
}

private function dailyActNext():void
{
    _dailyActState++;
    _dailyActSub = 0;
    _dailyActSince = getTimer();
    logLine("[日常活动] 进入状态 " + _dailyActState);
    hudUpdate();
}

// ===== 1. 魂力品质提升 =====
// 打开武魂信息面板，选择备战席中能使用品质灵丹的位置，点击品质提升。
// 子状态: 0=检查物品 1=打开面板 2=选择位置 3=点击品质提升 4=完成
private function dailyActSoulQuality():void
{
    if (_dailyActSub == 0)
    {
        try
        {
            var items:Array = [12244, 12245, 12246];
            var hasItem:Boolean = false;
            for each (var id:int in items)
            {
                if (dailyItemCount(id) > 0) { hasItem = true; break; }
            }
            if (!hasItem)
            {
                logLine("[日常活动] 无品质灵丹，跳过魂力品质提升");
                _dailyActSub = 4;
                return;
            }
            logLine("[日常活动] 有品质灵丹，开始魂力品质提升");
        }
        catch (err:Error) { logLine("[日常活动] 魂力品质检查异常: " + err.toString()); }
        _dailyActSub = 1;
    }
    else if (_dailyActSub == 1)
    {
        try
        {
            var ctrl:* = dailySafeInstance("ui.newSoulSkill.SoulSkillControl");
            if (ctrl)
            {
                try { ctrl["openPanel"](); }
                catch (e0:Error)
                {
                    try { ctrl["showPanel"](); }
                    catch (e1:Error)
                    {
                        logLine("[日常活动] 武魂信息面板打开失败");
                        _dailyActSub = 4;
                        return;
                    }
                }
                logLine("[日常活动] 武魂信息面板已打开");
            }
            else
            {
                logLine("[日常活动] 武魂信息模块不可用，跳过");
                _dailyActSub = 4;
                return;
            }
            _dailyActSub = 2;
            _dailyActSince = getTimer();
        }
        catch (err:Error) { logLine("[日常活动] 武魂信息异常: " + err.toString()); _dailyActSub = 4; }
    }
    else if (_dailyActSub == 2)
    {
        // 等待面板加载，选择备战席中能使用品质灵丹的位置
        if (getTimer() - _dailyActSince > 2000)
        {
            try
            {
                var ctrl2:* = dailySafeInstance("ui.newSoulSkill.SoulSkillControl");
                if (ctrl2)
                {
                    var panel:* = null;
                    try { panel = ctrl2["m_panel"] || ctrl2["m_soulPanel"] || ctrl2["panel"]; } catch (e2:Error) {}
                    
                    if (panel)
                    {
                        // 尝试选择备战席位置 0-3，找到能使用品质灵丹的位置
                        var selected:Boolean = false;
                        for (var pos:int = 0; pos < 4 && !selected; pos++)
                        {
                            try
                            {
                                var slot:* = (panel as DisplayObjectContainer)["fla_mcSlot" + pos] || 
                                             (panel as DisplayObjectContainer)["slot" + pos] ||
                                             (panel as DisplayObjectContainer)["f_mcSlot" + pos];
                                if (slot && slot.visible && slot.mouseEnabled)
                                {
                                    slot.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true));
                                    selected = true;
                                    _dailyActData.soulSlot = pos;
                                    logLine("[日常活动] 选择备战席位置 " + pos);
                                }
                            }
                            catch (e3:Error) {}
                        }
                        
                        if (!selected)
                        {
                            logLine("[日常活动] 未找到可用的备战席位置");
                            _dailyActSub = 4;
                            return;
                        }
                        
                        _dailyActSub = 3;
                        _dailyActSince = getTimer();
                    }
                    else
                    {
                        logLine("[日常活动] 武魂信息面板未找到");
                        _dailyActSub = 4;
                        return;
                    }
                }
                else
                {
                    logLine("[日常活动] 武魂信息模块不可用");
                    _dailyActSub = 4;
                }
            }
            catch (err:Error) { logLine("[日常活动] 选择位置异常: " + err.toString()); _dailyActSub = 4; }
        }
    }
    else if (_dailyActSub == 3)
    {
        // 等待UI刷新，点击品质提升按钮
        if (getTimer() - _dailyActSince > 500)
        {
            try
            {
                var ctrl3:* = dailySafeInstance("ui.newSoulSkill.SoulSkillControl");
                if (ctrl3)
                {
                    var panel3:* = null;
                    try { panel3 = ctrl3["m_panel"] || ctrl3["m_soulPanel"] || ctrl3["panel"]; } catch (e4:Error) {}
                    
                    if (panel3)
                    {
                        // 点击品质提升按钮
                        var btnNames:Array = ["fla_btnQuality", "btnQuality", "f_btnQuality", 
                                             "fla_btnImproveQuality", "btnImproveQuality"];
                        var clicked:Boolean = false;
                        for each (var btnName:String in btnNames)
                        {
                            try
                            {
                                var btn:* = zcFindChildByName(panel3 as DisplayObjectContainer, btnName);
                                if (btn && btn.visible && btn.mouseEnabled)
                                {
                                    btn.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true));
                                    clicked = true;
                                    logLine("[日常活动] 品质提升按钮已点击: " + btnName);
                                    break;
                                }
                            }
                            catch (e5:Error) {}
                        }
                        
                        if (!clicked)
                        {
                            // 尝试通过协议发送
                            var send:* = def("net.protocol.soul.Send");
                            if (send && "sendDoSoulImproveQuality" in send)
                            {
                                send["sendDoSoulImproveQuality"](0);
                                logLine("[日常活动] 品质提升协议已发送");
                                clicked = true;
                            }
                        }
                        
                        if (!clicked)
                        {
                            logLine("[日常活动] 未找到品质提升按钮");
                            _dailyActSub = 4;
                            return;
                        }
                        
                        _dailyActSub = 4;
                        _dailyActSince = getTimer();
                    }
                }
            }
            catch (err:Error) { logLine("[日常活动] 品质提升异常: " + err.toString()); _dailyActSub = 4; }
        }
    }
    
    if (_dailyActSub >= 4) dailyActNext();
}

// ===== 2. 技能灵炼 =====
// 检查是否有技能可灵炼，有则使用初级灵炼丹灵炼一次。
private function dailyActSkillRefine():void
{
    if (_dailyActSub == 0)
    {
        try
        {
            var ctrl:* = dailySafeInstance("ui.newSoulSkill.SoulSkillControl");
            var send:* = def("ui.newSoulSkill.EnhanceSend");
            if (ctrl && send)
            {
                var data:* = ctrl["m_skillPanelData"];
                if (data && "slot" in data && "enhanceSkillSlot" in data)
                {
                    send["requestLottery"](data["slot"], data["enhanceSkillSlot"], 1, 0);
                    logLine("[日常活动] 技能灵炼已发送");
                }
                else logLine("[日常活动] 技能灵炼数据不可用，跳过");
            }
            else logLine("[日常活动] 技能灵炼面板不可用，跳过");
        }
        catch (err:Error) { logLine("[日常活动] 技能灵炼异常: " + err.toString() + "，跳过"); }
        _dailyActSub = 1;
    }
    if (_dailyActSub >= 1) dailyActNext();
}

// ===== 3. 煮酒答题 =====
// 前往煮酒区域 → 打开答题面板 → 自动回答15题。
// 子状态: 0=前往 1=等待进入区域 2=答题中 3=完成
private function dailyActBonFire():void
{
    var bf:* = dailySafeInstance("newFunc.bonFire.BonFireControl");
    if (!bf) { logLine("[日常活动] 煮酒答题模块不可用，跳过"); dailyActNext(); return; }
    try
    {
        switch (_dailyActSub)
        {
            case 0:
                bf["goToBonFire"]();
                logLine("[日常活动] 正在前往煮酒答题区域...");
                _dailyActSub = 1;
                break;
            case 1:
                if (Boolean(bf["isInside"]))
                {
                    bf["openAnswerPanel"]();
                    logLine("[日常活动] 煮酒答题面板已打开");
                    _dailyActSub = 2;
                    _dailyActSince = getTimer();
                }
                else if (getTimer() - _dailyActSince > 30000)
                {
                    logLine("[日常活动] 等待煮酒区域超时，跳过");
                    _dailyActSub = 3;
                }
                break;
            case 2:
                var status:int = int(bf["answerStatus"]);
                if (status == 3)
                {
                    logLine("[日常活动] 煮酒答题已完成");
                    _dailyActSub = 3;
                }
                else if (status == 1)
                {
                    // 等待玩家回答 → 选中第一个选项并提交
                    var panel:* = bf["m_answerPanel"];
                    if (panel && Boolean(panel["isPopUp"]) && int(panel["select"]) < 0)
                    {
                        // 选中第一个选项 (fla_mcItem0)
                        var item0:* = (panel as DisplayObjectContainer)["fla_mcItem0"];
                        if (item0)
                        {
                            item0.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true));
                        }
                        // 点击提交按钮
                        var btnSubmit:* = zcFindChildByName(panel as DisplayObjectContainer, "fla_btnSubmit");
                        if (btnSubmit && btnSubmit.visible && btnSubmit.mouseEnabled)
                        {
                            btnSubmit.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true));
                        }
                    }
                }
                // status == 2: 等待下一题（游戏自动倒计时5秒后发送下一题）
                if (getTimer() - _dailyActSince > 180000)
                {
                    logLine("[日常活动] 煮酒答题超时(3分钟)，跳过");
                    _dailyActSub = 3;
                }
                break;
            case 3: dailyActNext(); break;
        }
    }
    catch (err:Error) { logLine("[日常活动] 煮酒答题异常: " + err.toString() + "，跳过"); _dailyActSub = 3; }
}

// ===== 4. 研习心法 =====
// 直接发送研习心法请求（频道0，1次）。
private function dailyActMentalMethod():void
{
    if (_dailyActSub == 0)
    {
        try
        {
            var send:* = def("newFunc.mentalMethod.MentalMethodSend");
            if (send && "sendLearnMentalMehtod" in send)
            {
                send["sendLearnMentalMehtod"](0, 1);
                logLine("[日常活动] 研习心法已发送");
            }
            else logLine("[日常活动] 心法研习接口不可用，跳过");
        }
        catch (err:Error) { logLine("[日常活动] 心法研习异常: " + err.toString() + "，跳过"); }
        _dailyActSub = 1;
    }
    if (_dailyActSub >= 1) dailyActNext();
}

// ===== 5. 躲猫猫 =====
// 打开躲猫猫面板，尝试通过m_movieClipArr查找战魂并交互。
// 子状态: 0=打开面板 1=等待面板加载 2=完成
private function dailyActCatchCat():void
{
    var cc:* = dailySafeInstance("control.catchCat.CatchCatModule");
    if (!cc) { logLine("[日常活动] 躲猫猫模块不可用，跳过"); dailyActNext(); return; }
    try
    {
        switch (_dailyActSub)
        {
            case 0:
                cc["openPanel"]();
                logLine("[日常活动] 躲猫猫面板已打开");
                _dailyActSub = 1;
                break;
            case 1:
                if (getTimer() - _dailyActSince > 3000)
                {
                    var panel:* = cc["m_catchCatPanel"];
                    var clicked:Boolean = false;
                    if (panel && Boolean(panel["isPopUp"]))
                    {
                        // 通过 m_movieClipArr 字典查找战魂并交互
                        var mcArr:* = panel["m_movieClipArr"];
                        if (mcArr)
                        {
                            for each (var mc:* in mcArr)
                            {
                                if (mc && mc.visible && mc.mouseEnabled)
                                {
                                    mc.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true));
                                    clicked = true;
                                    break;
                                }
                            }
                        }
                    }
                    logLine("[日常活动] 躲猫猫" + (clicked ? "已交互" : "自动战斗跳过"));
                    _dailyActSub = 2;
                }
                break;
            case 2: dailyActNext(); break;
        }
    }
    catch (err:Error) { logLine("[日常活动] 躲猫猫异常: " + err.toString() + "，跳过"); _dailyActSub = 2; }
}

// ===== 6/7. 过关斩将 =====
// 打开过关斩将面板，type=1普通 type=2精英。
// 子状态: 0=启动 1=等待战斗完成 2=完成
private function dailyActConquer(type:int):void
{
    var cc:* = dailySafeInstance("control.conquer.ConquerControl");
    if (!cc) { logLine("[日常活动] 过关斩将模块不可用，跳过"); dailyActNext(); return; }
    try
    {
        switch (_dailyActSub)
        {
            case 0:
                try
                {
                    cc["openPanel"](false, true, type);
                    logLine("[日常活动] 过关斩将" + (type == 1 ? "普通" : "精英") + "模式已启动");
                }
                catch (e0:Error)
                {
                    try { cc["openPanel"](); }
                    catch (e1:Error) { logLine("[日常活动] 过关斩将openPanel异常: " + e1.toString()); }
                }
                _dailyActSub = 1;
                break;
            case 1:
                var data:* = null;
                try { data = cc["m_data"]; } catch (e2:Error) {}
                if (data)
                {
                    var complete:Boolean = false;
                    try { complete = Boolean(data["complete"]); } catch (e3:Error) {}
                    if (complete)
                    {
                        logLine("[日常活动] 过关斩将" + (type == 1 ? "普通" : "精英") + "模式已完成");
                        _dailyActSub = 2;
                    }
                }
                else if (getTimer() - _dailyActSince > 180000)
                {
                    logLine("[日常活动] 过关斩将超时(3分钟)，跳过");
                    _dailyActSub = 2;
                }
                break;
            case 2: dailyActNext(); break;
        }
    }
    catch (err:Error) { logLine("[日常活动] 过关斩将异常: " + err.toString() + "，跳过"); _dailyActSub = 2; }
}

// ===== 8. 卧龙塔扫荡 =====
// 打开卧龙塔扫荡面板，选择前5层并点击扫荡按钮。
// 子状态: 0=打开面板 1=选择层数 2=等待点击 3=完成
private function dailyActWolongTower():void
{
    var tw:* = dailySafeInstance("ui.newTower.NewTowerControl");
    if (!tw) { logLine("[日常活动] 卧龙塔模块不可用，跳过"); dailyActNext(); return; }
    try
    {
        switch (_dailyActSub)
        {
            case 0:
                try
                {
                    tw["openClearPanel"]();
                    logLine("[日常活动] 卧龙塔扫荡面板已打开");
                }
                catch (e0:Error)
                {
                    logLine("[日常活动] 卧龙塔openClearPanel异常: " + e0.toString());
                }
                _dailyActSub = 1;
                break;
            case 1:
                if (getTimer() - _dailyActSince > 2000)
                {
                    var panel:* = null;
                    try { panel = tw["m_newTowerClearPanel"]; } catch (e1:Error) {}
                    if (panel)
                    {
                        var isPopUp:Boolean = false;
                        try { isPopUp = Boolean(panel["isPopUp"]); } catch (e2:Error) {}
                        if (isPopUp)
                        {
                            // 选择前5层 (fla_mcSelect1 ~ fla_mcSelect5)
                            var keyNum:int = 5;
                            try { keyNum = int(tw["funcData"]["keyNum"]); } catch (e3:Error) {}
                            var selectCount:int = Math.min(5, keyNum);
                            for (var i:int = 1; i <= selectCount; i++)
                            {
                                try
                                {
                                    var layer:* = (panel as DisplayObjectContainer)["fla_mcSelect" + i];
                                    if (layer && layer.mouseEnabled)
                                    {
                                        layer.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true));
                                    }
                                }
                                catch (e4:Error) {}
                            }
                            // 等待UI刷新后点击扫荡按钮
                            _dailyActData.selectAt = getTimer();
                            _dailyActData.selectCount = selectCount;
                        }
                        else
                        {
                            logLine("[日常活动] 卧龙塔面板isPopUp=false，跳过");
                            _dailyActSub = 2;
                        }
                    }
                    else
                    {
                        logLine("[日常活动] 卧龙塔m_newTowerClearPanel不存在，跳过");
                        _dailyActSub = 2;
                    }
                }
                break;
            case 2:
                // 等待层数选择完成后点击扫荡
                if (_dailyActData.selectAt && getTimer() - _dailyActData.selectAt > 500)
                {
                    var panel2:* = null;
                    try { panel2 = tw["m_newTowerClearPanel"]; } catch (e5:Error) {}
                    if (panel2)
                    {
                        var btnClear:* = null;
                        try { btnClear = zcFindChildByName(panel2 as DisplayObjectContainer, "fla_btnClear"); } catch (e6:Error) {}
                        if (btnClear && btnClear.visible && btnClear.mouseEnabled)
                        {
                            btnClear.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true));
                            logLine("[日常活动] 卧龙塔扫荡已发送，层数=" + _dailyActData.selectCount);
                        }
                        else
                        {
                            logLine("[日常活动] 卧龙塔扫荡按钮不可用（可能需要GP），跳过");
                        }
                    }
                    _dailyActSub = 3;
                }
                break;
            case 3:
                if (getTimer() - _dailyActSince > 3000) dailyActNext();
                break;
        }
    }
    catch (err:Error) { logLine("[日常活动] 卧龙塔异常: " + err.toString() + "，跳过"); _dailyActSub = 3; }
}

// ===== 9. 领取奖励 =====
// 尝试打开日常活动奖励面板并领取今日/本周奖励。
// 如果找不到面板则跳过。
private function dailyActClaimRewards():void
{
    if (_dailyActSub == 0)
    {
        // 尝试查找日常活动奖励面板 - 使用 DailySettlement.as 中的正确类名
        var panelNames:Array = [
            "ui.newReward.RewardControl",
            "ui.reward.NewItemRewardPanel",
            "ui.newReward.RewardPanel",
            "ui.function.FunctionRewardPanel",
            "ui.daily.DailyActivityPanel",
            "func.unifyTask.UnifyRecoverPanel"
        ];
        var found:* = null;
        var foundName:String = "";
        for each (var name:String in panelNames)
        {
            found = dailyPanel(name);
            if (found) { foundName = name; break; }
        }
        if (found)
        {
            _dailyActData.panel = found;
            logLine("[日常活动] 日常活动奖励面板已找到: " + foundName);
            _dailyActSub = 1;
        }
        else
        {
            logLine("[日常活动] 未找到日常活动奖励面板，跳过奖励领取");
            _dailyActSub = 2;
        }
    }
    else if (_dailyActSub == 1)
    {
        var panel2:* = _dailyActData.panel;
        if (panel2)
        {
            // 尝试点击今日奖励和本周奖励按钮
            var claimed:Boolean = false;
            var btnNames:Array = ["fla_btnTodayReward", "fla_btnWeekReward",
                "fla_btnAllReward", "fla_btnGetToday", "fla_btnGetWeek",
                "fla_btnConfirm", "f_btnYes"];
            for each (var btnName:String in btnNames)
            {
                try
                {
                    if (dailyClick(panel2, btnName)) claimed = true;
                }
                catch (e:Error) {}
            }
            if (claimed)
            {
                logLine("[日常活动] 奖励已领取");
                _dailyActSub = 2;
            }
            else if (getTimer() - _dailyActSince > 3000)
            {
                logLine("[日常活动] 未找到可领取的奖励按钮");
                _dailyActSub = 2;
            }
        }
        else _dailyActSub = 2;
    }
    if (_dailyActSub >= 2) dailyActNext();
}

// ===== 10. 完成 =====
private function dailyActDone():void
{
    if (_dailyActTimer >= 0) clearInterval(_dailyActTimer);
    _dailyActTimer = -1;
    _dailyActState = 10;
    logLine("[日常活动] 所有日常活动已完成");
    dailyStop("固定副本和日常活动计划已处理完成");
}
