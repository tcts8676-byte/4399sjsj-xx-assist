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
    import flash.utils.getQualifiedClassName;
    import flash.utils.getTimer;
    import flash.utils.setInterval;

    [SWF(width="1000", height="560", backgroundColor="#000000", frameRate="29")]
    public class Hook extends Sprite
    {
        // ===== F12 快捷键帮助 =====
        private static const HELP_LINES:Array = [
            "【副本操作】",
            "F1　城池征战",
            "F2　天命兽剧情副本",
            "F3　日常副本(离线版)       Ctrl+F3 日常副本(AI)",
            "F4　刷星魂石",
            "",
            "【功能操作】",
            "F5　魂器捕捉",
            "F6　校场PK",
            "Ctrl+F7　过关斩将探查　　开始 / 停止（读副本配置）",
            "",
            "【登录器操作】",
            "F9　开启采集上报AI模型",
            "F10 帧率切换"
        ];

        // ===== F1 城池征战 常量 =====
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

        // ===== F2 天命兽 常量与状态 =====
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
        private var _heldKeys:Object = {};
        private var _mythk:mythkF5;
        private var _pk:mythkF9;
        private var _farm:FarmFight;
        private var _frameRateControl:FrameRateControl;

        // F3 活动/试炼塔副本：等待真实回包、场景变化和副本结算。
        private var _dailyOn:Boolean = false;
        private var _dailyOffline:Boolean = false;
        private var _dailyCombat:DailyCombatControl;
        private var _dailyTimer:int = -1;
        private var _dailyState:String = "OFF";
        private var _dailySince:int = 0;
        private var _dailyHeartbeat:int = 0;
        // 需要只打一次的日常副本；现在按“把战斗次数全部打完”，不再限制单次。
        private static const DAILY_ONCE:Object = {};
        private var _dailyJobs:Array = [];
        private var _dailyIndex:int = 0;
        private var _dailyJob:Object;
        private var _dailyUsed:Object = {};
        private var _dailyBlocked:Object = {};
        private var _dailyHooks:Object = {};
        private var _dailyReplies:Object = {};
        private var _dailyAction:int = 0;
        private var _dailyCompleted:int = 0;
        private var _dailySummary:Array = [];
        private var _dailyCardAt:int = 0;
        private var _dailySawReward:Boolean = false;
        private var _dailyPassResult:int = -1;
        private var _dailyPassSource:String = "";
        private var _dailyQuietAt:int = 0;
        private var _dailyTrackAt:int = 0;
        private var _dailyTrackTarget:int = -1;
        private var _dailyTrackMode:String = "";
        private var _dailyEvalTried:Boolean = false;
        private var _dailyPortalStuckAt:int = 0;
        private var _tmPortalFrom28724:Boolean = false;
        private var _battleLink:LocalBattleLink;
        private var _battleAIRequest:uint = 0;
        private var _battleAIControlTimer:int = -1;
        private var _battleAIAt:int = -5000;
        private var _battleAIUntil:int = 0;
        private var _battleAIMap:int = -1;
        private var _battleAIEpoch:int = 0;
        private var _battleAIKeys:Array = [];
        private var _battleAIMoveKeys:Array = [];
        private var _battleAIMoveUntil:int = 0;
        private var _battleAIControlling:Boolean = false;
        private var _battleAIReleaseAt:int = 0;
        private var _battleAISoul:int = -1;
        private var _battleAISession:String = "";
        private var _battleAILogAt:int = -10000;
        private var _battleAILastAction:String = "";

        // F9只观察真实舞台键盘事件，绝不调用作战/移动/奖励处理。
        private var _demoOn:Boolean = false;
        private var _demoEnabled:Boolean = false;
        private var _demoSegment:int = 0;
        private var _demoSceneAt:int = 0;
        private var _demoTimer:int = -1;
        private var _demoSession:String = "";
        private var _demoEpisode:String = "";
        private var _demoSeq:int = 0;
        private var _demoEpisodeNo:int = 0;
        private var _demoHeld:Object = {};
        private var _demoEvents:Array = [];
        private var _demoFocused:Boolean = true;
        private var _demoDied:Boolean = false;
        private var _demoPartial:Boolean = false;
        private var _demoAwaitLeave:Boolean = false;
        private var _demoOutsideAt:int = 0;
        private var _demoLastState:XML;
        private var _demoQueue:Array = [];
        private var _demoRequest:uint = 0;
        private var _demoPostAt:int = 0;
        private var _demoRetryAt:int = 0;
        private var _demoErrorAt:int = -10000;
        private var _demoSaved:int = 0;
        private var _demoDropped:int = 0;
        private var _demoSessionDropped:int = 0;

        // ===== F2 天命兽剧情副本 状态 =====
        private var _tmOn:Boolean = false;
        private var _starOn:Boolean = false;
        private var _starVitalityTries:int = 0;
        private var _tmState:int = TM_OFF;
        private var _tmSince:int = 0;
        private var _tmTickId:int = -1;
        private var _tmMsg:String = "未运行（F2 开启）";
        private var _tmHooked:Boolean = false;
        private var _tmRounds:int = 0;           // 完成的剧情副本次数
        private var _tmDungeonIdx:int = 0;       // 当前刷到第几个剧情副本
        private var _tmDungeonList:Array = [];   // 剧情副本id列表
        private var _tmDungeonInfoList:Array = []; // 剧情副本详细信息（id+名称+区域）
        private var _tmDungeonNames:Array = [];  // 剧情副本名称（与列表同下标，未知为空）
        private var _tmStage:int = 0;            // 当前关卡(1-3)
        private var _tmLastInRoom:Boolean = false;
        private var _tmLastSkill:int = 0;
        private var _tmJKeyUpAt:int = 0;         // J普攻松开时间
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

        // ===== F1 城池征战 状态 =====
        private var _zcOn:Boolean = false;
        private var _zcState:int = ZC_OFF;
        private var _zcSince:int = 0;
        private var _zcTickId:int = -1;
        private var _zcMsg:String = "未运行（F1 开启）";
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
            stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown, true, 500);
            stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown, false, 500);
            stage.addEventListener(KeyboardEvent.KEY_UP, onKeyUp, true, 500);
            stage.addEventListener(KeyboardEvent.KEY_UP, onKeyUp, false, 500);
            stage.addEventListener(Event.DEACTIVATE, dailyDeactivate);
            stage.addEventListener(Event.ACTIVATE, demoActivate);
            stage.addEventListener(MouseEvent.CLICK, demoClick, true);
            stage.addEventListener(MouseEvent.MOUSE_MOVE, onDragMove);
            stage.addEventListener(MouseEvent.MOUSE_UP, onDragEnd);
            postLog("###CLEAR###\n===== Hook 启动 =====\n");
            logLine("[后台学习] 默认关闭，按 F9 开始采集");
            _frameRateControl = new FrameRateControl(stage, logLine, fpsExtraText);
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
            var key:int = int(e.keyCode);
            if (key == Keyboard.F3 && e.ctrlKey && !e.altKey && !e.shiftKey)
            {
                e.preventDefault(); e.stopImmediatePropagation();
                var chord:String = "ctrl-f3";
                if (_heldKeys[chord]) return;
                _heldKeys[chord] = true;
                if (!_dailyOn || _dailyOffline) stopOtherScripts("daily");
                toggleDaily(false); hudUpdate(); return;
            }
            if (key == 70 && e.ctrlKey && !e.altKey && !e.shiftKey)
            {
                e.preventDefault(); e.stopImmediatePropagation();
                var c7:String = "ctrl-f7";
                if (_heldKeys[c7]) return;
                _heldKeys[c7] = true;
                conquerProbeToggle(); hudUpdate(); return;
            }
            if (e.ctrlKey || e.altKey || e.shiftKey || !isScriptKey(key))
            {
                demoKey(e, true);
                return;
            }
            e.preventDefault();
            e.stopImmediatePropagation();
            if (_heldKeys[key]) return;
            _heldKeys[key] = true;
            if (key == Keyboard.F12) { toggleHelp(); return; }
            if (key == Keyboard.F9) { toggleDemo(); return; }
            var gd:* = def("data.GameData");
            if (!gd || !gd["me"] || Number(gd["me"]["maxHP"]) <= 0)
            {
                logLine("[快捷键] 请进入游戏后再启动脚本");
                return;
            }
            switch (key)
            {
                case Keyboard.F1:
                    if (!_zcOn) stopOtherScripts("campaign");
                    toggleCampaign(); break;
                case Keyboard.F2:
                    if (_starOn) tmStop("切换到天命兽剧情副本");
                    if (!_tmOn) stopOtherScripts("tm");
                    toggleTM(); break;
                case Keyboard.F3:
                    if (!_dailyOn || !_dailyOffline) stopOtherScripts("daily");
                    toggleDaily(true); break;
                case Keyboard.F4:
                    if (!_starOn) stopOtherScripts("star");
                    toggleTM(true); break;
                case Keyboard.F5:
                    if (!_mythk || !_mythk.capturing) stopOtherScripts("capture");
                    ensureMythk().toggleCapture(); break;
                case Keyboard.F6:
                    if (!_pk || !_pk.running) stopOtherScripts("pk");
                    ensurePK().togglePK(); break;
            }
            hudUpdate();
        }

        private function isScriptKey(key:int):Boolean
        {
            return key == Keyboard.F1 || key == Keyboard.F2 || key == Keyboard.F3 || key == Keyboard.F4
                || key == Keyboard.F5 || key == Keyboard.F6 || key == Keyboard.F9 || key == Keyboard.F12;
        }

        private function stopOtherScripts(next:String):void
        {
            if (_demoOn) demoStop("自动脚本运行，暂停手动采集");
            if (next != "campaign" && _zcOn) zcStop("切换脚本");
            if (next != "tm" && _tmOn) tmStop("切换脚本");
            if (next != "daily" && _dailyOn) dailyStop("切换脚本");
            if (next != "capture" && _mythk && _mythk.capturing) _mythk.stopCapture("切换脚本");
            if (next != "pk" && _pk && _pk.running) _pk.stop("切换脚本");
        }

        private function ensureMythk():mythkF5
        {
            if (!_mythk)
            {
                _mythk = new mythkF5(stage, hudUpdate);
            }
            return _mythk;
        }

        private function ensurePK():mythkF9
        {
            if (!_pk) _pk = new mythkF9(stage, hudUpdate);
            return _pk;
        }

        // F1/F2/F3 共用的离线刷图战斗核心（技能CD/怪物位置/传送门 异步感知 + 优先级仲裁）
        private function farm():FarmFight
        {
            if (!_farm) _farm = new FarmFight(def, logLine, stage);
            return _farm;
        }

        private function onKeyUp(e:KeyboardEvent):void
        {
            delete _heldKeys[e.keyCode];
            if (int(e.keyCode) == Keyboard.F3 && (e.ctrlKey || e.altKey || e.shiftKey)) delete _heldKeys["ctrl-f3"];
            if (int(e.keyCode) == 70 && (e.ctrlKey || e.altKey || e.shiftKey)) delete _heldKeys["ctrl-f7"];
            if (!e.ctrlKey && !e.altKey && !e.shiftKey && isScriptKey(int(e.keyCode)))
            {
                e.preventDefault();
                e.stopImmediatePropagation();
            }
            else demoKey(e, false);
        }

        // ===== F3 活动大厅 / 试炼塔副本 =====
        private function dailyDeactivate(e:Event):void
        {
            _heldKeys = {};
            _demoFocused = false;
            _demoHeld = {};
            _demoEvents = [];
            _demoSegment++;
        }

        // ===== F9 手动刷图示范（只读采集 + 本地可靠队列） =====
        private function demoActivate(e:Event):void
        {
            _demoFocused = true;
        }

        private function toggleDemo():void
        {
            _demoEnabled = !_demoEnabled;
            if (!_demoEnabled)
            {
                if (_demoOn) demoStop("用户按 F9 停止采集");
                else logLine("[后台学习] 用户已暂停采集");
            }
            else
            {
                logLine("[后台学习] 用户按 F9 开启采集，进入游戏后记录手动操作");
                if (_demoTimer < 0) _demoTimer = setInterval(demoTick, 250);
                demoTick();
            }
            hudUpdate();
        }

        private function demoAutomation():Boolean
        {
            return _dailyOn || _tmOn || _zcOn || (_mythk && _mythk.capturing) || (_pk && _pk.running);
        }

        private function demoStart():void
        {
            var gd:* = def("data.GameData");
            if (!gd || !gd["me"] || Number(gd["me"]["maxHP"]) <= 0) return;
            _demoSession = String(new Date().time) + "-" + getTimer() + "-" + int(gd["me"]["id"]);
            _demoSeq = 0; _demoEpisodeNo = 0; _demoEpisode = "";
            _demoSessionDropped = 0;
            _demoHeld = {}; _demoEvents = []; _demoSegment++;
            _demoDied = false; _demoAwaitLeave = false; _demoOutsideAt = 0;
            _demoPartial = dailyInFight(); _demoLastState = null;
            _demoOn = true;
            dailyHook(5387);
            dailyHook(5451);
            if (_demoTimer < 0) _demoTimer = setInterval(demoTick, 250);
            logLine("[后台学习] F9采集已开始，再按 F9 停止");
            hudUpdate();
        }

        private function demoStop(reason:String):void
        {
            if (!_demoOn) return;
            if (_demoEpisode) demoFinish("stopped", "F9");
            demoEnqueue("session_end", null, "stopped", "F9");
            _demoOn = false;
            _demoHeld = {}; _demoEvents = [];
            logLine("[F9采集] 停止采集：" + reason + "；已确认保存=" + _demoSaved
                + " 待上传=" + _demoQueue.length + " 缓冲丢弃=" + _demoDropped);
            demoPump();
            hudUpdate();
        }

        private function demoInputFocus():Boolean
        {
            if (!_demoFocused) return false;
            try
            {
                var chat:* = def("control.ui.ChatControl");
                if (chat && chat["getInstance"]()["isInputFocus"]()) return false;
            }
            catch (ignored:Error) {}
            return true;
        }

        private function demoAction(code:int):String
        {
            var kc:* = def("control.KeyControl");
            if (!kc) return "";
            var props:Array = ["gMoveUpCode", "gMoveDownCode", "gMoveLeftCode", "gMoveRightCode", "gAttack_Code", "gJump_Code"];
            var names:Array = ["move_up", "move_down", "move_left", "move_right", "attack", "jump"];
            for (var i:int = 0; i < props.length; i++) if (code > 0 && code == int(kc[props[i]])) return names[i];
            for (i = 1; i <= 8; i++) if (code > 0 && code == int(kc["gAttack_" + i + "Code"])) return "skill_" + i;
            for (i = 1; i <= 6; i++) if (code > 0 && code == int(kc["gUse_" + i + "Code"])) return "use_" + i;
            if (code >= 48 && code <= 57) return "number_" + (code - 48);
            return "";
        }

        private function demoKey(e:KeyboardEvent, down:Boolean):void
        {
            if (!_demoOn || demoAutomation() || !_demoEpisode || !dailyInFight()) return;
            if (!demoInputFocus() || e.ctrlKey || e.altKey)
            {
                _demoHeld = {}; _demoEvents = [];
                _demoSegment++;
                return;
            }
            var name:String = demoAction(int(e.keyCode));
            if (!name) return;
            var code:int = int(e.keyCode);
            if (down && _demoHeld[code]) return; // 操作系统长按重复不算新动作。
            if (!down && !_demoHeld[code]) return; // 焦点/聊天重置后的松键不冒充新示范。
            if (!down && _demoHeld[code]) name = String(_demoHeld[code].action);
            if (down) _demoHeld[code] = {action:name, at:getTimer()};
            else delete _demoHeld[code];
            if (_demoEvents.length < 128)
                _demoEvents.push({action:name, code:code, edge:down ? "down" : "up", at:getTimer(), shift:e.shiftKey});
        }

        private function demoTick():void
        {
            try
            {
                if (_demoOn && (!_demoEnabled || demoAutomation())) demoStop("自动功能运行中，暂停人工示范");
                if (!_demoOn && _demoEnabled && !demoAutomation()) demoStart();
                if (_demoOn)
                {
                    var gd:* = def("data.GameData");
                    var me:* = gd ? gd["me"] : null;
                    var fight:Boolean = me && dailyInFight();
                    if (!fight)
                    {
                        _demoHeld = {}; _demoEvents = [];
                        _demoAwaitLeave = false;
                        if (_demoEpisode)
                        {
                            if (_demoOutsideAt == 0) _demoOutsideAt = getTimer();
                            if (getTimer() - _demoOutsideAt >= 2000)
                                demoFinish(me ? "left" : "disconnected", "scene");
                        }
                        if (me && getTimer() - _demoSceneAt >= 2000)
                        {
                            _demoSceneAt = getTimer();
                            demoEnqueue("context", demoSceneState(me));
                        }
                    }
                    else
                    {
                        _demoOutsideAt = 0;
                        var loading:* = def("ui.loading.FightLoadingControl");
                        if (!_demoAwaitLeave && (!loading || loading["getInstance"]()["checkLoadingComplete"]()))
                        {
                            if (!_demoEpisode && Number(me["HP"]) > 0)
                            {
                                _demoEpisode = _demoSession + ":" + (++_demoEpisodeNo);
                                _demoDied = false;
                                logLine("[F9采集] 开始战斗 episode=" + _demoEpisode + " 武魂=" + me["soulID"] + " 地图=" + me["mapID"]);
                            }
                            if (_demoEpisode)
                            {
                                if (!demoInputFocus()) { _demoHeld = {}; _demoEvents = []; _demoSegment++; }
                                _demoLastState = battleSnapshot(me, _demoSession, _demoEpisode);
                                try { _demoLastState.@dungeon = int(dailyInstance("control.room.RoomControl")["stateData"]["roomType"]); }
                                catch (ignored:Error) {}
                                demoEnqueue("sample", _demoLastState);
                                if (!_demoDied && (Number(me["HP"]) <= 0 || Boolean(me["isDead"])))
                                {
                                    _demoDied = true;
                                    demoEnqueue("death", _demoLastState, "death", "HP");
                                }
                            }
                        }
                    }
                }
                demoPump();
            }
            catch (err:Error)
            {
                if (getTimer() - _demoErrorAt > 10000)
                {
                    _demoErrorAt = getTimer();
                    logLine("[F9采集] 采集异常：" + err.message);
                }
                demoPump();
            }
            if (!_demoEnabled && !_demoOn && !_demoQueue.length && !_demoRequest && _demoTimer >= 0)
            {
                clearInterval(_demoTimer);
                _demoTimer = -1;
            }
        }

        private function demoFinish(outcome:String, source:String):void
        {
            if (!_demoEpisode) return;
            demoEnqueue("finish", _demoLastState, outcome, source);
            logLine("[F9采集] 战斗结束 outcome=" + outcome + " source=" + source + " episode=" + _demoEpisode);
            _demoEpisode = ""; _demoPartial = false;
            _demoHeld = {}; _demoEvents = [];
            _demoAwaitLeave = dailyInFight();
        }

        private function demoEnqueue(kind:String, state:XML, outcome:String = "", source:String = ""):void
        {
            var row:XML = <demo/>;
            row.@session = _demoSession; row.@episode = (kind == "ui" || kind == "context") ? "" : _demoEpisode;
            row.@seq = ++_demoSeq; row.@t = getTimer(); row.@type = kind;
            row.@outcome = outcome; row.@result_source = source;
            row.@partial = _demoPartial ? 1 : 0;
            row.@focused = demoInputFocus() ? 1 : 0;
            row.@segment = _demoSegment;
            row.@controller = "human";
            if (state) row.appendChild(state.copy());
            var input:XML = <input/>;
            if (kind == "sample" || kind == "finish")
            {
                for (var code:String in _demoHeld)
                {
                    var held:XML = <held/>;
                    held.@code = code; held.@action = _demoHeld[code].action;
                    held.@at = _demoHeld[code].at;
                    input.appendChild(held);
                }
                for each (var event:Object in _demoEvents)
                {
                    var key:XML = <key/>;
                    key.@code = event.code; key.@action = event.action;
                    key.@edge = event.edge; key.@at = event.at;
                    key.@shift = event.shift ? 1 : 0;
                    input.appendChild(key);
                }
                _demoEvents = [];
            }
            row.appendChild(input);
            if (_demoQueue.length >= 120)
            {
                // 不移除正在发送的包；重试使用相同session+seq，服务端会去重。
                var dropAt:int = _demoRequest ? 1 : 0;
                for (var i:int = dropAt; i < _demoQueue.length; i++)
                    if (String(XML(_demoQueue[i]).@type) == "sample") { dropAt = i; break; }
                _demoQueue.splice(dropAt, 1);
                _demoDropped++;
                _demoSessionDropped++;
            }
            row.@dropped = _demoSessionDropped;
            _demoQueue.push(row);
        }

        // 主城任务上下文只读留档，不把面板点击伪装成六战术标签。
        private function demoSceneState(me:*):XML
        {
            var state:XML = <state/>;
            state.@map = int(me["mapID"]); state.@session = _demoSession; state.@episode = "";
            var player:XML = <player/>;
            player.@x = Number(me["x"]); player.@y = Number(me["y"]);
            player.@hp = Math.max(0, Number(me["HP"])); player.@max_hp = Number(me["maxHP"]);
            player.@soul = int(me["soulID"]); state.appendChild(player);
            var tasks:XML = <tasks/>;
            try
            {
                var module:* = dailyInstance("func.mission.MissionModule");
                var data:* = module["stateData"];
                tasks.@selected = int(data["taskInfoId"]);
                tasks.@count = int(data["getTaskCount"]());
                tasks.@unfinished = int(data["getUnfinishTaskCount"]());
                tasks.@complete = data["isCurrentShowTaskComplete"] ? 1 : 0;
                for (var i:int = 0; i < Math.min(32, int(tasks.@count)); i++)
                {
                    var mission:* = data["getMissionDataByIndex"](i);
                    if (!mission) continue;
                    var task:XML = <task/>;
                    task.@id = int(mission["taskId"]); task.@state = int(mission["state"]);
                    var conditions:* = mission["subTaskVec"];
                    for (var j:int = 0; conditions && j < Math.min(8, conditions.length); j++)
                    {
                        var condition:* = conditions[j];
                        var progress:XML = <condition/>;
                        progress.@id = int(condition["id"]); progress.@state = int(condition["state"]);
                        progress.@progress = int(condition["progress"]); progress.@total = int(condition["totalProgress"]);
                        task.appendChild(progress);
                    }
                    tasks.appendChild(task);
                }
            }
            catch (ignored:Error) { tasks.@available = 0; }
            state.appendChild(tasks);
            return state;
        }

        private function demoClick(e:MouseEvent):void
        {
            if (!_demoOn || demoAutomation() || !demoInputFocus()) return;
            var target:DisplayObject = e.target as DisplayObject;
            if (!target || target == stage) return;
            var path:Array = [];
            var node:DisplayObject = target;
            while (node && node != stage && path.length < 10)
            {
                if (node == _hud || node == _panel) return;
                path.unshift(getQualifiedClassName(node) + ":" + node.name);
                node = node.parent;
            }
            var gd:* = def("data.GameData");
            if (!gd || !gd["me"]) return;
            _demoSegment++; // 鼠标动作未纳入战斗标签，断开因果配对。
            var state:XML = demoSceneState(gd["me"]);
            var ui:XML = <ui/>;
            ui.@target = path.join("/").substr(0, 1500);
            ui.@x = e.stageX; ui.@y = e.stageY;
            state.appendChild(ui);
            demoEnqueue("ui", state);
        }

        private function demoPump():void
        {
            var now:int = getTimer();
            if (_demoRequest && now - _demoPostAt > 3500)
            {
                battleLink().cancel(_demoRequest);
                _demoRequest = 0; _demoRetryAt = now + 1000;
            }
            if (_demoRequest || !_demoQueue.length || now < _demoRetryAt) return;
            try
            {
                if (!battleLink().ready)
                {
                    if (now - _demoErrorAt > 10000)
                    {
                        _demoErrorAt = now;
                        logLine("[F9采集] 等待本地TCP 127.0.0.1:8767；待上传=" + _demoQueue.length);
                    }
                    return;
                }
                _demoPostAt = now;
                var id:uint = battleLink().request("/observe", XML(_demoQueue[0]),
                    function(reply:XML):void { if (_demoRequest == id) demoUploaded(reply); },
                    function(message:String):void { if (_demoRequest == id) demoUploadError(message); }, 3000);
                _demoRequest = id;
            }
            catch (err:Error) { demoUploadError(err.message); }
        }

        private function demoUploaded(ack:XML):void
        {
            try
            {
                var row:XML = _demoQueue.length ? XML(_demoQueue[0]) : null;
                if (!row || ack.name() != "saved" || String(ack.@session) != String(row.@session)
                    || String(ack.@seq) != String(row.@seq)) { demoUploadError("保存确认不匹配"); return; }
                if (row.name() == "demo" && String(row.@type) == "sample") _demoSaved++;
                _demoQueue.shift(); _demoRequest = 0;
                demoPump();
            }
            catch (err:Error) { demoUploadError(err.message); }
        }

        private function demoUploadError(message:String):void
        {
            _demoRequest = 0; _demoRetryAt = getTimer() + 2000;
            if (getTimer() - _demoErrorAt > 10000)
            {
                _demoErrorAt = getTimer();
                logLine("[F9采集] 本地知识库未确认保存：" + message + "；待上传=" + _demoQueue.length);
            }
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
            if (state != "FIGHT")
            {
                if (_dailyCombat) _dailyCombat.reset();
                battleAIReset();
                if (_battleAIControlTimer >= 0) clearInterval(_battleAIControlTimer);
                _battleAIControlTimer = -1;
            }
            logLine("[日常阶段] " + _dailyState + " → " + state);
            _dailyState = state;
            _dailySince = getTimer();
            _dailyQuietAt = 0;
            if (state == "FIGHT" && _battleAIControlTimer < 0)
                _battleAIControlTimer = setInterval(battleAIControlTick, 100);
            hudUpdate();
        }

        private function dailyStop(reason:String):void
        {
            battleAIReset();
            if (_battleAIControlTimer >= 0) clearInterval(_battleAIControlTimer);
            _battleAIControlTimer = -1;
            _dailyOn = false;
            if (_dailyTimer >= 0) clearInterval(_dailyTimer);
            _dailyTimer = -1;
            dailyRelease();
            logLine("[日常停止] " + reason + "；结束副本=" + _dailyCompleted);
            if (_dailySummary.length) logLine("[日常汇总]\n" + _dailySummary.join("\n"));
            _dailyState = "OFF";
            hudUpdate();
        }

        private function toggleDaily(offline:Boolean = false):void
        {
            if (_dailyOn)
            {
                var same:Boolean = _dailyOffline == offline;
                dailyStop(same ? "用户按热键停止" : "切换日常作战模式");
                if (same) return;
            }
            var gd:* = def("data.GameData");
            if (!gd || !gd["me"]) { logLine("[日常] 请进入游戏后按 F3"); return; }
            if (zcIsInRoom()) { logLine("[日常] 请先退出当前队伍/副本，再按 F3"); return; }
            if (_zcOn) toggleCampaign();
            if (_tmOn) toggleTM();
            _dailyJobs = []; _dailySummary = [];
            _dailyReplies = {};
            _dailyIndex = 0; _dailyCompleted = 0;
            _dailyUsed = {}; _dailyBlocked = {};
            _dailyJob = null;
            _dailyOn = true;
            _dailyOffline = offline;
            if (!_dailyCombat) _dailyCombat = new DailyCombatControl(def, logLine);
            logLine("[日常模式] " + (offline ? "F3 离线I技能规则（不请求Python）" : "Ctrl+F3 本地模型辅助，I技能执行"));
            _battleAISession = String(new Date().time);
            _dailyHeartbeat = getTimer();
            try
            {
                tmInstallHooks();
                for each (var pid:int in [5377,5387,5449,5451]) dailyHook(pid);
                dailyState("BOOT");
                dailySend("net.protocol.pass.Send", "getPassList");
                _dailyTimer = setInterval(dailyTick, 500);
            }
            catch (err:Error) { dailyStop(err.message); }
        }

        // 原回调先处理数据；只窥探字节并恢复位置。重启F3不重复包装。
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
                if ((_dailyOn || _demoOn) && pid == 5387)
                {
                    var position:uint = b["position"];
                    try { passResult = int(b["readByte"]()); info = [passResult]; }
                    finally { b["position"] = position; }
                }
                // 5451 onAdventureFinish 本身表示通关；首字节不是失败码。
                if ((_dailyOn || _demoOn) && pid == 5451) passResult = 1;
                original(b);
                if (_demoOn && (pid == 5387 || pid == 5451) && passResult >= 0)
                    demoFinish(passResult == 0 ? "failed" : "success", String(pid));
                if (!_dailyOn) return;
                if (pid == 5387 || pid == 5451) { _dailyPassResult = passResult; _dailyPassSource = String(pid); }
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
            try
            {
                btn.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true, false, 0, 0, null, false, false, false, false, 1));
            }
            catch (eClick:Error)
            {
                // 游戏原生回调异常（如 #1069）不应终止F3流程
                logLine("[日常点击异常] " + name + " " + eClick.message);
                return true;
            }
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
            if (DungeonScanCache.holdsJobs(model))
            {
                _dailyJobs = DungeonScanCache.jobs();
                for (var i:int = 0; i < _dailyJobs.length; i++)
                {
                    _dailyJobs[i].done = false;
                    _dailyJobs[i].quota = null;
                }
                logLine("[日常扫描] 复用缓存副本列表共=" + _dailyJobs.length + "，本次未重新扫描");
            }
            else
            {
                _dailyJobs = DungeonScan.jobs(model, logLine);
                DungeonScanCache.putJobs(model, _dailyJobs);
                logLine("[日常发现] 活动全部+其他秘境+试炼塔第1/2/3/5项，共=" + _dailyJobs.length);
            }
            for each (var job:Object in _dailyJobs)
            {
                var quota:Object = dailyQuota(job);
                // 明确指定的单次副本只打一次；其余按次数打完。
                job.once = Boolean(DAILY_ONCE[int(job.id)]) || !quota.limited;
                logLine("[日常次数] " + job.name + " id=" + job.id + " 类型=" + job.kind + " tower=" + job.tower
                    + " 配置=" + quota.counts + " GP额外=" + quota.gp + " 已用=" + quota.used
                    + " 上限=" + quota.max + " 共享键=" + quota.key + " 非GP=" + job.nonGP
                    + (job.once ? " 只打一次" : ""));
            }
            logLine("[日常次数] 本轮待打副本共=" + _dailyJobs.length);
        }

        private function dailyQuota(job:Object):Object
        {
            var gd:* = def("data.GameData");
            var model:* = dailyInstance("data.Adventure.AdventureModel");
            var ad:* = model["getDataById"](int(job.id));
            if (!ad) return {max:0, used:0, gp:0, key:"p" + job.id, limited:false, counts:"无配置"};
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
                var base:int = lg ? int(lg["maxCnt"]) : int(counts[0]);
                var holiday:int = Boolean(gd["holiday"]) ? (lg ? int(lg["holidayExtra"]) : (counts.length > 2 ? int(counts[2]) : 0)) : 0;
                max = DailyCombatRules.quotaLimit(base, gp, holiday,
                    int(gd["me"]["vipStatus"]) == 1 || int(gd["me"]["vipStatus"]) == 3, Boolean(job.nonGP));
            }
            else if (job.tower) max = pd ? int(pd["cycleCount"]) : 0;
            else max = 0; // 活力型无限副本排除，不再提供单次挑战额度。
            if (_dailyUsed[key] != null) used = Math.max(used, int(_dailyUsed[key]));
            return {max:Math.max(0,max), used:used, gp:gp, key:key,
                limited:Boolean(lg || (counts && counts.length > 1)
                    || (job.tower && pd && int(pd["cycleCount"]) > 0)), counts:counts ? counts.join(",") : "无"};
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
                        + " elapsed=" + (now - _dailySince));
                }
                try { dailyNotice(); } catch (eNotice:Error) { logLine("[日常弹窗异常] " + eNotice.message); }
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
                            _tmRunUntil = 0;
                            _dailyTrackAt = 0; _dailyTrackTarget = -1; _dailyTrackMode = "";
                            _dailySawReward = false; _dailyCardAt = 0;
                            _dailyEvalTried = false;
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
                        // 奖励弹窗已确认（_dailySawReward）或离开战斗 → 结算，不再留在FIGHT。
                        if (dailyRewards(now) || !dailyInFight() || _dailySawReward)
                        {
                            dailyRelease();
                            dailyState("SETTLE");
                            return;
                        }
                        if (now - _dailySince > 600000)
                        {
                            _dailyBlocked[_dailyJob.id] = true;
                            _dailySummary.push("战斗10分钟超时：" + _dailyJob.name);
                            dailyExitJob(false); return;
                        }
                        if (now - _dailySince > 3000 && _dailyAction != 2)
                        {
                            _dailyAction = 2;
                            // 服务端AI会用普通攻击自动战斗，离线模式必须关掉。
                            if (!_dailyOffline) tmSendAIStart();
                            else logLine("[离线日常] 不启用服务端AI，仅由I技能自主战斗");
                        }
                        // 死亡不复活，直接跳过该副本挑战下一个。
                        var gd:* = def("data.GameData");
                        if (gd && gd["me"] && Boolean(gd["me"]["isDead"]))
                        {
                            _dailyBlocked[_dailyJob.id] = true;
                            _dailySummary.push("死亡跳过：" + _dailyJob.name);
                            logLine("[日常死亡] 不复活，跳过副本 " + _dailyJob.name);
                            dailyExitJob(false); return;
                        }
                        dailyCombatTick(now);
                        break;
                    case "SETTLE":
                        if (now - _dailySince > 90000)
                        {
                            _dailyBlocked[_dailyJob.id] = true;
                            _dailySummary.push("结算90秒未结束：" + _dailyJob.name);
                            dailyExitJob(_dailySawReward);
                            return;
                        }
                        if (dailyRewards(now)) { _dailyQuietAt = 0; return; }
                        if (_dailyQuietAt == 0) _dailyQuietAt = now;
                        if (now - _dailyQuietAt < 8000) return;
                        dailyExitJob(_dailySawReward);
                        break;
                    case "EXIT":
                        if (dailyInFight() || zcIsInRoom())
                        {
                            if (now - _dailySince > 15000)
                            {
                                if (dailyInFight()) tmLeave();
                                dailyInstance("control.room.RoomControl")["requestLeaveRoom"]();
                            }
                            if (now - _dailySince > 20000)
                            {
                                _dailyBlocked[_dailyJob.id] = true;
                                _dailySummary.push("退出超时，跳过该副本：" + _dailyJob.name);
                                dailyState("NEXT");
                            }
                            return;
                        }
                        if (now - _dailySince < 3000) return;
                        dailyState("NEXT");
                        break;
                }
            }
            catch (err:Error)
            {
                logLine("[日常异常] state=" + _dailyState + " " + err.message + " stack=" + err.getStackTrace());
                // 战斗/结算/退出阶段的非致命异常不终止整轮，跳过当前副本继续下一个。
                if (_dailyState == "FIGHT" || _dailyState == "SETTLE" || _dailyState == "EXIT")
                {
                    _dailySummary.push("异常跳过：" + (_dailyJob ? _dailyJob.name : "?") + " " + err.message);
                    if (_dailyJob) _dailyBlocked[_dailyJob.id] = true;
                    dailyExitJob(_dailySawReward);
                    return;
                }
                dailyStop(err.message);
            }
        }

        private function dailyNextDungeon():void
        {
            if (_dailyIndex >= _dailyJobs.length) { dailyStop("活动大厅和试炼塔副本流程结束"); return; }
            _dailyJob = _dailyJobs[_dailyIndex];
            var q:Object = dailyQuota(_dailyJob);
            var ad:* = dailyInstance("data.Adventure.AdventureModel")["getDataById"](int(_dailyJob.id));
            var rc:* = dailyInstance("control.room.RoomControl");
            var skip:String = "";
            if (_dailyBlocked[_dailyJob.id] || _dailyJob.done) skip = "已处理/本轮失败跳过";
            else if (q.limited && q.used >= q.max) skip = "次数已用完(非GP上限已过滤)";
            else if (!rc["checkTime"](int(_dailyJob.id))) skip = "当前未开放";
            else if (!rc["checkLevelEnough"](int(_dailyJob.id), true)) skip = "等级不足";
            else if (!rc["checkGPEnough"](int(_dailyJob.id))) skip = "GP资格不足";
            else if (ad && int(ad["vit"]) > tmVit()) skip = "活力不足";
            else if (!rc["checkCanEnter"](int(_dailyJob.id))) skip = "客户端进入条件不满足";
            if (skip)
            {
                logLine("[日常副本跳过] " + _dailyJob.name + " id=" + _dailyJob.id + " " + skip + " used/max=" + q.used + "/" + q.max);
                _dailyIndex++;
                return;
            }
            _dailyJob.quota = q;
            _dailyAction = 0;
            _dailyPassResult = -1;
            _dailyPassSource = "";
            tmUncheckStory();
            logLine("[日常进本] " + (_dailyJob.tower ? "试炼塔" : "活动大厅") + " " + _dailyJob.name
                + " id=" + _dailyJob.id + " used/max=" + q.used + "/" + q.max + " GP=" + q.gp
                + (_dailyJob.once ? " 只打一次" : ""));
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
                if (!q.limited || _dailyJob.once) _dailyJob.done = true;
                logLine("[日常副本结束] " + _dailyJob.name + " 奖励已处理，本地已用=" + _dailyUsed[q.key]
                    + (_dailyJob.once ? "（只打一次，已完成）" : ""));
            }
            if (dailyInFight()) tmLeave();
            dailyInstance("control.room.RoomControl")["requestLeaveRoom"]();
            dailyState("EXIT");
        }

        private function dailyRelease():void
        {
            if (_dailyCombat) _dailyCombat.reset();
            battleAIRelease();
            tmReleaseMove();
            var keys:* = def("control.KeyControl");
            if (keys)
            {
                keys["doKeyUp"](int(keys["gAttack_2Code"]) > 0 ? int(keys["gAttack_2Code"]) : 73);
                keys["doKeyUp"](int(keys["gAttack_Code"]) > 0 ? int(keys["gAttack_Code"]) : 74);
            }
            _tmCharging = false;
            _tmJKeyUpAt = 0;
            _dailyAttackKeyUpAt = 0;
        }

        // F3 每tick独立追怪：技能CD好了优先释放，其次追怪/走位/传送门。
        private var _dailyStuckX:Number = -99999;
        private var _dailyStuckY:Number = -99999;
        private var _dailyStuckAt:int = 0;
        private var _dailyAttackAt:int = 0;
        private var _dailyAttackKeyUpAt:int = 0;

        // F3 离线模式只按 I（gAttack_2Code）。
        private function dailyICode():int
        {
            var kc:* = def("control.KeyControl");
            var code:int = kc ? int(kc["gAttack_2Code"]) : 0;
            return code > 0 ? code : 73;
        }

        // F3 离线战斗：目标仍来自 F3 的 tmNearestMonster（阵营地图），
        // 但追怪/攻击/蓄力/普攻与过图全部复用 F2 的 tmSkillTick + tmMoveTowardPortal。
        private function dailyOfflineTick(now:int):Object
        {
            if (_tmPortalId < 0) dailyScanPortal();
            var target:Object = tmNearestMonster();
            // 服务端 28724 推的门立刻通行；主动扫描到的门要等清完怪再走。
            var toPortal:Boolean = _tmPortalId >= 0 && (_tmPortalFrom28724 || !target);
            if (toPortal)
            {
                dailyToPortal(now);
            }
            else
            {
                // 无门可走就按 F2 打法追最近的怪：CD内J普攻贴近，CD好后蓄力I。
                if (_tmPortalId >= 0 && !_tmPortalFrom28724 && target
                    && now - _dailyScanPortalLogAt > 3000)
                {
                    _dailyScanPortalLogAt = now;
                    logLine("[离线日常] 扫描门待清怪 id=" + _tmPortalId);
                }
                tmSkillTick(now);
            }
            // 传送门长时间未切图则清除重扫，避免无效坐标卡死。
            if (_tmPortalId >= 0)
            {
                if (_dailyPortalStuckAt == 0) _dailyPortalStuckAt = now;
                else if (now - _dailyPortalStuckAt > 45000)
                {
                    logLine("[离线日常] 45秒未切图，清除传送门重扫 id=" + _tmPortalId);
                    _tmPortalId = -1;
                    _dailyPortalStuckAt = 0;
                }
            }
            else _dailyPortalStuckAt = 0;
            return target;
        }

        private function dailyCombatTick(now:int):void
        {
            var gd:* = def("data.GameData");
            var me:* = gd ? gd["me"] : null;
            if (!me) return;
            var target:Object;
            var targetId:int = -1;
            if (_dailyOffline)
            {
                target = dailyOfflineTick(now);
                targetId = target ? int(target.id) : -1;
                if (targetId != _dailyTrackTarget || now - _dailyTrackAt >= 3000)
                {
                    _dailyTrackAt = now; _dailyTrackTarget = targetId;
                    logLine("[离线日常] 模式=" + (_tmPortalId >= 0 && (_tmPortalFrom28724 || !target) ? "传送门" : (target ? "追怪/攻击" : "等待传送门"))
                        + " 目标=" + targetId
                        + " 距离=" + (target ? Number(target.dist).toFixed(1) : "-")
                        + " 蓄力=" + _tmCharging + " 传送门=" + _tmPortalId);
                }
                dailyAntiStuck(now, me, dailyICode());
                return;
            }
            if (_tmPortalId < 0) dailyScanPortal();
            target = tmNearestMonster();
            targetId = target ? int(target.id) : -1;
            // 本地策略接管战斗；已确认的28724门仍优先通行。
            if (target && !(_tmPortalId >= 0 && _tmPortalFrom28724))
            {
                if (battleAITick(now, me)) return;
            }
            // 扫描门遇怪先打怪，但保留门坐标，清完怪直接走（不再每tick清掉重扫）。
            if (_tmPortalId >= 0 && !_tmPortalFrom28724 && target
                && now - _dailyScanPortalLogAt > 3000)
            {
                _dailyScanPortalLogAt = now;
                logLine("[日常传送门] 扫描门待清怪 id=" + _tmPortalId);
            }
            var walkPortal:Boolean = _tmPortalId >= 0 && (_tmPortalFrom28724 || !target);
            var mode:String = walkPortal ? "传送门" : (target ? "攻击/走位" : "等待传送门");
            if (_tmPortalId < 0 && target && !_tmCharging
                && (Number(target.dist) > 180 || Math.abs(Number(target.y) - Number(me["y"])) > 70))
                mode = "追怪";
            if (targetId != _dailyTrackTarget || mode != _dailyTrackMode || now - _dailyTrackAt >= 3000)
            {
                _dailyTrackAt = now;
                _dailyTrackTarget = targetId;
                _dailyTrackMode = mode;
                var portalInfo:String = "";
                if (_tmPortalId >= 0)
                {
                    try
                    {
                        var mtcP:* = def("control.map.MapTransportControl");
                        var instP:* = mtcP ? mtcP["getInstance"]() : null;
                        var tdP:* = instP ? instP["m_transportDatas"][_tmPortalId] : null;
                        if (tdP) portalInfo = " 门坐标=" + tdP["x"] + "," + tdP["y"];
                    } catch (eP:Error) {}
                }
                logLine("[日常追怪] 模式=" + mode + " 目标=" + targetId
                    + " 自身=" + me["x"] + "," + me["y"]
                    + (target ? " 目标坐标=" + target.x + "," + target.y + " 距离=" + Number(target.dist).toFixed(1) : "")
                    + " 怪物数=" + (gd["g_monsterList"] ? gd["g_monsterList"]["size"] : "?")
                    + " 蓄力=" + _tmCharging + " 传送门=" + _tmPortalId + portalInfo);
            }
            dailyAntiStuck(now, me);
            // 传送门模式：长时间不切图则清除重扫（门可能已失效/坐标错）
            if (_tmPortalId >= 0)
            {
                if (_dailyPortalStuckAt == 0) _dailyPortalStuckAt = now;
                else if (now - _dailyPortalStuckAt > 45000)
                {
                    logLine("[日常传送门] 45秒未切图，清除重扫 id=" + _tmPortalId);
                    _tmPortalId = -1;
                    _dailyPortalStuckAt = 0;
                }
            }
            else _dailyPortalStuckAt = 0;
            // 传送门模式：只走向门，不打怪（避免被怪牵制卡住）
            if (walkPortal)
            {
                dailyToPortal(now);
                return;
            }
            // 没怪也没门：等28724推门，先松手别乱跑
            if (!target && _tmPortalId < 0)
            {
                dailyRelease();
                return;
            }
            tmSkillTick(now);
        }

        private function battleLink():LocalBattleLink
        {
            if (!_battleLink) _battleLink = new LocalBattleLink();
            return _battleLink;
        }

        private function battleAIRelease():void
        {
            var kc:* = def("control.KeyControl");
            if (kc) for each (var key:int in _battleAIKeys) kc["doKeyUp"](key);
            if (kc) for each (var moveKey:int in _battleAIMoveKeys) kc["doKeyUp"](moveKey);
            _battleAIKeys = [];
            _battleAIMoveKeys = [];
            _battleAIReleaseAt = 0;
            _battleAIMoveUntil = 0;
            _battleAIControlling = false;
            removeEventListener(Event.ENTER_FRAME, battleAIFrame);
        }

        private function battleAIReset():void
        {
            battleAIRelease();
            if (_battleLink && _battleAIRequest) _battleLink.cancel(_battleAIRequest);
            _battleAIRequest = 0;
            _battleAIUntil = 0;
            _battleAIAt = -5000;
        }

        private function battleAIFrame(e:Event):void
        {
            var gd:* = def("data.GameData");
            var me:* = gd ? gd["me"] : null;
            if (!_dailyOn || _dailyState != "FIGHT" || !me || Number(me["HP"]) <= 0
                || int(me["mapID"]) != _battleAIMap || int(me["soulID"]) != _battleAISoul
                || (_tmPortalId >= 0 && _tmPortalFrom28724))
            {
                battleAIRelease();
                return;
            }
            var kc:* = def("control.KeyControl");
            if (getTimer() >= _battleAIReleaseAt)
            {
                if (kc) for each (var key:int in _battleAIKeys) kc["doKeyUp"](key);
                _battleAIKeys = [];
            }
            if (getTimer() >= _battleAIMoveUntil) battleAISetMove([], 0);
            if (!_battleAIKeys.length && !_battleAIMoveKeys.length)
                removeEventListener(Event.ENTER_FRAME, battleAIFrame);
        }

        private function battleAISetMove(keys:Array, until:int):void
        {
            var kc:* = def("control.KeyControl");
            if (!kc) return;
            var key:int;
            for each (key in _battleAIMoveKeys) if (keys.indexOf(key) < 0) kc["doKeyUp"](key);
            for each (key in keys)
                if (key > 0 && (_battleAIMoveKeys.indexOf(key) < 0 || !kc["state"] || !kc["state"][key])) kc["doKeyDown"](key);
            _battleAIMoveKeys = keys;
            _battleAIMoveUntil = until;
        }

        private function battleAIControlTick():void
        {
            if (!_dailyOn || _dailyState != "FIGHT") return;
            try
            {
                var gd:* = def("data.GameData");
                var me:* = gd ? gd["me"] : null;
                var loading:* = def("ui.loading.FightLoadingControl");
                if (!me || Number(me["HP"]) <= 0 || !dailyInFight()
                    || (loading && !loading["getInstance"]()["checkLoadingComplete"]()))
                {
                    battleAIReset();
                    return;
                }
                if (_dailyOffline)
                {
                    // 100ms 节奏驱动 I 技能长按/松开；500ms 的日常流程只负责副本推进与日志。
                    if (_dailyCombat) dailyOfflineTick(getTimer());
                    return;
                }
                if ((_tmPortalId >= 0 && _tmPortalFrom28724) || !tmNearestMonster())
                {
                    if (_battleAIRequest || _battleAIControlling) battleAIReset();
                    return;
                }
                battleAITick(getTimer(), me);
            }
            catch (err:Error) { battleAIError(err.message); }
        }

        private function battleAITick(now:int, me:*):Boolean
        {
            if (_battleAIControlling && now >= _battleAIUntil) battleAIRelease();
            if ((_battleAIControlling || _battleAIRequest)
                && (int(me["mapID"]) != _battleAIMap || int(me["soulID"]) != _battleAISoul)) battleAIReset();
            // 独立控制循环，每200ms请求；同向移动续租，不每次松手。
            if (_battleAIRequest && now - _battleAIAt > 1300)
            {
                battleLink().cancel(_battleAIRequest);
                battleAIError("TCP请求超时");
            }
            if (!_battleAIRequest && now - _battleAIAt >= 200)
            {
                try
                {
                    if (!battleLink().ready)
                    {
                        if (now - _battleAILogAt > 10000)
                        {
                            _battleAILogAt = now;
                            logLine("[本地AI] 等待本地TCP 127.0.0.1:8767：" + battleLink().lastError);
                        }
                        return now < _battleAIUntil;
                    }
                    _battleAIAt = now;
                    var state:XML = battleSnapshot(me, _battleAISession, _battleAISession + ":" + _dailySince);
                    _battleAIMap = int(me["mapID"]);
                    _battleAISoul = int(me["soulID"]);
                    _battleAIEpoch = _dailySince;
                    var id:uint = battleLink().request("/act", state,
                        function(reply:XML):void { if (_battleAIRequest == id) battleAIResult(reply); },
                        function(message:String):void { if (_battleAIRequest == id) battleAIError(message); });
                    _battleAIRequest = id;
                }
                catch (err:Error) { battleAIError(err.message); }
            }
            return now < _battleAIUntil;
        }

        // F3决策和F9采集共享只读状态，采集不会触发任何游戏操作。
        private function battleSnapshot(me:*, session:String, episode:String):XML
        {
            var gd:* = def("data.GameData");
            var state:XML = <state/>;
            state.@map = int(me["mapID"]);
            state.@session = session; state.@episode = episode;
            var p:XML = <player/>;
            p.@x = Number(me["x"]); p.@y = Number(me["y"]);
            p.@hp = Math.max(0, Number(me["HP"])); p.@max_hp = Number(me["maxHP"]);
            p.@vitality = tmVit(); p.@max_vitality = tmMaxVit();
            p.@soul = int(me["soulID"]);
            p.@mp = Number(me["MP"]); p.@max_mp = Number(me["maxMP"]);
            p.@act = int(me["actID"]); p.@skill = int(me["curSkillID"]);
            p.@dir = int(me["dir"]); p.@facing = int(me["panelDir"]);
            p.@height = Number(me["h"]);
            p.@rage = Number(me["iCurAMP"]); p.@axe = Number(me["curCMP"]);
            p.@energy = Number(me["iCurSPV"]); p.@heroism = Number(me["curEMP"]);
            p.@unrivalled = Number(me["curGMP"]);
            state.appendChild(p);
            var list:Array = BattleTargets.collect(def, me, true);
            var count:int = 0;
            for each (var target:Object in list)
            {
                var m:* = target.role;
                var enemy:XML = target.neutral ? <obstacle/> : <monster/>;
                enemy.@id = target.id; enemy.@x = Number(m["x"]); enemy.@y = Number(m["y"]);
                enemy.@hp = Number(m["HP"]);
                enemy.@act = int(m["actID"]); enemy.@skill = int(m["curSkillID"]);
                enemy.@soul = int(m["soulID"]); enemy.@dir = int(m["panelDir"]);
                enemy.@height = Number(m["h"]);
                if (target.neutral) enemy.@obstacle = int("isObstacle" in m ? m["isObstacle"] : 0);
                var enemySkill:* = gd["g_skillAll"] ? gd["g_skillAll"]["getSkill"](int(m["curSkillID"])) : null;
                if (enemySkill)
                {
                    enemy.@range_x = Number(enemySkill["rangeX"]); enemy.@range_y = Number(enemySkill["rangeY"]);
                }
                state.appendChild(enemy);
                if (++count >= 128) break;
            }
            var kc:* = def("control.KeyControl");
            var sc:* = def("control.player.me.SkillMeActControl");
            for (var slot:int = 1; slot <= 6; slot++)
            {
                var code:int = int(kc["gAttack_" + slot + "Code"]);
                if (code <= 0) continue;
                var ids:* = sc["getInstance"]()["getSkillArrByKeyCode"](code, false);
                if (!ids || !ids.length) continue;
                var sk:* = gd["g_skillList"]["getSkill"](int(ids[0]));
                if (!sk || !Boolean(sk["castByKey"])) continue;
                var skill:XML = <skill/>;
                skill.@slot = slot; skill.@id = int(ids[0]); skill.@cd = Number(sk["coolTime"]);
                skill.@range_x = Number(sk["rangeX"]); skill.@range_y = Number(sk["rangeY"]);
                skill.@charge = Boolean(sk["isKeepDelayBuff"]) ? 1 : 0;
                skill.@cost = Number(sk["consumeMP"]); skill.@resource = int(sk["consumeType"]);
                state.appendChild(skill);
            }
            battleAIMapState(state, me, gd);
            return state;
        }

        // 读取碰撞网格/弹道数据，不读取屏幕图像；每次发送当前位置周围41×41格。
        private function battleAIMapState(state:XML, me:*, gd:*):void
        {
            try
            {
                var grid:* = dailyInstance("control.map.MapGridControl");
                var cw:int = int(grid["mapGridW"]), ch:int = int(grid["mapGridH"]);
                if (cw > 0 && ch > 0 && grid["m_mapGridBtd"])
                {
                    var node:XML = <grid/>;
                    var ox:int = Math.floor(Number(me["x"]) / cw) - 20;
                    var oy:int = Math.floor(Number(me["y"]) / ch) - 20;
                    node.@x = ox; node.@y = oy;
                    node.@cw = cw; node.@ch = ch;
                    var rows:Array = [];
                    for (var y:int = 0; y < 41; y++)
                    {
                        var row:String = "";
                        for (var x:int = 0; x < 41; x++) row += String(grid["getCellValue"](ox + x, oy + y));
                        rows.push(row);
                    }
                    node.appendChild(rows.join("\n"));
                    state.appendChild(node);
                }
            }
            catch (mapError:Error) { state.@grid_error = "unavailable"; }
            try
            {
                var bullets:* = gd["g_shootList"]["getValues"]();
                var count:int = 0;
                for each (var b:* in bullets)
                {
                    if (!b || int(b["social"]) == 0 || int(b["social"]) == int(me["social"])) continue;
                    if (Number(b["showDelayTime"]) > 0) continue;
                    if (Math.abs(Number(b["x"]) - Number(me["x"])) > 1200
                        || Math.abs(Number(b["y"]) - Number(me["y"])) > 600) continue;
                    var hazard:XML = <hazard/>;
                    hazard.@id = int(b["id"]);
                    hazard.@x = Number(b["x"]); hazard.@y = Number(b["y"]);
                    hazard.@vx = Number(b["speedX"]) * int(b["dir"]);
                    hazard.@vy = Number(b["speedY"]);
                    hazard.@range_x = Number(b["rangeX"]); hazard.@range_y = Number(b["rangeY"]);
                    hazard.@height = Number(b["h"]); hazard.@range_z = Number(b["rangeZ"]);
                    state.appendChild(hazard);
                    if (++count >= 64) break;
                }
            }
            catch (bulletError:Error) { state.@hazard_error = "unavailable"; }
        }

        private function battleAIError(message:String):void
        {
            _battleAIRequest = 0;
            _battleAIAt = getTimer() + 2500;
            _battleAIUntil = 0;
            battleAIRelease();
            if (getTimer() - _battleAILogAt > 10000)
            {
                _battleAILogAt = getTimer();
                logLine("[本地AI] TCP请求失败，暂用原战斗逻辑：" + message);
            }
        }

        private function battleAIResult(a:XML):void
        {
            _battleAIRequest = 0;
            try
            {
                var gd:* = def("data.GameData");
                var me:* = gd ? gd["me"] : null;
                if (!_dailyOn || _dailyState != "FIGHT" || _dailySince != _battleAIEpoch
                    || !me || int(me["mapID"]) != _battleAIMap || int(me["soulID"]) != _battleAISoul || Number(me["HP"]) <= 0
                    || getTimer() - _battleAIAt > 1200 || (_tmPortalId >= 0 && _tmPortalFrom28724)) return;
                if (a.name() != "action") return;
                if (!a.@dx.length() || !a.@dy.length() || !a.@slot.length() || !a.@hold.length()) return;
                var dx:int = int(a.@dx), dy:int = int(a.@dy), slot:int = int(a.@slot);
                if (dx < -1 || dx > 1 || dy < -1 || dy > 1 || slot < -1 || slot > 6) return;
                if (!tmNearestMonster()) return;
                if (!_battleAIControlling)
                {
                    dailyRelease();
                    _battleAIControlling = true;
                }
                var kc:* = def("control.KeyControl");
                var moves:Array = [];
                var key:int;
                if (dx)
                {
                    key = int(kc[dx > 0 ? "gMoveRightCode" : "gMoveLeftCode"]);
                    if (key > 0) moves.push(key);
                }
                if (dy)
                {
                    key = int(kc[dy > 0 ? "gMoveDownCode" : "gMoveUpCode"]);
                    if (key > 0) moves.push(key);
                }
                var now:int = getTimer();
                // 只有方向变化才松旧键/按新键；正常200ms更新会在350ms租约到期前续上。
                var lease:int = int(a.@lease);
                if (lease <= 0) lease = 350;
                battleAISetMove(moves, now + Math.max(200, Math.min(450, lease)));
                if (moves.length || slot < 0 || now >= _battleAIReleaseAt)
                {
                    for each (key in _battleAIKeys) kc["doKeyUp"](key);
                    _battleAIKeys = [];
                }
                var face:int = int(a.@face);
                if (slot >= 0 && !moves.length && !_battleAIKeys.length && (face == 1 || face == -1))
                {
                    var faceKey:int = int(kc[face > 0 ? "gMoveRightCode" : "gMoveLeftCode"]);
                    if (faceKey > 0)
                    {
                        kc["doKeyDown"](faceKey);
                        dailyInstance("control.player.me.KeyMoveMeControl")["key4DirectionMovePlayer"](faceKey);
                        kc["doKeyUp"](faceKey);
                    }
                }
                if (slot >= 0 && !moves.length && !_battleAIKeys.length)
                {
                    key = int(kc[slot == 0 ? "gAttack_Code" : "gAttack_" + slot + "Code"]);
                    if (key > 0) { kc["doKeyDown"](key); _battleAIKeys.push(key); }
                    _battleAIReleaseAt = now + Math.max(50, Math.min(slot > 0 ? 350 : 180, int(a.@hold)));
                }
                _battleAIUntil = now + 650;
                addEventListener(Event.ENTER_FRAME, battleAIFrame);
                var actionName:String = String(a.@source) + ":" + String(a.@tactic) + ":" + slot;
                if (actionName != _battleAILastAction || getTimer() - _battleAILogAt >= 3000)
                {
                    _battleAILastAction = actionName;
                    _battleAILogAt = getTimer();
                    logLine("[本地AI] " + a.@source + " " + a.@tactic + " slot=" + slot + " move=" + dx + "," + dy);
                }
            }
            catch (err:Error)
            {
                _battleAIUntil = 0;
                battleAIRelease();
                logLine("[本地AI] 执行动作失败：" + err.message);
            }
        }

        // 走向传送门（F3 与 F2 共用）：先松开蓄力/走位键，再调 F2 的 tmMoveTowardPortal。
        private function dailyToPortal(now:int):void
        {
            try
            {
                if (_tmCharging)
                {
                    var kc:* = def("control.KeyControl");
                    if (kc)
                    {
                        kc["doKeyUp"](int(kc["gAttack_2Code"]) > 0 ? int(kc["gAttack_2Code"]) : 73);
                    }
                    _tmCharging = false;
                }
                tmReleaseMove();
                tmMoveTowardPortal(now);
            }
            catch (err:Error)
            {
            }
        }

        private var _dailyScanPortalLogAt:int = 0;

        private function dailyScanPortal():void
        {
            try
            {
                var mtc:* = def("control.map.MapTransportControl");
                if (!mtc) return;
                var inst:* = mtc["getInstance"]();
                var datas:* = inst ? inst["m_transportDatas"] : null;
                if (!datas) return;
                for (var tid:String in datas)
                {
                    var td:* = datas[tid];
                    if (!td || Number(td["x"]) <= 0) continue;
                    // 只认已显示（未隐藏）的传送门：地图加载时 m_transportDatas 就有数据，
                    // 但实际要等 28724 showTransport 才激活；隐藏门走过去无效会被怪牵制。
                    try
                    {
                        if (inst["isTransportHide"] && Boolean(inst["isTransportHide"](int(tid)))) continue;
                    } catch (eHide:Error) {}
                    _tmPortalId = int(tid);
                    _tmPortalAt = getTimer();
                    _tmPortalFrom28724 = false;
                    logLine("[日常传送门] 主动扫描到 id=" + _tmPortalId + " x=" + td["x"] + " y=" + td["y"]);
                    return;
                }
            }
            catch (err:Error) {}
        }

        // 位置卡住超1.5秒 → 按攻击键脱困（不用跳跃），2秒内不重复；蓄力中不触发
        private function dailyAntiStuck(now:int, me:*, antiKey:int = 0):void
        {
            try
            {
                // 到时松开之前按下的攻击键
                if (_dailyAttackKeyUpAt > 0 && now >= _dailyAttackKeyUpAt)
                {
                    var kcUp:* = def("control.KeyControl");
                    if (kcUp)
                    {
                        var atkUp:int = antiKey > 0 ? antiKey : int(kcUp["gAttack_Code"]);
                        if (atkUp <= 0) atkUp = 74;
                        kcUp["doKeyUp"](atkUp);
                    }
                    _dailyAttackKeyUpAt = 0;
                }
                // 蓄力I技能中不算卡住，避免打断蓄力
                if (_tmCharging || (_dailyCombat && _dailyCombat.holding))
                {
                    _dailyStuckX = Number(me["x"]);
                    _dailyStuckY = Number(me["y"]);
                    _dailyStuckAt = now;
                    return;
                }
                var px:Number = Number(me["x"]);
                var py:Number = Number(me["y"]);
                var moved:Boolean = Math.abs(px - _dailyStuckX) > 3 || Math.abs(py - _dailyStuckY) > 3;
                if (moved)
                {
                    _dailyStuckX = px; _dailyStuckY = py; _dailyStuckAt = now;
                    return;
                }
                if (now - _dailyStuckAt < 1500) return;
                if (now - _dailyAttackAt < 2000) return;
                if (_dailyAttackKeyUpAt > 0) return;
                _dailyAttackAt = now;
                var kc:* = def("control.KeyControl");
                if (!kc) return;
                var atk:int = antiKey > 0 ? antiKey : int(kc["gAttack_Code"]);
                if (atk <= 0) atk = 74;
                kc["doKeyDown"](atk);
                _dailyAttackKeyUpAt = now + 150;
                _dailyStuckAt = now;
                logLine("[日常脱困] 位置未变 攻击 key=" + atk + " pos=" + px + "," + py);
            }
            catch (err:Error) {}
        }

        private function dailyRewards(now:int):Boolean
        {
            var panel:* = tmFindRewardPanel();
            if (panel)
            {
                _dailySawReward = true;
                var rewardControl:* = dailyInstance("ui.newReward.RewardControl");
                var flipped:Boolean = false;
                try { flipped = rewardControl && Boolean(rewardControl["isItemFlip"](1)); } catch (eFlip:Error) {}
                if (_dailyCardAt == 0 || (!flipped && now - _dailyCardAt > 2000))
                {
                    var card:* = tmFindRewardCard(panel);
                    if (card)
                    {
                        card.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true, false, 0, 0, null, false, false, false, false, 1));
                        _dailyCardAt = now;
                        logLine("[日常奖励] 翻第一张牌");
                    }
                }
                else if (now - _dailyCardAt > 5500)
                {
                    if (!dailyClick(panel, "fla_btnConfirm"))
                    {
                        try
                        {
                            if (rewardControl) rewardControl["getInstance"]()["dispatchEvent"](new Event("CLICK_CONFIRM"));
                            logLine("[日常奖励] 已派发 CLICK_CONFIRM");
                        }
                        catch (eConfirm:Error) {}
                    }
                }
                if (now - _dailySince > 90000 && _dailyState == "SETTLE")
                {
                    _dailySummary.push("奖励弹窗超时：" + (_dailyJob ? _dailyJob.name : "?"));
                    dailyExitJob(_dailySawReward);
                }
                return true;
            }
            panel = tmFindEvaluatePanel();
            if (panel)
            {
                // TeamEvaluatePanel：clickToQuickEnd是private(外部访问#1069)，监听在m_content(唯一子)。
                // 直接对子显示对象派发CLICK；失败只记一次，后续交给SETTLE静默超时自动过。
                if (!_dailyEvalTried)
                {
                    _dailyEvalTried = true;
                    try
                    {
                        var mev:MouseEvent = new MouseEvent(MouseEvent.CLICK, true, false, 0, 0, null, false, false, false, false, 1);
                        var doc:DisplayObjectContainer = panel as DisplayObjectContainer;
                        if (doc && doc.numChildren > 0)
                        {
                            var content:DisplayObject = doc.getChildAt(0);
                            for (var cj:int = 0; cj < 5; cj++) content.dispatchEvent(mev);
                            logLine("[日常评价] TeamEvaluatePanel 已对m_content连点");
                        }
                        else
                        {
                            logLine("[日常评价] TeamEvaluatePanel 无子显示对象");
                        }
                    }
                    catch (eEval:Error)
                    {
                        logLine("[日常评价] 快进失败 " + eEval.message + " → 交给超时关闭");
                    }
                }
                return true;
            }
            panel = dailyPanel("ui.evaluate.EvaluatePanel");
            if (panel)
            {
                try { panel["toEnd"](); panel["onKeyDown"](74); logLine("[日常评价] EvaluatePanel 已快进"); }
                catch (eEval2:Error) { logLine("[日常评价] EvaluatePanel 异常 " + eEval2.message); }
                return true;
            }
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

        private var _dailyLastNotice:String = "";
        private function dailyNotice():void
        {
            var panel:* = dailyPanel("ui.prompt.BasicPrompt");
            if (!panel) { _dailyLastNotice = ""; return; }
            var message:* = panel["promptMessage"];
            var text:String = message ? String(message["content"]) : "";
            if (text != _dailyLastNotice)
            {
                _dailyLastNotice = text;
                logLine("[日常弹窗] type=" + (message ? message["type"] : "?") + " text=" + text);
            }
            if (!_dailyOn) return;
            // 购买、不足、失败等不自动批准；纯奖励/恭喜弹窗（含OK_CANCEL type=4）点确认/是。
            if (/购买|不足|是否|不会|失败|确认开启|是否花费/.test(text)) return;
            if (!/获得|奖励|你得到了|恭喜/.test(text)) return;
            // type: 1=YES 2=YES_NO 3=OK 4=OK_CANCEL
            var t:int = message ? int(message["type"]) : 0;
            var clicked:Boolean = false;
            if (t == 1 || t == 2) clicked = dailyClick(panel, "YES");
            else if (t == 3 || t == 4) clicked = dailyClick(panel, "OK");
            if (!clicked) clicked = dailyClick(panel, "OK") || dailyClick(panel, "YES");
            if (!clicked)
            {
                try { panel["windowClose"](); clicked = true; } catch (e:Error) {}
            }
            if (clicked)
            {
                logLine("[日常奖励弹窗] 已确认：" + text + " type=" + t);
                if (_dailyState == "FIGHT" || _dailyState == "SETTLE" || _dailyState == "EXIT") _dailySawReward = true;
            }
        }

        // ===== F1 城池征战 =====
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
                _zcMsg = "已停止（可随时 F1 再开）";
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
                _zcMsg = "未运行（F1 开启）";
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
            hudUpdate();
        }

        // ===== F2 天命兽剧情副本 =====
        // 流程：PREP(体力/能量维护) → MAP(开天命兽图) → SELECT(取下一个剧情id)
        //       → ENTER(requestAccessToOnePass+进本) → LOADING → FIGHT(蓄力I/CD跑位/走向传送门)
        //       → EVALUATE(点快进) → REWARD(抽牌+确定) → EXIT(leaveInstance) → 循环
        // 能量满(nowExp>=maxExp) → GP升备选武魂；体力不足 → 吃活力果
        private function toggleTM(star:Boolean = false):void
        {
            if (_tmOn)
            {
                tmStop("用户按 " + (_starOn ? "F4" : "F2") + " 停止（完成 " + _tmRounds + " 轮）");
                return;
            }
            // 与城池征战互斥
            if (_zcOn)
            {
                logLine("城池征战运行中，先 F1 关闭再开天命兽");
                return;
            }
            tmInstallHooks();
            _starOn = star;
            _starVitalityTries = 0;
            _tmOn = true;
            _tmRounds = 0;
            _tmDungeonIdx = 0;
            _tmDungeonList = [];
            _tmDungeonInfoList = [];
            _tmDungeonNames = [];
            _tmDungeonClears = 0;
            _tmEnterFails = 0;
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
            logLine(_starOn ? "[星魂石] F4启动：只循环远航·渡口远航昆仑丘玄冥谷第3个剧情副本（争夺元神下）" : "天命兽剧情启动：先检查体力/能量…");
            tmSetState(TM_PREP);
            if (_tmTickId < 0)
            {
                _tmTickId = setInterval(tmTick, TM_TICK_MS);
            }
            hudUpdate();
        }

        private function tmStop(msg:String):void
        {
            var feature:String = _starOn ? "星魂石" : "天命兽剧情";
            _tmOn = false;
            if (_tmTickId >= 0)
            {
                clearInterval(_tmTickId);
                _tmTickId = -1;
            }
            tmReleaseMove();
            tmSetState(TM_OFF);
            _tmMsg = "已停止：" + msg;
            _starOn = false;
            logLine(feature + "停止：" + msg);
            hudUpdate();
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
                _tmMsg = "未运行（F2 开启）";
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
                    + " 本副本=" + _tmDungeonClears + (_starOn ? "（持续循环）" : "/" + TM_CLEARS_PER_DUNGEON)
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
            if (_starOn)
            {
                starPrepTick(now);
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

        private function starPrepTick(now:int):void
        {
            try
            {
                var model:* = dailyInstance("data.Adventure.AdventureModel");
                var rc:* = dailyInstance("control.room.RoomControl");
                var ad:*;
                if (_tmDungeonList.length == 0)
                {
                    var canEnter:Function = function(item:*):Boolean
                    {
                        return item["resetEnabled"]() && rc["checkTime"](int(item["id"]))
                            && rc["checkLevelEnough"](int(item["id"]), false)
                            && rc["checkGPEnough"](int(item["id"])) && rc["checkCanEnter"](int(item["id"]));
                    };
                    if (DungeonScanCache.holdsStar(model))
                    {
                        var cachedAd:* = model["getDataById"](int(DungeonScanCache.starId()));
                        if (cachedAd && canEnter(cachedAd))
                        {
                            ad = cachedAd;
                            logLine("[星魂石] 复用缓存远航副本 id=" + ad["id"] + " 名称=" + StarSoulDungeon.label(ad));
                        }
                        else DungeonScanCache.clearStar();
                    }
                    if (!ad)
                    {
                        ad = StarSoulDungeon.find(model["getTeamListByType"](2), model, canEnter, logLine);
                        if (ad) DungeonScanCache.putStar(int(ad["id"]), StarSoulDungeon.label(ad));
                    }
                    if (!ad) { tmStop("未找到可进入的远航·渡口远航昆仑丘玄冥谷第3个剧情副本（争夺元神下），请检查解锁/等级/开放条件"); return; }
                    _tmDungeonList = [int(ad["id"])];
                    _tmDungeonNames = [StarSoulDungeon.label(ad)];
                    logLine("[星魂石] 锁定远航副本 id=" + ad["id"] + " 区域=" + ad["title"] + " 名称=" + ad["passName"]);
                }
                _tmDungeonIdx = 0;
                var id:int = int(_tmDungeonList[0]);
                ad = model["getDataById"](id);
                if (!ad || !ad["resetEnabled"]() || !rc["checkTime"](id)
                    || !rc["checkLevelEnough"](id, false) || !rc["checkGPEnough"](id) || !rc["checkCanEnter"](id))
                {
                    tmStop("争夺元神（下）当前不可进入或次数已用完");
                    return;
                }
                var required:int = Math.max(0, int(ad["vit"]));
                if (tmVit() < required)
                {
                    if (now - _tmVitUsedAt < 8000) { _tmMsg = "等待活力恢复…"; return; }
                    if (_starVitalityTries >= 3 || !tmUseVitalityFruit())
                    {
                        tmStop("活力不足或未确认恢复，请手动补充");
                        return;
                    }
                    _starVitalityTries++;
                    _tmVitUsedAt = now;
                    _tmMsg = "已请求补充活力，等待恢复…";
                    return;
                }
                _starVitalityTries = 0;
                    _tmMsg = "准备" + _tmDungeonNames[_tmDungeonIdx];
                tmSetState(TM_SELECT);
            }
            catch (err:Error) { tmStop("星魂石副本准备异常：" + err.message); }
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
                    if (_starOn) { tmStop("争夺元神（下）连续两次进本失败"); return; }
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

        // I技能：冷却好→长按3.1秒蓄力→松开；冷却中→平砍J+跑位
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
            var jKey:int = int(kc["gAttack_Code"]); // J=74 普攻
            if (jKey <= 0)
            {
                jKey = 74;
            }
            // 到时松开之前按下的J
            if (_tmJKeyUpAt > 0 && now >= _tmJKeyUpAt)
            {
                kc["doKeyUp"](jKey);
                _tmJKeyUpAt = 0;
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
            // I技能CD中：有怪且在攻击范围内 → 按J普攻；否则走位贴近
            var nmCD:Object = tmNearestMonster();
            if (nmCD && _tmPortalId < 0)
            {
                var distCD:Number = Number(nmCD.dist);
                var meCD:* = def("data.GameData") ? def("data.GameData")["me"] : null;
                var yDiffCD:Number = meCD ? Math.abs(Number(nmCD.y) - Number(meCD["y"])) : 0;
                if (distCD <= 160 && yDiffCD <= 70)
                {
                    // 在J攻击范围内：停走位，按J平砍（每250ms重按一次防松开）
                    tmReleaseMove();
                    if (now - _tmLastSkill > 250)
                    {
                        _tmLastSkill = now;
                        if (!kc["state"] || !kc["state"][jKey])
                        {
                            kc["doKeyDown"](jKey);
                            _tmJKeyUpAt = now + 120;
                        }
                    }
                    // 同时朝怪微调距离（太远接近）
                    if (distCD > 90 && now - _tmRunUntil > 0)
                    {
                        tmChaseMonster(now);
                    }
                    return;
                }
                // 太远/太高差：走位贴近
                if (now - _tmLastSkill > 200)
                {
                    _tmLastSkill = now;
                    tmKiteMonster(now, nmCD);
                }
            }
            else
            {
                tmReleaseMove();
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

        // 找最近存活敌方怪物；返回 {id,x,y,dist} 或 null。
        private function tmNearestMonster():Object
        {
            // 与游戏SkillHitTestControl一致：敌对营地地图（含玩家型敌人）+ 中立可破坏物。
            try
            {
                var gdc:* = def("data.GameData");
                var me:* = gdc ? gdc["me"] : null;
                if (!me) return null;
                var targets:Array = BattleTargets.collect(def, me);
                var enemy:Object = BattleTargets.nearest(targets, me);
                return BattleTargets.nearest(targets, me, BattleTargets.blockedOnRoute(def, me, enemy));
            }
            catch (err:Error)
            {
                logLine("[目标扫描] 失败 " + err.message);
            }
            return null;
        }

        // 朝最近存活怪移动（横版优先水平）
        private function tmChaseMonster(now:int, target:Object = null):void
        {
            try
            {
                var nm:Object = target ? target : tmNearestMonster();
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
        private var _tmPortalMoveMap:int = -1;

        private function tmPortalMoveFrame(e:Event):void
        {
            var gd:* = def("data.GameData");
            var me:* = gd ? gd["me"] : null;
            if ((!_dailyOn && !_tmOn) || !me || Number(me["HP"]) <= 0
                || int(me["mapID"]) != _tmPortalMoveMap || _tmPortalId < 0 || getTimer() >= _tmRunUntil)
                tmReleaseMove();
        }

        private function tmReleaseMove():void
        {
            removeEventListener(Event.ENTER_FRAME, tmPortalMoveFrame);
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
                var adx:Number = Math.abs(dx);
                var ady:Number = Math.abs(dy);
                var dist:Number = Math.sqrt(dx * dx + dy * dy);
                // 很近则松手等待自动踏上传送格（继续微调会因过冲来回横跳）
                if (adx < 20 && ady < 16)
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
                // 近距离短点按防过冲，远距离长按快速接近
                var holdMs:int = dist < 80 ? 100 : (dist < 160 ? 180 : 400);
                // 近距离两轴都修（传送门常略偏Y），远距离先主轴
                var k:int = 0;
                if (ady > 6 && ady >= adx * 0.4)
                {
                    k = dy > 0 ? int(kc["gMoveDownCode"]) : int(kc["gMoveUpCode"]);
                }
                else if (adx > 4)
                {
                    k = dx > 0 ? int(kc["gMoveRightCode"]) : int(kc["gMoveLeftCode"]);
                }
                else if (ady > 4)
                {
                    k = dy > 0 ? int(kc["gMoveDownCode"]) : int(kc["gMoveUpCode"]);
                }
                if (k > 0)
                {
                    kc["doKeyDown"](k);
                    _tmRunDir = -1;
                    _tmRunUntil = now + holdMs;
                    _tmPortalMoveMap = int(me["mapID"]);
                    addEventListener(Event.ENTER_FRAME, tmPortalMoveFrame);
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
                    if (_dailyOn) battleAIReset();
                    _tmPortalId = tid;
                    _tmPortalAt = getTimer();
                    _tmPortalFrom28724 = true;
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
                if (_dailyOn) battleAIReset();
                logLine("◀ 793 切图 mapId=" + newMap);
                _tmPortalId = -1;
                _tmPortalFrom28724 = false;
                _dailyPortalStuckAt = 0;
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
                if (_starOn) { tmStop("争夺元神（下）退出超时，请手动退出当前副本"); return; }
                logLine("退出副本等待超时 → 完成本轮");
                tmFinishRound();
            }
        }

        // 一轮完成：同副本计数，刷满10次才切换下一个
        private function tmFinishRound():void
        {
            _tmRounds++;
            _tmDungeonClears++;
            if (_starOn)
            {
                _tmDungeonIdx = 0;
                _tmEnterFails = 0;
                logLine("[星魂石] 完成第 " + _tmRounds + " 轮，继续" + _tmDungeonNames[_tmDungeonIdx]);
                tmReleaseMove();
                tmSetState(TM_PREP);
                return;
            }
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
                    if (_starOn)
                    {
                        tmReleaseMove();
                        tmLeave();
                        tmStop("死亡且无复活币，已停止星魂石循环");
                        return true;
                    }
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
                    if (int(item["curHeapNum"]) <= 0) return false;
                    var index:int = int(item["index"]);
                    var itemId:int = int(item["itemId"]);
                    var send:* = def("net.protocol.goods.Send");
                    var gd:* = def("data.GameData");
                    if (gd && (int(gd["g_propCool"]["getValue"](itemId)) > 0
                        || int(gd["g_propCool"]["getValue"]("type" + item["coolType"])) > 0)) return false;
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

        // ===== F12 帮助面板 =====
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
            var helpH:int = HELP_LINES.length * 17 + 8;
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

            _panel.name = "mytShortcutHelp";
            _title = makeText("快捷键帮助（可拖拽）", 13, 0x9fd0ff, true, "left", w - 20);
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

        // ===== 统一运行状态条：仅脚本运行时显示，停止回调立即移除 =====
        // ===== Ctrl+F7 过关斩将探查：只读配置/次数/场景，不进本、不改客户端 =====
        private var _cqProbeOn:Boolean = false;
        private var _cqProbeId:int = 0;
        private var _cqProbeLogAt:int = 0;
        private static const CQ_PASS:int = 900001;

        private function conquerProbeToggle():void
        {
            if (!_cqProbeOn)
            {
                _cqProbeOn = true;
                _cqProbeId = 0;
                _cqProbeLogAt = 0;
                conquerProbeDump("[过关斩将] 探查开启");
                return;
            }
            _cqProbeOn = false;
            conquerProbeDump("[过关斩将] 探查停止");
        }

        // 把「过关斩将」的配置、剩余次数、协议注册和当前场景打到日志。
        private function conquerProbeDump(reason:String):void
        {
            try
            {
                var gd:* = def("data.GameData");
                var me:* = gd ? gd["me"] : null;
                var cfg:* = def("control.conquer.ConquerControl");
                var inst:* = cfg ? cfg["getInstance"]() : null;
                var box:* = gd ? gd["g_passKeyBox"] : null;
                var pass:* = box ? box["getValue"](CQ_PASS) : null;
                var cfgObj:* = inst ? inst["config"] : null;
                var data:* = inst ? inst["m_data"] : null;
                var boxList:* = null;
                try { boxList = gd["g_comPassList"]; } catch (e0:Error) { boxList = null; }
                logLine(reason + " mapID=" + (me ? int(me["mapID"]) : -1)
                    + " scene=" + (me ? int(me["sceneID"]) : -1)
                    + " inConquer=" + (inst ? String(inst["m_inConquer"]) : "?")
                    + " type=" + (cfg ? int(cfg["m_type"]) : -1)
                    + " cfgReady=" + (cfgObj ? "Y" : "N")
                    + " conquerLevel=" + (data ? int(data["conquerLevel"]) : -1)
                    + " complete=" + (data ? String(data["complete"]) : "?"));
                logLine("[过关斩将] 副本900001 剩余=" + (pass ? int(pass["cycleCount"]) : -1)
                    + " 已用=" + (boxList && pass ? String(boxList["getPassComCount"](CQ_PASS)) : "?")
                    + " isPass=" + (pass ? String(pass["isPass"]) : "?"));
                for (var t:int = 1; t <= 3; t++)
                {
                    var op:* = cfgObj ? cfgObj["getOneConquerPassBYidAndType"](1, t) : null;
                    if (!op) { logLine("[过关斩将] type=" + t + " 第1关 配置缺失"); continue; }
                    logLine("[过关斩将] type=" + t + " 第1关 passID=" + int(op["passID"])
                        + " sceneId=" + int(op["sceneId"])
                        + " bossId=" + int(op["bossId"])
                        + " bossName=" + String(op["bossName"])
                        + " soulID=" + int(op["soulID"]));
                }
                var regs:Array = [];
                var gw:* = def("net.Gateway");
                for each (var pid:int in [5424, 5427, 5430, 5433, 5434, 5435, 5436, 5442, 5444])
                {
                    var fn:* = null;
                    try { fn = gw["register"][pid]; } catch (e1:Error) { fn = null; }
                    regs.push(pid + "=" + (fn ? "Y" : "N"));
                }
                logLine("[过关斩将] 协议 " + regs.join(" "));
            }
            catch (err:Error)
            {
                logLine("[过关斩将] 探查异常 " + err.message);
            }
        }

        private function conquerProbeTick(now:int):void
        {
            if (!_cqProbeOn) return;
            if (now - _cqProbeLogAt < 5000) return;
            _cqProbeLogAt = now;
            _cqProbeId = CQ_PASS;
            conquerProbeDump("[过关斩将] 心跳");
        }

        private function hudUpdate():void
        {
            var active:Boolean = _tmOn || _zcOn || _dailyOn
                || (_mythk && _mythk.capturing) || (_pk && _pk.running);
            if (!active)
            {
                if (_hud && _hud.parent)
                {
                    _hud.parent.removeChild(_hud);
                    logLine("[脚本提示] 已关闭");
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
                _hud.name = "mytScriptStatus";
                _hud.y = 25;
                _hud.mouseEnabled = _hud.mouseChildren = false;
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
            var funcName:String = _tmOn ? (_starOn ? "F4 刷星魂石" : "F2 天命兽剧情副本") : "F1 城池征战";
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
                clears = _starOn ? String(_tmDungeonClears) + "（持续循环）" : _tmDungeonClears + "/" + TM_CLEARS_PER_DUNGEON;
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
                _hudText.text = (_dailyOffline ? "F3 离线规则刷日常" : "Ctrl+F3 活动/试炼塔副本")
                    + "　阶段：" + _dailyState + "　"
                    + (_dailyJob ? _dailyJob.name + "(" + _dailyJob.id + ")" : "")
                    + "　结束副本：" + _dailyCompleted
                    + (_dailyCombat ? "　战斗：" + _dailyCombat.status : "");
            if (_mythk && _mythk.capturing)
                _hudText.text = "F5 魂器捕捉　" + _mythk.statusText;
            if (_pk && _pk.running)
                _hudText.text = "F6 校场PK　" + _pk.statusText;
            if (_cqProbeOn)
                _hudText.text = "Ctrl+F7 过关斩将探查中（见日志）";
            conquerProbeTick(getTimer());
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

        // FPS 面板追加：出战武魂编号 + 进行中的副本编号（房间 > 日常/F4 目标 > 0）。
        private function fpsExtraText():String
        {
            var soul:String = "-";
            var pass:String = "-";
            try
            {
                var gd:* = def("data.GameData");
                var me:* = gd ? gd["me"] : null;
                if (me) soul = String(int(me["soulID"]));
            }
            catch (e1:Error) { }
            try
            {
                var rc:* = def("control.room.RoomControl");
                var st:* = rc ? rc["getInstance"]()["stateData"] : null;
                var room:int = st ? int(st["roomType"]) : 0;
                if (room > 0) pass = String(room);
            }
            catch (e2:Error) { }
            if (pass == "-")
            {
                if (_dailyOn && _dailyJob) pass = String(int(_dailyJob.id)) + "*";
                else if (_tmOn && _tmDungeonList.length)
                    pass = String(int(_tmDungeonList[_tmDungeonIdx])) + "*";
            }
            return "  武魂=" + soul + " 副本=" + pass;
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
