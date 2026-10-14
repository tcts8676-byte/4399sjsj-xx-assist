package
{
    import flash.display.DisplayObject;
    import flash.display.DisplayObjectContainer;
    import flash.display.Loader;
    import flash.display.Sprite;
    import flash.events.Event;
    import flash.events.IOErrorEvent;
    import flash.events.KeyboardEvent;
    import flash.events.MouseEvent;
    import flash.net.URLLoader;
    import flash.net.URLLoaderDataFormat;
    import flash.net.URLRequest;
    import flash.net.URLRequestMethod;
    import flash.system.ApplicationDomain;
    import flash.system.LoaderContext;
    import flash.text.TextField;
    import flash.text.TextFormat;
    import flash.ui.Keyboard;
    import flash.utils.ByteArray;
    import flash.utils.clearInterval;
    import flash.utils.getDefinitionByName;
    import flash.utils.getTimer;
    import flash.utils.setInterval;

    [SWF(width="1000", height="560", backgroundColor="#000000", frameRate="29")]
    public class Hook extends Sprite
    {
        // ===== F1 帮助面板文案 =====
        private static const HELP_LINES:Array = [
            "Ctrl+F1　城池征战　开关",
            "Ctrl+F2　天命兽剧情副本　开关",
            "F2　　　一键日常　启动 / 停止",
            "　　　　活动大厅 → 试炼塔(非GP) → 日常 → 今日/本周奖励",
            "F1　　　关闭本面板（可拖拽）",
            "",
            "顶部状态条：功能 / 进行中副本 / 次数 / 总数"
        ];

        // ===== Ctrl+F1 城池征战 常量 =====
        private static const ZC_PASS_ID:int = 117501;
        private static const ZC_TICK_MS:int = 500;
        private static const ZC_PREP_WAIT:int = 2500;
        private static const ZC_SEARCH_TIMEOUT:int = 120000;
        private static const ZC_CHALLENGE_TIMEOUT:int = 25000;
        private static const ZC_FIGHT_TIMEOUT:int = 420000;
        private static const ZC_REPAIR_WAIT:int = 8000;
        private static const ZC_RETRY_WAIT:int = 5000;
        private static const ZC_COOLDOWN_WAIT:int = 6000;      // 战斗结束后多等一会（加载动画）
        private static const ZC_WALL_FIX_AT:int = 100;
        private static const ZC_DONATE_FAIL_MAX:int = 3;
        private static const ZC_MAINTAIN_UPGRADE_WAIT:int = 3500;
        private static const ZC_MAINTAIN_DONATE_WAIT:int = 4000;
        private static const ZC_SEARCH_ENSURE_CLICK:int = 5000; // 匹配5秒无果则点一次「继续寻找」
        private static const ZC_HEARTBEAT_MS:int = 15000;
        private static const ZC_SKILL_INTERVAL_MS:int = 300;    // 放技能间隔
        private static const ZC_BUILDING_MAX:int = 25;
        private static const ZC_GODCAMP_DAILY:int = 5000;
        private static const ZC_DONATE_KEEP_FOOD:int = 200;     // 捐献后至少保留的肉块

        // 征战状态机
        private static const ZC_OFF:int = 0;
        private static const ZC_PREP:int = 1;
        private static const ZC_REPAIR:int = 2;
        private static const ZC_SEARCH:int = 3;
        private static const ZC_CHALLENGE:int = 4;
        private static const ZC_FIGHT:int = 5;
        private static const ZC_COOLDOWN:int = 6;
        private static const ZC_RETRY:int = 7;
        private static const ZC_MAINTAIN:int = 8;

        // MAINTAIN 子步骤
        private static const MT_UPGRADE:int = 0;
        private static const MT_WAIT_UPGRADE:int = 1;
        private static const MT_DONATE:int = 2;
        private static const MT_WAIT_DONATE:int = 3;
        private static const MT_FINAL:int = 4;

        // ===== Ctrl+F2 天命兽 常量与状态 =====
        private static const TM_OFF:int = 0;
        private static const TM_PREP:int = 1;         // 准备（检查体力/能量）
        private static const TM_MAP:int = 2;          // 打开天命兽地图
        private static const TM_SELECT:int = 3;       // 选择下一个剧情副本
        private static const TM_ENTER:int = 4;        // 进入副本（建房+进本）
        private static const TM_LOADING:int = 5;      // 等待加载进场景
        private static const TM_FIGHT:int = 6;        // 战斗中（蓄力I+等AI推关）
        private static const TM_EVALUATE:int = 7;     // 评价面板（点击快进）
        private static const TM_REWARD:int = 8;       // 抽牌奖励（选卡+确定）
        private static const TM_EXIT:int = 9;         // 退出副本
        private static const TM_GP:int = 10;          // 能量满→GP升级武魂
        private static const TM_RETRY:int = 11;
        private static const TM_CLOSE_POPUP:int = 12; // 关闭弹出的解放对话框

        private static const TM_TICK_MS:int = 500;
        private static const TM_PREP_WAIT:int = 2000;
        private static const TM_MAP_WAIT:int = 4000;
        private static const TM_SELECT_WAIT:int = 2000;
        private static const TM_ENTER_WAIT:int = 8000;
        private static const TM_LOADING_TIMEOUT:int = 45000;
        private static const TM_FIGHT_TIMEOUT:int = 300000;  // 单副本5分钟
        private static const TM_EVALUATE_WAIT:int = 12000;
        private static const TM_REWARD_WAIT:int = 15000;
        private static const TM_EXIT_WAIT:int = 6000;
        private static const TM_GP_WAIT:int = 5000;
        private static const TM_RETRY_WAIT:int = 5000;
        private static const TM_I_HOLD_MS:int = 3100;        // I技能蓄力3秒+
        private static const TM_I_GAP_MS:int = 1500;         // 蓄力间隔
        private static const TM_AI_DELAY:int = 3000;         // 进本后发AI的延迟
        private static const TM_POPUP_CHECK_MS:int = 800;    // 弹窗检查间隔
        private static const TM_VIT_MIN:int = 10;            // 低于此体力先吃果
        private static const TM_SOUL_MAX:int = 100;

        // ===== 基础设施 =====
        private var _net:URLLoader;
        private var _game:Loader;
        private var _panel:Sprite;
        private var _title:TextField;
        private var _shown:Boolean = false;
        private var _pollId:int = -1;
        private var _dragging:Boolean = false;
        private var _dragX:Number = 0;
        private var _dragY:Number = 0;
        private var _hud:Sprite;
        private var _hudText:TextField;
        private var _hudPollId:int = -1;
        private var _t0:int = -1;
        private var _f1Held:Boolean = false;
        private var _ctrlF1Held:Boolean = false;
        private var _ctrlF2Held:Boolean = false;
        private var _f2Held:Boolean = false;

        // F2 日常：所有动作等待真实回包/场景变化，不把打开任务入口当完成。
        private var _dailyOn:Boolean = false;
        private var _dailyTimer:int = -1;
        private var _dailyState:String = "OFF";
        private var _dailySince:int = 0;
        private var _dailyHeartbeat:int = 0;
        private var _dailyJobs:Array = [];
        private var _dailyIndex:int = 0;
        private var _dailyJob:Object;
        private var _dailyUsed:Object = {};
        private var _dailyBlocked:Object = {};
        private var _dailyHooks:Object = {};
        private var _dailyReplies:Object = {};
        private var _dailyTasks:Array = [];
        private var _dailyTaskIndex:int = 0;
        private var _dailyTask:Object;
        private var _dailyAction:int = 0;
        private var _dailyActionAt:int = 0;
        private var _dailyCompleted:int = 0;
        private var _dailySummary:Array = [];
        private var _dailyCardAt:int = 0;
        private var _dailySawReward:Boolean = false;
        private var _dailyPassResult:int = -1;
        private var _dailyQuietAt:int = 0;
        private var _dailyRewardPending:Object;
        private var _dailyRewardTried:Object = {};
        private var _dailyCatTried:Object = {};
        private var _dailyReturnToTask:Boolean = false;

        // ===== Ctrl+F2 天命兽剧情副本 状态 =====
        private var _tmOn:Boolean = false;
        private var _tmState:int = TM_OFF;
        private var _tmSince:int = 0;
        private var _tmTickId:int = -1;
        private var _tmMsg:String = "未运行（Ctrl+F2 开启）";
        private var _tmHooked:Boolean = false;
        private var _tmRounds:int = 0;           // 完成的剧情副本次数
        private var _tmDungeonIdx:int = 0;       // 当前刷到第几个剧情副本
        private var _tmDungeonList:Array = [];   // 剧情副本id列表
        private var _tmDungeonInfoList:Array = []; // 剧情副本详细信息（id+名称+区域）
        private var _tmDungeonNames:Array = [];  // 剧情副本名称（与列表同下标，未知为空）
        private var _tmStage:int = 0;            // 当前关卡(1-3)
        private var _tmLastInRoom:Boolean = false;
        private var _tmLastSkill:int = 0;
        private var _tmChargeStart:int = 0;      // I技能蓄力开始时间
        private var _tmCharging:Boolean = false;
        private var _tmChargeCount:int = 0;      // 已完成蓄力次数
        private var _tmAiSent:Boolean = false;
        private var _tmRewardHandled:Boolean = false;
        private var _tmEvalHandled:Boolean = false;
        private var _tmGpBusy:Boolean = false;
        private var _tmGpSlot:int = 0;
        private var _tmVitUsedAt:int = 0;
        private var _tmHeartbeat:int = 0;
        private var _tmEnterAttempts:int = 0;
        private var _tmDiscoverTried:Boolean = false;
        private var _tmPortalId:int = -1;       // 当前已显示的传送门id（28724回包）
        private var _tmPortalAt:int = 0;        // 传送门出现时间
        private var _tmStageEnterAt:int = 0;    // 当前关卡进入时间
        private var _tmEnterFails:int = 0;      // 当前进本失败次数（超时/被拒）
        private var _tmDungeonClears:int = 0;   // 当前副本已刷次数
        private var _tmReviveClicked:Boolean = false; // 本死亡已点过复活按钮
        private var _tmReviveAt:int = 0;        // 最近一次点复活的时间
        private static const TM_CLEARS_PER_DUNGEON:int = 10; // 每副本刷10次再换下一个

        // ===== Ctrl+F1 城池征战 状态 =====
        private var _zcOn:Boolean = false;
        private var _zcState:int = ZC_OFF;
        private var _zcSince:int = 0;
        private var _zcTickId:int = -1;
        private var _zcMsg:String = "未运行（Ctrl+F1 开启）";
        private var _zcRounds:int = 0;
        private var _zcHooked:Boolean = false;
        private var _zcMatchPid:int = 0;
        private var _zcGotMatch:Boolean = false;
        private var _zcDonateRet:int = -9999;
        private var _zcDonateFails:int = 0;
        private var _zcEnteredRoom:Boolean = false;
        private var _zcMaintainStep:int = MT_UPGRADE;
        private var _zcUpgradeRet:int = -9999;
        private var _zcGodCampRet:int = -9999;
        private var _zcLastHeartbeat:int = 0;
        private var _zcSkillLast:int = 0;
        private var _zcSearchEnsureDone:Boolean = false;
        private var _zcChallengeRetried:Boolean = false;
        private var _zcLastInRoom:Boolean = false;
        private var _zcRoomEnterAt:int = 0;
        private var _zcRoomExitAt:int = 0;
        private var _zcEvaluateAuto:Boolean = false;

        public function Hook()
        {
            super();
            addEventListener(Event.ADDED_TO_STAGE, onAdded);
        }

        private function onAdded(e:Event):void
        {
            removeEventListener(Event.ADDED_TO_STAGE, onAdded);
            _t0 = getTimer();
            stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
            stage.addEventListener(KeyboardEvent.KEY_UP, onKeyUp);
            stage.addEventListener(Event.DEACTIVATE, dailyDeactivate);
            stage.addEventListener(MouseEvent.MOUSE_MOVE, onDragMove);
            stage.addEventListener(MouseEvent.MOUSE_UP, onDragEnd);
            postLog("###CLEAR###\n===== Hook 启动 =====\n");
            boot();
        }

        private function boot():void
        {
            var params:Object = loaderInfo.parameters;
            var ver:String = params && params["version"] ? String(params["version"]) : "1.0.0.9527";
            var rv:String = params && params["resVersion"] ? String(params["resVersion"]) : "";
            var url:String = rv + "/Loading_" + ver.split(".").join("_") + ".swf";
            _net = new URLLoader();
            _net.dataFormat = URLLoaderDataFormat.BINARY;
            _net.addEventListener(Event.COMPLETE, onRawReady);
            _net.addEventListener(IOErrorEvent.IO_ERROR, onGameFail);
            _net.load(new URLRequest(url));
        }

        private function onRawReady(e:Event):void
        {
            _net.removeEventListener(Event.COMPLETE, onRawReady);
            _net.removeEventListener(IOErrorEvent.IO_ERROR, onGameFail);
            var raw:ByteArray = _net.data as ByteArray;
            _net = null;
            if (!raw)
            {
                onGameFail(null);
                return;
            }
            _game = new Loader();
            _game.contentLoaderInfo.addEventListener(Event.COMPLETE, onGameReady);
            _game.contentLoaderInfo.addEventListener(IOErrorEvent.IO_ERROR, onGameFail);
            _game.loadBytes(raw, new LoaderContext(false, ApplicationDomain.currentDomain));
        }

        private function onGameReady(e:Event):void
        {
            _game.contentLoaderInfo.removeEventListener(Event.COMPLETE, onGameReady);
            _game.contentLoaderInfo.removeEventListener(IOErrorEvent.IO_ERROR, onGameFail);
            stage.addChild(_game.content);
        }

        private function onGameFail(e:Event):void
        {
            var tf:TextField = makeText("游戏加载失败：原始 Loading.swf 不可用", 16, 0xff6666, true, "left", 600);
            tf.x = 120;
            tf.y = 270;
            addChild(tf);
        }

        // ===== 按键 =====
        private function onKeyDown(e:KeyboardEvent):void
        {
            if (e.keyCode == Keyboard.F1)
            {
                if (e.ctrlKey)
                {
                    if (!_ctrlF1Held)
                    {
                        _ctrlF1Held = true;
                        toggleCampaign();
                    }
                }
                else
                {
                    if (!_f1Held)
                    {
                        _f1Held = true;
                        toggleHelp();
                    }
                }
            }
            else if (e.keyCode == Keyboard.F2)
            {
                if (e.ctrlKey)
                {
                    if (!_ctrlF2Held)
                    {
                        _ctrlF2Held = true;
                        if (_dailyOn) dailyStop("切换到 Ctrl+F2");
                        toggleTM();
                    }
                }
                else if (!_f2Held && !e.altKey && !e.shiftKey)
                {
                    _f2Held = true;
                    toggleDaily();
                }
            }
        }

        private function onKeyUp(e:KeyboardEvent):void
        {
            if (e.keyCode == Keyboard.F1)
            {
                _f1Held = false;
                _ctrlF1Held = false;
            }
            else if (e.keyCode == Keyboard.F2)
            {
                _ctrlF2Held = false;
                _f2Held = false;
            }
        }

        // ===== F2 一键日常 =====
        private function dailyDeactivate(e:Event):void
        {
            _f2Held = false;
            _ctrlF2Held = false;
        }

        private function dailyInstance(name:String):*
        {
            var cls:* = def(name);
            if (!cls) throw new Error("模块未加载：" + name);
            return cls["getInstance"]();
        }

        private function dailySend(name:String, method:String, args:Array = null):void
        {
            var cls:* = def(name);
            if (!cls) throw new Error("协议模块未加载：" + name);
            cls[method].apply(cls, args || []);
            logLine("[日常请求] " + name + "." + method + "(" + (args || []).join(",") + ")");
        }

        private function dailyState(state:String):void
        {
            logLine("[日常阶段] " + _dailyState + " → " + state);
            _dailyState = state;
            _dailySince = getTimer();
            _dailyQuietAt = 0;
            hudUpdate();
        }

        private function dailyStop(reason:String):void
        {
            _dailyOn = false;
            if (_dailyTimer >= 0) clearInterval(_dailyTimer);
            _dailyTimer = -1;
            dailyRelease();
            logLine("[日常停止] " + reason + "；结束副本=" + _dailyCompleted
                + "；任务处理=" + _dailyTaskIndex + "/" + _dailyTasks.length);
            if (_dailySummary.length) logLine("[日常汇总]\n" + _dailySummary.join("\n"));
            _dailyState = "OFF";
            hudUpdate();
        }

        private function toggleDaily():void
        {
            if (_dailyOn) { dailyStop("用户按 F2 停止"); return; }
            var gd:* = def("data.GameData");
            if (!gd || !gd["me"]) { logLine("[日常] 请进入游戏后按 F2"); return; }
            if (zcIsInRoom()) { logLine("[日常] 请先退出当前队伍/副本，再按 F2"); return; }
            if (_zcOn) toggleCampaign();
            if (_tmOn) toggleTM();
            _dailyJobs = []; _dailyTasks = []; _dailySummary = [];
            _dailyReplies = {};
            _dailyIndex = 0; _dailyTaskIndex = 0; _dailyCompleted = 0;
            _dailyUsed = {}; _dailyBlocked = {}; _dailyRewardTried = {}; _dailyCatTried = {};
            _dailyJob = null; _dailyTask = null; _dailyRewardPending = null;
            _dailyReturnToTask = false;
            _dailyOn = true;
            _dailyHeartbeat = getTimer();
            try
            {
                tmInstallHooks();
                for each (var pid:int in [5377,4369,4373,5387,5449,5797,1615,8207,9007,9009]) dailyHook(pid);
                dailyState("BOOT");
                dailySend("net.protocol.pass.Send", "getPassList");
                dailyInstance("func.sportGameThird.SportGameThirdControl")["openPanel"](5);
                _dailyTimer = setInterval(dailyTick, 500);
            }
            catch (err:Error) { dailyStop(err.message); }
        }

        // 原回调先处理数据；只窥探字节并恢复位置。重启F2不重复包装。
        private function dailyHook(pid:int):void
        {
            if (_dailyHooks[pid]) return;
            var nd:* = def("signal.NetData");
            var dic:* = nd ? nd["g_msgDic"] : null;
            var original:* = dic ? dic[pid] : null;
            if (!(original is Function)) { logLine("[日常钩子] 尚无回调 pid=" + pid); return; }
            dic[pid] = function(b:*):void
            {
                var info:Array = _dailyOn ? zcPeek(b, Math.min(3, int(b["bytesAvailable"]) / 4)) : [];
                var passResult:int = -1;
                if (_dailyOn && pid == 5387)
                {
                    var position:uint = b["position"];
                    try { passResult = int(b["readByte"]()); info = [passResult]; }
                    finally { b["position"] = position; }
                }
                original(b);
                if (!_dailyOn) return;
                if (pid == 5387) _dailyPassResult = passResult;
                _dailyReplies[pid] = getTimer();
                logLine("[日常回包] pid=" + pid + " 首字段=" + info.join(",") + " state=" + _dailyState);
            };
            _dailyHooks[pid] = true;
        }

        private function dailyPanel(name:String):*
        {
            var cls:* = def(name);
            return cls ? zcFindChild(stage, cls) : null;
        }

        private function dailyClick(panel:*, name:String):Boolean
        {
            var btn:* = panel ? zcFindChildByName(panel as DisplayObjectContainer, name) : null;
            if (!btn || !btn.visible || !btn.mouseEnabled) return false;
            // SimpleButton/F_button 的灰态由原生处理，避免点击隐藏倒计时按钮。
            try { if ("enabled" in btn && !btn["enabled"]) return false; } catch (ignored:Error) {}
            btn.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true));
            logLine("[日常点击] " + name);
            return true;
        }

        private function dailyInFight():Boolean
        {
            var cfg:* = def("cfg.staticCFG");
            return cfg && int(cfg["currentFightArea"]) != 0;
        }

        private function dailyBuildJobs():void
        {
            var model:* = dailyInstance("data.Adventure.AdventureModel");
            var cfg:* = dailyInstance("func.sportGameThird.data.SportGameActivityConfigData");
            cfg["initConfig"]();
            var seen:Object = {};
            for each (var activityId:int in cfg["getActivityDic"]())
            {
                var activity:* = cfg["getItem"](activityId);
                if (!activity) continue;
                var id:int = int(activity["adventure"]);
                var ad:* = model["getDataById"](id);
                var name:String = String(activity["activityName"]);
                // 大厅中的小游戏/煮酒/竞技不是普通副本；试炼塔留到第二阶段。
                if (!ad || int(ad["teamType"]) == 3 || /煮酒|盛宴|竞技|PK/i.test(name))
                {
                    logLine("[日常大厅跳过] " + name + " id=" + id + " 非普通活动副本/留待试炼塔");
                    continue;
                }
                if (!seen[id]) { seen[id] = true; _dailyJobs.push({id:id, name:name, tower:false, once:false}); }
            }
            for each (ad in model["getTeamListByType"](3))
            {
                if (!ad || seen[int(ad["id"])]) continue;
                id = int(ad["id"]);
                seen[id] = true;
                _dailyJobs.push({id:id, name:String(ad["title"]), tower:true, once:false});
            }
            logLine("[日常发现] 活动/试炼塔副本共=" + _dailyJobs.length);
            for each (var job:Object in _dailyJobs)
            {
                var quota:Object = dailyQuota(job);
                logLine("[日常次数] " + job.name + " id=" + job.id + " tower=" + job.tower
                    + " 配置=" + quota.counts + " GP额外=" + quota.gp + " 已用=" + quota.used
                    + " 上限=" + quota.max + " 共享键=" + quota.key);
            }
        }

        private function dailyQuota(job:Object):Object
        {
            var gd:* = def("data.GameData");
            var model:* = dailyInstance("data.Adventure.AdventureModel");
            var ad:* = model["getDataById"](int(job.id));
            if (!ad) return {max:0, used:0, gp:0, key:"p" + job.id, counts:"无配置"};
            var counts:Array = ad["countList"] as Array;
            var pd:* = gd["g_passKeyBox"]["getValue"](int(job.id));
            var lg:* = pd && int(pd["limitGroup"]) > 0
                ? gd["g_limitGroupBox"]["getValue"](int(pd["limitGroup"])) : null;
            var gp:int = lg ? int(lg["gpExtra"]) : (counts && counts.length > 1 ? int(counts[1]) : 0);
            var key:String = lg ? "g" + pd["limitGroup"] : "p" + job.id;
            var used:int = 0;
            if (lg)
                for each (var passId:int in lg["passIdArr"]) used += int(gd["g_comPassList"]["getPassComCount"](passId));
            else used = int(gd["g_comPassList"]["getPassComCount"](int(job.id)));
            var max:int;
            if (lg || (counts && counts.length > 1))
            {
                max = int(model["getLimitCount"](int(job.id)));
                // 保留周末次数，仅减GP。共享组使用同一份used防止换难度绕过上限。
                if (job.tower && (int(gd["me"]["vipStatus"]) == 1 || int(gd["me"]["vipStatus"]) == 3)) max -= gp;
            }
            else if (job.tower) max = pd ? int(pd["cycleCount"]) : 0;
            else max = used + 1; // 活力型无限副本只打一遍，不会无限刷。
            if (_dailyUsed[key] != null) used = Math.max(used, int(_dailyUsed[key]));
            return {max:Math.max(0,max), used:used, gp:gp, key:key,
                limited:Boolean(lg || job.tower || (counts && counts.length > 1)), counts:counts ? counts.join(",") : "无"};
        }

        private function dailyTick():void
        {
            if (!_dailyOn) return;
            var now:int = getTimer();
            try
            {
                if (now - _dailyHeartbeat > 15000)
                {
                    _dailyHeartbeat = now;
                    logLine("[日常心跳] state=" + _dailyState + " job=" + (_dailyJob ? _dailyJob.id : "-")
                        + " fight=" + dailyInFight() + " room=" + zcIsInRoom() + " vit=" + tmVit()
                        + " task=" + (_dailyTask ? _dailyTask.desc : "-") + " elapsed=" + (now - _dailySince));
                }
                dailyNotice();
                switch (_dailyState)
                {
                    case "BOOT":
                        if (!(_dailyReplies[5377] >= _dailySince))
                        {
                            if (now - _dailySince > 20000) dailyStop("刷新副本次数无5377回包");
                            return;
                        }
                        dailyBuildJobs();
                        var hall:* = dailyPanel("func.sportGameThird.ui.SportGameActivityPanel");
                        if (hall) hall["hide"]();
                        dailyState("NEXT");
                        break;
                    case "NEXT": dailyNextDungeon(); break;
                    case "ENTER":
                        if (dailyInFight())
                        {
                            _tmPortalId = -1; _tmStage = 1; _tmStageEnterAt = now;
                            _tmCharging = false; _tmChargeCount = 0; _tmLastSkill = 0;
                            _dailySawReward = false; _dailyCardAt = 0;
                            dailyState("FIGHT");
                        }
                        else if (now - _dailySince > 2500 && _dailyAction == 0 && zcIsInRoom())
                        {
                            _dailyAction = 1;
                            dailyInstance("control.room.RoomControl")["requestEnterPass"](int(_dailyJob.id));
                            logLine("[日常进本] 房间已创建，requestEnterPass=" + _dailyJob.id);
                        }
                        else if (now - _dailySince > 30000)
                        {
                            _dailyBlocked[_dailyJob.id] = true;
                            _dailySummary.push("副本进本超时：" + _dailyJob.name + "(" + _dailyJob.id + ")");
                            dailyExitJob(false);
                        }
                        break;
                    case "FIGHT":
                        if (_dailyPassResult == 0)
                        {
                            _dailyBlocked[_dailyJob.id] = true;
                            _dailySummary.push("服务器判定失败：" + _dailyJob.name);
                            dailyExitJob(false); return;
                        }
                        if (dailyRewards(now) || !dailyInFight()) { dailyRelease(); dailyState("SETTLE"); return; }
                        if (now - _dailySince > 600000)
                        {
                            _dailyBlocked[_dailyJob.id] = true;
                            _dailySummary.push("战斗10分钟超时：" + _dailyJob.name);
                            dailyExitJob(false); return;
                        }
                        if (now - _dailySince > 3000 && _dailyAction != 2) { _dailyAction = 2; tmSendAIStart(); }
                        // 不调用天命兽死亡状态机，避免它切换自己的副本序号。
                        var gd:* = def("data.GameData");
                        if (gd["me"] && Boolean(gd["me"]["isDead"]))
                        {
                            _dailyBlocked[_dailyJob.id] = true;
                            _dailySummary.push("死亡退出：" + _dailyJob.name);
                            dailyExitJob(false); return;
                        }
                        tmSkillTick(now); tmMoveTowardPortal(now);
                        break;
                    case "SETTLE":
                        if (now - _dailySince > 90000) { dailyStop("结算90秒未结束，请检查奖励弹窗"); return; }
                        if (dailyRewards(now)) { _dailyQuietAt = 0; return; }
                        if (_dailyQuietAt == 0) _dailyQuietAt = now;
                        if (now - _dailyQuietAt < 8000) return;
                        if (!_dailySawReward)
                        {
                            _dailyBlocked[_dailyJob.id] = true;
                            _dailySummary.push("未检测到奖励，停止重复该副本：" + _dailyJob.name);
                        }
                        dailyExitJob(_dailySawReward);
                        break;
                    case "EXIT":
                        if (dailyInFight() || zcIsInRoom())
                        {
                            if (now - _dailySince > 20000) dailyStop("退出超时，请检查队伍/结算弹窗");
                            return;
                        }
                        if (now - _dailySince < 3000) return;
                        if (_dailyReturnToTask) { _dailyReturnToTask = false; dailyRefreshTask(); }
                        else dailyState("NEXT");
                        break;
                    case "TASK_LOAD":
                        if (_dailyReplies[4369] >= _dailySince)
                        {
                            var model:* = dailyInstance("data.medal.MedalModel");
                            _dailyTasks = [];
                            for each (var task:* in model["AchieveSortList"])
                                _dailyTasks.push({Id:int(task["Id"]), name:String(task["name"]), desc:String(task["desc"]),
                                    goType:int(task["goType"]), goParam:int(task["goParam"]), prog:int(task["prog"])});
                            logLine("[日常任务列表] 共=" + _dailyTasks.length);
                            for each (var t:Object in _dailyTasks) logLine("[日常任务配置] " + t.Id + " " + t.name + " " + t.desc + " goto=" + t.goType + "," + t.goParam);
                            dailyState("TASK_NEXT");
                        }
                        else if (now - _dailySince > 20000) dailyStop("日常列表4369回包超时");
                        break;
                    case "TASK_NEXT": dailyNextTask(); break;
                    case "TASK_ACT": dailyTaskAction(now); break;
                    case "TASK_VERIFY":
                        if (_dailyReplies[4369] >= _dailySince)
                        {
                            var current:* = dailyCurrentTask();
                            if (current && (int(current["fin"]) == 0 || int(current["proNow"]) >= int(current["prog"])))
                            {
                                if (/躲猫猫/.test(String(_dailyTask.desc))) dailyClaimCats();
                                dailyEndTask("完成，服务器进度=" + current["proNow"] + "/" + current["prog"]);
                            }
                            else if (_dailyAction >= 50 || int(_dailyTask.attempts) >= 50 || !_dailyTask.repeat)
                                dailyEndTask("动作后仍未完成，进度=" + (current ? current["proNow"] : "未知"));
                            else { _dailyActionAt = 0; dailyState("TASK_ACT"); }
                        }
                        else if (now - _dailySince > 20000) dailyStop("任务刷新无4369回包");
                        break;
                    case "CLAIM_LOAD":
                        if (_dailyReplies[4369] >= _dailySince) dailyState("CLAIM");
                        else if (now - _dailySince > 20000) dailyStop("领取前刷新无4369回包");
                        break;
                    case "CLAIM": dailyClaim(now); break;
                }
            }
            catch (err:Error)
            {
                logLine("[日常异常] state=" + _dailyState + " " + err.getStackTrace());
                dailyStop(err.message);
            }
        }

        private function dailyNextDungeon():void
        {
            if (_dailyIndex >= _dailyJobs.length) { dailyOpenTasks(); return; }
            _dailyJob = _dailyJobs[_dailyIndex];
            var q:Object = dailyQuota(_dailyJob);
            var ad:* = dailyInstance("data.Adventure.AdventureModel")["getDataById"](int(_dailyJob.id));
            var rc:* = dailyInstance("control.room.RoomControl");
            var skip:String = "";
            if (_dailyBlocked[_dailyJob.id] || _dailyJob.done) skip = "已处理/本轮失败跳过";
            else if (q.used >= q.max) skip = "次数已用完(非GP上限已过滤)";
            else if (!rc["checkTime"](int(_dailyJob.id))) skip = "当前未开放";
            else if (!rc["checkLevelEnough"](int(_dailyJob.id), true)) skip = "等级不足";
            else if (!rc["checkGPEnough"](int(_dailyJob.id))) skip = "GP资格不足";
            else if (ad && int(ad["vit"]) > tmVit()) skip = "活力不足";
            else if (!rc["checkCanEnter"](int(_dailyJob.id))) skip = "客户端进入条件不满足";
            if (skip)
            {
                logLine("[日常副本跳过] " + _dailyJob.name + " id=" + _dailyJob.id + " " + skip + " used/max=" + q.used + "/" + q.max);
                _dailyIndex++;
                if (_dailyReturnToTask)
                {
                    _dailyReturnToTask = false;
                    _dailyTask.repeat = false;
                    dailyEndTask("目标副本跳过：" + skip);
                }
                return;
            }
            _dailyJob.quota = q;
            _dailyAction = 0;
            _dailyPassResult = -1;
            tmUncheckStory();
            logLine("[日常进本] " + (_dailyJob.tower ? "试炼塔" : "活动大厅") + " " + _dailyJob.name
                + " id=" + _dailyJob.id + " used/max=" + q.used + "/" + q.max + " GP=" + q.gp);
            dailyState("ENTER");
            rc["requestAccessToOnePass"](int(_dailyJob.id));
        }

        private function dailyExitJob(success:Boolean):void
        {
            dailyRelease();
            if (success)
            {
                _dailyCompleted++;
                var q:Object = _dailyJob.quota;
                _dailyUsed[q.key] = int(q.used) + 1; // 服务端计数延迟时保守计数，防止超限。
                if (_dailyJob.once || !q.limited) _dailyJob.done = true;
                logLine("[日常副本结束] " + _dailyJob.name + " 奖励已处理，本地已用=" + _dailyUsed[q.key]);
            }
            if (dailyInFight()) tmLeave();
            dailyInstance("control.room.RoomControl")["requestLeaveRoom"]();
            dailyState("EXIT");
        }

        private function dailyRelease():void
        {
            tmReleaseMove();
            var keys:* = def("control.KeyControl");
            if (keys) keys["doKeyUp"](int(keys["gAttack_2Code"]) > 0 ? int(keys["gAttack_2Code"]) : 73);
            _tmCharging = false;
        }

        private function dailyRewards(now:int):Boolean
        {
            var panel:* = tmFindRewardPanel();
            if (panel)
            {
                _dailySawReward = true;
                var rewardControl:* = dailyInstance("ui.newReward.RewardControl");
                if (_dailyCardAt == 0 || (!rewardControl["isItemFlip"](1) && now - _dailyCardAt > 2000))
                {
                    var card:* = tmFindRewardCard(panel);
                    if (card) { card.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true)); _dailyCardAt = now; logLine("[日常奖励] 翻第一张牌"); }
                }
                else if (now - _dailyCardAt > 5500) dailyClick(panel, "fla_btnConfirm");
                if (now - _dailySince > 90000 && _dailyState == "SETTLE") dailyStop("奖励弹窗90秒未消失，请检查翻牌回包");
                return true;
            }
            panel = tmFindEvaluatePanel();
            if (panel) { panel["clickToQuickEnd"](); return true; }
            panel = dailyPanel("ui.evaluate.EvaluatePanel");
            if (panel) { panel["toEnd"](); panel["onKeyDown"](74); return true; }
            panel = dailyPanel("ui.room.prepareFight.PrepareFightEvaluatePanel");
            if (panel)
            {
                _dailySawReward = true;
                var view:* = zcFindChildByName(panel as DisplayObjectContainer, "fla_mcSuccess");
                if (view) view.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true));
                return true;
            }
            panel = dailyPanel("ui.reward.NewItemRewardPanel");
            if (panel)
            {
                _dailySawReward = true;
                if (_dailyCardAt == 0 && dailyClick(panel, "f_btnCard1")) _dailyCardAt = now;
                else if (_dailyCardAt > 0 && now - _dailyCardAt > 5500) dailyClick(panel, "f_btnYes");
                return true;
            }
            return false;
        }

        private function dailyOpenTasks():void
        {
            dailyInstance("control.practiceTower.PracticeTowerControl")["closePanel"]();
            var achieve:* = dailyInstance("control.AchieveControl");
            achieve["closePanel"]();
            achieve["openPage"] = 0;
            // PanelAchieve.openInit(1)是勋章页；0才是日常活跃度页。
            achieve["openPanelByType"](0);
            dailyState("TASK_LOAD");
            dailySend("net.protocol.achieve.Send", "getActList");
        }

        private function dailyCurrentTask():*
        {
            if (!_dailyTask) return null;
            for each (var t:* in dailyInstance("data.medal.MedalModel")["AchieveSortList"])
                if (int(t["Id"]) == int(_dailyTask.Id)) return t;
            return null;
        }

        private function dailyEndTask(reason:String):void
        {
            var shop:* = dailyPanel("func.secretShop.ui.SecretShopPanel");
            if (shop) shop["hide"]();
            var text:String = _dailyTask.Id + " " + _dailyTask.desc + "：" + reason;
            logLine("[日常任务结果] " + text);
            _dailySummary.push(text);
            _dailyTaskIndex++;
            dailyState("TASK_NEXT");
        }

        private function dailyNextTask():void
        {
            if (_dailyTaskIndex >= _dailyTasks.length)
            {
                dailyState("CLAIM_LOAD"); dailySend("net.protocol.achieve.Send", "getActList"); return;
            }
            _dailyTask = _dailyTasks[_dailyTaskIndex];
            var t:* = dailyCurrentTask();
            if (!t) { dailyEndTask("服务器列表已移除"); return; }
            var text:String = _dailyTask.name + " " + _dailyTask.desc;
            if (/钞能力|鈔能力|钞能|充值|充任意|竞技经验/.test(text) || _dailyTask.name == "竞技")
            { dailyEndTask("按要求跳过主要奖励分类"); return; }
            if (/煮酒盛宴|实际宝箱|實際寶箱|实体宝箱|实绩宝箱/.test(text))
            { dailyEndTask("按要求跳过指定任务"); return; }
            if (int(t["fin"]) == 0 || int(t["proNow"]) >= int(t["prog"]))
            { dailyEndTask("已完成，进度=" + t["proNow"] + "/" + t["prog"]); return; }
            _dailyAction = 0; _dailyActionAt = 0; _dailyTask.repeat = false;
            _dailyTask.attempts = 0;
            logLine("[日常任务开始] " + text + " 进度=" + t["proNow"] + "/" + t["prog"]);
            dailyState("TASK_ACT");
        }

        private function dailyRefreshTask():void
        {
            dailyInstance("control.AchieveControl")["openPanelByType"](0);
            dailyState("TASK_VERIFY");
            dailySend("net.protocol.achieve.Send", "getActList");
        }

        private function dailyTaskDungeon(id:int):void
        {
            _dailyTask.attempts = int(_dailyTask.attempts) + 1;
            var ad:* = dailyInstance("data.Adventure.AdventureModel")["getDataById"](id);
            if (!ad) { dailyEndTask("未找到目标副本配置 id=" + id); return; }
            _dailyReturnToTask = true;
            dailyInstance("control.AchieveControl")["closePanel"]();
            _dailyJobs.splice(_dailyIndex, 0, {id:id, name:String(ad["title"]), tower:int(ad["teamType"]) == 3, once:true});
            dailyState("NEXT");
        }

        private function dailyTaskAction(now:int):void
        {
            var text:String = _dailyTask.desc;
            if (_dailyActionAt > 0 && now - _dailyActionAt < 4000) return;
            if (_dailyActionAt > 0) { dailyRefreshTask(); return; }
            if (/躲猫猫/.test(text) || (_dailyTask.goType == 1 && _dailyTask.goParam == 7)) { dailyCatchCat(now); return; }
            if (/煮酒答题/.test(text) || (_dailyTask.goType == 1 && _dailyTask.goParam == 54))
            {
                // answerIndex是服务器在揭晓期返回的答案，不用揭晓结果冒充可提前作答的答案。
                dailyEndTask("跳过：未取得当前答题期可用的正确答案"); return;
            }
            if (_dailyTask.goType == 2 && _dailyTask.goParam > 100) { dailyTaskDungeon(int(_dailyTask.goParam)); return; }
            if (/消耗活力/.test(text))
            {
                var cfg:* = dailyInstance("func.sportGameThird.data.SportGameActivityConfigData");
                var best:* = null;
                var model:* = dailyInstance("data.Adventure.AdventureModel");
                for each (var aid:int in cfg["getActivityDic"]())
                {
                    var ac:* = cfg["getItem"](aid);
                    var ad:* = ac ? model["getDataById"](int(ac["adventure"])) : null;
                    if (ad && int(ad["vit"]) > 0 && int(ad["vit"]) <= tmVit() && int(ad["teamType"]) != 3
                        && (!ad["countList"] || ad["countList"].length <= 1) && !_dailyBlocked[int(ad["id"])]
                        && !/煮酒/.test(String(ac["activityName"])) && (!best || int(ad["vit"]) < int(best["vit"]))) best = ad;
                }
                if (!best) { dailyEndTask("没有可用活力副本/活力不足"); return; }
                _dailyTask.repeat = true; _dailyAction++;
                dailyTaskDungeon(int(best["id"])); return;
            }
            if (/神秘商人/.test(text) || (_dailyTask.goType == 1 && _dailyTask.goParam == 11)) { dailyShop(now); return; }
            var sm:* = dailyInstance("data.soul.SoulModel");
            var slot:int = int(sm["getCurSoulId"]());
            var soul:* = sm["getSoul"](slot);
            var bp:* = dailyInstance("control.data.DataBackpackControl");
            if (/提升.*品质/.test(text))
            {
                var quality:int = int(soul["ball"]["m_soulImproveQuality"]);
                var materials:Array = quality >= 5 ? [12058] : (quality >= 4 ? [12253,12058] : [12251,12253,12058]);
                var material:int = 0;
                for each (var m:int in materials) if (int(bp["getCountBySubType"](m)) > 0) { material = m; break; }
                if (!material || quality >= 6) { dailyEndTask("品质已满/缺少品质材料"); return; }
                dailySend("ui.soul.soulInfo.SoulShopSend", "requestSoulImproveQuality", [slot,material,1]);
            }
            else if (/技能灵炼/.test(text))
            {
                var skills:* = dailyInstance("ui.newSoulSkill.SoulSkillControl");
                skills["initQualityCFG"]();
                var info:* = soul["ball"]["soulSkillEnhanceInfoList"];
                var enhance:int = 0;
                for (var i:int = 0; info && i < info.length; i++)
                {
                    if (!info[i]) continue;
                    var cost:Array = skills["getCostInfoByQualityId"](int(info[i][1]),0);
                    if (cost && cost.length >= 2 && int(cost[1]) > 0 && int(bp["getCountBySubType"](int(cost[0]))) >= int(cost[1])) { enhance = i + 1; break; }
                }
                if (!enhance) { dailyEndTask("没有可灵炼槽位/材料不足"); return; }
                dailySend("ui.newSoulSkill.EnhanceSend", "requestLottery", [slot,enhance,1,0]);
            }
            else if (/提升.*等级|升级.*武魂|消耗能量/.test(text))
            {
                var target:int = tmFindBackupSoulToUpgrade();
                if (target <= 0 || tmEnergy() <= 0) { dailyEndTask("没有可升级武魂/能量不足"); return; }
                tmFeedSoul(target, Math.min(tmEnergy(),1000));
            }
            else
            {
                dailyEndTask("未匹配到已核实的操作协议 goto=" + _dailyTask.goType + "," + _dailyTask.goParam); return;
            }
            _dailyAction++;
            _dailyActionAt = now;
        }

        private function dailyShop(now:int):void
        {
            var shop:* = dailyInstance("func.secretShop.SecretShopControl");
            if (_dailyAction == 0)
            {
                shop["funcData"]["isProtocal"] = false;
                shop["openMainPanel"]();
                _dailyAction = 1; _dailyActionAt = 0; return;
            }
            if (!shop["funcData"]["isProtocal"])
            { if (now - _dailySince > 20000) dailyEndTask("神秘商人数据超时"); return; }
            var money:* = dailyInstance("control.MoneyControl");
            var arr:* = shop["funcData"]["shopItemArr"];
            var index:int = -1;
            var price:Number = Number.MAX_VALUE;
            for (var i:int = 0; arr && i < arr.length; i++)
            {
                var item:* = arr[i]; var c:* = item ? item["configDataItem"] : null;
                // 日常只购买现货中银两最便宜的一件，避免元宝/珍贵材料消耗。
                if (item && !item["buyed"] && c && int(c["resType"]) == 83 && Number(c["resNum"]) <= Number(money["tael"]) && Number(c["resNum"]) < price)
                { index = i; price = Number(c["resNum"]); }
            }
            if (index < 0) { dailyEndTask("无可购买银两商品/银两不足"); return; }
            shop["requestShopping"](index + 1);
            logLine("[日常商人] 购买位置=" + (index+1) + " 银两=" + price);
            _dailyAction = 2; _dailyActionAt = now;
            _dailyTask.repeat = false;
        }

        private function dailyCatchCat(now:int):void
        {
            var cats:* = dailyInstance("control.catchCat.CatchCatModule");
            var candidate:* = null;
            for (var i:int = 0; i < 7; i++)
            {
                var cat:* = cats["getCatchCatDataByIndex"](i);
                if (!cat || _dailyCatTried[int(cat["id"])] == "done" || int(cat["info"]) <= 0) continue;
                if (int(cat["state"]) == 3) { candidate = cat; break; }
                if (_dailyCatTried[int(cat["id"])] == "collect") continue;
                if (int(cat["state"]) == 1 || int(cat["state"]) == 2)
                {
                    if (int(cat["type"]) == 2) { candidate = cat; break; }
                    if ((int(cat["type"]) == 1 || int(cat["type"]) == 5 || int(cat["type"]) == 6)
                        && dailyInstance("data.Adventure.AdventureModel")["getDataById"](int(cat["info"]))) { candidate = cat; break; }
                }
            }
            if (!candidate) { dailyEndTask("没有可执行的已知物品答案；副本/特殊类型答案未核实则跳过"); return; }
            var id:int = int(candidate["id"]);
            logLine("[日常躲猫猫] id=" + id + " type=" + candidate["type"] + " 答案ItemId=" + candidate["info"] + " state=" + candidate["state"]);
            if (int(candidate["state"]) == 3)
            {
                dailySend("net.protocol.catchCat.Send", "sendGetDailyReward", [id]);
                _dailyCatTried[id] = "done";
            }
            else if (int(candidate["state"]) == 1) dailySend("net.protocol.catchCat.Send", "sendAcceptHide", [id]);
            else
            {
                if (int(candidate["type"]) != 2)
                {
                    _dailyCatTried[id] = "collect";
                    _dailyTask.repeat = true;
                    dailyTaskDungeon(int(candidate["info"]));
                    return;
                }
                // 8206 参数是HideId；ItemId是查找到的目标映射，不是发送参数。
                dailySend("net.protocol.catchCat.Send", "sendCollectItem", [id]);
                _dailyCatTried[id] = "collect";
            }
            _dailyTask.repeat = true;
            _dailyAction++; _dailyActionAt = now;
            if (_dailyAction > 20) dailyEndTask("躲猫猫处理次数达到上限");
        }

        private function dailyClaimCats():void
        {
            var cats:* = dailyInstance("control.catchCat.CatchCatModule");
            for (var i:int = 0; i < 7; i++)
            {
                var cat:* = cats["getCatchCatDataByIndex"](i);
                if (cat && int(cat["state"]) == 3 && _dailyCatTried[int(cat["id"])] != "done")
                {
                    dailySend("net.protocol.catchCat.Send", "sendGetDailyReward", [int(cat["id"])]);
                    _dailyCatTried[int(cat["id"])] = "done";
                }
            }
        }

        private var _dailyLastNotice:String = "";
        private function dailyNotice():void
        {
            var award:* = dailyPanel("ui.achieve.base.AchieveInfo");
            if (award) dailyClick(award, "fla_btnOk");
            var panel:* = dailyPanel("ui.prompt.BasicPrompt");
            if (!panel) { _dailyLastNotice = ""; return; }
            var message:* = panel["promptMessage"];
            var text:String = message ? String(message["content"]) : "";
            if (text != _dailyLastNotice)
            {
                _dailyLastNotice = text;
                logLine("[日常弹窗] type=" + (message ? message["type"] : "?") + " text=" + text);
            }
            // 只关闭纯奖励告知；购买、无奖励助战、难度确认不自动批准。
            if (message && (int(message["type"]) == 1 || int(message["type"]) == 3)
                && /获得|奖励|你得到了/.test(text) && !/购买|不足|是否|不会|失败/.test(text))
            {
                panel["windowClose"]();
                logLine("[日常奖励弹窗] 已关闭：" + text);
                if (_dailyState == "FIGHT" || _dailyState == "SETTLE") _dailySawReward = true;
            }
        }

        private function dailyClaim(now:int):void
        {
            var model:* = dailyInstance("data.medal.MedalModel");
            if (_dailyRewardPending)
            {
                var pending:Object = _dailyRewardPending;
                var list:Array = pending.type == 1 ? model["list1"] : model["list2"];
                for each (var reward:Array in list)
                    if (int(reward[3]) == pending.level && int(reward[1]) == 1)
                    {
                        logLine("[日常领奖成功] " + (pending.type == 1 ? "今日" : "本周") + " level=" + pending.level);
                        _dailyRewardPending = null; break;
                    }
                if (_dailyRewardPending && now - int(pending.at) < 10000) return;
                if (_dailyRewardPending)
                {
                    _dailySummary.push("奖励领取未确认：type=" + pending.type + " level=" + pending.level);
                    _dailyRewardPending = null;
                }
            }
            for (var type:int = 1; type <= 2; type++)
            {
                list = type == 1 ? model["list1"] : model["list2"];
                var value:int = type == 1 ? int(model["daily"]) : int(model["weekly"]);
                for each (reward in list)
                {
                    var key:String = type + ":" + reward[3];
                    if (int(reward[1]) == 1 || int(reward[0]) > value || _dailyRewardTried[key]) continue;
                    _dailyRewardTried[key] = true;
                    _dailyRewardPending = {type:type, level:int(reward[3]), at:now};
                    dailySend("net.protocol.achieve.Send", "getActAward", [int(reward[3]),type]);
                    logLine("[日常领奖] " + (type == 1 ? "今日" : "本周") + " 活跃度=" + value + " 门槛=" + reward[0]);
                    return;
                }
            }
            dailyStop("日常流程结束；今日活跃度=" + model["daily"] + " 本周活跃度=" + model["weekly"]);
        }

        // ===== Ctrl+F1 城池征战 =====
        private function toggleCampaign():void
        {
            if (_zcOn)
            {
                _zcOn = false;
                if (_zcTickId >= 0)
                {
                    clearInterval(_zcTickId);
                    _zcTickId = -1;
                }
                zcCloseAttackPanel();
                zcSetState(ZC_OFF);
                _zcMsg = "已停止（可随时 Ctrl+F1 再开）";
                logLine("城池征战已停止（完成 " + _zcRounds + " 轮）");
                hudUpdate();
                return;
            }
            zcInstallHooks();
            if (_dailyOn) dailyStop("切换到城池征战");
            _zcOn = true;
            _zcRounds = 0;
            _zcDonateFails = 0;
            _zcGotMatch = false;
            _zcEnteredRoom = false;
            _zcSearchEnsureDone = false;
            _zcChallengeRetried = false;
            _zcEvaluateAuto = false;
            _zcLastHeartbeat = getTimer();
            logLine("城池征战启动：先刷新城池数据…");
            zcRequestData();
            zcSetState(ZC_PREP);
            if (_zcTickId < 0)
            {
                _zcTickId = setInterval(zcTick, ZC_TICK_MS);
            }
            hudUpdate();
        }

        private function zcSetState(s:int):void
        {
            if (_zcState != s)
            {
                logLine("【状态】" + zcStateNameByInt(_zcState) + " → " + zcStateNameByInt(s));
            }
            _zcState = s;
            _zcSince = getTimer();
            _zcGotMatch = false;
            _zcEnteredRoom = false;
            _zcSearchEnsureDone = false;
            _zcChallengeRetried = false;
            if (s == ZC_MAINTAIN)
            {
                _zcMaintainStep = MT_UPGRADE;
            }
            if (s == ZC_OFF)
            {
                _zcMsg = "未运行（Ctrl+F1 开启）";
            }
        }

        private function zcStateNameByInt(s:int):String
        {
            switch (s)
            {
                case ZC_PREP: return "刷新数据";
                case ZC_REPAIR: return "修墙";
                case ZC_SEARCH: return "匹配";
                case ZC_CHALLENGE: return "进本";
                case ZC_FIGHT: return "战斗";
                case ZC_COOLDOWN: return "冷却";
                case ZC_RETRY: return "重试等待";
                case ZC_MAINTAIN: return "仓库维护";
            }
            return "未运行";
        }

        private function zcStateName():String
        {
            return zcStateNameByInt(_zcState);
        }

        private function zcTick():void
        {
            if (!_zcOn)
            {
                return;
            }
            var now:int = getTimer();
            var inRoom:Boolean = zcIsInRoom();

            // 房间进出沿检测（详细日志）
            if (inRoom != _zcLastInRoom)
            {
                if (inRoom)
                {
                    _zcRoomEnterAt = now;
                    logLine("◈ 检测到进入房间 isInRoom=true（" + (now - _t0) / 1000 + "s）");
                }
                else
                {
                    _zcRoomExitAt = now;
                    logLine("◈ 检测到离开房间 isInRoom=false（距进房 "
                        + (_zcRoomEnterAt > 0 ? (now - _zcRoomEnterAt) / 1000 : -1) + "s）");
                }
                _zcLastInRoom = inRoom;
            }

            // 手动/意外进了别的战斗：等打完
            if ((_zcState == ZC_PREP || _zcState == ZC_COOLDOWN || _zcState == ZC_RETRY
                || _zcState == ZC_MAINTAIN) && inRoom)
            {
                _zcMsg = "等待当前战斗结束…";
                zcAutoConfirmEvaluate();
                return;
            }

            // 心跳日志（SEARCH/CHALLENGE/FIGHT 每15秒）
            if (now - _zcLastHeartbeat > ZC_HEARTBEAT_MS)
            {
                _zcLastHeartbeat = now;
                var wareHb:Object = zcWare();
                logLine("♥ 心跳[" + zcStateName() + "] inRoom=" + inRoom
                    + " 仓库=" + wareHb.used + "/" + wareHb.cap
                    + " 耐久=" + zcWallDuration() + "% 轮数=" + _zcRounds);
            }

            switch (_zcState)
            {
                case ZC_PREP:
                    if (now - _zcSince < ZC_PREP_WAIT)
                    {
                        _zcMsg = "刷新城池数据…";
                        return;
                    }
                    var stopp:String = zcCheckStop();
                    if (stopp)
                    {
                        zcStop(stopp);
                        return;
                    }
                    // 仓库满 → 优先升级/捐献腾地方，而不是直接停
                    var ware:Object = zcWare();
                    if (ware.full)
                    {
                        logLine("仓库已满（" + ware.used + "/" + ware.cap + "）→ 进入维护（升级/捐献）");
                        zcSetState(ZC_MAINTAIN);
                        return;
                    }
                    if (zcWallDuration() < ZC_WALL_FIX_AT && _zcDonateFails < ZC_DONATE_FAIL_MAX)
                    {
                        if (zcStartRepair())
                        {
                            zcSetState(ZC_REPAIR);
                            return;
                        }
                    }
                    if (zcStartSearch())
                    {
                        zcSetState(ZC_SEARCH);
                        logLine("已打开征战界面（耐久 " + zcWallDuration()
                            + "%，肉块 " + zcAttackFood() + "，仓库 " + ware.used + "/" + ware.cap + "）");
                    }
                    else
                    {
                        zcStop("打开征战界面失败（openMainPanel 未弹出面板）");
                    }
                    break;

                case ZC_MAINTAIN:
                    zcMaintainTick(now);
                    break;

                case ZC_REPAIR:
                    if (_zcDonateRet != -9999)
                    {
                        var ret:int = _zcDonateRet;
                        _zcDonateRet = -9999;
                        if (ret == 1)
                        {
                            _zcDonateFails = 0;
                            logLine("✓ 城墙维修成功（回包=1），复查耐久…");
                        }
                        else
                        {
                            _zcDonateFails++;
                            logLine("✗ 城墙维修失败，回包=" + ret
                                + (_zcDonateFails >= ZC_DONATE_FAIL_MAX ? "（已达上限，不再自动维修）" : ""));
                        }
                        zcSetState(ZC_PREP);
                        return;
                    }
                    if (now - _zcSince > ZC_REPAIR_WAIT)
                    {
                        _zcDonateFails++;
                        logLine("✗ 维修城墙无回包（等待超时），失败 " + _zcDonateFails + " 次");
                        zcSetState(ZC_PREP);
                    }
                    break;

                case ZC_SEARCH:
                    // 自动确认结算面板（防止残留）
                    zcAutoConfirmEvaluate();
                    // 进本按钮兜底：匹配5秒无果且面板在，点一次「继续寻找」
                    if (!_zcSearchEnsureDone && !_zcGotMatch
                        && now - _zcSince > ZC_SEARCH_ENSURE_CLICK)
                    {
                        _zcSearchEnsureDone = true;
                        if (zcClickAttackBtn("fla_btnContinue"))
                        {
                            logLine("匹配5秒无30509回包 → 已兜底点击「继续寻找」");
                        }
                        else
                        {
                            var pChk:* = zcFindAttackPanel();
                            logLine("匹配5秒无回包且找不到继续寻找按钮（面板" +
                                (pChk ? "在但按钮不可点" : "不在）") + "）");
                        }
                    }
                    if (_zcGotMatch)
                    {
                        var myId:int = zcMyId();
                        if (_zcMatchPid != myId)
                        {
                            zcDoChallenge();
                            logLine("✓ 匹配成功（城主id=" + _zcMatchPid + "，我的id=" + myId + "）→ 自动挑战");
                        }
                        else
                        {
                            logLine("✓ 匹配到自己的城池（id=" + _zcMatchPid + "），游戏自动进本");
                        }
                        zcSetState(ZC_CHALLENGE);
                        return;
                    }
                    if (now - _zcSince > ZC_SEARCH_TIMEOUT)
                    {
                        logLine("✗ 匹配超时（" + (ZC_SEARCH_TIMEOUT / 1000) + "秒）→ 关面板重试");
                        zcCloseAttackPanel();
                        zcSetState(ZC_RETRY);
                    }
                    break;

                case ZC_CHALLENGE:
                    zcAutoConfirmEvaluate();
                    if (inRoom)
                    {
                        zcSetState(ZC_FIGHT);
                        _zcEnteredRoom = true;
                        _zcSince = now;
                        logLine("✓ 已进入征战副本 " + ZC_PASS_ID + "，开始自动战斗（自动放技能）");
                        return;
                    }
                    if (now - _zcSince > ZC_CHALLENGE_TIMEOUT)
                    {
                        if (!_zcChallengeRetried)
                        {
                            _zcChallengeRetried = true;
                            logLine("✗ 进本超时（" + (ZC_CHALLENGE_TIMEOUT / 1000)
                                + "秒）→ 再发一次挑战请求");
                            zcDoChallenge();
                            _zcSince = now;
                        }
                        else
                        {
                            logLine("✗ 进本二次超时 → 关面板重试");
                            zcCloseAttackPanel();
                            zcSetState(ZC_RETRY);
                        }
                    }
                    break;

                case ZC_FIGHT:
                    // 自动确认「获得战斗奖励」面板
                    if (zcAutoConfirmEvaluate())
                    {
                        if (!_zcEvaluateAuto)
                        {
                            _zcEvaluateAuto = true;
                            logLine("✓ 已自动点击结算确认按钮");
                        }
                    }
                    // 自动放技能
                    if (now - _zcSkillLast >= ZC_SKILL_INTERVAL_MS)
                    {
                        _zcSkillLast = now;
                        zcCastSkills();
                    }
                    if (!inRoom)
                    {
                        _zcRounds++;
                        _zcEvaluateAuto = false;
                        var ware2:Object = zcWare();
                        logLine("══ 第 " + _zcRounds + " 轮结束　仓库 " + ware2.used + "/" + ware2.cap
                            + (ware2.full ? "（已满→将维护）" : "") + " ══");
                        zcSetState(ZC_COOLDOWN);
                        return;
                    }
                    if (now - _zcSince > ZC_FIGHT_TIMEOUT)
                    {
                        logLine("✗ 战斗超时（" + (ZC_FIGHT_TIMEOUT / 60000) + "分钟）→ 强制离开副本");
                        zcLeaveInstance();
                        zcSetState(ZC_COOLDOWN);
                    }
                    break;

                case ZC_COOLDOWN:
                    zcAutoConfirmEvaluate();
                    if (inRoom)
                    {
                        return;
                    }
                    // 等加载动画/结算完全退出再开下一轮
                    if (now - _zcSince >= ZC_COOLDOWN_WAIT)
                    {
                        logLine("冷却结束，刷新数据准备下一轮");
                        zcRequestData();
                        zcSetState(ZC_PREP);
                    }
                    else
                    {
                        _zcMsg = "等待结算/加载完成…（" + (ZC_COOLDOWN_WAIT - (now - _zcSince)) / 1000 + "s）";
                    }
                    break;

                case ZC_RETRY:
                    if (now - _zcSince >= ZC_RETRY_WAIT)
                    {
                        logLine("重试等待结束，刷新数据");
                        zcRequestData();
                        zcSetState(ZC_PREP);
                    }
                    break;
            }
        }

        // ===== 仓库维护：升级建筑 → 捐献神军营 =====
        private function zcMaintainTick(now:int):void
        {
            var ware:Object;
            switch (_zcMaintainStep)
            {
                case MT_UPGRADE:
                    logLine("── 维护步骤1/4：尝试升级建筑 ──");
                    logLine(zcTryUpgradeBuildings());
                    _zcMaintainStep = MT_WAIT_UPGRADE;
                    _zcSince = now;
                    break;
                case MT_WAIT_UPGRADE:
                    if (now - _zcSince < ZC_MAINTAIN_UPGRADE_WAIT)
                    {
                        _zcMsg = "等待升级回包…";
                        return;
                    }
                    ware = zcWare();
                    logLine("升级后仓库 " + ware.used + "/" + ware.cap + (ware.full ? "（仍满）" : "（已腾出空间✓）"));
                    if (!ware.full)
                    {
                        logLine("维护完成，继续征战");
                        zcSetState(ZC_PREP);
                        return;
                    }
                    _zcMaintainStep = MT_DONATE;
                    break;
                case MT_DONATE:
                    logLine("── 维护步骤2/4：尝试神军营捐献 ──");
                    logLine(zcTryGodCampDonate());
                    _zcMaintainStep = MT_WAIT_DONATE;
                    _zcSince = now;
                    break;
                case MT_WAIT_DONATE:
                    if (now - _zcSince < ZC_MAINTAIN_DONATE_WAIT)
                    {
                        _zcMsg = "等待捐献回包…";
                        return;
                    }
                    ware = zcWare();
                    logLine("捐献后仓库 " + ware.used + "/" + ware.cap + (ware.full ? "（仍满）" : "（已腾出空间✓）"));
                    if (!ware.full)
                    {
                        logLine("维护完成，继续征战");
                        zcSetState(ZC_PREP);
                        return;
                    }
                    _zcMaintainStep = MT_FINAL;
                    break;
                case MT_FINAL:
                    logLine("✗ 仓库仍满：升级与捐献都无法腾出空间 → 停止征战");
                    zcStop("仓库已满且无法通过升级/捐献腾出空间，请手动处理");
                    break;
            }
        }

        // 优先主城(1)/仓库(4)；都到25级后升产粮(3)/采石(2)
        private function zcTryUpgradeBuildings():String
        {
            try
            {
                var kdcI:* = zcKdc();
                var km:* = def("func.kingdom.KingdomModule");
                if (!kdcI || !km)
                {
                    return "升级模块未加载";
                }
                var order:Array = [1, 4];
                var lvHome:int = int(kdcI["getBuildingLevel"](1));
                var lvStore:int = int(kdcI["getBuildingLevel"](4));
                if (lvHome >= ZC_BUILDING_MAX && lvStore >= ZC_BUILDING_MAX)
                {
                    order = [3, 2];
                    logLine("主城/仓库已满" + ZC_BUILDING_MAX + "级，改为升产粮坊(3)/采石场(2)"
                        + "（当前 产粮=" + int(kdcI["getBuildingLevel"](3))
                        + " 采石=" + int(kdcI["getBuildingLevel"](2)) + "）");
                }
                else
                {
                    logLine("升级优先级：主城(Lv" + lvHome + ")/仓库(Lv" + lvStore + ")");
                }
                var names:Object = { 1: "主城", 2: "采石场", 3: "产粮坊", 4: "仓库" };
                var results:Array = [];
                for (var i:int = 0; i < order.length; i++)
                {
                    var bid:int = int(order[i]);
                    var lv:int = int(kdcI["getBuildingLevel"](bid));
                    if (lv >= ZC_BUILDING_MAX)
                    {
                        results.push(names[bid] + "已满" + ZC_BUILDING_MAX + "级");
                        continue;
                    }
                    var code:int = int(kdcI["checkCanLevelUp"](bid));
                    if (code == 0)
                    {
                        var ok:Boolean = Boolean(km["getInstance"]()["requestLevelUp"](bid));
                        results.push(names[bid] + " Lv" + lv + "→" + (lv + 1) + (ok ? " 已发升级" : " 发送失败"));
                    }
                    else
                    {
                        results.push(names[bid] + " Lv" + lv + " 不可升级(code=" + code + ")");
                    }
                }
                return "升级结果：" + results.join("；");
            }
            catch (err:Error)
            {
                return "升级异常：" + err.message;
            }
            return "升级异常：未知";
        }

        // 捐献多余石料/肉块给神军营（1贡献=1石/肉，神军石1=2000贡献，日上限5000）
        private function zcTryGodCampDonate():String
        {
            try
            {
                var gc:* = def("func.barracks.godCamp.GodCampControl");
                var gs:* = def("func.barracks.protocal.GodCampSend");
                var kdcI:* = zcKdc();
                if (!gc || !gs || !kdcI)
                {
                    return "神军营模块未加载（未加入军营则无法捐献）";
                }
                var funcData:* = gc["getInstance"]()["godCampFuncData"];
                if (!funcData)
                {
                    return "未查询到军营数据（可能未加入神军营）";
                }
                var member:* = funcData["myMemberData"];
                if (!member)
                {
                    return "军营成员数据未加载";
                }
                var donateToday:int = int(member["donateToday"]);
                var remain:int = ZC_GODCAMP_DAILY - donateToday;
                if (remain <= 0)
                {
                    return "今日贡献已达上限（" + donateToday + "/" + ZC_GODCAMP_DAILY + "）";
                }
                var stone:int = int(kdcI["getRealResNumByType"](33));
                var food:int = int(kdcI["getRealResNumByType"](34));
                var god:int = int(kdcI["getRealResNumByType"](36));
                var ware:Object = zcWare();
                var freeNeeded:int = int(ware.used) - int(ware.cap) + 600;
                if (freeNeeded < 100)
                {
                    freeNeeded = 100;
                }
                // 保留最低肉块（征战还要用）
                var foodAvail:int = food - ZC_DONATE_KEEP_FOOD;
                if (foodAvail < 0)
                {
                    foodAvail = 0;
                }
                var n33:int = Math.min(stone, freeNeeded, remain);
                var n34:int = Math.min(foodAvail, freeNeeded - n33, remain - n33);
                if (n33 < 1 && n34 < 1)
                {
                    return "无可捐献（石=" + stone + " 肉=" + food + " 剩余贡献额度=" + remain + "）";
                }
                gs["request_barracks_donate"](n33, n34, 0);
                return "已发捐献：石料" + n33 + " 肉块" + n34
                    + "（今日贡献 " + donateToday + " + " + (n33 + n34) + "，额度余 " + (remain - n33 - n34) + "）";
            }
            catch (err:Error)
            {
                return "捐献异常：" + err.message;
            }
            return "捐献异常：未知";
        }

        // ===== 战斗内自动放技能（模拟按键，走游戏全部校验）=====
        private function zcCastSkills():void
        {
            try
            {
                var kc:* = def("control.KeyControl");
                if (!kc)
                {
                    return;
                }
                var keys:Array = [
                    int(kc["gAttack_Code"]),
                    int(kc["gAttack_1Code"]),
                    int(kc["gAttack_2Code"]),
                    int(kc["gAttack_3Code"]),
                    int(kc["gAttack_4Code"]),
                    int(kc["gAttack_5Code"]),
                    int(kc["gAttack_6Code"])
                ];
                var casted:int = 0;
                for (var i:int = 0; i < keys.length; i++)
                {
                    var k:int = int(keys[i]);
                    if (k > 0)
                    {
                        kc["doKeyDown"](k);
                        kc["doKeyUp"](k);
                        casted++;
                    }
                }
            }
            catch (err:Error)
            {
            }
        }

        // ===== 自动确认「获得战斗奖励」结算面板 =====
        private function zcAutoConfirmEvaluate():Boolean
        {
            try
            {
                var cls:* = def("func.kingdom.kingdomAttack.KingdomAttackEvaluate");
                if (!cls || !stage)
                {
                    return false;
                }
                var p:* = zcFindChild(stage, cls);
                if (!p)
                {
                    return false;
                }
                // 优先找确认按钮 fla_btnClose 派发点击（等效 onConfirmClick → leaveInstance）
                var btn:* = zcFindChildByName(p as DisplayObjectContainer, "fla_btnClose");
                if (btn)
                {
                    btn.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true, false, 0, 0, null, false, false, false, false, 1));
                    return true;
                }
                // 兜底：windowClose + 自己发 leaveInstance
                logLine("结算面板在但找不到确认按钮 → windowClose+leaveInstance 兜底");
                try
                {
                    p["windowClose"]();
                }
                catch (e1:Error)
                {
                }
                zcLeaveInstance();
                return true;
            }
            catch (err:Error)
            {
            }
            return false;
        }

        // ===== 停止条件（仓库满不再直接停，改走维护）=====
        private function zcCheckStop():String
        {
            try
            {
                var gdc:* = def("data.GameData");
                var me:* = gdc ? gdc["me"] : null;
                if (!me)
                {
                    return "未进入游戏";
                }
                if (int(me["country"]) == 0)
                {
                    return "未加入国家（请先点主城选择国家）";
                }
                try
                {
                    var sm:* = def("data.soul.SoulModel");
                    var sid:int = int(sm["getInstance"]()["getCurSoulId"]());
                    var soul:* = sm["getInstance"]()["getSoul"](sid);
                    if (soul && soul["ball"]
                        && (Boolean(soul["ball"]["stagePayOver"]) || Boolean(soul["ball"]["veteranOver"])))
                    {
                        return "出战武魂已过期，请续期后再征战";
                    }
                }
                catch (e1:Error)
                {
                }
                var kdcI:* = zcKdc();
                if (!kdcI)
                {
                    return "城池数据未加载（请先进一次城池）";
                }
                var food:int = int(kdcI["getRealResNumByType"](34));
                var need:int = zcAttackFood();
                if (food < need)
                {
                    return "征战所需肉块不足（" + food + "/" + need + "），请自行补充后再开";
                }
            }
            catch (err:Error)
            {
                return "检查失败：" + err.message;
            }
            return null;
        }

        // ===== 数据辅助 =====
        private function zcWare():Object
        {
            var o:Object = { used: 0, cap: 0, full: false, ok: false };
            try
            {
                var kdcI:* = zcKdc();
                if (!kdcI)
                {
                    return o;
                }
                var stone:int = int(kdcI["getRealResNumByType"](33));
                var food:int = int(kdcI["getRealResNumByType"](34));
                var bar:int = int(kdcI["getRealResNumByType"](36));
                var store:* = kdcI["getBuildingData"](4);
                var cap:int = store ? int(store["currentStorage"]) : 0;
                o.used = stone + food + bar;
                o.cap = cap;
                o.full = cap > 0 && int(o.used) >= cap;
                o.ok = cap > 0;
            }
            catch (err:Error)
            {
            }
            return o;
        }

        private function zcKdc():*
        {
            try
            {
                var kdc:* = def("func.kingdom.data.KingdomDataControl");
                return kdc ? kdc["getInstance"]() : null;
            }
            catch (err:Error)
            {
            }
            return null;
        }

        private function zcWall():*
        {
            try
            {
                var kdcI:* = zcKdc();
                return kdcI ? kdcI["getBuildingData"](6) : null;
            }
            catch (err:Error)
            {
            }
            return null;
        }

        private function zcWallDuration():int
        {
            var w:* = zcWall();
            return w ? int(w["duration"]) : -1;
        }

        private function zcAttackFood():int
        {
            var w:* = zcWall();
            return w ? int(int(w["level"]) * 20) : 0;
        }

        private function zcMyId():int
        {
            try
            {
                var gdc:* = def("data.GameData");
                return gdc ? int(gdc["g_id"]) : 0;
            }
            catch (err:Error)
            {
            }
            return 0;
        }

        private function zcIsInRoom():Boolean
        {
            try
            {
                var rc:* = def("control.room.RoomControl");
                return rc ? Boolean(rc["getInstance"]()["isInRoom"]) : false;
            }
            catch (err:Error)
            {
            }
            return false;
        }

        private function zcRequestData():void
        {
            try
            {
                var ks:* = def("net.protocol.kingdom.KingdomSend");
                if (ks)
                {
                    ks["requestAllData"](zcMyId());
                    logLine("已请求城池全量数据(30466)");
                }
            }
            catch (err:Error)
            {
                logLine("请求城池数据失败：" + err.message);
            }
        }

        // 等同点城池底部「征战」；先关一遍面板重置 m_isInLife，否则第二轮不会自动 startSearch
        private function zcStartSearch():Boolean
        {
            try
            {
                var hadPanel:Boolean = zcFindAttackPanel() != null;
                zcCloseAttackPanel();
                if (hadPanel)
                {
                    logLine("开战前面板已存在 → 先 windowClose 重置 m_isInLife");
                }
                var kac:* = def("func.kingdom.kingdomAttack.KingdomAttackControl");
                if (!kac)
                {
                    return false;
                }
                kac["getInstance"]()["openMainPanel"]();
                return true;
            }
            catch (err:Error)
            {
                logLine("打开征战界面异常：" + err.message);
                return false;
            }
            return false;
        }

        private function zcDoChallenge():void
        {
            try
            {
                var rc:* = def("control.room.RoomControl");
                if (rc)
                {
                    rc["getInstance"]()["requestAccessToOnePass"](ZC_PASS_ID);
                    logLine("已发 requestAccessToOnePass(" + ZC_PASS_ID + ")");
                }
            }
            catch (err:Error)
            {
                logLine("发起挑战失败：" + err.message);
            }
        }

        private function zcLeaveInstance():void
        {
            try
            {
                var send:* = def("net.protocol.map.Send");
                if (send)
                {
                    send["leaveInstance"]();
                    logLine("已发 leaveInstance 离开副本");
                }
            }
            catch (err:Error)
            {
                logLine("离开副本失败：" + err.message);
            }
        }

        private function zcStartRepair():Boolean
        {
            try
            {
                var wall:* = zcWall();
                var kdcI:* = zcKdc();
                if (!wall || !kdcI)
                {
                    return false;
                }
                var dur:int = int(wall["duration"]);
                var stone:int = int(kdcI["getRealResNumByType"](33));
                if (stone < 10)
                {
                    logLine("城墙耐久 " + dur + "% 需维修，但石料不足（" + stone + "），跳过");
                    return false;
                }
                var per10:int = 0;
                try
                {
                    var kwc:* = def("func.kingdom.data.KingdomWallConfigData");
                    var item:* = kwc["getInstance"]()["getItem"](int(wall["level"]));
                    per10 = item ? int(item["durationPer10"]) : 0;
                }
                catch (e1:Error)
                {
                }
                if (per10 <= 0)
                {
                    per10 = 5;
                }
                var need:int = Math.ceil((100 - dur) / per10) * 10;
                var donateNum:int = need;
                if (donateNum > stone)
                {
                    donateNum = int(stone / 10) * 10;
                }
                if (donateNum < 10)
                {
                    return false;
                }
                var ks:* = def("net.protocol.kingdom.KingdomSend");
                if (!ks)
                {
                    return false;
                }
                _zcDonateRet = -9999;
                ks["requestUnifyDonate"](donateNum);
                logLine("自动维修城墙：耐久 " + dur + "% → 捐赠石料 " + donateNum
                    + "（约 +" + int(donateNum / 10 * per10) + "%）");
                return true;
            }
            catch (err:Error)
            {
                logLine("维修城墙异常：" + err.message);
                return false;
            }
            return false;
        }

        private function zcStop(msg:String):void
        {
            _zcOn = false;
            if (_zcTickId >= 0)
            {
                clearInterval(_zcTickId);
                _zcTickId = -1;
            }
            zcCloseAttackPanel();
            zcSetState(ZC_OFF);
            _zcMsg = "已停止：" + msg;
            logLine("城池征战停止：" + msg);
        }

        // ===== Ctrl+F2 天命兽剧情副本 =====
        // 流程：PREP(体力/能量维护) → MAP(开天命兽图) → SELECT(取下一个剧情id)
        //       → ENTER(requestAccessToOnePass+进本) → LOADING → FIGHT(蓄力I/CD跑位/走向传送门)
        //       → EVALUATE(点快进) → REWARD(抽牌+确定) → EXIT(leaveInstance) → 循环
        // 能量满(nowExp>=maxExp) → GP升备选武魂；体力不足 → 吃活力果
        private function toggleTM():void
        {
            if (_tmOn)
            {
                _tmOn = false;
                if (_tmTickId >= 0)
                {
                    clearInterval(_tmTickId);
                    _tmTickId = -1;
                }
                tmReleaseMove();
                tmSetState(TM_OFF);
                _tmMsg = "已停止（Ctrl+F2 再开）";
                logLine("天命兽剧情已停止（完成 " + _tmRounds + " 次）");
                hudUpdate();
                return;
            }
            // 与城池征战互斥
            if (_zcOn)
            {
                logLine("城池征战运行中，先 Ctrl+F1 关闭再开天命兽");
                return;
            }
            tmInstallHooks();
            _tmOn = true;
            _tmRounds = 0;
            _tmDungeonIdx = 0;
            _tmDungeonList = [];
            _tmDungeonInfoList = [];
            _tmDungeonNames = [];
            _tmDungeonClears = 0;
            _tmReviveClicked = false;
            _tmStage = 0;
            _tmChargeCount = 0;
            _tmCharging = false;
            _tmAiSent = false;
            _tmRewardHandled = false;
            _tmEvalHandled = false;
            _tmGpBusy = false;
            _tmDiscoverTried = false;
            _tmHeartbeat = getTimer();
            _tmLastInRoom = zcIsInRoom();
            logLine("天命兽剧情启动：先检查体力/能量…");
            tmSetState(TM_PREP);
            if (_tmTickId < 0)
            {
                _tmTickId = setInterval(tmTick, TM_TICK_MS);
            }
            hudUpdate();
        }

        private function tmStop(msg:String):void
        {
            _tmOn = false;
            if (_tmTickId >= 0)
            {
                clearInterval(_tmTickId);
                _tmTickId = -1;
            }
            tmReleaseMove();
            tmSetState(TM_OFF);
            _tmMsg = "已停止：" + msg;
            logLine("天命兽剧情停止：" + msg);
        }

        private function tmSetState(s:int):void
        {
            if (_tmState != s)
            {
                logLine("【天命】" + tmStateNameByInt(_tmState) + " → " + tmStateNameByInt(s));
            }
            _tmState = s;
            _tmSince = getTimer();
            if (s == TM_FIGHT)
            {
                _tmStage = 1;
                _tmAiSent = false;
                _tmCharging = false;
                _tmChargeCount = 0;
                _tmEvalHandled = false;
                _tmRewardHandled = false;
                _tmPortalId = -1;
                _tmStageEnterAt = getTimer();
            }
            if (s == TM_OFF)
            {
                _tmMsg = "未运行（Ctrl+F2 开启）";
            }
        }

        private function tmStateNameByInt(s:int):String
        {
            switch (s)
            {
                case TM_PREP: return "准备";
                case TM_MAP: return "开地图";
                case TM_SELECT: return "选副本";
                case TM_ENTER: return "进本";
                case TM_LOADING: return "加载";
                case TM_FIGHT: return "战斗";
                case TM_EVALUATE: return "评价";
                case TM_REWARD: return "抽牌";
                case TM_EXIT: return "退出";
                case TM_GP: return "GP升级";
                case TM_RETRY: return "重试";
                case TM_CLOSE_POPUP: return "关弹窗";
            }
            return "未运行";
        }

        private function tmTick():void
        {
            // 无论 TM 是否开启，都周期性关闭断线重连等 BasicPrompt 弹窗
            if (tmConfirmBasicPrompt())
            {
                logLine("已自动关闭 BasicPrompt 弹窗（断线重连/系统提示）");
            }
            if (!_tmOn)
            {
                return;
            }
            var now:int = getTimer();
            var inRoom:Boolean = zcIsInRoom();

            // 房间沿检测
            if (inRoom != _tmLastInRoom)
            {
                logLine("◈ 天命 isInRoom=" + inRoom + (inRoom ? "（进房）" : "（离房）"));
                _tmLastInRoom = inRoom;
            }

            // 任何状态下检测并关闭解放/魂力弹窗
            if (_tmState != TM_CLOSE_POPUP && _tmState != TM_GP)
            {
                if (tmCloseSoulPopups())
                {
                    logLine("检测到武魂解放弹窗 → 已关闭");
                }
            }

            // 死亡复活面板（PanelSOS）处理：有复活币直接复活，无币判本场失败
            if (inRoom && tmHandleDeath(now))
            {
                return;
            }

            // 心跳
            if (now - _tmHeartbeat > 15000)
            {
                _tmHeartbeat = now;
                logLine("♥ 天命心跳[" + tmStateNameByInt(_tmState) + "] inRoom=" + inRoom
                    + " 体力=" + tmVit() + "/" + tmMaxVit()
                    + " 能量=" + tmEnergy() + "/" + tmMaxEnergy()
                    + " 副本#" + (_tmDungeonIdx + 1) + "/" + Math.max(_tmDungeonList.length, 1)
                    + " 本副本=" + _tmDungeonClears + "/" + TM_CLEARS_PER_DUNGEON
                    + " 关卡=" + _tmStage + " 完成=" + _tmRounds);
            }

            switch (_tmState)
            {
                case TM_PREP:
                    tmPrepTick(now, inRoom);
                    break;
                case TM_MAP:
                    tmMapTick(now);
                    break;
                case TM_SELECT:
                    tmSelectTick(now);
                    break;
                case TM_ENTER:
                    tmEnterTick(now, inRoom);
                    break;
                case TM_LOADING:
                    tmLoadingTick(now, inRoom);
                    break;
                case TM_FIGHT:
                    tmFightTick(now, inRoom);
                    break;
                case TM_EVALUATE:
                    tmEvaluateTick(now, inRoom);
                    break;
                case TM_REWARD:
                    tmRewardTick(now, inRoom);
                    break;
                case TM_EXIT:
                    tmExitTick(now, inRoom);
                    break;
                case TM_GP:
                    tmGpTick(now, inRoom);
                    break;
                case TM_RETRY:
                    if (now - _tmSince >= TM_RETRY_WAIT)
                    {
                        logLine("天命重试等待结束");
                        tmSetState(TM_PREP);
                    }
                    break;
            }
        }

        // ===== PREP：体力/能量维护后进入地图 =====
        private function tmPrepTick(now:int, inRoom:Boolean):void
        {
            if (inRoom)
            {
                _tmMsg = "等待离开房间…";
                return;
            }
            if (now - _tmSince < TM_PREP_WAIT)
            {
                _tmMsg = "检查体力/能量…";
                return;
            }
            // 能量满 → GP升级（优先，升级完回来继续）
            if (tmEnergy() >= tmMaxEnergy() && tmMaxEnergy() > 0)
            {
                logLine("能量已满（" + tmEnergy() + "/" + tmMaxEnergy() + "）→ GP升级备选武魂");
                tmSetState(TM_GP);
                return;
            }
            // 体力不足 → 吃活力果
            if (tmVit() < TM_VIT_MIN && now - _tmVitUsedAt > 8000)
            {
                if (tmUseVitalityFruit())
                {
                    _tmVitUsedAt = now;
                    _tmMsg = "已使用活力果，等待恢复…";
                    return;
                }
                else if (tmVit() <= 0)
                {
                    tmStop("体力为0且找不到活力果，请手动补充");
                    return;
                }
            }
            // 打开天命兽地图
            if (tmOpenBeastMap())
            {
                logLine("已请求打开天命兽地图");
                tmSetState(TM_MAP);
            }
            else
            {
                logLine("打开天命兽地图失败 → 重试");
                tmSetState(TM_RETRY);
            }
        }

        // ===== MAP：等地图数据加载，发现剧情副本列表 =====
        private function tmMapTick(now:int):void
        {
            if (now - _tmSince < TM_MAP_WAIT)
            {
                _tmMsg = "等待天命兽地图数据…";
                return;
            }
            if (!_tmDiscoverTried || _tmDungeonList.length == 0)
            {
                _tmDiscoverTried = true;
                tmDiscoverDungeons();
            }
            if (_tmDungeonList.length > 0)
            {
                logLine("发现 " + _tmDungeonList.length + " 个剧情副本：" + _tmDungeonList.join(","));
                if (_tmDungeonIdx >= _tmDungeonList.length)
                {
                    _tmDungeonIdx = 0;
                }
                tmSetState(TM_SELECT);
            }
            else
            {
                logLine("未能从地图数据发现剧情副本，尝试直接进入兜底列表");
                // 兜底：常见天命兽剧情id模式（100001,100011...或按图点）
                if (_tmDungeonList.length == 0)
                {
                    _tmDungeonList = tmFallbackDungeonList();
                }
                if (_tmDungeonList.length > 0)
                {
                    logLine("兜底副本列表：" + _tmDungeonList.join(","));
                    tmSetState(TM_SELECT);
                }
                else
                {
                    tmStop("无法获取天命兽剧情副本列表");
                }
            }
        }

        // ===== SELECT：取出下一个待刷的剧情副本id =====
        private function tmSelectTick(now:int):void
        {
            if (now - _tmSince < TM_SELECT_WAIT)
            {
                _tmMsg = "选择剧情副本 " + (_tmDungeonIdx + 1) + "/" + _tmDungeonList.length;
                return;
            }
            if (_tmDungeonList.length == 0)
            {
                tmStop("副本列表为空");
                return;
            }
            // 轮完一圈，重置索引继续循环
            if (_tmDungeonIdx >= _tmDungeonList.length)
            {
                _tmDungeonIdx = 0;
                logLine("══ 所有剧情副本已刷完一轮，重新开始 ══");
            }
            var passId:int = int(_tmDungeonList[_tmDungeonIdx]);
            logLine("准备进入剧情副本 #" + (_tmDungeonIdx + 1) + "/" + _tmDungeonList.length
                + " id=" + passId);
            // 取消体验剧情（勾选框=看剧情；我们要 unchecked → catchLookBattleStory=1）
            tmUncheckStory();
            _tmEnterAttempts = 0;
            // _tmEnterFails 不在此重置——只有成功进本或换副本时才清零，
            // 这样同一副本反复超时/被拒时能累计到 2 次后跳过
            tmSetState(TM_ENTER);
        }

        // ===== ENTER：建房并进本 =====
        private function tmEnterTick(now:int, inRoom:Boolean):void
        {
            if (inRoom)
            {
                logLine("✓ 已进入房间/副本场景");
                _tmEnterFails = 0;
                tmSetState(TM_LOADING);
                return;
            }
            if (now - _tmSince < 300)
            {
                return;
            }
            var passId:int = int(_tmDungeonList[_tmDungeonIdx]);
            if (_tmEnterAttempts == 0)
            {
                _tmEnterAttempts = 1;
                // 先建房（requestAccessToOnePass 内部 requestCreatRoom）
                try
                {
                    var rc:* = def("control.room.RoomControl");
                    if (rc)
                    {
                        rc["getInstance"]()["requestAccessToOnePass"](passId);
                        logLine("已发 requestAccessToOnePass(" + passId + ")");
                    }
                }
                catch (err:Error)
                {
                    logLine("requestAccessToOnePass 异常：" + err.message);
                }
            }
            else if (_tmEnterAttempts == 1 && now - _tmSince > 2500)
            {
                // 2.5秒后尝试直接进本（有些模式建房后需再 requestEnterPass）
                _tmEnterAttempts = 2;
                try
                {
                    var rc2:* = def("control.room.RoomControl");
                    if (rc2)
                    {
                        rc2["getInstance"]()["requestEnterPass"](passId);
                        logLine("已发 requestEnterPass(" + passId + ")");
                    }
                }
                catch (err2:Error)
                {
                    logLine("requestEnterPass 异常：" + err2.message);
                }
            }
            // 期间可能弹出系统提示（天命兽等级不够等）→ 点确定继续 requestCreatRoom
            if (now - _tmSince > 3500 && tmConfirmBasicPrompt())
            {
                logLine("✓ 已点掉系统提示弹窗（确定继续）→ 等待进本");
                _tmSince = now;
                return;
            }
            if (now - _tmSince > TM_ENTER_WAIT)
            {
                _tmEnterFails++;
                if (_tmEnterFails >= 2)
                {
                    // 服务器持续拒绝（天命兽等级不够等）→ 跳过此副本
                    logLine("✗ 进本被拒（" + _tmEnterFails + "次）→ 跳过副本 #" + (_tmDungeonIdx + 1));
                    tmCloseSoulPopups();
                    _tmEnterFails = 0;
                    _tmDungeonClears = 0;
                    _tmDungeonIdx++;
                    if (_tmDungeonIdx >= _tmDungeonList.length)
                    {
                        _tmDungeonIdx = 0;
                        logLine("══ 所有剧情副本已尝试一轮（部分跳过），重新开始 ══");
                    }
                    tmSetState(TM_PREP);
                }
                else
                {
                    logLine("✗ 进本超时（attempts=" + _tmEnterAttempts + "）→ 关弹窗重试");
                    tmCloseSoulPopups();
                    tmSetState(TM_RETRY);
                }
            }
        }

        // ===== LOADING：等场景加载完成（isInRoom=true 且加载UI消失）=====
        private function tmLoadingTick(now:int, inRoom:Boolean):void
        {
            if (!inRoom)
            {
                // 还没进房间就掉了
                if (now - _tmSince > 5000)
                {
                    logLine("✗ 加载中失去房间 → 重试");
                    tmSetState(TM_RETRY);
                }
                return;
            }
            // 等场景加载稳定：进房后再等几秒让 AI 挂上
            if (now - _tmSince >= TM_AI_DELAY)
            {
                // 取消剧情时 RoomControl.onSwitchMap 会自动 requestAIStart；
                // 这里补发一次确保 AI 开启（幂等）
                if (!_tmAiSent)
                {
                    _tmAiSent = true;
                    tmSendAIStart();
                }
                logLine("✓ 场景加载完成，进入战斗（AI已请求，I技能蓄力开启）");
                tmSetState(TM_FIGHT);
                return;
            }
            if (now - _tmSince > TM_LOADING_TIMEOUT)
            {
                logLine("✗ 场景加载超时 → 强制退出重试");
                tmLeave();
                tmSetState(TM_RETRY);
            }
        }

        // ===== FIGHT：蓄力I技能 + CD期间跑位 + 走向传送门 =====
        private function tmFightTick(now:int, inRoom:Boolean):void
        {
            // 离开房间 = 本副本结束（可能直接退出或进结算）
            if (!inRoom)
            {
                logLine("★ 副本战斗结束（离开房间）→ 尝试处理结算");
                tmReleaseMove();
                tmSetState(TM_EVALUATE);
                return;
            }
            if (now - _tmSince > TM_FIGHT_TIMEOUT)
            {
                logLine("✗ 战斗超时(" + (TM_FIGHT_TIMEOUT / 1000) + "s) → 强制退出");
                tmLeave();
                tmSetState(TM_EVALUATE);
                return;
            }
            // 持续关解放弹窗
            tmCloseSoulPopups();
            // 检测是否出现了评价/抽牌面板（提前进入结算流程）
            if (tmFindEvaluatePanel() != null)
            {
                logLine("检测到评价面板 → 进入结算流程");
                tmReleaseMove();
                tmSetState(TM_EVALUATE);
                return;
            }
            if (tmFindRewardPanel() != null)
            {
                logLine("检测到抽牌面板 → 进入抽牌流程");
                tmReleaseMove();
                tmSetState(TM_REWARD);
                return;
            }
            // 技能逻辑
            tmSkillTick(now);
            // 朝传送门移动（在CD跑位时叠加方向）
            tmMoveTowardPortal(now);
        }

        // I技能：冷却好→长按3.1秒蓄力→松开；冷却中→随机跑位
        private function tmSkillTick(now:int):void
        {
            var kc:* = def("control.KeyControl");
            var smac:* = def("control.player.me.SkillMeActControl");
            if (!kc || !smac)
            {
                return;
            }
            var iKey:int = int(kc["gAttack_2Code"]); // I=73
            if (iKey <= 0)
            {
                iKey = 73;
            }
            // 查I技能CD
            var cd:int = 999;
            try
            {
                var ids:* = smac["getInstance"]()["getSkillArrByKeyCode"](iKey, false);
                if (ids && ids.length > 0)
                {
                    var gdc:* = def("data.GameData");
                    var skillList:* = gdc ? gdc["g_skillList"] : null;
                    if (skillList)
                    {
                        var sk:* = skillList["getSkill"](int(ids[0]));
                        if (sk)
                        {
                            cd = int(sk["coolTime"]);
                        }
                    }
                }
            }
            catch (err:Error)
            {
            }
            var ready:Boolean = (cd <= 0);
            if (_tmCharging)
            {
                // 蓄力中：保持按住，到时松开
                if (now - _tmChargeStart >= TM_I_HOLD_MS)
                {
                    kc["doKeyUp"](iKey);
                    _tmCharging = false;
                    _tmChargeCount++;
                    logLine("I技能蓄力释放完成（第" + _tmChargeCount + "次）CD≈" + cd + "ms");
                    tmReleaseMove();
                }
                return;
            }
            if (ready)
            {
                // 有传送门：不蓄力，交给 tmMoveTowardPortal
                if (_tmPortalId >= 0)
                {
                    return;
                }
                // 冷却好：先确认离怪够近，否则先追怪
                var nmNear:Object = tmNearestMonster();
                if (nmNear && nmNear.dist > 180)
                {
                    if (now - _tmLastSkill > 100)
                    {
                        _tmLastSkill = now;
                        tmChaseMonster(now);
                    }
                    return;
                }
                // 足够近：停止跑位，开始蓄力
                tmReleaseMove();
                kc["doKeyDown"](iKey);
                _tmCharging = true;
                _tmChargeStart = now;
                return;
            }
            // CD中：距离带走位（水平保持90~200，垂直贴近怪物Y上下摆动躲避）；无怪则站住（传送门由 tmMoveTowardPortal 处理）
            if (!_tmCharging && _tmPortalId < 0 && now - _tmLastSkill > 200)
            {
                _tmLastSkill = now;
                var nmCD:Object = tmNearestMonster();
                if (nmCD)
                {
                    tmKiteMonster(now, nmCD);
                }
                else
                {
                    tmReleaseMove();
                }
            }
        }

        // CD期间走位：水平保持 90~200 的距离带（太近后撤、太远接近，保证技能好了够得着），
        // 垂直贴近怪物Y；Y也对齐后在怪物Y轴上下摆动躲避攻击
        private function tmKiteMonster(now:int, nm:Object):void
        {
            try
            {
                var gdc:* = def("data.GameData");
                var me:* = gdc ? gdc["me"] : null;
                if (!me)
                {
                    return;
                }
                var kc:* = def("control.KeyControl");
                if (!kc)
                {
                    return;
                }
                if (now < _tmRunUntil)
                {
                    return; // 当前方向还在走
                }
                var dx:Number = Number(nm.x) - Number(me["x"]);
                var dy:Number = Number(nm.y) - Number(me["y"]);
                var adx:Number = Math.abs(dx);
                tmReleaseMove();
                var k:int = 0;
                if (adx < 90)
                {
                    // 太近会被打到 → 后撤
                    k = dx > 0 ? int(kc["gMoveLeftCode"]) : int(kc["gMoveRightCode"]);
                }
                else if (adx > 200)
                {
                    // 太远技能好了打不到 → 接近
                    k = dx > 0 ? int(kc["gMoveRightCode"]) : int(kc["gMoveLeftCode"]);
                }
                else if (Math.abs(dy) > 35)
                {
                    k = dy > 0 ? int(kc["gMoveDownCode"]) : int(kc["gMoveUpCode"]);
                }
                else
                {
                    // 距离带内且Y贴近 → 在怪物Y轴上下摆动
                    _tmRunDir = _tmRunDir == 0 ? 1 : 0;
                    k = _tmRunDir == 0 ? int(kc["gMoveUpCode"]) : int(kc["gMoveDownCode"]);
                }
                if (k > 0)
                {
                    kc["doKeyDown"](k);
                }
                _tmRunUntil = now + 250;
            }
            catch (err:Error)
            {
            }
        }

        // 找最近存活怪物；返回 {x,y,dist} 或 null
        private function tmNearestMonster():Object
        {
            try
            {
                var gdc:* = def("data.GameData");
                if (!gdc)
                {
                    return null;
                }
                var ml:* = gdc["g_monsterList"];
                if (!ml)
                {
                    return null;
                }
                var map:* = ml["map"];
                if (!map)
                {
                    return null;
                }
                var me:* = gdc["me"];
                if (!me)
                {
                    return null;
                }
                var px:Number = Number(me["x"]);
                var py:Number = Number(me["y"]);
                var bestX:Number = 0;
                var bestY:Number = 0;
                var bestD:Number = 1e18;
                var found:Boolean = false;
                for each (var m:* in map)
                {
                    if (!m)
                    {
                        continue;
                    }
                    if (Boolean(m["isDeath"]))
                    {
                        continue;
                    }
                    var hp:Number = Number(m["HP"]);
                    if (hp <= 0)
                    {
                        continue;
                    }
                    var mx:Number = Number(m["x"]);
                    var my:Number = Number(m["y"]);
                    var dx:Number = mx - px;
                    var dy:Number = my - py;
                    var d:Number = dx * dx + dy * dy;
                    if (d < bestD)
                    {
                        bestD = d;
                        bestX = mx;
                        bestY = my;
                        found = true;
                    }
                }
                if (!found)
                {
                    return null;
                }
                return { x: bestX, y: bestY, dist: Math.sqrt(bestD) };
            }
            catch (err:Error)
            {
            }
            return null;
        }

        // 朝最近存活怪移动（横版优先水平）
        private function tmChaseMonster(now:int):void
        {
            try
            {
                var nm:Object = tmNearestMonster();
                if (!nm)
                {
                    return;
                }
                var gdc:* = def("data.GameData");
                var me:* = gdc ? gdc["me"] : null;
                if (!me)
                {
                    return;
                }
                var dx:Number = Number(nm.x) - Number(me["x"]);
                var dy:Number = Number(nm.y) - Number(me["y"]);
                // 够近停住
                if (Math.abs(dx) < 90 && Math.abs(dy) < 70)
                {
                    tmReleaseMove();
                    return;
                }
                var kc:* = def("control.KeyControl");
                if (!kc)
                {
                    return;
                }
                tmReleaseMove();
                var kx:int = 0;
                var ky:int = 0;
                if (Math.abs(dx) > 40)
                {
                    kx = dx > 0 ? int(kc["gMoveRightCode"]) : int(kc["gMoveLeftCode"]);
                }
                if (Math.abs(dy) > 30)
                {
                    ky = dy > 0 ? int(kc["gMoveDownCode"]) : int(kc["gMoveUpCode"]);
                }
                if (kx > 0)
                {
                    kc["doKeyDown"](kx);
                }
                else if (ky > 0)
                {
                    kc["doKeyDown"](ky);
                }
                _tmRunDir = -1;
                _tmRunUntil = now + 200;
            }
            catch (err:Error)
            {
            }
        }

        private var _tmRunDir:int = -1;
        private var _tmRunUntil:int = 0;

        private function tmReleaseMove():void
        {
            try
            {
                var kc:* = def("control.KeyControl");
                if (!kc)
                {
                    return;
                }
                kc["doKeyUp"](int(kc["gMoveUpCode"]));
                kc["doKeyUp"](int(kc["gMoveDownCode"]));
                kc["doKeyUp"](int(kc["gMoveLeftCode"]));
                kc["doKeyUp"](int(kc["gMoveRightCode"]));
            }
            catch (err:Error)
            {
            }
            _tmRunDir = -1;
        }

        // 朝传送门方向移动（覆盖随机跑位的方向键）
        // 传送门出现由协议28724驱动；位置读 MapTransportControl.m_transportDatas（public）
        private function tmMoveTowardPortal(now:int):void
        {
            try
            {
                if (_tmPortalId < 0)
                {
                    return; // 还没收到 showTransport
                }
                var mtc:* = def("control.map.MapTransportControl");
                if (!mtc)
                {
                    return;
                }
                var inst:* = mtc["getInstance"]();
                var datas:* = inst ? inst["m_transportDatas"] : null;
                if (!datas)
                {
                    return;
                }
                var td:* = datas[_tmPortalId];
                if (!td)
                {
                    return;
                }
                var tx:Number = Number(td["x"]);
                var ty:Number = Number(td["y"]);
                var gdc:* = def("data.GameData");
                var me:* = gdc ? gdc["me"] : null;
                if (!me)
                {
                    return;
                }
                var px:Number = Number(me["x"]);
                var py:Number = Number(me["y"]);
                var dx:Number = tx - px;
                var dy:Number = ty - py;
                // 距离近则停（游戏会自动踏上传送格切图）
                if (Math.abs(dx) < 25 && Math.abs(dy) < 25)
                {
                    return;
                }
                var kc:* = def("control.KeyControl");
                if (!kc)
                {
                    return;
                }
                tmReleaseMove();
                var k:int = 0;
                if (Math.abs(dx) > Math.abs(dy))
                {
                    k = dx > 0 ? int(kc["gMoveRightCode"]) : int(kc["gMoveLeftCode"]);
                }
                else
                {
                    k = dy > 0 ? int(kc["gMoveDownCode"]) : int(kc["gMoveUpCode"]);
                }
                if (k > 0)
                {
                    kc["doKeyDown"](k);
                    _tmRunDir = -1;
                    _tmRunUntil = now + 300;
                }
            }
            catch (err:Error)
            {
            }
        }

        // 28724 showTransport：int transportId（关卡打完后服务器推传送门）
        private function onShowTransport(b:*):void
        {
            try
            {
                var peek:Array = zcPeek(b, 1);
                var tid:int = int(peek[0]);
                if (tid > 0)
                {
                    _tmPortalId = tid;
                    _tmPortalAt = getTimer();
                    // 取消蓄力，松开I键，立即去传送门
                    if (_tmCharging)
                    {
                        try
                        {
                            var kcI:* = def("control.KeyControl");
                            if (kcI)
                            {
                                kcI["doKeyUp"](int(kcI["gAttack_2Code"]) > 0 ? int(kcI["gAttack_2Code"]) : 73);
                            }
                        }
                        catch (errK:Error)
                        {
                        }
                        _tmCharging = false;
                    }
                    tmReleaseMove();
                    logLine("◀ 28724 传送门出现 id=" + tid + " → 开始走向传送门");
                }
            }
            catch (err:Error)
            {
                logLine("28724 解析失败：" + err.message);
            }
        }

        // 793 ntfTeleport：切图（进入下一层/离开副本）
        private function onNtfTeleport(b:*):void
        {
            try
            {
                var peek:Array = zcPeek(b, 1);
                var newMap:int = int(peek[0]);
                logLine("◀ 793 切图 mapId=" + newMap);
                _tmPortalId = -1;
                _tmStage++;
                _tmStageEnterAt = getTimer();
                logLine("→ 进入关卡 " + _tmStage);
            }
            catch (err:Error)
            {
                logLine("793 解析失败：" + err.message);
            }
        }

        // ===== EVALUATE：评价面板点击快进 =====
        private function tmEvaluateTick(now:int, inRoom:Boolean):void
        {
            // 尝试点评价面板任意处快进
            if (!_tmEvalHandled)
            {
                var ep:* = tmFindEvaluatePanel();
                if (ep)
                {
                    try
                    {
                        ep["clickToQuickEnd"]();
                        _tmEvalHandled = true;
                        logLine("✓ 已点击评价面板快进");
                    }
                    catch (err:Error)
                    {
                        // 兜底：派发点击
                        try
                        {
                            ep.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true, false, 0, 0, null, false, false, false, false, 1));
                            _tmEvalHandled = true;
                            logLine("✓ 已对评价面板派发点击快进");
                        }
                        catch (e2:Error)
                        {
                        }
                    }
                }
            }
            // 出现抽牌面板 → 转 REWARD
            if (tmFindRewardPanel() != null)
            {
                tmSetState(TM_REWARD);
                return;
            }
            // 已离开房间且无评价/抽牌 → 直接算完成
            if (!inRoom && now - _tmSince > 3000)
            {
                if (!_tmRewardHandled && tmFindRewardPanel() == null)
                {
                    // 可能没奖励直接退出了
                    logLine("离开房间且无抽牌面板 → 本轮完成");
                    tmFinishRound();
                    return;
                }
            }
            if (now - _tmSince > TM_EVALUATE_WAIT)
            {
                logLine("评价等待超时 → 检查抽牌/退出");
                if (tmFindRewardPanel() != null)
                {
                    tmSetState(TM_REWARD);
                }
                else if (!inRoom)
                {
                    tmFinishRound();
                }
                else
                {
                    // 还在房间里，强制退出
                    tmLeave();
                    tmSetState(TM_EXIT);
                }
            }
        }

        // ===== REWARD：自动选第一张牌 + 确定 =====
        private function tmRewardTick(now:int, inRoom:Boolean):void
        {
            var rp:* = tmFindRewardPanel();
            if (!rp)
            {
                // 面板消失了
                if (now - _tmSince > 2000)
                {
                    logLine("抽牌面板已消失 → 退出副本");
                    tmSetState(TM_EXIT);
                }
                return;
            }
            // 第一步：点第一张卡（RewardItem1）
            if (!_tmRewardHandled)
            {
                var card:* = tmFindRewardCard(rp);
                if (card)
                {
                    try
                    {
                        card.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true, false, 0, 0, null, false, false, false, false, 1));
                        _tmRewardHandled = true;
                        logLine("✓ 已点击第一张卡牌");
                        _tmSince = getTimer(); // 重置等待（等确定按钮出现）
                        return;
                    }
                    catch (err:Error)
                    {
                        logLine("点击卡牌异常：" + err.message);
                    }
                }
            }
            // 第二步：确定按钮出现后点击（剧情模式翻牌后5秒出现）
            if (_tmRewardHandled)
            {
                var btn:* = zcFindChildByName(rp as DisplayObjectContainer, "fla_btnConfirm");
                if (!btn)
                {
                    // 也尝试在 RewardControl 上派发 CLICK_CONFIRM
                    try
                    {
                        var rc:* = def("ui.newReward.RewardControl");
                        if (rc)
                        {
                            // 等倒计时到
                            if (now - _tmSince > 5500)
                            {
                                rc["getInstance"]()["dispatchEvent"](new Event("CLICK_CONFIRM"));
                                logLine("✓ 已派发 CLICK_CONFIRM");
                                tmSetState(TM_EXIT);
                                return;
                            }
                        }
                    }
                    catch (e2:Error)
                    {
                    }
                }
                else
                {
                    try
                    {
                        btn.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true, false, 0, 0, null, false, false, false, false, 1));
                        logLine("✓ 已点击确定按钮");
                        tmSetState(TM_EXIT);
                        return;
                    }
                    catch (e3:Error)
                    {
                    }
                }
            }
            if (now - _tmSince > TM_REWARD_WAIT)
            {
                logLine("✗ 抽牌超时 → 强制退出");
                tmSetState(TM_EXIT);
            }
        }

        // ===== EXIT：退出副本 =====
        private function tmExitTick(now:int, inRoom:Boolean):void
        {
            if (!inRoom)
            {
                tmFinishRound();
                return;
            }
            if (now - _tmSince > 1500)
            {
                tmLeave();
            }
            if (now - _tmSince > TM_EXIT_WAIT)
            {
                logLine("退出副本等待超时 → 完成本轮");
                tmFinishRound();
            }
        }

        // 一轮完成：同副本计数，刷满10次才切换下一个
        private function tmFinishRound():void
        {
            _tmRounds++;
            _tmDungeonClears++;
            if (_tmDungeonClears >= TM_CLEARS_PER_DUNGEON)
            {
                var doneId:String = _tmDungeonList.length > 0 ? String(_tmDungeonList[_tmDungeonIdx]) : "?";
                logLine("═══ 副本 id=" + doneId + " 已刷满 " + TM_CLEARS_PER_DUNGEON
                    + " 次 → 切换下一个 ═══");
                _tmDungeonClears = 0;
                _tmDungeonIdx++;
                _tmEnterFails = 0;
            }
            else
            {
                logLine("═══ 第 " + _tmRounds + " 次完成（当前副本 "
                    + _tmDungeonClears + "/" + TM_CLEARS_PER_DUNGEON + " 次）═══");
            }
            tmReleaseMove();
            tmSetState(TM_PREP);
        }

        // ===== GP升级：能量满时升级备选武魂 =====
        private function tmGpTick(now:int, inRoom:Boolean):void
        {
            if (inRoom)
            {
                _tmMsg = "GP升级需离开副本，等待…";
                return;
            }
            // 关闭解放弹窗
            if (tmCloseSoulPopups())
            {
                logLine("GP升级中关闭解放弹窗");
            }
            switch (_tmGpStep)
            {
                case GP_FIND:
                    _tmGpSlot = tmFindBackupSoulToUpgrade();
                    if (_tmGpSlot <= 0)
                    {
                        logLine("没有可升级的备选武魂（都满级或没备选）");
                        tmSetState(TM_PREP);
                        return;
                    }
                    logLine("GP升级目标：备选槽 " + _tmGpSlot
                        + "（Lv" + tmSoulLevel(_tmGpSlot) + "）能量=" + tmEnergy());
                    _tmGpStep = GP_FEED;
                    _tmSince = now;
                    break;
                case GP_FEED:
                    // 直接发喂养协议：把当前能量全部喂给该武魂（服务器按需扣）
                    var energy:int = tmEnergy();
                    if (energy <= 0)
                    {
                        logLine("能量已用完");
                        _tmGpStep = GP_FIND;
                        tmSetState(TM_PREP);
                        return;
                    }
                    tmFeedSoul(_tmGpSlot, energy);
                    logLine("已发 feedSoul slot=" + _tmGpSlot + " exp=" + energy);
                    _tmGpStep = GP_WAIT;
                    _tmSince = now;
                    break;
                case GP_WAIT:
                    if (now - _tmSince < TM_GP_WAIT)
                    {
                        _tmMsg = "等待升级回包…";
                        return;
                    }
                    // 检查是否满级 → 封印并换新
                    var lv:int = tmSoulLevel(_tmGpSlot);
                    if (lv >= TM_SOUL_MAX)
                    {
                        logLine("槽 " + _tmGpSlot + " 已满级" + TM_SOUL_MAX + " → 封印并换新武魂");
                        _tmGpStep = GP_SEAL;
                        _tmSince = now;
                        return;
                    }
                    // 能量还有且没满级 → 继续喂
                    if (tmEnergy() > 0 && lv > 0)
                    {
                        _tmGpStep = GP_FEED;
                        return;
                    }
                    // 没能量或槽空了
                    _tmGpStep = GP_FIND;
                    if (tmEnergy() <= 0)
                    {
                        logLine("能量用完，GP升级结束");
                        tmSetState(TM_PREP);
                    }
                    break;
                case GP_SEAL:
                    tmSealSoul(_tmGpSlot);
                    logLine("已发 sealSoul slot=" + _tmGpSlot);
                    _tmGpStep = GP_WAIT_SEAL;
                    _tmSince = now;
                    break;
                case GP_WAIT_SEAL:
                    if (now - _tmSince < 3000)
                    {
                        return;
                    }
                    // 从背包装备下一个武魂到空槽
                    var newSlot:int = tmEquipNextSoul();
                    if (newSlot > 0)
                    {
                        logLine("已从背包装备新武魂到槽 " + newSlot);
                        _tmGpStep = GP_FIND;
                        _tmSince = now;
                    }
                    else
                    {
                        logLine("背包没有可装备的武魂了");
                        _tmGpStep = GP_FIND;
                    }
                    break;
            }
        }

        // GP 子步骤
        private static const GP_FIND:int = 0;
        private static const GP_FEED:int = 1;
        private static const GP_WAIT:int = 2;
        private static const GP_SEAL:int = 3;
        private static const GP_WAIT_SEAL:int = 4;
        private var _tmGpStep:int = GP_FIND;

        // ===== 天命兽辅助函数 =====
        private function tmInstallHooks():void
        {
            if (_tmHooked)
            {
                return;
            }
            logLine("天命兽钩子：28724=" + hookProto(28724, onShowTransport)
                + " 793=" + hookProto(793, onNtfTeleport)
                + " 5451=预留(冒险结束)");
            _tmHooked = true;
        }

        private function tmOpenBeastMap():Boolean
        {
            try
            {
                var bc:* = def("newFunc.beastWordMap.BeastWorldControl");
                if (bc)
                {
                    bc["getInstance"]()["openPanel"]();
                    return true;
                }
                // 兜底：AdventureMapContorl
                var amc:* = def("ui.adventure.AdventureMapContorl");
                if (amc)
                {
                    amc["getInstance"]()["openPanel"]();
                    return true;
                }
            }
            catch (err:Error)
            {
                logLine("开天命兽图异常：" + err.message);
            }
            return false;
        }

        // 从 AdventureModel 发现天命兽剧情副本id
        private function tmDiscoverDungeons():void
        {
            try
            {
                var am:* = def("data.Adventure.AdventureModel");
                if (!am)
                {
                    return;
                }
                var inst:* = am["getInstance"]();
                // 尝试 getBeastMapPointList
                var points:* = null;
                try
                {
                    points = inst["getBeastMapPointList"]();
                }
                catch (e1:Error)
                {
                }
                if (!points)
                {
                    return;
                }
                // points 是稀疏 Array，按 id 索引，元素是 AdventureMapPointData
                var n:int = points["length"] ? int(points["length"]) : 0;
                logLine("天命兽图点数量：" + n);
                for (var i:int = 0; i < n; i++)
                {
                    var pt:* = points[i];
                    if (!pt)
                    {
                        continue;
                    }
                    // AdventureMapPointData 公开字段：id/groupId/name 等
                    var groupId:int = 0;
                    try
                    {
                        groupId = int(pt["groupId"]);
                    }
                    catch (ep:Error)
                    {
                    }
                    if (groupId <= 0)
                    {
                        continue;
                    }
                    // 通过 group 获取组内全部副本（AdventureGroup.getList()，4剧情+1组队）
                    try
                    {
                        var grp:* = inst["getGroupById"](groupId);
                        if (grp)
                        {
                            var grpName:String = "";
                            try { grpName = String(grp["groupName"]); } catch (eg:Error) {}
                            var glist:* = grp["getList"]();
                            if (glist && glist["length"] != undefined)
                            {
                                var gl:int = int(glist["length"]);
                                for (var j:int = 0; j < gl; j++)
                                {
                                    var ad:* = glist[j];
                                    if (!ad) { continue; }
                                    var pid:int = 0;
                                    try { pid = int(ad["passId"]); } catch (ePass:Error) {}
                                    if (pid <= 0)
                                    {
                                        try { pid = int(ad["id"]); } catch (eId:Error) {}
                                    }
                                    // 剧情副本判定：id%10==1（组队%10==2等排除）
                                    if (pid > 0 && pid % 10 == 1)
                                    {
                                        if (_tmDungeonList.indexOf(pid) < 0)
                                        {
                                            _tmDungeonList.push(pid);
                                            var advTitle:String = "";
                                            try { advTitle = String(ad["title"]); } catch (et:Error) {}
                                            var infoStr:String = "id=" + pid + " group=" + groupId;
                                            if (advTitle) { infoStr += " 名称=" + advTitle; }
                                            if (grpName) { infoStr += " 区域=" + grpName; }
                                            logLine("发现剧情副本 " + infoStr);
                                            _tmDungeonInfoList.push(infoStr);
                                            _tmDungeonNames.push(advTitle);
                                        }
                                    }
                                }
                            }
                        }
                    }
                    catch (e2:Error)
                    {
                    }
                }
                // 也尝试直接遍历 adventureList / target
                if (_tmDungeonList.length == 0)
                {
                    try
                    {
                        var list:* = inst["adventureList"];
                        if (list && list["length"] != undefined)
                        {
                            var n2:int = int(list["length"]);
                            for (var k:int = 0; k < n2; k++)
                            {
                                var a2:* = list[k];
                                if (!a2)
                                {
                                    continue;
                                }
                                var id2:int = int(a2["id"]);
                                if (id2 > 0 && id2 % 10 == 1 && _tmDungeonList.indexOf(id2) < 0)
                                {
                                    _tmDungeonList.push(id2);
                                    _tmDungeonNames.push("");
                                    logLine("从 adventureList 发现 id=" + id2);
                                }
                            }
                        }
                    }
                    catch (e3:Error)
                    {
                    }
                }
                logLine("剧情副本列表共 " + _tmDungeonList.length + " 个：" + _tmDungeonList.join(","));
                // 输出副本详细信息到独立文件（供人工核对）
                if (_tmDungeonInfoList.length > 0)
                {
                    var dumpStr:String = "=== 天命兽剧情副本列表 ===\n";
                    for (var di:int = 0; di < _tmDungeonInfoList.length; di++)
                    {
                        dumpStr += (di + 1) + ". " + _tmDungeonInfoList[di] + "\n";
                    }
                    postLog("###DUNGEON_LIST###\n" + dumpStr + "###END###\n");
                }
            }
            catch (err:Error)
            {
                logLine("发现副本列表异常：" + err.message);
            }
        }

        // 兜底副本id列表（天命兽剧情常见段，运行时会用真实数据覆盖）
        private function tmFallbackDungeonList():Array
        {
            // 从 BeastWorldMapPanel 上的图点按钮反推
            var result:Array = [];
            try
            {
                var cls:* = def("newFunc.beastWordMap.BeastWorldMapPanel");
                if (!cls || !stage)
                {
                    return result;
                }
                var panel:* = zcFindChild(stage, cls);
                if (!panel)
                {
                    return result;
                }
                // mapPointVec 是 Vector.<F_button>，public
                var vec:* = panel["mapPointVec"];
                if (!vec)
                {
                    return result;
                }
                var n:int = int(vec["length"]);
                logLine("从地图面板读到 " + n + " 个图点按钮");
                // 点击每个图点尝试触发 AdventureList，从中提取剧情id 太复杂；
                // 这里改为：用AdventureModel.forceSetTarget 后的curTarget
            }
            catch (err:Error)
            {
            }
            return result;
        }

        private function tmUncheckStory():void
        {
            try
            {
                var cd:* = def("cookie.CacheData");
                if (cd)
                {
                    var inst:* = cd["getInstance"]();
                    var cur:int = int(inst["catchLookBattleStory"]);
                    if (cur != 1)
                    {
                        inst["catchLookBattleStory"] = 1;
                        logLine("已取消体验剧情勾选（catchLookBattleStory 0→1）");
                    }
                }
            }
            catch (err:Error)
            {
            }
        }

        private function tmSendAIStart():void
        {
            try
            {
                var send:* = def("net.protocol.adventure.Send");
                if (send)
                {
                    send["requestAIStart"]();
                    logLine("已发 requestAIStart(5459) 开启挂机");
                }
            }
            catch (err:Error)
            {
                logLine("发AI开始失败：" + err.message);
            }
        }

        private function tmLeave():void
        {
            try
            {
                var send:* = def("net.protocol.map.Send");
                if (send)
                {
                    send["leaveInstance"](1);
                    logLine("已发 leaveInstance(1) 退出副本");
                }
            }
            catch (err:Error)
            {
                logLine("退出副本失败：" + err.message);
            }
        }

        // 死亡处理：PanelSOS 复活面板在舞台上时 →
        // 有复活币(道具subtype 14023)点「复活」按钮；没有则本场副本判失败并跳到下一个
        // 返回 true 表示本 tick 正在处理死亡（跳过其余战斗逻辑）
        private function tmHandleDeath(now:int):Boolean
        {
            try
            {
                var apc:* = def("control.pass.alive.AlivePanelControl");
                if (!apc)
                {
                    return false;
                }
                var panel:* = apc["getInstance"]()["sosPanel"];
                if (!panel || !Boolean(panel["isPopUp"]))
                {
                    _tmReviveClicked = false;
                    return false;
                }
                var dbc:* = def("control.data.DataBackpackControl");
                var coins:int = dbc ? int(dbc["getInstance"]()["getCountBySubType"](14023)) : 0;
                if (coins <= 0)
                {
                    // 无复活币 → 本场副本失败：退出并跳过该副本
                    logLine("✗ 死亡且无复活币 → 本场副本失败，退出并跳过副本 #"
                        + (_tmDungeonIdx + 1) + "/" + Math.max(_tmDungeonList.length, 1));
                    _tmReviveClicked = false;
                    _tmDungeonClears = 0;
                    _tmDungeonIdx++;
                    if (_tmDungeonIdx >= _tmDungeonList.length)
                    {
                        _tmDungeonIdx = 0;
                        logLine("══ 所有剧情副本已尝试一轮，重新开始 ══");
                    }
                    tmReleaseMove();
                    tmLeave();
                    tmSetState(TM_PREP);
                    return true;
                }
                if (_tmReviveClicked && now - _tmReviveAt < 5000)
                {
                    return true; // 已点复活，等服务器回包（回包会关面板）
                }
                var btn:* = zcFindChildByName(panel as DisplayObjectContainer, "fla_btnMoneyAlive");
                if (!btn)
                {
                    return true; // 面板资源未就绪，下个tick再试
                }
                btn.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true, false, 0, 0, null, false, false, false, false, 1));
                _tmReviveClicked = true;
                _tmReviveAt = now;
                logLine("死亡 → 使用复活币复活（剩 " + coins + " 枚）");
                return true;
            }
            catch (err:Error)
            {
                logLine("死亡处理异常：" + err.message);
            }
            return false;
        }

        private function tmFindEvaluatePanel():*
        {
            try
            {
                var cls:* = def("ui.evaluate.TeamEvaluatePanel");
                if (!cls || !stage)
                {
                    return null;
                }
                return zcFindChild(stage, cls);
            }
            catch (err:Error)
            {
            }
            return null;
        }

        private function tmFindRewardPanel():*
        {
            try
            {
                var cls:* = def("ui.newReward.RewardPanel");
                if (!cls || !stage)
                {
                    return null;
                }
                return zcFindChild(stage, cls);
            }
            catch (err:Error)
            {
            }
            return null;
        }

        // 在 RewardPanel 里找第一张可点的卡（RewardItem1 或 fla_item*）
        private function tmFindRewardCard(panel:*):*
        {
            try
            {
                // 方式1：RewardItem1 实例
                var cls:* = def("ui.newReward.RewardItem1");
                if (cls)
                {
                    var item:* = zcFindChild(panel as DisplayObjectContainer, cls);
                    if (item)
                    {
                        return item;
                    }
                }
                // 方式2：按名字 fla_item0 / fla_item1 ...
                for (var i:int = 0; i < 8; i++)
                {
                    var byName:* = zcFindChildByName(panel as DisplayObjectContainer, "fla_item" + i);
                    if (byName)
                    {
                        return byName;
                    }
                    byName = zcFindChildByName(panel as DisplayObjectContainer, "fla_mcItem" + i);
                    if (byName)
                    {
                        return byName;
                    }
                }
                // 方式3：RewardItem 基类
                var cls2:* = def("ui.newReward.RewardItem");
                if (cls2)
                {
                    return zcFindChild(panel as DisplayObjectContainer, cls2);
                }
            }
            catch (err:Error)
            {
            }
            return null;
        }

        // 关闭武魂解放/魂力弹窗
        // 找 BasicPrompt（通用系统提示，如天命兽等级不够）并点 YES/OK（触发 onGo → requestCreatRoom）
        private function tmConfirmBasicPrompt():Boolean
        {
            try
            {
                var bpClass:* = def("ui.prompt.BasicPrompt");
                if (!bpClass || !stage)
                {
                    return false;
                }
                var p:* = zcFindChild(stage, bpClass);
                if (!p)
                {
                    return false;
                }
                // YES 按钮 name="YES"（确定），优先点它；没有则点 OK
                var btn:DisplayObject = zcFindChildByName(p as DisplayObjectContainer, "YES");
                if (!btn)
                {
                    btn = zcFindChildByName(p as DisplayObjectContainer, "OK");
                }
                if (btn)
                {
                    btn.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true, false, 0, 0, null, false, false, false, false, 1));
                    return true;
                }
                // 没按钮就直接关
                p["windowClose"]();
                return true;
            }
            catch (err:Error)
            {
            }
            return false;
        }

        private function tmCloseSoulPopups():Boolean
        {
            var closed:Boolean = false;
            try
            {
                // TravelerSeletePanel（行者/解放选择）
                var t1:* = def("func.traveler.TravelerSeletePanel");
                if (t1 && stage)
                {
                    var p1:* = zcFindChild(stage, t1);
                    if (p1)
                    {
                        p1["windowClose"]();
                        closed = true;
                    }
                }
                // SoulForceUnleashed（魂力解放，只有确定按钮）
                var t2:* = def("ui.soul.SoulForceUnleashed");
                if (t2 && stage)
                {
                    var p2:* = zcFindChild(stage, t2);
                    if (p2)
                    {
                        var ok:* = zcFindChildByName(p2 as DisplayObjectContainer, "fla_btnOK");
                        if (ok)
                        {
                            ok.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true, false, 0, 0, null, false, false, false, false, 1));
                        }
                        else
                        {
                            p2["hide"]();
                        }
                        closed = true;
                    }
                }
            }
            catch (err:Error)
            {
            }
            return closed;
        }

        // 找备选槽位(2/3/4)中未满级的武魂，返回slotId；没有返回0
        private function tmFindBackupSoulToUpgrade():int
        {
            try
            {
                var sm:* = def("data.soul.SoulModel");
                if (!sm)
                {
                    return 0;
                }
                var inst:* = sm["getInstance"]();
                // 优先 2→3→4（备选栏），跳过槽1（出战=神孙策）
                for (var slot:int = 2; slot <= 4; slot++)
                {
                    var s:* = inst["getSoul"](slot);
                    if (s && s["ball"])
                    {
                        var lv:int = int(s["ball"]["soulBallLv"]);
                        if (lv > 0 && lv < TM_SOUL_MAX)
                        {
                            return slot;
                        }
                    }
                }
            }
            catch (err:Error)
            {
            }
            return 0;
        }

        private function tmSoulLevel(slot:int):int
        {
            try
            {
                var sm:* = def("data.soul.SoulModel");
                var s:* = sm["getInstance"]()["getSoul"](slot);
                if (s && s["ball"])
                {
                    return int(s["ball"]["soulBallLv"]);
                }
            }
            catch (err:Error)
            {
            }
            return 0;
        }

        // 喂养武魂：protocol 5646
        private function tmFeedSoul(slot:int, exp:int):void
        {
            try
            {
                var send:* = def("net.protocol.soul.Send");
                if (send)
                {
                    send["sendFeedSoulId"](slot, exp);
                }
            }
            catch (err:Error)
            {
                logLine("feedSoul 异常：" + err.message);
            }
        }

        // 封印武魂：protocol 5658
        private function tmSealSoul(slot:int):void
        {
            try
            {
                var send:* = def("net.protocol.soul.Send");
                if (send)
                {
                    send["sendSealSoulBall"](slot);
                }
            }
            catch (err:Error)
            {
                logLine("sealSoul 异常：" + err.message);
            }
        }

        // 从背包装备第一个武魂到空槽；返回新slotId，失败0
        private function tmEquipNextSoul():int
        {
            try
            {
                var sm:* = def("data.soul.SoulModel");
                var emptySlot:int = int(sm["getInstance"]()["getEmptySlot"]());
                if (emptySlot <= 0)
                {
                    return 0;
                }
                // 遍历背包武魂道具（ItemKind1=1, ItemKind2=16）
                var gl:* = def("data.propData.GoodsList");
                var souls:* = null;
                if (gl)
                {
                    try
                    {
                        souls = gl["getAllSoulItems"] ? gl["getAllSoulItems"]() : null;
                    }
                    catch (e1:Error)
                    {
                    }
                }
                if (!souls)
                {
                    // 兜底：从 g_goodsList 实例
                    var gdc:* = def("data.GameData");
                    var goods:* = gdc ? gdc["g_goodsList"] : null;
                    if (goods && goods["getAllSoulItems"])
                    {
                        souls = goods["getAllSoulItems"]();
                    }
                }
                if (!souls)
                {
                    return 0;
                }
                var n:int = int(souls["length"]);
                for (var i:int = 0; i < n; i++)
                {
                    var item:* = souls[i];
                    // 跳过已装备的
                    var equipped:Boolean = Boolean(sm["getInstance"]()["soulIsEquiped"](int(item["itemId"])));
                    if (!equipped)
                    {
                        var send:* = def("net.protocol.soul.Send");
                        if (send)
                        {
                            send["sendEquipSoulBall"](emptySlot, int(item["itemId"]), int(item["index"]));
                            return emptySlot;
                        }
                    }
                }
            }
            catch (err:Error)
            {
                logLine("装备武魂异常：" + err.message);
            }
            return 0;
        }

        private function tmVit():int
        {
            try
            {
                var gdc:* = def("data.GameData");
                return gdc && gdc["me"] ? int(gdc["me"]["nowVit"]) : 0;
            }
            catch (err:Error)
            {
            }
            return 0;
        }

        private function tmMaxVit():int
        {
            try
            {
                var gdc:* = def("data.GameData");
                return gdc && gdc["me"] ? int(gdc["me"]["maxVit"]) : 100;
            }
            catch (err:Error)
            {
            }
            return 100;
        }

        private function tmEnergy():int
        {
            try
            {
                var gdc:* = def("data.GameData");
                return gdc && gdc["me"] ? int(gdc["me"]["nowExp"]) : 0;
            }
            catch (err:Error)
            {
            }
            return 0;
        }

        private function tmMaxEnergy():int
        {
            try
            {
                var gdc:* = def("data.GameData");
                return gdc && gdc["me"] ? int(gdc["me"]["maxExp"]) : 80000;
            }
            catch (err:Error)
            {
            }
            return 80000;
        }

        // 在背包中找名字含"活力"或"果"的道具并使用；成功true
        private function tmUseVitalityFruit():Boolean
        {
            try
            {
                var gdc:* = def("data.GameData");
                var goods:* = gdc ? gdc["g_goodsList"] : null;
                if (!goods)
                {
                    return false;
                }
                // getAllItems 或遍历 dic
                var items:* = null;
                try
                {
                    items = goods["getAllItems"] ? goods["getAllItems"]() : null;
                }
                catch (e1:Error)
                {
                }
                if (!items)
                {
                    try
                    {
                        items = goods["m_list"] ? goods["m_list"] : goods["dic"];
                    }
                    catch (e2:Error)
                    {
                    }
                }
                if (!items)
                {
                    return false;
                }
                var n:int = 0;
                try
                {
                    n = int(items["length"]);
                }
                catch (e3:Error)
                {
                    // Dictionary 用 for each
                    for each (var it:* in items)
                    {
                        if (tmTryUseVitItem(it))
                        {
                            return true;
                        }
                    }
                    return false;
                }
                for (var i:int = 0; i < n; i++)
                {
                    if (tmTryUseVitItem(items[i]))
                    {
                        return true;
                    }
                }
            }
            catch (err:Error)
            {
                logLine("找活力果异常：" + err.message);
            }
            return false;
        }

        private function tmTryUseVitItem(item:*):Boolean
        {
            if (!item)
            {
                return false;
            }
            try
            {
                var name:String = item["name"] != undefined ? String(item["name"]) : "";
                if (name.indexOf("活力") >= 0 || name.indexOf("活力果") >= 0)
                {
                    var index:int = int(item["index"]);
                    var itemId:int = int(item["itemId"]);
                    var send:* = def("net.protocol.goods.Send");
                    if (send && index > 0)
                    {
                        send["useRenew"](index);
                        logLine("✓ 使用活力果 name=" + name + " itemId=" + itemId + " index=" + index);
                        return true;
                    }
                }
            }
            catch (err:Error)
            {
            }
            return false;
        }

        // ===== 协议旁听 =====
        private function zcInstallHooks():void
        {
            if (_zcHooked)
            {
                return;
            }
            logLine("协议钩子：30509=" + hookProto(30509, onZcMatchData)
                + " 30501=" + hookProto(30501, onZcUnifyRet)
                + " 30481=" + hookProto(30481, onZcDonateRes)
                + " 30469=" + hookProto(30469, onZcUpgradeRes)
                + " 30525=" + hookProto(30525, onZcGodCampRet));
            _zcHooked = true;
        }

        // 30509 匹配数据：int ret, unsignedInt pid, …
        private function onZcMatchData(b:*):void
        {
            var peek:Array = zcPeek(b, 2);
            var ret:int = int(peek[0]);
            var pid:int = int(peek[1]);
            if (_zcOn)
            {
                logLine("◀ 30509 匹配回包 ret=" + ret + " pid=" + pid
                    + " 我的id=" + zcMyId() + " 状态=" + zcStateName());
                if (_zcState == ZC_SEARCH)
                {
                    _zcMatchPid = pid;
                    _zcGotMatch = true;
                }
            }
        }

        // 30501 城池通用错误码
        private function onZcUnifyRet(b:*):void
        {
            if (!_zcOn)
            {
                return;
            }
            var peek:Array = zcPeek(b, 1);
            var ret:int = int(peek[0]);
            logLine("◀ 30501 城池回包 ret=" + ret + " 状态=" + zcStateName());
            if (ret == -29)
            {
                logLine("服务端：资源仓库满(-29) → 进入维护（升级/捐献）");
                zcCloseAttackPanel();
                zcSetState(ZC_MAINTAIN);
                return;
            }
            if (_zcState != ZC_SEARCH && _zcState != ZC_CHALLENGE)
            {
                return;
            }
            if (ret == -30)
            {
                logLine("服务端：征战匹配失败(-30) → 关面板重试");
                zcCloseAttackPanel();
                zcSetState(ZC_RETRY);
            }
            else if (ret == -31)
            {
                logLine("服务端：耐久值过低(-31) → 关面板重试");
                zcCloseAttackPanel();
                zcSetState(ZC_RETRY);
            }
            else if (ret == -15)
            {
                zcStop("服务端返回资源满(-15)，停止征战");
            }
            else if (ret == -16)
            {
                zcStop("服务端返回资源不足(-16)，停止征战");
            }
        }

        // 30481 城墙维修捐赠回包
        private function onZcDonateRes(b:*):void
        {
            if (!_zcOn)
            {
                return;
            }
            var peek:Array = zcPeek(b, 1);
            _zcDonateRet = int(peek[0]);
            logLine("◀ 30481 修墙捐赠回包 ret=" + _zcDonateRet);
        }

        // 30469 建筑升级回包：int result, unsignedInt id
        private function onZcUpgradeRes(b:*):void
        {
            if (!_zcOn)
            {
                return;
            }
            var peek:Array = zcPeek(b, 2);
            _zcUpgradeRet = int(peek[0]);
            logLine("◀ 30469 升级回包 result=" + _zcUpgradeRet + " id=" + int(peek[1])
                + (_zcUpgradeRet == 1 ? " ✓成功" : " ✗失败"));
        }

        // 30525 军营通用回包：int opType, int result, …（opType5=捐献）
        private function onZcGodCampRet(b:*):void
        {
            if (!_zcOn)
            {
                return;
            }
            var peek:Array = zcPeek(b, 2);
            var opType:int = int(peek[0]);
            var result:int = int(peek[1]);
            _zcGodCampRet = result;
            if (opType == 5)
            {
                logLine("◀ 30525 军营捐献回包 opType=" + opType + " result=" + result
                    + (result == 1 ? " ✓捐献成功" : " ✗失败"));
            }
        }

        // ===== 字节窥探 / 协议包装 =====
        private function zcPeek(b:*, n:int):Array
        {
            var out:Array = [];
            var pos:int = -1;
            var i:int = 0;
            try
            {
                pos = int(b["position"]);
                for (i = 0; i < n; i++)
                {
                    out.push(int(b["readInt"]()));
                }
                b["position"] = pos;
            }
            catch (err:Error)
            {
                try
                {
                    if (pos >= 0)
                    {
                        b["position"] = pos;
                    }
                }
                catch (err2:Error)
                {
                }
            }
            while (out.length < n)
            {
                out.push(0);
            }
            return out;
        }

        private function hookProto(pid:int, fn:Function):String
        {
            var ret:String = "未执行";
            try
            {
                var nd:* = def("signal.NetData");
                var dic:* = nd ? nd["g_msgDic"] : null;
                if (!dic)
                {
                    ret = "找不到signal.NetData";
                }
                else
                {
                    var orig:* = dic[pid];
                    if (orig == null)
                    {
                        dic[pid] = fn;
                        ret = "已注册";
                    }
                    else
                    {
                        dic[pid] = function(b:*):void
                        {
                            fn(b);
                            orig(b);
                        };
                        ret = "已包装";
                    }
                }
            }
            catch (err:Error)
            {
                ret = "失败:" + err.message;
            }
            return ret;
        }

        // ===== 面板查找 / 关闭 / 按钮点击 =====
        private function zcFindAttackPanel():*
        {
            try
            {
                var cls:* = def("func.kingdom.kingdomAttack.KingdomAttackPanel");
                if (!cls || !stage)
                {
                    return null;
                }
                return zcFindChild(stage, cls);
            }
            catch (err:Error)
            {
            }
            return null;
        }

        private function zcFindChild(root:DisplayObjectContainer, cls:*):*
        {
            if (!root)
            {
                return null;
            }
            if (root is cls)
            {
                return root;
            }
            var n:int = root.numChildren;
            for (var i:int = 0; i < n; i++)
            {
                var c:DisplayObject = root.getChildAt(i);
                var hit:* = zcFindChild(c as DisplayObjectContainer, cls);
                if (hit)
                {
                    return hit;
                }
            }
            return null;
        }

        private function zcFindChildByName(root:DisplayObjectContainer, name:String):DisplayObject
        {
            if (!root)
            {
                return null;
            }
            if (root.name == name)
            {
                return root;
            }
            var n:int = root.numChildren;
            for (var i:int = 0; i < n; i++)
            {
                var c:DisplayObject = root.getChildAt(i);
                if (c.name == name)
                {
                    return c;
                }
                if (c is DisplayObjectContainer)
                {
                    var hit:DisplayObject = zcFindChildByName(c as DisplayObjectContainer, name);
                    if (hit)
                    {
                        return hit;
                    }
                }
            }
            return null;
        }

        // 点征战面板上的具名按钮（如 fla_btnContinue=继续寻找）
        private function zcClickAttackBtn(btnName:String):Boolean
        {
            try
            {
                var p:* = zcFindAttackPanel();
                if (!p)
                {
                    return false;
                }
                var btn:* = zcFindChildByName(p as DisplayObjectContainer, btnName);
                if (!btn)
                {
                    return false;
                }
                btn.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true, false, 0, 0, null, false, false, false, false, 1));
                return true;
            }
            catch (err:Error)
            {
            }
            return false;
        }

        private function zcCloseAttackPanel():void
        {
            try
            {
                var p:* = zcFindAttackPanel();
                if (p)
                {
                    p["windowClose"]();
                    logLine("已 windowClose 征战面板（重置 m_isInLife）");
                }
            }
            catch (err:Error)
            {
            }
        }

        // ===== F1 帮助面板 =====
        private function toggleHelp():void
        {
            if (_shown)
            {
                if (_panel && _panel.parent)
                {
                    _panel.parent.removeChild(_panel);
                }
                if (_pollId >= 0)
                {
                    clearInterval(_pollId);
                    _pollId = -1;
                }
                _shown = false;
                return;
            }
            if (!_panel)
            {
                buildPanel();
            }
            _panel.x = 8;
            _panel.y = 60;
            stage.addChild(_panel);
            _shown = true;
            refreshHelp();
            if (_pollId < 0)
            {
                _pollId = setInterval(refreshHelp, 1000);
            }
        }

        private function buildPanel():void
        {
            var w:int = 420;
            var helpH:int = HELP_LINES.length * 14 + 8;
            var top:int = 30;
            var h:int = top + helpH + 10;
            _panel = new Sprite();
            _panel.graphics.lineStyle(1, 0x3d7fd6, 0.9);
            _panel.graphics.beginFill(0x08111e, 0.93);
            _panel.graphics.drawRoundRect(0, 0, w, h, 8, 8);
            _panel.graphics.endFill();
            _panel.graphics.lineStyle(1, 0x3d7fd6, 0.5);
            _panel.graphics.moveTo(8, top - 6);
            _panel.graphics.lineTo(w - 8, top - 6);

            _title = makeText("刷图脚本　F1 关闭面板（可拖拽）", 13, 0x9fd0ff, true, "left", w - 20);
            _title.x = 10;
            _title.y = 6;
            _title.mouseEnabled = true;
            _panel.addChild(_title);

            var help:TextField = makeText(HELP_LINES.join("\n"), 11, 0xc8dcf0, false, "left", w - 20);
            help.x = 10;
            help.y = top;
            help.height = helpH;
            help.multiline = true;
            help.wordWrap = true;
            _panel.addChild(help);

            _panel.addEventListener(MouseEvent.MOUSE_DOWN, onDragStart);
        }

        private function refreshHelp():void
        {
            if (!_panel)
            {
                return;
            }
            if (_panel.parent === stage && stage.getChildIndex(_panel) < stage.numChildren - 1)
            {
                stage.addChild(_panel);
            }
        }

        // ===== 顶部状态条（F1/F2 任一开启时常驻显示，全关时隐藏） =====
        private function hudUpdate():void
        {
            var active:Boolean = _tmOn || _zcOn || _dailyOn;
            if (!active)
            {
                if (_hud && _hud.parent)
                {
                    _hud.parent.removeChild(_hud);
                }
                if (_hudPollId >= 0)
                {
                    clearInterval(_hudPollId);
                    _hudPollId = -1;
                }
                return;
            }
            if (!_hud)
            {
                _hud = new Sprite();
                _hud.graphics.beginFill(0x050b16, 0.85);
                _hud.graphics.drawRect(0, 0, 1000, 24);
                _hud.graphics.endFill();
                _hud.graphics.lineStyle(1, 0x3d7fd6, 0.8);
                _hud.graphics.moveTo(0, 23.5);
                _hud.graphics.lineTo(1000, 23.5);
                _hudText = makeText("", 12, 0xdfeeff, true, "left", 984);
                _hudText.x = 8;
                _hudText.y = 4;
                _hud.addChild(_hudText);
            }
            if (!_hud.parent)
            {
                stage.addChild(_hud);
            }
            if (stage.getChildIndex(_hud) < stage.numChildren - 1)
            {
                stage.addChild(_hud);
            }
            var funcName:String = _tmOn ? "天命兽剧情副本" : "城池征战";
            var dungeon:String = "-";
            var clears:String = "-";
            var total:String = "0";
            if (_tmOn)
            {
                if (_tmDungeonList.length > 0)
                {
                    var idx:int = _tmDungeonIdx;
                    if (idx < 0 || idx >= _tmDungeonList.length)
                    {
                        idx = 0;
                    }
                    var did:int = int(_tmDungeonList[idx]);
                    var dname:String = "";
                    if (idx < _tmDungeonNames.length && _tmDungeonNames[idx])
                    {
                        dname = String(_tmDungeonNames[idx]);
                    }
                    dungeon = dname ? (dname + " (" + did + ")") : String(did);
                }
                else
                {
                    dungeon = "发现中…";
                }
                clears = _tmDungeonClears + "/" + TM_CLEARS_PER_DUNGEON;
                total = String(_tmRounds);
            }
            else
            {
                dungeon = "—";
                total = String(_zcRounds);
            }
            _hudText.text = "触发功能：" + funcName
                + "　进行中的副本：" + dungeon
                + "　当前副本次数：" + clears
                + "　总刷图次数：" + total;
            if (_dailyOn)
                _hudText.text = "F2 一键日常　阶段：" + _dailyState + "　"
                    + (_dailyJob ? _dailyJob.name + "(" + _dailyJob.id + ")" : "")
                    + "　结束副本：" + _dailyCompleted + "　任务：" + _dailyTaskIndex + "/" + _dailyTasks.length
                    + (_dailyTask ? "　" + _dailyTask.desc : "");
            if (_hudPollId < 0)
            {
                _hudPollId = setInterval(hudUpdate, 500);
            }
        }

        private function makeText(text:String, size:int, color:int, bold:Boolean, align:String, width:Number):TextField
        {
            var tf:TextField = new TextField();
            tf.defaultTextFormat = new TextFormat(null, size, color, bold, null, null, null, null, align);
            tf.text = text;
            tf.selectable = false;
            tf.mouseEnabled = false;
            tf.width = width;
            tf.height = size + 7;
            return tf;
        }

        private function onDragStart(e:MouseEvent):void
        {
            _dragging = true;
            _dragX = stage.mouseX - _panel.x;
            _dragY = stage.mouseY - _panel.y;
        }

        private function onDragMove(e:MouseEvent):void
        {
            if (!_dragging || !_panel)
            {
                return;
            }
            _panel.x = stage.mouseX - _dragX;
            _panel.y = stage.mouseY - _dragY;
        }

        private function onDragEnd(e:MouseEvent):void
        {
            _dragging = false;
        }

        // ===== 日志（只写本地文件，不在页面显示） =====
        private function logLine(msg:String):void
        {
            var ts:String = _t0 < 0 ? "" : ((getTimer() - _t0) / 1000).toFixed(1) + "s ";
            postLog(ts + msg + "\n");
        }

        private function postLog(text:String):void
        {
            try
            {
                var loader:URLLoader = new URLLoader();
                loader.dataFormat = URLLoaderDataFormat.TEXT;
                var req:URLRequest = new URLRequest("/www_sjsj/myt/hook-log");
                req.method = URLRequestMethod.POST;
                req.contentType = "text/plain;charset=UTF-8";
                req.data = text;
                loader.load(req);
            }
            catch (err:Error)
            {
            }
        }

        private function def(name:String):*
        {
            try
            {
                return getDefinitionByName(name);
            }
            catch (e:Error)
            {
                return null;
            }
        }
    }
}
