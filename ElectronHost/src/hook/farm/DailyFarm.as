        // F3 编排：赠心 → 检查武魂（10501/10217） → 固定本 → 创建队伍"活动"分类动态本。
        // 所有武魂战斗策略统一由 FarmFight / SoulCombatRegistry 选择。
        // 神孙策分支跳过 280032 副本。
        private var _dailyOn:Boolean = false;
        private var _dailyState:String = "OFF";
        private var _dailyTimer:int = -1;
        private var _dailySince:int = 0;
        private var _dailyAccount:int = 0;
        private var _dailyPassIndex:int = 0;
        private var _dailyPassId:int = 0;
        private var _dailyCompleted:int = 0;
        private var _dailyRuns:Object = {};
        private var _dailyBeforeUsed:int = 0;
        private var _dailyBeforeRemaining:int = 0;
        private var _dailyJobs:Array = [];
        private var _dailyJob:Object;
        private var _dailyBudget:Object = {};
        private var _dailyPlanBuilt:Boolean = false;
        private var _dailyOwnDungeon:Boolean = false;
        private var _dailyEnterSent:Boolean = false;
        private var _dailyResult:int = -1;
        private var _dailyPortal:int = -1;
        private var _dailyPortalMap:int = -1;
        private var _dailyHooks:Object = {};
        private var _dailyReplies:Object = {};
        private var _dailyQuotaAt:int = 0;
        private var _dailyLogAt:int = 0;
        private var _dailySoulID:int = 0;                       // 本轮 F3 的出战武魂
        private var _dailyCombat:FarmFight;
        private var _jChainAuto:Boolean = false;                // F3自动开启过J连段（结束时恢复原状态）

        private function toggleDaily():void
        {
            if (_dailyOn) { dailyStop("用户按 F3 停止"); return; }
            if (dailyInFight() || zcIsInRoom())
            { logLine("[F3] 请先退出队伍/副本后再启动"); return; }
            var gd:* = def("data.GameData");
            if (!gd || !gd["me"]) return;
            _dailyAccount = int(gd["me"]["id"]);
            _dailyOn = true; _dailyPassIndex = 0; _dailyPassId = 0;
            _dailyCompleted = 0; _dailyRuns = {}; _dailyReplies = {};
            _dailyJobs = []; _dailyJob = null; _dailyBudget = {}; _dailyPlanBuilt = false;
            _dailyOwnDungeon = false;
            _dailySoulID = int(gd["me"]["soulID"]);
            // F3运行期间自动开启J连段（Ctrl+F1同款能力）：战斗策略在Boss技能CD期
            // 虚拟按住J追打；F3结束时恢复用户原开关状态（我们开的才关）。
            if (_jChain && !_jChain.isEnabled) { _jChain.toggleEnabled(); _jChainAuto = true; }
            logLine("[F3启动] 版本=soul-combat-v6 出战武魂=" + _dailySoulID
                + "；先赠心，再由统一武魂策略执行固定本+动态活动"
                + (_jChainAuto ? "；J连段已随F3自动开启" : ""));
            startGiftHearts();
        }

        private function dailyStop(reason:String):void
        {
            _dailyOn = false;
            JChainBridge.clear();                     // 兜底释放J补刀虚拟按住
            if (_jChainAuto && _jChain && _jChain.isEnabled) _jChain.toggleEnabled();
            _jChainAuto = false;
            if (_dailyTimer >= 0) clearInterval(_dailyTimer);
            _dailyTimer = -1;
            if (_dailyActTimer >= 0) clearInterval(_dailyActTimer);
            _dailyActTimer = -1;
            if (_dailyCombat) _dailyCombat.reset();
            heartCleanup(reason);
            dailyReleaseDungeonHooks();
            if (_dailyOwnDungeon)
            {
                try
                {
                    if (dailyInFight()) tmLeave();
                    if (zcIsInRoom()) dailyInstance("control.room.RoomControl")["requestLeaveRoom"]();
                }
                catch (exitError:Error) { logLine("[F3退出异常] " + exitError.toString()); }
            }
            _dailyOwnDungeon = false;
            _dailyState = "OFF";
            logLine("[F3结束] " + reason + "；成功挂心=" + _heartCompleted
                + "；完成副本=" + _dailyCompleted + "；分项=" + HeartProtocolObserver.format(_dailyRuns));
            hudUpdate();
        }

        private function dailyAfterHearts():void
        {
            if (!_dailyOn) return;
            var gd:* = def("data.GameData");
            if (!gd || !gd["me"] || int(gd["me"]["id"]) != _dailyAccount)
            { dailyStop("赠心后账号已变化"); return; }
            _dailySoulID = int(gd["me"]["soulID"]);
            try
            {
                logLine("[F3武魂检查] soul=" + _dailySoulID + "；使用统一武魂战斗策略");
                _dailyCombat = farm();
                _dailyCombat.reset();
                for each (var pid:int in [5377,5387,5451,28724,793]) dailyDungeonHook(pid);
                _dailyTimer = setInterval(dailyDungeonTick, 100);
                dailyRefreshQuota("D_CHECK");
            }
            catch (err:Error) { dailyStop("副本初始化失败：" + err.toString()); }
        }

        private function dailySetState(state:String):void
        {
            if (state != "D_FIGHT" && _dailyCombat) _dailyCombat.reset();
            logLine("[F3副本阶段] " + _dailyState + " → " + state + " 副本=" + _dailyPassId);
            _dailyState = state; _dailySince = getTimer(); _dailyLogAt = _dailySince;
            hudUpdate();
        }

        private function dailyRefreshQuota(state:String):void
        {
            delete _dailyReplies[5377];
            dailySetState(state);
            dailyRequestQuota();
        }

        private function dailyRequestQuota():void
        {
            _dailyQuotaAt = getTimer();
            def("net.protocol.pass.Send")["getPassList"]();
            logLine("[F3次数请求] getPassList，等待5377刷新服务器累计次数");
        }

        private function dailyBuildPlan():void
        {
            var model:* = dailyInstance("data.Adventure.AdventureModel");
            var activities:Array = DungeonScan.activityJobs(model, dailyInstance("ui.adventure.AdventureMapContorl"),
                dailyInstance("func.sportGameThird.data.SportGameActivityConfigData")["m_notAdventureIdMap"], logLine);
            _dailyJobs = DailyDungeonPlan.jobs(model, activities);
            _dailyPlanBuilt = true;
            var names:Array = [];
            for each (var job:Object in _dailyJobs) names.push(job.id + "/" + job.passId + ":" + job.name);
            logLine("[F3副本计划] 固定5项+当前活动，共=" + _dailyJobs.length + "；" + names.join(" | "));
        }

        private function dailyQuota(job:Object):Object
        {
            return DailyDungeonPlan.quota(def("data.GameData"), dailyInstance("data.Adventure.AdventureModel"),
                dailyInstance("control.room.RoomControl"), job, int(_dailyRuns[job.id]));
        }

        private function dailyChooseDungeon():void
        {
            while (_dailyPassIndex < _dailyJobs.length)
            {
                _dailyJob = _dailyJobs[_dailyPassIndex];
                _dailyPassId = int(_dailyJob.id);
                // 黑名单副本（182522，2026-10-23 放开副本限制后F3唯一保留的排除项）。
                if (DailyDungeonPlan.isBlocked(_dailyPassId))
                { logLine("[F3副本跳过] " + _dailyPassId + " 黑名单副本（F3永久排除）"); _dailyPassIndex++; continue; }
                var quota:Object = dailyQuota(_dailyJob);
                if (!quota)
                { logLine("[F3副本跳过] " + _dailyPassId + " 当前版本/账号缺少副本配置"); _dailyPassIndex++; continue; }
                _dailyJob.passId = int(quota.passId);
                logLine("[F3副本次数] entry=" + _dailyPassId + " pass=" + quota.passId + " 来源=" + _dailyJob.source
                    + " 共享组=" + quota.group + " 限次=" + quota.limited
                    + " 已用=" + quota.used + " 游戏上限=" + quota.total
                    + " 游戏剩余=" + quota.serverRemaining + " 本流程剩余=" + quota.remaining);
                if (int(quota.remaining) <= 0)
                {
                    logLine("[F3副本跳过] " + _dailyPassId + (_dailyPassId == 700003
                        ? " 当天已有消耗或剩余额度不足完整4次，无需重复刷" : " 剩余次数为0"));
                    _dailyPassIndex++; continue;
                }
                if (_dailyBudget[_dailyPassId] == null) _dailyBudget[_dailyPassId] = int(quota.remaining);
                if (int(_dailyRuns[_dailyPassId]) >= int(_dailyBudget[_dailyPassId]))
                    throw new Error("次数未同步或已跨日，停止重复挑战：" + _dailyPassId);
                if (enterDailyDungeon(_dailyPassId, quota)) return;
                _dailyPassIndex++;
            }
            dailyActStart();
        }

        // 统一进本入口：校验原生资格 → 建房 → 等待原生进本，必要时从自己的房间发开始。
        private function enterDailyDungeon(passId:int, quota:Object):Boolean
        {
            var rc:* = dailyInstance("control.room.RoomControl");
            if (dailyInFight() || zcIsInRoom()) throw new Error("进入副本前仍在其他房间/副本");
            var ad:* = dailyInstance("data.Adventure.AdventureModel")["getDataById"](passId);
            if (!DungeonScan.visibleActivity(ad, dailyInstance("ui.adventure.AdventureMapContorl"),
                dailyInstance("func.sportGameThird.data.SportGameActivityConfigData")["m_notAdventureIdMap"]))
            { logLine("[F3副本跳过] " + passId + " 日期未开放或原生列表隐藏"); return false; }
            // 魂力解放可能把 SoulModel.curShowSoul 指向备选武魂（没带天命兽），
            // checkCanEnter 用 getCurSoulId() 判断 → 先还原为出战槽再校验，避免误跳过
            SoulSelectionFix.restore(def, logLine);
            if (!rc["checkTime"](passId) || !rc["checkLevelEnough"](passId, true)
                || !rc["checkGPEnough"](passId) || !rc["checkCanEnter"](passId))
            { logLine("[F3副本跳过] " + passId + " 原生等级/时间/GP/武魂资格不满足"); return false; }
            var me:* = def("data.GameData")["me"];
            if (ad && int(ad["vit"]) > int(me["nowVit"]))
            { logLine("[F3副本跳过] " + passId + " 活力不足"); return false; }
            _dailyBeforeUsed = int(quota.used);
            _dailyBeforeRemaining = int(quota.serverRemaining);
            _dailyEnterSent = false; _dailyResult = -1;
            _dailyPortal = -1; _dailyPortalMap = -1;
            _dailySawReward = false; _dailyCardAt = 0; _dailyEvalTried = false; _dailyQuietAt = 0;
            delete _dailyReplies[5387]; delete _dailyReplies[5451];
            _dailyOwnDungeon = true;
            tmUncheckStory();
            dailySetState("D_ENTER");
            logLine("[F3进入副本] id=" + passId + " 已用=" + quota.used + " 剩余=" + quota.remaining);
            rc["requestAccessToOnePass"](passId);
            return true;
        }

        private function dailyDungeonTick():void
        {
            if (!_dailyOn) return;
            try
            {
                var now:int = getTimer();
                var gd:* = def("data.GameData");
                var me:* = gd ? gd["me"] : null;
                if (!me || int(me["id"]) != _dailyAccount) { dailyStop("账号已切换或离线"); return; }
                if (now - _dailyLogAt > 5000)
                {
                    _dailyLogAt = now;
                    logLine("[F3副本心跳] state=" + _dailyState + " id=" + _dailyPassId + " map=" + me["mapID"]
                        + " HP=" + me["HP"] + " room=" + zcIsInRoom() + " fight=" + dailyInFight()
                        + " result=" + _dailyResult + " 战斗=" + (_dailyCombat ? _dailyCombat.status : "-"));
                }
                switch (_dailyState)
                {
                    case "D_CHECK":
                        if (!_dailyReplies[5377])
                        { if (now - _dailySince > 20000) dailyStop("刷新副本次数超时"); return; }
                        if (!_dailyPlanBuilt) dailyBuildPlan();
                        dailyChooseDungeon(); break;
                    case "D_ENTER":
                        if (dailyInFight()) { dailySetState("D_FIGHT"); return; }
                        if (!_dailyEnterSent && zcIsInRoom() && now - _dailySince > 2500)
                        {
                            var room:* = dailyInstance("control.room.RoomControl");
                            if (int(room["stateData"]["roomType"]) != _dailyPassId
                                && int(room["stateData"]["roomType"]) != int(_dailyJob.passId))
                                throw new Error("已进入非目标副本的房间");
                            _dailyEnterSent = true;
                            room["requestEnterPass"](_dailyPassId);
                            logLine("[F3房间开始] requestEnterPass=" + _dailyPassId);
                        }
                        if (now - _dailySince > 30000) dailyStop("进入副本超时：" + _dailyPassId);
                        break;
                    case "D_FIGHT":
                        if (_dailyResult == 0)
                        { dailyStop("服务器判定副本失败：" + _dailyPassId); return; }
                        if (_dailyResult == 1 || dailyHandleSettlement(now))
                        { dailySetState("D_SETTLE"); return; }
                        if (now - _dailySince > 600000) { dailyStop("副本战斗超过10分钟"); return; }
                        // 加载由共用核心每 50ms 检查，不重复 reset 武魂计数，也不等目标刷新。
                        if (Boolean(me["isDead"]) || Number(me["HP"]) <= 0)
                        { dailyStop("角色死亡：" + _dailyPassId); return; }
                        if (!dailyInFight()) { dailyStop("未收到通关结果就离开副本"); return; }
                        attackDailyMonstersAndAdvance(now);
                        break;
                    case "D_SETTLE":
                        if (now - _dailySince > 90000) { dailyStop("副本结算超时"); return; }
                        if (dailyHandleSettlement(now)) { _dailyQuietAt = 0; return; }
                        if (!_dailySawReward && dailyInFight()) return;
                        if (_dailyQuietAt == 0) _dailyQuietAt = now;
                        if (now - _dailyQuietAt < 8000) return;
                        dailySetState("D_EXIT");
                        if (dailyInFight()) tmLeave();
                        if (zcIsInRoom()) dailyInstance("control.room.RoomControl")["requestLeaveRoom"]();
                        break;
                    case "D_EXIT":
                        if (dailyInFight() || zcIsInRoom())
                        { if (now - _dailySince > 20000) dailyStop("副本退出超时"); return; }
                        if (now - _dailySince < 1000) return;
                        _dailyOwnDungeon = false;
                        dailyRefreshQuota("D_VERIFY");
                        break;
                    case "D_VERIFY":
                        if (!_dailyReplies[5377])
                        { if (now - _dailySince > 20000) dailyStop("结算后刷新次数超时"); return; }
                        var quota:Object = dailyQuota(_dailyJob);
                        if (!quota) { dailyStop("结算后副本配置消失"); return; }
                        if (quota.limited && int(quota.used) <= _dailyBeforeUsed
                            && int(quota.serverRemaining) >= _dailyBeforeRemaining)
                        {
                            if (now - _dailySince > 20000) { dailyStop("结算后服务器次数未减少，停止重复刷本"); return; }
                            if (now - _dailyQuotaAt >= 2000)
                            { delete _dailyReplies[5377]; dailyRequestQuota(); }
                            return;
                        }
                        _dailyCompleted++;
                        _dailyRuns[_dailyPassId] = int(_dailyRuns[_dailyPassId]) + 1;
                        if (!quota.limited) quota.remaining = 0;
                        logLine("[F3副本完成] id=" + _dailyPassId + " 已用=" + quota.used
                            + " 剩余=" + quota.remaining + " 游戏剩余=" + quota.serverRemaining);
                        if (!quota.limited || _dailyPassId == 700003 || int(quota.remaining) == 0) _dailyPassIndex++;
                        dailySetState("D_CHECK"); // 本次5377已完成，下一拍按真实剩余额度选本。
                        break;
                }
            }
            catch (err:Error) { dailyStop("副本异常：" + err.toString() + " stack=" + err.getStackTrace()); }
        }

        // 攻击与自动下一关的统一调用点；战斗控制器只使用游戏原生按键。
        private function attackDailyMonstersAndAdvance(now:int):void
        {
            var me:* = def("data.GameData")["me"];
            _dailyCombat.attackAndAdvance(now, int(_dailyJob.passId),
                _dailyPortalMap == int(me["mapID"]) ? _dailyPortal : -1);
        }

        private function dailyDungeonHook(pid:int):void
        {
            var dictionary:* = def("signal.NetData")["g_msgDic"];
            var original:* = dictionary[pid];
            if (!(original is Function)) throw new Error("缺少副本回调：" + pid);
            var wrapper:Function = HeartProtocolObserver.wrap(original,
                function(packet:ByteArray):Object
                {
                    var info:Object = {at:getTimer()};
                    if (pid == 5387) info.result = packet.readByte();
                    else if (pid == 28724 || pid == 793) info.id = packet.readInt();
                    return info;
                },
                function(info:Object):void
                {
                    if (!_dailyOn || !info) return;
                    _dailyReplies[pid] = info;
                    if (pid == 5387) _dailyResult = int(info.result) == 0 ? 0 : 1;
                    if (pid == 5451) _dailyResult = 1;
                    if (pid == 28724)
                    { _dailyPortal = int(info.id); _dailyPortalMap = int(def("data.GameData")["me"]["mapID"]); }
                    if (pid == 793) { _dailyPortal = -1; _dailyPortalMap = -1; if (_dailyCombat) _dailyCombat.roomChanged(); }
                    logLine("[F3副本回包] pid=" + pid + " " + HeartProtocolObserver.format(info) + " state=" + _dailyState);
                },
                function(err:Error, phase:String):void { heartSafeLog("[F3协议观察异常] pid=" + pid + " " + phase + " " + err.toString()); });
            _dailyHooks[pid] = {original:original, wrapper:wrapper}; dictionary[pid] = wrapper;
        }

        private function dailyReleaseDungeonHooks():void
        {
            var nd:* = def("signal.NetData");
            var dictionary:* = nd ? nd["g_msgDic"] : null;
            for (var key:String in _dailyHooks)
            {
                var hook:Object = _dailyHooks[key];
                if (dictionary && dictionary[int(key)] === hook.wrapper) dictionary[int(key)] = hook.original;
            }
            _dailyHooks = {};
        }
