package
{
    import flash.display.Loader;
    import flash.display.Sprite;
    import flash.events.Event;
    import flash.events.IOErrorEvent;
    import flash.events.KeyboardEvent;
    import flash.events.MouseEvent;
    import flash.net.URLLoader;
    import flash.net.URLLoaderDataFormat;
    import flash.net.FileReference;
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
        // ===== 按键功能介绍（F7 面板内显示） =====
        // 注意：伤害数字由服务端计算（客户端只上报命中，36872 下发伤害），
        // 只有服务端加的 buff 才会真实改变伤害；本地模拟只影响面板/图标。
        private static const HELP_LINES:Array = [
            "F2  循环攻击副本内全部怪物直到死亡（再按一次停止）",
            "F3  本地秒杀全部怪物（HP清零+死亡动画，仅本地，服务端不认）",
            "F4  释放自加攻技能（运行时扫 propSkill，只用当前武魂已学会的）",
            "F6  本地模拟加攻击 buff（仅本地面板/图标，不改伤害）",
            "Shift+F6  GM 1321 直加 buff（管理端口未开放则无响应）",
            "F7  开关本面板　　F8  propBuff 全量列表",
            "F9  导出全量列表 txt　　面板可拖拽移动",
            "Shift+F9  导出「角色技能列表」csv（武魂×技能×描述）"
        ];

        private var _net:URLLoader;
        private var _game:Loader;
        private var _panel:Sprite;
        private var _title:TextField;
        private var _values:Array = [];
        private var _shown:Boolean = false;
        private var _subscribed:Boolean = false;
        private var _pollId:int = -1;
        private var _dragging:Boolean = false;
        private var _dragX:Number = 0;
        private var _dragY:Number = 0;
        private var _status:TextField;
        private var _logLines:Array = [];
        private var _buffIds:Array = [];
        private var _buffIdx:int = 0;
        private var _watchId:int = -1;
        private var _watchTries:int = 0;
        private var _watchPoll:int = -1;
        private var _buffScanned:Boolean = false;
        private var _replyHooked:Boolean = false;
        private var _traceHooked:Boolean = false;
        private var _saw1322:Boolean = false;
        private var _saw1297:Boolean = false;
        private var _saw1298:Boolean = false;
        private var _awaitId:int = -1;
        private var _awaitTries:int = 0;
        private var _awaitPoll:int = -1;
        private var _sawUnknown:Array = [];
        private var _sentAt:int = -1;
        private var _lastSendId:int = -1;
        private var _pushHooked:Boolean = false;
        private var _throwHooked:Boolean = false;
        private var _sawThrow:Boolean = false;
        private var _allHooked:Boolean = false;
        private var _spyCount:int = 0;
        private var _allBuffs:Array = [];
        private var _listPanel:Sprite;
        private var _listText:TextField;
        private var _listTitle:TextField;
        private var _listShown:Boolean = false;
        private var _pool:Array = [];
        private var _poolIdx:int = 0;
        private var _poolBuilt:Boolean = false;
        private var _poolWatching:Boolean = false;
        private var _retryLeft:int = 0;
        private var _buffMap:Object = null;
        private var _badSids:Object = {};
        private var _localAtkIds:Object = {};
        private var _colsLogged:Boolean = false;
        private var _lastCastSid:int = 0;

        // ===== F2：循环攻击副本内全部怪物直到死亡 =====
        private var _f2Held:Boolean = false;
        private var _hitQueue:Array = [];
        private var _hitSkill:* = null;
        private var _hitMe:* = null;
        private var _hitPoll:int = -1;
        private var _hitCount:int = 0;
        private var _hitDoneAt:int = -1;
        private var _hitReplyCount:int = 0;
        private var _hitReportPoll:int = -1;
        private var _hitReportTries:int = 0;
        private var _hitReplyHits:int = 0;
        private var _hitLogged:int = 0;
        private var _hitBeforeHP:Object = {};
        private var _damageHooked:Boolean = false;
        // 循环控制
        private var _hitRunning:Boolean = false;
        private var _hitRound:int = 0;
        private var _hitLoopPoll:int = -1;
        private var _hitKilled:int = 0;
        private var _hitLostTotal:int = 0;

        private static const HIT_MAX:int = 20;
        private static const HIT_INTERVAL:int = 150;
        // 每轮之间等 36865 回包落地 + 怪物死亡动画的宽限时间
        private static const HIT_ROUND_WAIT:int = 800;
        // 安全上限：防止服务端不扣血时无限循环
        private static const HIT_ROUND_MAX:int = 40;

        private static const PROP_TYPES:Object = { 5: 1, 15: 1, 18: 1, 19: 1, 20: 1, 21: 1, 22: 1, 33: 1 };
        private static const LOG_LINES:int = 7;

        // ===== F6 本地模拟加 buff 可自定义项 =====
        // 攻击倍率：100 = 最终攻击 = (当前攻击 + 配置ADD加成) × 100
        private static const ATK_MULT:Number = 100;
        // buff 持续时间（毫秒）：1800000 = 30 分钟；设为 0 则用 propBuff 配置里的 time
        private static const BUFF_TIME_MS:int = 1800000;

        // ===== F4：自带加攻 buff 的技能 [skillId, buffId] =====
        // 离线从 cfg.data propSkill 的 selfBuffList（"buffId,概率;..."）提取，按加成强度降序。
        // selfBuffList 客户端代码从不读取，只有服务端执行：客户端 playThrow 请求释放技能 →
        // 服务端按配置加 buff → 1297/1298 推回 → 伤害由服务端真实计算。
        private static const ATK_BUFF_SKILLS:Array = [
            [20990510,209905103], [212805012,21280502],
            [212805022,21280502], [212805032,21280502],
            [212805042,21280502], [212805052,21280502],
            [212805062,21280502], [212805072,21280502],
            [212805082,21280502], [212805092,21280502],
            [212805102,21280502], [20710310,20710310],
            [20970110,20970110], [21670400,21670403],
            [21670401,21670403], [21670402,21670403],
            [21670403,21670403], [21670404,21670403],
            [21670405,21670403], [21670406,21670403],
            [21690400,21690404], [21690401,21690404],
            [21690402,21690404], [21690403,21690404],
            [21690404,21690404], [21690405,21690404],
            [21690406,21690404], [21730400,217304012],
            [21730401,217304012], [21730402,217304012],
            [21730403,217304012], [21730404,217304012],
            [21730405,217304012], [21730406,217304012],
            [20710309,20710309], [20970109,20970109],
            [21750400,21750401], [21750401,21750401],
            [21750402,21750401], [21750403,21750401],
            [21750404,21750401], [21750405,21750401],
            [21750406,21750401], [217504002,21750401],
            [217504012,21750401], [217504022,21750401],
            [217504032,21750401], [217504042,21750401],
            [217504052,21750401], [217504062,21750401],
            [20710308,20710308], [20970108,20970108],
            [20710307,20710307], [20970107,20970107],
            [20710306,20710306], [20970106,20970106],
            [21530405,215304052], [21710400,21710400],
            [21710401,21710400], [21710402,21710400],
            [21710403,21710400], [21710404,21710400],
            [21710405,21710400], [21710406,21710400],
            [20560406,205602062], [25300103,25300103],
            [25300102,25300102], [20280306,20280306],
            [25300100,25300101], [25300101,25300101],
            [30010210,30010210], [30010209,30010209],
            [30010208,30010208], [30010207,30010207],
            [30010206,30010206], [30010205,30010205],
            [30010204,30010204], [30010203,30010203],
            [10790206,10790206], [20360106,10790206],
            [20360206,10790206], [20360306,10790206],
            [20360406,10790206], [20360506,10790206],
            [30010202,30010202], [203601062,10790206],
            [203601063,10790206], [203604062,10790206],
            [203605062,10790206], [203605063,10790206],
            [203605064,10790206], [30010201,30010201]
        ];

        private var _t0:int = -1;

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
            stage.addEventListener(MouseEvent.MOUSE_MOVE, onDragMove);
            stage.addEventListener(MouseEvent.MOUSE_UP, onDragEnd);
            postLog("===== Hook 启动 =====\n");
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
            hookTrace();
        }

        private function onGameFail(e:Event):void
        {
            var tf:TextField = makeText("游戏加载失败：原始 Loading.swf 不可用", 16, 0xff6666, true, "left", 600);
            tf.x = 120;
            tf.y = 270;
            addChild(tf);
        }

        private function onKeyDown(e:KeyboardEvent):void
        {
            if (e.keyCode == Keyboard.F2)
            {
                // 按住期间 KEY_DOWN 会自动重复，这里只认首次按下
                if (!_f2Held)
                {
                    _f2Held = true;
                    hitAllMonsters();
                }
            }
            else if (e.keyCode == Keyboard.F3)
            {
                killAllMonsters();
            }
            else if (e.keyCode == Keyboard.F4)
            {
                castAtkBuffSkill();
            }
            else if (e.keyCode == Keyboard.F7)
            {
                togglePanel();
            }
            else if (e.keyCode == Keyboard.F8)
            {
                toggleBuffList();
            }
            else if (e.keyCode == Keyboard.F9)
            {
                if (e.shiftKey)
                {
                    exportSoulSkillCsv();
                }
                else
                {
                    saveBuffList();
                }
            }
            else if (e.keyCode == Keyboard.F6)
            {
                if (e.shiftKey)
                {
                    requestAttackBuff();
                }
                else
                {
                    simulateAttackBuff();
                }
            }
        }

        private function onKeyUp(e:KeyboardEvent):void
        {
            if (e.keyCode == Keyboard.F2)
            {
                _f2Held = false;
            }
        }

        // ===== F2：遍历副本内全部怪物，每只各攻击一次 =====
        // 数据侧：GameData.g_monsterList.map.content（MonsterData 字典）
        // 攻击侧：MessageControl.sendSkillHitTestNowMsg → 事件 GAME_PLAY_ATTACT
        //         → NetEventManager → net.protocol.fight.Send.playerAttack(36864)
        // 协议单包最多 20 个目标，所以按 20 个/包分批，批间隔 HIT_INTERVAL 毫秒
        // 打完一轮后等 HIT_ROUND_WAIT 再扫描存活怪进入下一轮，直到全部死亡或达 HIT_ROUND_MAX 轮
        private function hitAllMonsters():void
        {
            // 再按 F2 = 手动停止循环
            if (_hitRunning)
            {
                stopHitLoop("F2 已手动停止（第 " + _hitRound + " 轮，击杀 " + _hitKilled + "）");
                return;
            }
            hookTrace();
            try
            {
                var gdc:* = def("data.GameData");
                var me:* = gdc ? gdc["me"] : null;
                var ml:* = gdc ? gdc["g_monsterList"] : null;
                var content:* = (ml && ml["map"]) ? ml["map"]["content"] : null;
                if (!me || !content)
                {
                    setStatus("还没进入游戏副本（GameData.me / 怪物表为空）");
                    return;
                }
                var skill:* = pickHitSkill();
                if (!skill)
                {
                    setStatus("没有可用技能（g_skillList 为空，先载入游戏）");
                    return;
                }
                stopHitSend();
                _hitMe = me;
                _hitSkill = skill;
                _hitBeforeHP = {};
                _hitRunning = true;
                _hitRound = 0;
                _hitKilled = 0;
                _hitLostTotal = 0;
                _hitCount = 0;
                _hitDoneAt = -1;
                _hitReplyCount = 0;
                _hitReplyHits = 0;
                _hitLogged = 0;
                hookReply();
                hookThrow();
                hookDamageReply();
                _sentAt = getTimer();
                _spyCount = 0;
                setStatus("F2 开始循环攻击（技能=" + int(skill["id"]) + "，再按 F2 停止）");
                hitOneRound();
            }
            catch (err:Error)
            {
                setStatus("F2 打怪失败：" + err.message);
                stopHitLoop(null);
            }
        }

        // 一轮：重新扫描存活怪物 → 若不在射程先走近 → 面向怪物后用 skillHitTestNow 出招
        // 服务端用怪物真实位置做几何校验，伪坐标无效；必须真实走近 + 面向正确。
        private function hitOneRound():void
        {
            if (!_hitRunning || !_hitMe || !_hitSkill)
            {
                return;
            }
            _hitRound++;
            if (_hitRound > HIT_ROUND_MAX)
            {
                stopHitLoop("F2 达轮次上限 " + HIT_ROUND_MAX + " 轮仍未清完（击杀 " + _hitKilled
                    + "，可能服务端不扣血），已停止");
                return;
            }
            try
            {
                var gdc:* = def("data.GameData");
                var ml:* = gdc ? gdc["g_monsterList"] : null;
                var content:* = (ml && ml["map"]) ? ml["map"]["content"] : null;
                if (!content)
                {
                    stopHitLoop("F2 怪物表消失（离开副本？），已停止");
                    return;
                }
                var meSocial:int = int(_hitMe["social"]);
                var nearest:* = null;
                var nearestD:Number = Number.MAX_VALUE;
                var alive:int = 0;
                for each (var m:* in content)
                {
                    if (!m || m["isDead"] || int(m["social"]) == meSocial)
                    {
                        continue;
                    }
                    alive++;
                    var dx:Number = Number(m["x"]) - Number(_hitMe["x"]);
                    var dy:Number = Number(m["y"]) - Number(_hitMe["y"]);
                    var d:Number = dx * dx + dy * dy;
                    if (d < nearestD)
                    {
                        nearestD = d;
                        nearest = m;
                    }
                }
                if (alive == 0)
                {
                    stopHitLoop("F2 全部怪物已死亡（第 " + _hitRound + " 轮，击杀 " + _hitKilled + "）");
                    return;
                }
                // 技能射程（方块/圆形判定用的包围盒）；怪不在射程内先走过去
                var rx:Number = Math.abs(Number(_hitSkill["rangeX"]));
                var ry:Number = Math.abs(Number(_hitSkill["rangeY"]));
                var rr:Number = Number(_hitSkill["rangeR"]);
                if (rr > 0)
                {
                    rx = rr;
                    ry = rr;
                }
                var dist:Number = Math.sqrt(nearestD);
                var reach:Number = Math.max(rx, ry) * 0.6;
                if (reach < 40)
                {
                    reach = 80;
                }
                if (dist > reach)
                {
                    walkToward(nearest);
                    logLine("R" + _hitRound + " 距最近怪 " + int(dist) + " > 射程 " + int(reach)
                        + "，先走近（存活 " + alive + "）");
                    // 必须先清旧定时器，否则 setInterval 叠加导致同帧狂发出招
                    if (_hitLoopPoll >= 0)
                    {
                        clearInterval(_hitLoopPoll);
                    }
                    _hitLoopPoll = setInterval(hitOneRound, HIT_ROUND_WAIT);
                    return;
                }
                stopWalk();
                // 面向最近怪：testSkillCube 用 panelDir 决定命中盒朝向，背对=0命中
                _hitMe["panelDir"] = Number(nearest["x"]) >= Number(_hitMe["x"]) ? 1 : -1;
                _hitBeforeHP = {};
                for each (var m2:* in content)
                {
                    if (m2 && !m2["isDead"] && int(m2["social"]) != meSocial)
                    {
                        _hitBeforeHP[int(m2["id"])] = Number(m2["HP"]);
                    }
                }
                _hitCount = alive;
                _hitDoneAt = getTimer();
                var how:String = releaseSkillReal(_hitMe, _hitSkill);
                // 真实命中检测：HitTestMath 按技能形状过滤，只把打得到的目标上报服务端
                var shtc:* = def("control.skill.SkillHitTestControl");
                if (shtc)
                {
                    shtc["getInstance"]()["skillHitTestNow"](_hitMe, _hitSkill);
                    logLine("R" + _hitRound + " 出招=" + how + " 距怪 " + int(dist)
                        + " dir=" + int(_hitMe["panelDir"]) + "（skillHitTestNow 已按射程过滤，存活 " + alive + "）");
                }
                else
                {
                    hitOneRoundReal(alive);
                    logLine("R" + _hitRound + " 出招=" + how + " 无 SkillHitTestControl，退回真实坐标上报");
                }
                if (_hitLoopPoll >= 0)
                {
                    clearInterval(_hitLoopPoll);
                }
                _hitLoopPoll = setInterval(checkRoundDone, HIT_ROUND_WAIT);
            }
            catch (err:Error)
            {
                stopHitLoop("F2 第 " + _hitRound + " 轮失败：" + err.message);
            }
        }

        // 退回路径：用怪物真实坐标上报（不做几何过滤）
        private function hitOneRoundReal(alive:int):void
        {
            var gdc:* = def("data.GameData");
            var ml:* = gdc ? gdc["g_monsterList"] : null;
            var content:* = (ml && ml["map"]) ? ml["map"]["content"] : null;
            var meSocial:int = int(_hitMe["social"]);
            var queue:Array = [];
            var batch:Array = [];
            for each (var m:* in content)
            {
                if (!m || m["isDead"] || int(m["social"]) == meSocial)
                {
                    continue;
                }
                batch.push([
                    int(m["id"]), m["x"], m["y"], m["h"],
                    int(m["xRange"]), int(m["yRange"]), int(m["actID"])
                ]);
                if (batch.length >= HIT_MAX)
                {
                    queue.push(batch);
                    batch = [];
                }
            }
            if (batch.length > 0)
            {
                queue.push(batch);
            }
            _hitQueue = queue;
            flushHitBatch();
            if (_hitQueue.length > 0)
            {
                _hitPoll = setInterval(flushHitBatch, HIT_INTERVAL);
            }
        }

        // 用游戏自己的寻路系统走到怪物身边（按键上下不可靠，desPos+findPath 才是完整移动）
        private function walkToward(monster:*):void
        {
            if (!monster || !_hitMe)
            {
                return;
            }
            try
            {
                var rpc:* = def("data.baseData.RolePosData");
                var pos:* = rpc ? new rpc() : null;
                if (!pos)
                {
                    walkByKeys(monster);
                    return;
                }
                pos["x"] = Number(monster["x"]);
                pos["y"] = Number(monster["y"]);
                _hitMe["desPos"] = pos;
                var fpc:* = def("control.map.astar.FindPathControl");
                if (fpc)
                {
                    _hitMe["findPath"] = fpc["getInstance"]()["findPath"](pos["x"], pos["y"]);
                }
            }
            catch (err:Error)
            {
                walkByKeys(monster);
            }
        }

        // 按键方式（备用）
        private function walkByKeys(monster:*):void
        {
            var kc:* = def("control.KeyControl");
            if (!kc || !monster)
            {
                return;
            }
            var dx:Number = Number(monster["x"]) - Number(_hitMe["x"]);
            var dy:Number = Number(monster["y"]) - Number(_hitMe["y"]);
            var left:int = int(kc["gMoveLeftCode"]);
            var right:int = int(kc["gMoveRightCode"]);
            var up:int = int(kc["gMoveUpCode"]);
            var down:int = int(kc["gMoveDownCode"]);
            kc["doKeyUp"](left);
            kc["doKeyUp"](right);
            kc["doKeyUp"](up);
            kc["doKeyUp"](down);
            if (dx > 10)
            {
                kc["doKeyDown"](right);
            }
            else if (dx < -10)
            {
                kc["doKeyDown"](left);
            }
            if (dy > 10)
            {
                kc["doKeyDown"](down);
            }
            else if (dy < -10)
            {
                kc["doKeyDown"](up);
            }
        }

        private function stopWalk():void
        {
            try
            {
                var kc:* = def("control.KeyControl");
                if (!kc)
                {
                    return;
                }
                kc["doKeyUp"](int(kc["gMoveLeftCode"]));
                kc["doKeyUp"](int(kc["gMoveRightCode"]));
                kc["doKeyUp"](int(kc["gMoveUpCode"]));
                kc["doKeyUp"](int(kc["gMoveDownCode"]));
            }
            catch (err:Error)
            {
            }
        }

        // 直接调 sendSkillHitTestNowMsg 上报
        private function sendHitBatch(batch:Array):void
        {
            try
            {
                var mc:* = def("control.MessageControl");
                mc["getInstance"]()["sendSkillHitTestNowMsg"](batch, [], _hitMe, _hitSkill);
            }
            catch (err:Error)
            {
                logLine("sendHitBatch 失败: " + err.message);
            }
        }

        // ===== F3：本地秒杀全部怪物 =====
        // 直接把怪物 HP 清零、置 isDead，再走 Monster.onDeath() 死亡流程（与 F2 回包 HP≤0 时一致）。
        // 仅本地生效：服务端不知道怪死了，可能还会下发它的移动/攻击；掉落/结算需服务端确认。
        private function killAllMonsters():void
        {
            hookTrace();
            try
            {
                var gdc:* = def("data.GameData");
                var ml:* = gdc ? gdc["g_monsterList"] : null;
                var content:* = (ml && ml["map"]) ? ml["map"]["content"] : null;
                if (!content)
                {
                    setStatus("还没进入游戏副本（怪物表为空）");
                    return;
                }
                var meSocial:int = gdc["me"] ? int(gdc["me"]["social"]) : -99999;
                var killed:int = 0;
                var skip:int = 0;
                var rmc:* = def("control.player.RoleMonsterControl");
                for each (var m:* in content)
                {
                    if (!m || m["isDead"])
                    {
                        continue;
                    }
                    if (int(m["social"]) == meSocial)
                    {
                        skip++;
                        continue;
                    }
                    m["HP"] = 0;
                    m["isDead"] = true;
                    try
                    {
                        var disp:* = rmc ? rmc["getInstance"]()["getMonster"](int(m["id"])) : null;
                        if (disp)
                        {
                            disp["onDeath"]();
                        }
                    }
                    catch (e1:Error)
                    {
                    }
                    killed++;
                }
                setStatus("F3 本地秒杀 " + killed + " 只怪物（跳过同阵营 " + skip
                    + "）；仅本地生效，服务端不认");
            }
            catch (err:Error)
            {
                setStatus("F3 秒杀失败：" + err.message);
            }
        }

        // 先把技能"真实释放"出去：服务端只认"已释放的技能"的命中上报，
        // 只发 36868 prepare + 36864 命中（旧版做法）会被当成非法包丢弃 → 怪物不掉血。
        // 正常链路：SkillActControl.actSkill → StateSkillRelease → MessageControl.sendSkillCMD
        //          → GAME_PLAY_THROW → Send.playThrow(1282) 请求服务端释放技能。
        // 返回出招方式字符串，便于状态栏诊断。
        private function releaseSkillReal(me:*, skill:*):String
        {
            try
            {
                // playThrow(1282) 的第 1 个字段取 me.curSkillID，先填上免得发"技能0"
                me["curSkillID"] = int(skill["id"]);
                me["skillReleaseX"] = me["x"];
                me["skillReleaseY"] = me["y"];
                var mc:* = def("control.MessageControl");
                mc["getInstance"]()["sendSkillPrepare"](me, skill);
                var sac:* = def("control.skill.SkillActControl");
                var act:* = sac ? sac["getInstance"]()["actSkill"](skill, me) : null;
                if (act != null)
                {
                    return "actSkill(1282)";
                }
                // actSkill 失败（受伤硬直/死亡等）→ 退回手工派发出招事件
                mc["getInstance"]()["sendSkillCMD"](me, skill);
                return "sendSkillCMD(1282)";
            }
            catch (err:Error)
            {
                return "失败:" + err.message;
            }
            return "未执行";
        }

        // 选技能：优先攻击键槽位（KeyControl.gAttack_boxid）里的第一个，再退回任意可用技能
        private function pickHitSkill():*
        {
            try
            {
                var gdc:* = def("data.GameData");
                var list:* = gdc ? gdc["g_skillList"] : null;
                if (!list)
                {
                    return null;
                }
                var kc:* = def("control.KeyControl");
                var box:* = gdc["g_skillKeyBox"];
                var boxid:int = kc ? int(kc["gAttack_boxid"]) : 1;
                var ids:* = box ? box["getValue"](boxid) : null;
                if (ids && ids.length > 0)
                {
                    var s:* = list["getSkill"](int(ids[0]));
                    if (s)
                    {
                        return s;
                    }
                }
                var all:* = list["getValues"]();
                if (all)
                {
                    for each (var sk:* in all)
                    {
                        if (sk && sk["castByKey"])
                        {
                            return sk;
                        }
                    }
                }
            }
            catch (err:Error)
            {
            }
            return null;
        }

        private function flushHitBatch():void
        {
            if (!_hitRunning)
            {
                stopHitSend();
                return;
            }
            if (!_hitSkill || !_hitMe)
            {
                stopHitLoop("F2 技能/角色引用丢失，已停止");
                return;
            }
            if (_hitQueue.length == 0)
            {
                // 本轮发完：等 HIT_ROUND_WAIT 再扫描存活怪进入下一轮
                stopHitSend();
                if (_hitLoopPoll >= 0)
                {
                    clearInterval(_hitLoopPoll);
                }
                _hitLoopPoll = setInterval(checkRoundDone, HIT_ROUND_WAIT);
                return;
            }
            var batch:Array = _hitQueue.shift() as Array;
            var mc:* = def("control.MessageControl");
            mc["getInstance"]()["sendSkillHitTestNowMsg"](batch, [], _hitMe, _hitSkill);
            if (_hitQueue.length == 0)
            {
                stopHitSend();
                if (_hitLoopPoll >= 0)
                {
                    clearInterval(_hitLoopPoll);
                }
                _hitLoopPoll = setInterval(checkRoundDone, HIT_ROUND_WAIT);
            }
        }

        // 一轮发完后：统计存活 → 全死则结束，否则开下一轮
        private function checkRoundDone():void
        {
            if (_hitLoopPoll >= 0)
            {
                clearInterval(_hitLoopPoll);
                _hitLoopPoll = -1;
            }
            if (!_hitRunning)
            {
                return;
            }
            try
            {
                var gdc:* = def("data.GameData");
                var ml:* = gdc ? gdc["g_monsterList"] : null;
                var content:* = (ml && ml["map"]) ? ml["map"]["content"] : null;
                if (!content)
                {
                    stopHitLoop("F2 怪物表消失（离开副本？），已停止");
                    return;
                }
                var meSocial:int = int(_hitMe["social"]);
                var alive:int = 0;
                var died:int = 0;
                var damaged:int = 0;
                for each (var m:* in content)
                {
                    if (!m || int(m["social"]) == meSocial)
                    {
                        continue;
                    }
                    if (m["isDead"])
                    {
                        died++;
                        continue;
                    }
                    alive++;
                    var mid:int = int(m["id"]);
                    if (mid in _hitBeforeHP && Number(m["HP"]) < Number(_hitBeforeHP[mid]))
                    {
                        damaged++;
                        _hitLostTotal++;
                    }
                }
                _hitKilled = died;
                logLine("R" + _hitRound + " 后存活=" + alive + " 死亡=" + died + " 本轮掉血=" + damaged);
                if (alive == 0)
                {
                    stopHitLoop("F2 全部怪物已死亡（" + _hitRound + " 轮，击杀 " + died
                        + "，累计掉血判定 " + _hitLostTotal + " 次）");
                    return;
                }
                hitOneRound();
            }
            catch (err:Error)
            {
                stopHitLoop("F2 第 " + _hitRound + " 轮结算失败：" + err.message);
            }
        }

        private function stopHitLoop(msg:String):void
        {
            _hitRunning = false;
            if (_hitLoopPoll >= 0)
            {
                clearInterval(_hitLoopPoll);
                _hitLoopPoll = -1;
            }
            if (_hitReportPoll >= 0)
            {
                clearInterval(_hitReportPoll);
                _hitReportPoll = -1;
            }
            stopHitSend();
            _hitSkill = null;
            _hitMe = null;
            if (msg != null && msg.length > 0)
            {
                setStatus(msg);
            }
        }

        // 旁听并解析 36865：读完复位 position，不影响游戏自己的解析
        // 结构见 CallbackReceiver.playerAttackMonster：
        //   int 攻击者id, int 技能id, byte 朝向, UTF 攻击者HP, int 攻击者MP,
        //   int 未知, byte 未知, short 命中数,
        //   { int 目标id, short x,y,h, int 未知×2, int pos×3, int 新HP, int 新MP,
        //     byte 动作, byte 暴击, UTF 伤害数字, int serverX, int serverY,
        //     bool moveTime2[+int], bool checkHitBlock[+int×3] },
        //   short 落数, { int id, byte … }
        private function hookDamageReply():void
        {
            if (!_damageHooked)
            {
                _damageHooked = true;
                logLine("36865 " + hookProto(36865, onDamageReply));
            }
        }

        private function onDamageReply(b:*):void
        {
            if (_hitDoneAt < 0)
            {
                return;
            }
            _hitReplyCount++;
            var pos:int = -1;
            try
            {
                pos = int(b["position"]);
                var attackerId:int = int(b["readInt"]());
                var skillId:int = int(b["readInt"]());
                b["readByte"]();
                b["readUTF"]();
                b["readInt"]();
                b["readInt"]();
                b["readByte"]();
                var n:int = int(b["readShort"]());
                if (n > 0 && n < 64)
                {
                    var parts:Array = [];
                    for (var i:int = 0; i < n && i < 3; i++)
                    {
                        var tid:int = int(b["readInt"]());
                        b["readShort"]();
                        b["readShort"]();
                        b["readShort"]();
                        b["readInt"]();
                        b["readInt"]();
                        b["readInt"]();
                        b["readInt"]();
                        b["readInt"]();
                        var newHp:int = int(b["readInt"]());
                        var newMp:int = int(b["readInt"]());
                        b["readByte"]();
                        b["readByte"]();
                        var dmgStr:String = String(b["readUTF"]());
                        b["readInt"]();
                        b["readInt"]();
                        var hasMove:Boolean = Boolean(b["readBoolean"]());
                        if (hasMove)
                        {
                            b["readInt"]();
                        }
                        var chk:Boolean = Boolean(b["readBoolean"]());
                        if (chk)
                        {
                            b["readInt"]();
                            b["readInt"]();
                            b["readInt"]();
                        }
                        var oldHp:* = _hitBeforeHP[tid];
                        parts.push("id=" + tid + " HP"
                            + (oldHp === undefined ? "?" : (Number(oldHp) + "→" + newHp))
                            + " 伤=" + dmgStr);
                        // 服务端已算好伤害并放在回包里，客户端因闸门（技能/攻击者/怪物查不到）没应用。
                        // 这里直接把新 HP 写回怪物数据，绕过客户端的静默跳过。
                        applyMonsterDamage(tid, newHp, newMp, dmgStr);
                    }
                    _hitReplyHits += n;
                    if (_hitLogged < 4)
                    {
                        _hitLogged++;
                        // 诊断客户端三道闸门：攻击者能否查到、技能能否查到、怪物能否查到
                        var gdc:* = def("data.GameData");
                        var attacker:* = null;
                        var sk:* = null;
                        var mon:* = null;
                        try
                        {
                            attacker = gdc && gdc["g_playerList"] ? gdc["g_playerList"]["getPlayer"](attackerId) : null;
                        }
                        catch (e1:Error) {}
                        try
                        {
                            sk = gdc && gdc["g_skillAll"] ? gdc["g_skillAll"]["getSkill"](skillId) : null;
                        }
                        catch (e2:Error) {}
                        try
                        {
                            mon = gdc && gdc["g_monsterList"] ? gdc["g_monsterList"]["getMonster"](tid) : null;
                        }
                        catch (e3:Error) {}
                        logLine("回36865 skill=" + skillId + " 命中" + n
                            + " | " + parts.join(" | "));
                        logLine("闸门: 攻击者" + attackerId + (attacker ? "OK" : "查不到")
                            + " 技能" + skillId + (sk ? "OK" : "查不到")
                            + " 怪物" + (mon ? "OK" : "查不到"));
                    }
                }
            }
            catch (err:Error)
            {
            }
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

        // 直接把服务端回包里的新 HP 写进怪物数据（绕过客户端 AttackControl 的静默闸门），
        // 血量归零时走 Monster.onDeath() 死亡流程。
        private function applyMonsterDamage(tid:int, newHp:int, newMp:int, dmgStr:String):void
        {
            try
            {
                var gdc:* = def("data.GameData");
                var ml:* = gdc ? gdc["g_monsterList"] : null;
                var mon:* = ml ? ml["getMonster"](tid) : null;
                if (!mon)
                {
                    return;
                }
                var old:Number = Number(mon["HP"]);
                mon["HP"] = newHp;
                if (newMp > 0)
                {
                    mon["MP"] = Number(mon["MP"]) - newMp;
                }
                if (newHp <= 0 && !mon["isDead"])
                {
                    mon["isDead"] = true;
                    var rmc:* = def("control.player.RoleMonsterControl");
                    var disp:* = rmc ? rmc["getInstance"]()["getMonster"](tid) : null;
                    if (disp)
                    {
                        disp["onDeath"]();
                    }
                    logLine("击杀 id=" + tid + "（" + old + "→0）");
                }
            }
            catch (err:Error)
            {
            }
        }

        private function stopHitSend():void
        {
            if (_hitPoll >= 0)
            {
                clearInterval(_hitPoll);
                _hitPoll = -1;
            }
            _hitQueue = [];
            // 注意：不要在这里清 _hitSkill/_hitMe，循环中途 stopHitSend 后还要靠它们开下一轮；
            // 真正释放放在 stopHitLoop。
        }

        // F4：释放"自带加攻 buff"的技能 —— 走真实客户端技能路径
        // 链路：actSkill().act() → StateSkillRelease.start() → MessageControl.sendSkillCMD
        //       → GAME_PLAY_THROW → Send.playThrow(1282) 请求服务端释放技能
        //       → 服务端按 propSkill 该技能的自加攻 buff 配置加 buff → 1298 推回 → 伤害真实变化
        // 候选不再用写死的表（写死的全是别的武魂的技能，当前武魂一个都不会学会）：
        // 运行时取"当前武魂已学会的技能"，去 propSkill 原始配置里找列名含 buff 的列，
        // 解析出的 buffId 若在 propBuff 里是加攻类型（buffType 5/15/18-22 且 values 含 ATK）才算候选
        private function castAtkBuffSkill():void
        {
            hookTrace();
            hookReply();
            try
            {
                var gdc:* = def("data.GameData");
                var smac:* = def("control.player.me.SkillMeActControl");
                if (!gdc || !gdc["g_skillList"] || !smac)
                {
                    setStatus("技能数据未加载（需先载入游戏）");
                    return;
                }
                if (!_poolBuilt)
                {
                    buildPool();
                }
                if (_pool.length == 0)
                {
                    buildOfflinePool();
                }
                if (_pool.length == 0)
                {
                    setStatus("propSkill 扫不到「已学会 + 自加攻」的技能（配置未加载？）→ 回退本地模拟 buff111");
                    addFixedAttackBuff();
                    return;
                }
                _retryLeft = 3;
                _poolWatching = false;
                castNextFromPool();
            }
            catch (err:Error)
            {
                setStatus("F4 释放技能失败：" + err.message);
            }
        }

        // 取 propSkill 原始配置（含客户端没解析的服务端列）
        private function getSkillCfg():*
        {
            try
            {
                var g:* = def("cfg.Global");
                var rm:* = g ? g["g_ResourcesManager"] : null;
                return rm ? rm["getResXMLObject"]("propSkill") : null;
            }
            catch (err:Error)
            {
            }
            return null;
        }

        // propBuff id → {id,name,type,time,values}（配置未加载时不缓存，下次再试）
        private function ensureBuffMap():void
        {
            if (_buffMap)
            {
                return;
            }
            var cfg:* = getBuffCfg();
            if (!cfg)
            {
                return;
            }
            var m:Object = {};
            for (var k:String in cfg)
            {
                var e:* = cfg[k];
                if (!e)
                {
                    continue;
                }
                var id:int = int(e["id"] == undefined ? int(k) : e["id"]);
                m[String(id)] = {
                    id: id,
                    name: String(e["name"] == undefined ? "" : e["name"]),
                    type: int(e["buffType"]),
                    time: int(Number(e["time"] == undefined ? 0 : e["time"]) * 1000),
                    values: String(e["values"] == undefined ? "" : e["values"])
                };
            }
            _buffMap = m;
        }

        private function buffEntry(buffId:int):Object
        {
            ensureBuffMap();
            return _buffMap ? _buffMap[String(buffId)] : null;
        }

        private function isAtkBuffType(bt:int):Boolean
        {
            return PROP_TYPES[bt] == 1;
        }

        // NextSkillCtrl 列专用：客户端解析见 DataSkillControl.parseObjToSkillData
        // 格式 "type,time;段;段..."，type==5 表示"给自己加 buff"，第 1 段后每段 "buffId,时间"
        private function extractSelfCtrlBuffs(raw:String):Array
        {
            var out:Array = [];
            if (!raw)
            {
                return out;
            }
            var segs:Array = raw.split(";");
            if (segs.length < 2)
            {
                return out;
            }
            var head:Array = String(segs[0]).split(",");
            if (int(head[0]) != 5)
            {
                return out;
            }
            for (var i:int = 2; i < segs.length; i++)
            {
                var p:Array = String(segs[i]).split(",");
                if (p.length > 0 && !isNaN(Number(p[0])))
                {
                    out.push(int(p[0]));
                }
            }
            return out;
        }

        // 从配置串里抠出 buffId（"buffId,概率;buffId,概率" / "100,20" 都能抠）
        // 只认 3 位以上的数字，避免把概率、时长之类的小数字当成 buffId
        private function extractIds(raw:String):Array
        {
            var out:Array = [];
            if (!raw)
            {
                return out;
            }
            var m:Array = raw.match(/[0-9]{3,}/g);
            if (!m)
            {
                return out;
            }
            for (var i:int = 0; i < m.length; i++)
            {
                out.push(int(m[i]));
            }
            return out;
        }

        // 配置列名打分：self/add/release 类最可能是"给自己加"，next/ctrl/list 次之
        private function colScore(col:String):int
        {
            var c:String = col.toLowerCase();
            if (c.indexOf("self") >= 0 || c.indexOf("add") >= 0 || c.indexOf("release") >= 0)
            {
                return 3;
            }
            if (c.indexOf("next") >= 0 || c.indexOf("ctrl") >= 0 || c.indexOf("list") >= 0)
            {
                return 2;
            }
            return 1;
        }

        // 运行时扫描：已学会技能 ∩ propSkill 原始列 ∩ propBuff 加攻 buff → 候选池（按分降序）
        // 扫不到不缓存结果，下次 F4 再扫（配置可能还没加载完 / 可能换了武魂）
        private function buildPool():void
        {
            _pool = [];
            try
            {
                var gdc:* = def("data.GameData");
                var list:* = gdc ? gdc["g_skillList"] : null;
                var pss:* = getSkillCfg();
                if (!list)
                {
                    return;
                }
                if (!pss)
                {
                    logLine("propSkill 配置未加载（getResXMLObject 返回空）");
                    return;
                }
                var learned:* = list["getValues"]();
                if (!learned)
                {
                    logLine("g_skillList 为空（还没拿到已学会技能）");
                    return;
                }
                var raw:* = null;
                for each (var sk:* in learned)
                {
                    if (!sk)
                    {
                        continue;
                    }
                    var sid:int = int(sk["id"]);
                    raw = pss[String(sid)];
                    if (!raw)
                    {
                        continue;
                    }
                    if (!_colsLogged)
                    {
                        _colsLogged = true;
                        var keys:Array = [];
                        for (var ck:String in raw)
                        {
                            keys.push(ck);
                        }
                        logLine("已学会 " + learned.length + " 个技能；propSkill 列名: " + keys.join(","));
                    }
                    for (var k:String in raw)
                    {
                        var lk:String = k.toLowerCase();
                        // 列名含 buff（BuffCheck/ClearTargetBuff/hasBuffId…）或 NextSkillCtrl（type=5 是给自己加 buff）
                        var isCtrl:Boolean = lk.indexOf("nextskillctrl") >= 0;
                        if (!isCtrl && lk.indexOf("buff") < 0)
                        {
                            continue;
                        }
                        var colv:String = String(raw[k] == undefined ? "" : raw[k]);
                        var ids:Array = isCtrl ? extractSelfCtrlBuffs(colv) : extractIds(colv);
                        for (var i:int = 0; i < ids.length; i++)
                        {
                            var b:Object = buffEntry(ids[i]);
                            if (!b || !isAtkBuffType(int(b.type)))
                            {
                                continue;
                            }
                            if (String(b.values).toUpperCase().indexOf("ATK") < 0)
                            {
                                continue;
                            }
                            var fx:Object = parseAtkEffect(String(b.values));
                            // 只要真加攻的，跳过减攻/减益类
                            if (!fx.ok || (fx.add <= 0 && fx.mul <= 0))
                            {
                                continue;
                            }
                            var pw:Number = fx.mul > 0 ? fx.mul * 100000 : fx.add;
                            _pool.push({
                                sid: sid,
                                bid: int(b.id),
                                col: k,
                                skill: sk,
                                name: String(sk["name"] == undefined ? "" : sk["name"]),
                                bname: b.name,
                                btime: int(b.time),
                                bvalues: b.values,
                                score: colScore(k) * 10000000 + pw + int(b.time) / 1000
                            });
                        }
                    }
                }
                // 同一个技能只保留分最高的一条，避免重复施放
                var bySid:Object = {};
                for (var j:int = 0; j < _pool.length; j++)
                {
                    var c:Object = _pool[j];
                    if (!bySid[c.sid] || Number(bySid[c.sid].score) < Number(c.score))
                    {
                        bySid[c.sid] = c;
                    }
                }
                var best:Array = [];
                for (var kk:String in bySid)
                {
                    best.push(bySid[kk]);
                }
                best.sortOn("score", Array.NUMERIC | Array.DESCENDING);
                _pool = best;
                _poolBuilt = _pool.length > 0;
            }
            catch (err:Error)
            {
            }
        }

        // 运行时没扫到时的兜底：老的离线表，但只保留当前武魂真学会了的
        private function buildOfflinePool():void
        {
            try
            {
                var gdc:* = def("data.GameData");
                var list:* = gdc ? gdc["g_skillList"] : null;
                if (!list)
                {
                    return;
                }
                for (var i:int = 0; i < ATK_BUFF_SKILLS.length; i++)
                {
                    var sid:int = int(ATK_BUFF_SKILLS[i][0]);
                    var sk:* = list["getSkill"](sid);
                    if (!sk)
                    {
                        continue;
                    }
                    var b:Object = buffEntry(int(ATK_BUFF_SKILLS[i][1]));
                    _pool.push({
                        sid: sid,
                        bid: int(ATK_BUFF_SKILLS[i][1]),
                        col: "离线表",
                        skill: sk,
                        name: String(sk["name"] == undefined ? "" : sk["name"]),
                        bname: b ? b.name : "",
                        btime: b ? int(b.time) : 0,
                        bvalues: b ? b.values : "",
                        score: 0
                    });
                }
            }
            catch (err:Error)
            {
            }
        }

        // 从候选池里取下一个没失败过的技能施放；全部失败则回退本地模拟
        private function castNextFromPool():void
        {
            var gdc:* = def("data.GameData");
            var list:* = gdc ? gdc["g_skillList"] : null;
            var tries:int = 0;
            while (tries < _pool.length)
            {
                var c:Object = _pool[_poolIdx % _pool.length];
                _poolIdx++;
                tries++;
                if (_badSids[c.sid])
                {
                    continue;
                }
                var sk:* = c.skill ? c.skill : (list ? list["getSkill"](int(c.sid)) : null);
                if (!sk)
                {
                    _badSids[c.sid] = true;
                    continue;
                }
                // 清掉本地 CD，免得服务端/客户端拿冷却当借口
                try
                {
                    sk["coolTime"] = 0;
                }
                catch (e0:Error)
                {
                }
                stopAwait();
                stopWatch();
                _saw1322 = false;
                _saw1297 = false;
                _saw1298 = false;
                _sawUnknown = [];
                _sawThrow = false;
                _spyCount = 0;
                _awaitId = int(c.bid);
                _lastCastSid = int(c.sid);
                _sentAt = getTimer();
                hookThrow();
                var ok:Boolean = false;
                try
                {
                    var sac:* = def("control.skill.SkillActControl");
                    var act:* = sac ? sac["getInstance"]()["actSkill"](sk, gdc["me"]) : null;
                    ok = (act != null);
                }
                catch (e1:Error)
                {
                }
                if (!ok)
                {
                    _badSids[c.sid] = true;
                    continue;
                }
                _poolWatching = true;
                setStatus("F4 释放 " + c.sid + "「" + c.name + "」→ 列 " + c.col + " → buff" + c.bid
                    + "「" + c.bname + "」[" + c.bvalues + "] " + (c.btime / 1000) + "秒　房间=" + inRoom()
                    + "（等 1298 下发，6 秒没有就换下一个候选）");
                watchBuff(int(c.bid));
                return;
            }
            _poolWatching = false;
            setStatus("候选加攻技能全部试过仍无 buff（服务端没按配置给自己加？）→ 回退本地模拟 buff111");
            addFixedAttackBuff();
        }

        // F4 回退：本地模拟加固定 buff 111「一点点攻击力」(values=ADD,ATK,999999, buffType=5)
        private function addFixedAttackBuff():void
        {
            var e:Object = findBuffById(111);
            if (!e)
            {
                // 配置未加载时用离线 propBuff 表查到的 111 数据兜底
                e = { id: 111, name: "一点点攻击力", time: 600000, values: "ADD,ATK,999999" };
            }
            // 用该 buff 配置自带时长（111: time=600 秒）
            var ms:int = int(e.time) > 0 ? int(e.time) : 600000;
            localAddBuff(e, 1, ms, "");
            // 伤害是服务端算的：本地加完再请求服务端也加这个 buff，伤害才会真实变
            requestServerBuff(111);
        }

        // 按 id 在 propBuff 配置里找 buff（找不到返回 null）
        private function findBuffById(buffId:int):Object
        {
            try
            {
                var cfg:* = getBuffCfg();
                if (!cfg)
                {
                    return null;
                }
                for (var k:String in cfg)
                {
                    var e:* = cfg[k];
                    if (!e)
                    {
                        continue;
                    }
                    var id:int = int(e["id"] == undefined ? int(k) : e["id"]);
                    if (id == buffId)
                    {
                        return {
                            id: id,
                            name: String(e["name"] == undefined ? "" : e["name"]),
                            time: int(Number(e["time"] == undefined ? 0 : e["time"]) * 1000),
                            values: String(e["values"] == undefined ? "" : e["values"])
                        };
                    }
                }
            }
            catch (err:Error)
            {
            }
            return null;
        }

        // F6：本地模拟加一个"加攻击" buff（不走服务端，每按一次加一次）
        private function simulateAttackBuff():void
        {
            if (!_buffScanned)
            {
                scanPropBuff();
            }
            if (_buffIds.length == 0)
            {
                setStatus("propBuff 未找到攻击类 buff（配置未加载？）");
                return;
            }
            var e:Object = _buffIds[_buffIdx % _buffIds.length];
            _buffIdx++;
            // BUFF_TIME_MS 自定义时长；为 0 时退回配置 time，再退回 30 秒
            var ms:int = BUFF_TIME_MS > 0 ? BUFF_TIME_MS : (int(e.time) > 0 ? int(e.time) : 30000);
            localAddBuff(e, ATK_MULT, ms, "(" + _buffIdx + "/" + _buffIds.length + ")");
        }

        // 本地模拟调用 BuffControl.addBuff() 加攻击 buff（不走服务端）
        // mult=1 用配置原值（F4）；mult=ATK_MULT 用自定义倍率（F6）；ms 为持续毫秒；tag 附加到状态消息
        private function localAddBuff(e:Object, mult:Number, ms:int, tag:String):void
        {
            try
            {
                var gdc:* = def("data.GameData");
                var me:* = gdc ? gdc["me"] : null;
                if (!me)
                {
                    setStatus("未取到 GameData.me（未进入游戏）");
                    return;
                }
                var myId:int = int(gdc["g_id"]);
                var base:int = int(me["physicsAttack"]);
                var fx:Object = parseAtkEffect(String(e.values));
                // ADD 加成先加上，再乘 buff 自身倍率，最后乘外部倍率（F4 时 mult=1）
                var newAtk:int = int((base + fx.add) * (fx.mul > 0 ? fx.mul : 1) * mult);
                if (newAtk <= base)
                {
                    newAtk = fx.add > 0 ? base + fx.add : base + int(mult > 1 ? mult : 100);
                }
                var delta:int = newAtk - base;
                var bc:* = def("control.buff.BuffControl");
                if (!bc)
                {
                    setStatus("找不到 control.buff.BuffControl");
                    return;
                }
                // addBuff(buffId, roleId, effectPropertyID, effectValue, time, senderId, changeValue, skinId)
                // effectPropertyID 7 = 物理攻击（PropertyUtils / BuffChangePropertyForever 的 case 3）
                bc["getInstance"]()["addBuff"](int(e.id), myId, fx.propId, delta, ms, 0, 0, 0);
                // BuffChangeProperty/Forever 只刷新 UI，属性靠服务端回包；这里补上属性同步，模拟服务端 push
                me["physicsAttack"] = newAtk;
                _localAtkIds[int(e.id)] = true;
                var rim:* = def("ui.profile.RoleInfoManager");
                if (rim)
                {
                    rim["updateRole"](me);
                }
                setStatus("本地模拟加 buff " + e.id + "「" + e.name + "」攻击 " + base + "→" + newAtk
                    + "（×" + mult + "，" + (ms / 60000) + "分钟）" + tag);
                _poolWatching = false;
                watchBuff(int(e.id));
            }
            catch (err:Error)
            {
                setStatus("模拟加 buff 失败：" + err.message);
            }
        }

        // 解析 buff 配置 values："ADD,ATK,100;MUL,ATK,0.1" 或纯数字 "100"
        private function parseAtkEffect(raw:String):Object
        {
            var o:Object = { add: 0, mul: 0, propId: 7, ok: false };
            if (!raw)
            {
                return o;
            }
            var segs:Array = raw.split(";");
            for (var i:int = 0; i < segs.length; i++)
            {
                var p:Array = String(segs[i]).split(",");
                if (p.length < 1 || String(p[0]).length == 0)
                {
                    continue;
                }
                if (isNaN(Number(p[0])))
                {
                    // 属性词条：OP,ATTR,value
                    var op:String = String(p[0]).toUpperCase();
                    var at:String = p.length > 1 ? String(p[1]).toUpperCase() : "";
                    if (at.indexOf("ATK") < 0)
                    {
                        continue;
                    }
                    if (p.length < 3 || isNaN(Number(p[2])))
                    {
                        continue;
                    }
                    o.propId = at.indexOf("MAT") == 0 ? 6 : 7;
                    if (op == "ADD")
                    {
                        o.add += int(Number(p[2]));
                    }
                    else if (op == "MUL")
                    {
                        o.mul += Number(p[2]);
                    }
                    o.ok = true;
                }
                else if (!o.ok)
                {
                    // 纯数字型 values（buffType 15/18-22 等走 parseToIntArray）
                    o.add = int(Number(p[0]));
                    o.ok = o.add != 0;
                }
            }
            if (!o.ok && o.add == 0 && o.mul == 0)
            {
                o.add = 100;
            }
            return o;
        }

        // Shift+F6：只请求服务端加一个"加攻击" buff（PT_PLUG_IN_ADD_BUFF = 1321）
        // 不做本地模拟 → 容器里出现该 buff 就证明是服务端加的
        private function requestAttackBuff():void
        {
            hookTrace();
            if (!_buffScanned)
            {
                scanPropBuff();
            }
            if (_buffIds.length == 0)
            {
                setStatus("propBuff 未找到攻击类 buff（配置未加载？）");
                return;
            }
            var e:Object = _buffIds[_buffIdx % _buffIds.length];
            _buffIdx++;
            requestServerBuff(int(e.id));
            setStatus("Shift+F6 请求服务端 buff " + e.id + "「" + e.name + "」(" + _buffIdx + "/" + _buffIds.length + ") 房间=" + inRoom());
            watchBuff(int(e.id));
        }

        // 向服务端请求加 buff（1321）并轮询服务端是否真的加了（1322回包 / 1297推送 / 1298加buff推送）
        private function requestServerBuff(buffId:int):void
        {
            hookTrace();
            try
            {
                var send:* = def("net.protocol.fight.Send");
                if (!send)
                {
                    setStatus("找不到 net.protocol.fight.Send");
                    return;
                }
                _saw1322 = false;
                _saw1297 = false;
                _saw1298 = false;
                _sawUnknown = [];
                _sawThrow = false;
                _spyCount = 0;
                _lastSendId = buffId;
                _sentAt = getTimer();
                hookReply();
                hookThrow();
                send["plug_in_add_buff"](buffId);
                setStatus("已发1321 buffId=" + buffId + " 房间=" + inRoom() + "　等服务端回包…");
                awaitServerReply(buffId);
            }
            catch (err:Error)
            {
                setStatus("发送失败：" + err.message);
            }
        }

        // 轮询服务端是否接受（500ms × 10 次 = 5 秒）
        private function awaitServerReply(buffId:int):void
        {
            if (_awaitPoll >= 0)
            {
                clearInterval(_awaitPoll);
            }
            _awaitId = buffId;
            _awaitTries = 0;
            _awaitPoll = setInterval(checkServerReply, 500);
        }

        private function checkServerReply():void
        {
            _awaitTries++;
            if (_saw1322 || _saw1297 || _saw1298)
            {
                stopAwait();
                var src:String = _saw1298 ? "1298加buff推送" : (_saw1322 ? "1322回包" : "1297推送");
                setStatus("服务端已接受 buff " + _awaitId + "（" + src + "）→ 伤害由服务端计算，攻击力真实生效");
                if (_shown)
                {
                    refresh();
                }
                return;
            }
            if (_awaitTries >= 10)
            {
                stopAwait();
                setStatus("服务端无响应：1321 没回 1322/1297/1298（GM接口未开放？）→ 伤害不会变，仅本地面板属性已改"
                    + " | 房间=" + inRoom()
                    + (_sawUnknown.length > 0 ? " | 未注册协议=" + _sawUnknown.join("/") : ""));
            }
        }

        private function stopAwait():void
        {
            if (_awaitPoll >= 0)
            {
                clearInterval(_awaitPoll);
                _awaitPoll = -1;
            }
            _awaitId = -1;
        }

        private function inRoom():String
        {
            try
            {
                var rc:* = def("control.room.RoomControl");
                if (!rc)
                {
                    return "?";
                }
                return rc["getInstance"]()["isInRoom"] ? "是" : "否";
            }
            catch (err:Error)
            {
            }
            return "?";
        }

        // 取 propBuff 配置表（资源未加载时返回 null）
        private function getBuffCfg():*
        {
            try
            {
                var g:* = def("cfg.Global");
                if (!g)
                {
                    return null;
                }
                var rm:* = g["g_ResourcesManager"];
                if (!rm)
                {
                    return null;
                }
                return rm["getResXMLObject"]("propBuff");
            }
            catch (err:Error)
            {
            }
            return null;
        }

        // F8：全量扫描 propBuff，所有 buff 进 _allBuffs
        private function scanAllBuffs():void
        {
            var cfg:* = getBuffCfg();
            if (!cfg)
            {
                setStatus("propBuff 配置未加载（需先载入游戏）");
                return;
            }
            _allBuffs = [];
            for (var k:String in cfg)
            {
                var e:* = cfg[k];
                if (!e)
                {
                    continue;
                }
                _allBuffs.push({
                    id: int(e["id"] == undefined ? int(k) : e["id"]),
                    type: int(e["buffType"]),
                    name: String(e["name"] == undefined ? "" : e["name"]),
                    desc: String(e["Desc"] == undefined ? "" : e["Desc"]),
                    time: int(Number(e["time"] == undefined ? 0 : e["time"]) * 1000),
                    values: String(e["values"] == undefined ? "" : e["values"])
                });
            }
            _allBuffs.sortOn("id", Array.NUMERIC);
        }

        // 扫描 propBuff 配置，挑出"名字/描述/values 含攻击"且为属性增益类型的 buff
        private function scanPropBuff():void
        {
            try
            {
                var cfg:* = getBuffCfg();
                if (!cfg)
                {
                    return;
                }
                _buffScanned = true;
                for (var k:String in cfg)
                {
                    var e:* = cfg[k];
                    if (!e)
                    {
                        continue;
                    }
                    var bt:int = int(e["buffType"]);
                    if (!PROP_TYPES[bt])
                    {
                        continue;
                    }
                    var nm:String = String(e["name"] == undefined ? "" : e["name"]);
                    var ds:String = String(e["Desc"] == undefined ? "" : e["Desc"]);
                    var vs:String = String(e["values"] == undefined ? "" : e["values"]);
                    var atkInValues:Boolean = vs.toUpperCase().indexOf("ATK") >= 0;
                    var hit:Boolean = nm.indexOf("攻击") >= 0 || ds.indexOf("攻击") >= 0 || atkInValues;
                    if (!hit)
                    {
                        continue;
                    }
                    var sc:int = 0;
                    if (atkInValues)
                    {
                        sc += 4;
                    }
                    if (nm.indexOf("攻击") >= 0)
                    {
                        sc += 2;
                    }
                    if (bt == 5)
                    {
                        sc += 1;
                    }
                    _buffIds.push({
                        id: int(e["id"] == undefined ? int(k) : e["id"]),
                        name: nm,
                        type: bt,
                        time: int(Number(e["time"] == undefined ? 0 : e["time"]) * 1000),
                        values: vs,
                        score: sc
                    });
                }
                _buffIds.sortOn("score", Array.NUMERIC | Array.DESCENDING);
            }
            catch (err:Error)
            {
            }
        }

        // F8：打开/关闭全量 buff 列表面板
        private function toggleBuffList():void
        {
            if (_listShown)
            {
                if (_listPanel && _listPanel.parent)
                {
                    _listPanel.parent.removeChild(_listPanel);
                }
                _listShown = false;
                return;
            }
            scanAllBuffs();
            if (_allBuffs.length == 0)
            {
                return;
            }
            if (!_listPanel)
            {
                buildListPanel();
            }
            _listText.text = buffListText();
            _listTitle.text = "propBuff 全量列表（共 " + _allBuffs.length + " 条）　F8 关闭　F9 存 txt　滚轮翻页";
            _listPanel.x = int((stage.stageWidth - _listPanel.width) / 2);
            _listPanel.y = int((stage.stageHeight - _listPanel.height) / 2);
            stage.addChild(_listPanel);
            _listText.scrollV = 1;
            _listShown = true;
            logLine("已列出全部 buff：" + _allBuffs.length + " 条");
        }

        private function buildListPanel():void
        {
            var w:int = 780;
            var h:int = 500;
            _listPanel = new Sprite();
            _listPanel.graphics.lineStyle(1, 0x3d7fd6, 0.9);
            _listPanel.graphics.beginFill(0x08111e, 0.95);
            _listPanel.graphics.drawRoundRect(0, 0, w, h, 8, 8);
            _listPanel.graphics.endFill();
            _listTitle = makeText("", 13, 0x9fd0ff, true, "left", w - 20);
            _listTitle.x = 10;
            _listTitle.y = 6;
            _listPanel.addChild(_listTitle);
            _listText = new TextField();
            _listText.defaultTextFormat = new TextFormat(null, 11, 0xd8e6f5);
            _listText.x = 10;
            _listText.y = 28;
            _listText.width = w - 20;
            _listText.height = h - 38;
            _listText.multiline = true;
            _listText.wordWrap = false;
            _listText.selectable = true;
            _listText.mouseEnabled = true;
            _listPanel.addChild(_listText);
            _listText.addEventListener(MouseEvent.MOUSE_WHEEL, onListWheel);
        }

        private function onListWheel(e:MouseEvent):void
        {
            var v:int = _listText.scrollV + (e.delta > 0 ? -3 : 3);
            if (v < 1)
            {
                v = 1;
            }
            if (v > _listText.maxScrollV)
            {
                v = _listText.maxScrollV;
            }
            _listText.scrollV = v;
        }

        // 列表正文：id | buffType | 名称 | 时长秒 | values | 描述
        private function buffListText():String
        {
            var out:String = "# id | buffType | 名称 | 时长(秒) | values | 描述\n";
            for (var i:int = 0; i < _allBuffs.length; i++)
            {
                var b:Object = _allBuffs[i];
                out += b.id + " | " + b.type + " | " + b.name + " | " + (b.time / 1000)
                    + " | " + b.values + (b.desc ? " | " + b.desc : "") + "\n";
            }
            return out;
        }

        // F9：把全量列表导出成 txt
        private function saveBuffList():void
        {
            if (_allBuffs.length == 0)
            {
                scanAllBuffs();
            }
            if (_allBuffs.length == 0)
            {
                setStatus("无 buff 数据可导出（配置未加载）");
                return;
            }
            try
            {
                var ba:ByteArray = new ByteArray();
                ba.writeUTFBytes(buffListText());
                var fr:FileReference = new FileReference();
                fr.save(ba, "propBuff_list.txt");
                setStatus("已弹出保存框：propBuff_list.txt（" + _allBuffs.length + " 条）");
            }
            catch (err:Error)
            {
                setStatus("导出失败：" + err.message);
            }
        }

        // ===== Shift+F9：导出「角色技能列表」CSV（武魂 × 技能 × 描述）=====
        // 技能名称/描述不在源码里（源码只有解析逻辑），全在 cfg.data 运行时配置：
        //   武魂→技能ID  = data.GameData.g_soulKeyBox（activeSkills/passiveSkills/talentSkills/awakeSkill…）
        //   技能ID→名称  = data.GameData.g_skillAll（propSkill 解析结果）
        //   技能描述      = propSkillLearn 的 skillDesc / currSkillDesc
        // 所以只能进游戏后再扫；配置没加载时会提示。

        // 通用取属性：SoulSlotXmlData 这类封闭类用下标访问，缺属性/没加载不抛错
        private function pget(o:*, name:String, d:* = null):*
        {
            if (o == null)
            {
                return d;
            }
            try
            {
                var v:* = o[name];
                return (v === undefined) ? d : v;
            }
            catch (err:Error)
            {
            }
            return d;
        }

        private function pstr(o:*, name:String, d:String = ""):String
        {
            var v:* = pget(o, name, null);
            return (v == null) ? d : String(v);
        }

        private function pint(o:*, name:String, d:int = 0):int
        {
            var v:* = pget(o, name, null);
            return (v == null) ? d : int(v);
        }

        // 取任意一张 cfg 表（资源未加载返回 null）
        private function resCfg(name:String):*
        {
            try
            {
                var g:* = def("cfg.Global");
                var rm:* = g ? g["g_ResourcesManager"] : null;
                return rm ? rm["getResXMLObject"](name) : null;
            }
            catch (err:Error)
            {
            }
            return null;
        }

        // 技能ID列表通用化：数组/子数组/逗号串/纯数字都能拍平，0 和空值丢掉
        private function flatIds(v:*):Array
        {
            var out:Array = [];
            if (v == null)
            {
                return out;
            }
            if (v is Array)
            {
                var a:Array = v as Array;
                for (var i:int = 0; i < a.length; i++)
                {
                    var sub:Array = flatIds(a[i]);
                    for (var j:int = 0; j < sub.length; j++)
                    {
                        out.push(sub[j]);
                    }
                }
                return out;
            }
            var sv:String = String(v);
            var n:Number = Number(sv);
            if (!isNaN(n) && sv.indexOf(",") < 0 && sv.indexOf(".") < 0)
            {
                if (int(n) > 0)
                {
                    out.push(int(n));
                }
                return out;
            }
            var m:Array = sv.match(/[0-9]{3,}/g);
            if (m)
            {
                for (var k:int = 0; k < m.length; k++)
                {
                    out.push(int(m[k]));
                }
            }
            return out;
        }

        // 类型列可能是 "2" 或 "2,3"，取第一段
        private function firstInt(v:*):int
        {
            if (v == null)
            {
                return 0;
            }
            var s:String = String(v);
            var i:int = s.indexOf(",");
            if (i >= 0)
            {
                s = s.substring(0, i);
            }
            return int(s);
        }

        // propSkillLearn → {技能ID: 学习组记录}（skillDesc/currSkillDesc 都在这张表）
        private function buildLearnMap():Object
        {
            var m:Object = {};
            var cfg:* = resCfg("propSkillLearn");
            if (!cfg)
            {
                return m;
            }
            for (var k:String in cfg)
            {
                var e:* = cfg[k];
                if (!e)
                {
                    continue;
                }
                var rec:Object = {
                    id: pint(e, "id", int(k)),
                    name: pstr(e, "name"),
                    skillLevel: pint(e, "skillLevel"),
                    levelLimit: pint(e, "levelLimit"),
                    skillDesc: pstr(e, "skillDesc"),
                    currSkillDesc: pstr(e, "currSkillDesc")
                };
                var sids:Array = flatIds(pget(e, "skills"));
                if (sids.length == 0)
                {
                    sids = [rec.id];
                }
                for (var i:int = 0; i < sids.length; i++)
                {
                    var key:String = String(sids[i]);
                    // 同一个技能可能被多组学习记录引用，id 等于技能本身的那条优先
                    if (!m[key] || sids[i] == rec.id)
                    {
                        m[key] = rec;
                    }
                }
            }
            return m;
        }

        // 去掉描述里的 HTML 标签和换行（skillDesc 是直接塞进 htmlText 的）
        private function cleanDesc(v:String):String
        {
            if (!v)
            {
                return "";
            }
            var s:String = v;
            s = s.replace(/<[^>]*>/g, " ");
            s = s.replace(/&nbsp;/gi, " ");
            s = s.replace(/&amp;/gi, "&");
            s = s.replace(/&lt;/gi, "<");
            s = s.replace(/&gt;/gi, ">");
            s = s.replace(/\s+/g, " ");
            return s.replace(/^\s+|\s+$/g, "");
        }

        private function csvCell(v:String):String
        {
            var s:String = (v == null) ? "" : v;
            s = s.split("\r\n").join(" ").split("\n").join(" ").split("\r").join(" ");
            if (s.indexOf("\"") >= 0 || s.indexOf(",") >= 0)
            {
                s = "\"" + s.split("\"").join("\"\"") + "\"";
            }
            return s;
        }

        // 单条「武魂×技能」行
        private function soulSkillRow(soul:*, cat:String, sid:int, learn:Object):Array
        {
            var gdc:* = def("data.GameData");
            var all:* = gdc ? gdc["g_skillAll"] : null;
            var sk:* = all ? all["getSkill"](sid) : null;
            var raw:* = getSkillCfg();
            var e:* = raw ? raw[String(sid)] : null;

            var name:String = pstr(sk, "name");
            if (!name)
            {
                name = pstr(e, "name");
            }
            var level:int = sk ? pint(sk, "level") : pint(e, "level");
            var type:int = sk ? firstInt(pget(sk, "type")) : firstInt(pget(e, "type"));
            var boxid:int = sk ? pint(sk, "boxid") : pint(e, "boxid");
            var icon:String = pstr(sk, "icon");
            if (!icon)
            {
                icon = pstr(e, "icon");
            }
            var cType:int = sk ? pint(sk, "consumeType") : pint(e, "consumeType");
            var cVal:int = sk ? pint(sk, "consumeMP") : pint(e, "consumeMP");

            // SkillData.cool 已经是「原始值+50」，原始表里的是没加过的，换算成秒要区别对待
            var coolSec:String = "";
            var cs:Number = 0;
            if (sk)
            {
                cs = (pint(sk, "cool") - 50) / 1000;
            }
            else if (e)
            {
                cs = pint(e, "cool") / 1000;
            }
            if (cs > 0)
            {
                coolSec = cs.toFixed(1);
            }

            var li:Object = learn ? learn[String(sid)] : null;
            var liSkill:* = pget(sk, "learnItem");
            var desc:String = li ? pstr(li, "skillDesc") : "";
            var curDesc:String = li ? pstr(li, "currSkillDesc") : "";
            if (!desc)
            {
                desc = pstr(liSkill, "skillDesc");
            }
            if (!curDesc)
            {
                curDesc = pstr(liSkill, "currSkillDesc");
            }
            var learnId:int = li ? int(pint(li, "id")) : pint(liSkill, "id");
            var learnName:String = li ? pstr(li, "name") : pstr(liSkill, "name");
            var learnLv:int = li ? pint(li, "levelLimit") : pint(liSkill, "levelLimit");

            return [
                String(pint(soul, "itemId")),
                pstr(soul, "name"),
                String(pint(soul, "country")),
                String(pint(soul, "soulType")),
                cat,
                String(sid),
                name,
                String(level),
                String(type),
                String(boxid),
                coolSec,
                consumeTypeName(cType) + "(" + cType + ")",
                String(cVal),
                icon,
                cleanDesc(desc),
                cleanDesc(curDesc),
                learnId ? String(learnId) : "",
                learnName,
                learnLv ? String(learnLv) : ""
            ];
        }

        private function consumeTypeName(t:int):String
        {
            if (t == 2)
            {
                return "怒气";
            }
            if (t == 7)
            {
                return "血量";
            }
            if (t == 8)
            {
                return "豪气";
            }
            if (t == 9)
            {
                return "无双值";
            }
            return "内力";
        }

        private function pushSoulSkills(rows:Array, soul:*, cat:String, sids:Array, seen:Object, learn:Object):void
        {
            for (var i:int = 0; i < sids.length; i++)
            {
                var sid:int = int(sids[i]);
                if (sid <= 0 || seen[sid])
                {
                    continue;
                }
                seen[sid] = true;
                rows.push(soulSkillRow(soul, cat, sid, learn));
            }
        }

        // Shift+F9：导出全量「角色技能列表」
        private function exportSoulSkillCsv():void
        {
            setStatus("正在扫描角色技能…");
            try
            {
                var gdc:* = def("data.GameData");
                var box:* = gdc ? gdc["g_soulKeyBox"] : null;
                var content:* = box ? box["content"] : null;
                if (!content)
                {
                    setStatus("武魂表未加载（请先进入游戏）");
                    return;
                }
                var learn:Object = buildLearnMap();
                if (countKeys(learn) == 0)
                {
                    logLine("propSkillLearn 未加载 → 描述列会是空");
                }

                var souls:Array = [];
                for (var k:* in content)
                {
                    var s:* = content[k];
                    if (s)
                    {
                        souls.push({ soul: s, id: pint(s, "itemId") });
                    }
                }
                if (souls.length == 0)
                {
                    setStatus("武魂表为空（配置未加载）");
                    return;
                }
                souls.sortOn("id", Array.NUMERIC);

                var rows:Array = [];
                var CATS:Array = ["activeSkills", "passiveSkills", "talentSkills"];
                var CATN:Array = ["主动技能", "被动技能", "天赋技能"];
                for (var i:int = 0; i < souls.length; i++)
                {
                    var soul:* = souls[i].soul;
                    var seen:Object = {};
                    for (var c:int = 0; c < CATS.length; c++)
                    {
                        pushSoulSkills(rows, soul, CATN[c], flatIds(pget(soul, CATS[c])), seen, learn);
                    }
                    pushSoulSkills(rows, soul, "觉醒技能", [pint(soul, "awakeSkill")], seen, learn);
                    pushSoulSkills(rows, soul, "特殊技能", [pint(soul, "spSkillId")], seen, learn);
                    pushSoulSkills(rows, soul, "H键技能", [pint(soul, "hKeySkillId")], seen, learn);
                    pushSoulSkills(rows, soul, "触发H技能", flatIds(pget(soul, "triggerHSkill")), seen, learn);
                    pushSoulSkills(rows, soul, "魂铸技能", flatIds(pget(soul, "soulCastingSkill")), seen, learn);
                }
                if (rows.length == 0)
                {
                    setStatus("没有扫到任何角色技能（武魂表里技能列为空）");
                    return;
                }

                var header:Array = [
                    "武魂ID", "武魂名称", "国家", "武魂类型", "技能分类",
                    "技能ID", "技能名称", "技能等级", "技能类型", "技能栏",
                    "冷却(秒)", "消耗类型", "消耗值", "图标",
                    "描述", "当前等级效果", "学习组ID", "学习组名称", "学习等级要求"
                ];
                var lines:Array = [];
                var h:Array = [];
                for (var hi:int = 0; hi < header.length; hi++)
                {
                    h.push(csvCell(header[hi]));
                }
                lines.push(h.join(","));
                for (var r:int = 0; r < rows.length; r++)
                {
                    var row:Array = rows[r];
                    var cells:Array = [];
                    for (var ci:int = 0; ci < row.length; ci++)
                    {
                        cells.push(csvCell(String(row[ci])));
                    }
                    lines.push(cells.join(","));
                }
                var csv:String = lines.join("\r\n") + "\r\n";

                var ba:ByteArray = new ByteArray();
                ba.writeByte(0xEF); // UTF-8 BOM，Excel 双击直接不乱码
                ba.writeByte(0xBB);
                ba.writeByte(0xBF);
                ba.writeUTFBytes(csv);
                var fr:FileReference = new FileReference();
                fr.save(ba, "角色技能列表.csv");
                setStatus("已弹出保存框：角色技能列表.csv（" + souls.length + " 个武魂 / "
                    + rows.length + " 行）");
                logLine("角色技能扫描完成：武魂 " + souls.length + "，技能行 " + rows.length
                    + "，学习组 " + countKeys(learn));
            }
            catch (err:Error)
            {
                setStatus("导出角色技能失败：" + err.message);
            }
        }

        private function countKeys(o:Object):int
        {
            var n:int = 0;
            if (!o)
            {
                return 0;
            }
            for (var k:String in o)
            {
                n++;
            }
            return n;
        }

        // 包装协议回调：NetData.register 重复注册会抛错，且 g_msgDic 是公开静态字典，
        // 这里直接替换字典项 —— 有游戏原回调时"我们先记录，再交给游戏"，不会打断游戏逻辑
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
                        ret = "已包装游戏回调";
                    }
                }
            }
            catch (err:Error)
            {
                ret = "失败:" + err.message;
            }
            return ret;
        }

        // 挂 1322 ST_PLUG_IN_ADD_BUFF 回包 + 1297 ST_ADD_BUFF 推送 + 1298 ST_OBJ_ADD_BUFF（服务端加buff，游戏已注册→包装）
        private function hookReply():void
        {
            if (_replyHooked)
            {
                return;
            }
            logLine("1322 " + hookProto(1322, onPlugInBuffReply)
                + " | 1297 " + hookProto(1297, onAddBuffPush)
                + " | 1298 " + hookProto(1298, onServerAddBuff));
            _replyHooked = true;
            hookAllProtos();
        }

        // 旁听 g_msgDic 里**全部**已注册协议：buff 也可能从 1308/1309/1311 等更新协议下来，
        // 只盯 1297/1298 会漏。仅在观察窗口内打日志（_watchId / _sentAt 后15秒），不影响游戏处理
        private function hookAllProtos():void
        {
            if (_allHooked)
            {
                return;
            }
            try
            {
                var nd:* = def("signal.NetData");
                var dic:* = nd ? nd["g_msgDic"] : null;
                if (!dic)
                {
                    return;
                }
                var cnt:int = 0;
                for (var pid:* in dic)
                {
                    var ipid:int = int(pid);
                    if (ipid == 1322 || ipid == 1297 || ipid == 1298)
                    {
                        continue;
                    }
                    var orig:* = dic[pid];
                    if (!(orig is Function))
                    {
                        continue;
                    }
                    dic[pid] = makeProtoSpy(ipid, orig);
                    cnt++;
                }
                _allHooked = cnt > 0;
                if (cnt > 0)
                {
                    logLine("已旁听全部已注册协议 ×" + cnt + "（观察窗口内打印）");
                }
            }
            catch (err:Error)
            {
                logLine("全协议旁听失败: " + err.message);
            }
        }

        private function makeProtoSpy(pid:int, orig:Function):Function
        {
            return function(b:*):void
            {
                if (pid == 36865 && _hitDoneAt >= 0)
                {
                    _hitReplyCount++;
                }
                if (_watchId >= 0 || (_sentAt >= 0 && getTimer() - _sentAt < 15000))
                {
                    if (_spyCount < 20)
                    {
                        _spyCount++;
                        logLine("收 " + pid + (protoName(pid) ? " " + protoName(pid) : "")
                            + " hex=[" + dumpBytes(b) + "] int=[" + dumpInts(b).join(",") + "]");
                    }
                }
                orig(b);
            };
        }

        // 旁听出招事件：F4 后窗口内若 dispatch GAME_PLAY_THROW，说明 playThrow(1282) 真发出去了
        private function hookThrow():void
        {
            if (_throwHooked)
            {
                return;
            }
            try
            {
                var g:* = def("cfg.Global");
                var bus:* = g ? g["g_NetEvents"] : null;
                if (!bus)
                {
                    return;
                }
                bus["addEventListener"]("GAME_PLAY_THROW", onThrowEvt);
                _throwHooked = true;
            }
            catch (err:Error)
            {
            }
        }

        private function onThrowEvt(e:*):void
        {
            if (_watchId < 0 && (_sentAt < 0 || getTimer() - _sentAt > 15000))
            {
                return;
            }
            _sawThrow = true;
            try
            {
                var p:Array = e["Parameter"];
                logLine("出招 playThrow(1282) skill=" + (p && p.length > 0 ? p[0] : "?")
                    + " dir=" + (p && p.length > 1 ? p[1] : "?")
                    + " pos=" + (p && p.length > 4 ? p[2] + "," + p[3] : "?"));
            }
            catch (err:Error)
            {
            }
        }

        // 协议号 → 名字（Msg.MSG_MAP）
        private function protoName(pid:int):String
        {
            try
            {
                var m:* = def("net.protocol.Msg");
                var map:* = m ? m["MSG_MAP"] : null;
                if (map && map[pid] != undefined)
                {
                    return String(map[pid]);
                }
            }
            catch (err:Error)
            {
            }
            return "";
        }

        // 监听 SignalManager.siLogTrace：游戏把"未处理的协议号"打到这个 Signal，
        // 用来抓服务端下发但我们（或游戏）没注册的协议（典型：1297）
        private function hookTrace():void
        {
            if (_traceHooked)
            {
                return;
            }
            try
            {
                var sm:* = def("signal.SignalManager");
                if (!sm)
                {
                    return;
                }
                var sig:* = sm["siLogTrace"];
                if (!sig)
                {
                    return;
                }
                sig["add"](onTraceMsg);
                _traceHooked = true;
                logLine("已监听 siLogTrace（未处理协议号）");
            }
            catch (err:Error)
            {
                logLine("siLogTrace 挂载失败: " + err.message);
            }
        }

        private function onTraceMsg(msg:String):void
        {
            if (!msg)
            {
                return;
            }
            var key:String = "未处理的协议号";
            var i:int = msg.indexOf(key);
            if (i < 0)
            {
                return;
            }
            var hexs:String = String(msg.substr(i + key.length)).replace(/^[\s:：=]*/, "");
            var pid:int = parseInt(hexs, 16);
            if (isNaN(pid))
            {
                return;
            }
            if (_sawUnknown.length < 12)
            {
                _sawUnknown.push("0x" + pid.toString(16));
            }
            if (_watchId < 0 && (_sentAt < 0 || getTimer() - _sentAt > 15000))
            {
                return;
            }
            logLine("未注册协议 0x" + pid.toString(16) + " (id " + pid + (protoName(pid) ? " " + protoName(pid) : "") + ") 服务端下发被丢弃");
        }

        // 读 b 全部字节为 hex（读完复位 position，不影响后续 readInt）
        private function dumpBytes(b:*):String
        {
            var pos:int = -1;
            var out:String = "";
            try
            {
                pos = int(b["position"]);
                var n:int = 0;
                while (b["bytesAvailable"] > 0 && n < 32)
                {
                    var v:int = int(b["readUnsignedByte"]());
                    out += (v < 16 ? "0" : "") + v.toString(16) + " ";
                    n++;
                }
                b["position"] = pos;
            }
            catch (err:Error)
            {
            }
            return out;
        }

        // 读 b 中的 int 序列（复位 position）
        private function dumpInts(b:*):Array
        {
            var parts:Array = [];
            var pos:int = -1;
            try
            {
                pos = int(b["position"]);
                var n:int = 0;
                while (b["bytesAvailable"] >= 4 && n < 8)
                {
                    parts.push(int(b["readInt"]()));
                    n++;
                }
                b["position"] = pos;
            }
            catch (err:Error)
            {
            }
            return parts;
        }

        private function onPlugInBuffReply(b:*):void
        {
            _saw1322 = true;
            var dt:int = _sentAt >= 0 ? (getTimer() - _sentAt) : -1;
            logLine("回 1322 (+" + dt + "ms) hex=[" + dumpBytes(b) + "] int=[" + dumpInts(b).join(",") + "]");
        }

        private function onAddBuffPush(b:*):void
        {
            _saw1297 = true;
            var dt:int = _sentAt >= 0 ? (getTimer() - _sentAt) : -1;
            logLine("推 1297 (+" + dt + "ms) hex=[" + dumpBytes(b) + "] int=[" + dumpInts(b).join(",") + "]");
        }

        // 1298 ST_OBJ_ADD_BUFF：服务端下发"给某角色加buff"（游戏自己也要处理，我们只旁听）
        private function onServerAddBuff(b:*):void
        {
            var ids:Array = peekBuffPush(b);
            var dt:int = _sentAt >= 0 ? (getTimer() - _sentAt) : -1;
            var hit:Boolean = _awaitId >= 0 && ids.indexOf(_awaitId) >= 0;
            if (hit)
            {
                _saw1298 = true;
            }
            logLine("推 1298 加buff ids=[" + ids.join(",") + "]" + (hit ? " ←含目标buff" : "") + " (+" + dt + "ms)");
        }

        // 只窥 1298 的 buffId 列表，读完复位 position，不影响游戏自己的解析
        // 结构：int roleId, short count, { int buffId, int time, int n, n×int, int a, int b, int c }
        private function peekBuffPush(b:*):Array
        {
            var out:Array = [];
            var pos:int = -1;
            try
            {
                pos = int(b["position"]);
                b["readInt"]();
                var n:int = int(b["readShort"]());
                if (n > 0 && n < 64)
                {
                    for (var i:int = 0; i < n; i++)
                    {
                        out.push(int(b["readInt"]()));
                        b["readInt"]();
                        var k:int = int(b["readInt"]());
                        if (k < 0)
                        {
                            k = 0;
                        }
                        if (k > 64)
                        {
                            k = 64;
                        }
                        for (var j:int = 0; j < k; j++)
                        {
                            b["readInt"]();
                        }
                        b["readInt"]();
                        b["readInt"]();
                        b["readInt"]();
                    }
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
            return out;
        }

        // 发送后轮询自身 buffContainer，确认 buff 是否真的挂上
        private function watchBuff(id:int):void
        {
            if (_watchPoll >= 0)
            {
                clearInterval(_watchPoll);
                _watchPoll = -1;
            }
            _watchId = id;
            _watchTries = 0;
            _watchPoll = setInterval(checkWatch, 500);
        }

        private function checkWatch():void
        {
            _watchTries++;
            var found:Boolean = false;
            try
            {
                var gdc:* = def("data.GameData");
                var me:* = gdc ? gdc["me"] : null;
                var bc:* = me ? me["buffContainer"] : null;
                if (bc)
                {
                    var all:* = bc["getAllBuff"]();
                    if (all)
                    {
                        for each (var b:* in all)
                        {
                            if (b && b["data"] && int(b["data"]["id"]) == _watchId)
                            {
                                found = true;
                                break;
                            }
                        }
                    }
                }
            }
            catch (err:Error)
            {
            }
            if (found)
            {
                stopWatch();
                _poolWatching = false;
                setStatus("buff " + _watchId + " 已挂在角色buff栏"
                    + (_saw1298 || _saw1322 || _saw1297 ? "（服务端有下发，伤害真实生效）" : "（仅本地可见，服务端未下发，伤害不变）"));
                if (_shown)
                {
                    refresh();
                }
                return;
            }
            if (_watchTries >= 12)
            {
                stopWatch();
                var failSid:int = _lastCastSid;
                var retry:Boolean = _poolWatching && _retryLeft > 0 && _pool.length > 0;
                setStatus("buff " + _watchId + " 6秒未挂上 | 出招包=" + (_sawThrow ? "已发" : "未发")
                    + " 1322回包=" + (_saw1322 ? "有" : "无")
                    + " 1297推送=" + (_saw1297 ? "有" : "无")
                    + " 1298推送=" + (_saw1298 ? "有" : "无")
                    + " | 未注册协议=" + (_sawUnknown.length > 0 ? _sawUnknown.join("/") : "无")
                    + " | 房间=" + inRoom()
                    + (retry ? "（换下一个候选技能）" : "（上方日志有全部回包）"));
                if (retry)
                {
                    if (failSid > 0)
                    {
                        _badSids[failSid] = true;
                    }
                    _retryLeft--;
                    castNextFromPool();
                }
                else
                {
                    _poolWatching = false;
                }
            }
        }

        private function stopWatch():void
        {
            if (_watchPoll >= 0)
            {
                clearInterval(_watchPoll);
                _watchPoll = -1;
            }
            _watchId = -1;
        }

        // 多行滚动日志（7 行），避免后到的消息覆盖先到的诊断
        // 同时 POST 到本地代理 /www_sjsj/myt/hook-log，落盘到 hook/dist/hook-log.txt 供离线排查
        private function logLine(msg:String):void
        {
            var ts:String = _t0 < 0 ? "" : ((getTimer() - _t0) / 1000).toFixed(1) + "s ";
            var line:String = ts + msg;
            _logLines.push(line);
            while (_logLines.length > LOG_LINES)
            {
                _logLines.shift();
            }
            if (_status)
            {
                _status.text = _logLines.join("\n");
            }
            postLog(line + "\n");
        }

        // 异步落盘，不阻塞游戏逻辑；失败静默（代理没起/POST 被拒都不影响功能）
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

        private function setStatus(msg:String):void
        {
            logLine(msg);
            try
            {
                var pc:* = def("ui.prompt.PromptControl");
                if (pc)
                {
                    pc["getInstance"]()["autoDestroyText"](msg);
                }
            }
            catch (err:Error)
            {
            }
        }

        private function togglePanel():void
        {            if (_shown)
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
            _panel.x = stage.stageWidth - _panel.width - 8;
            _panel.y = 8;
            stage.addChild(_panel);
            _shown = true;
            refresh();
            if (_pollId < 0)
            {
                _pollId = setInterval(refresh, 1000);
            }
        }

        private function buildPanel():void
        {
            var w:int = 340;
            var rowH:int = 20;
            var top:int = 28;
            var helpH:int = HELP_LINES.length * 13 + 6;
            var logH:int = LOG_LINES * 13 + 4;
            var h:int = top + rowH + helpH + logH + 14;
            _panel = new Sprite();
            _panel.graphics.lineStyle(1, 0x3d7fd6, 0.9);
            _panel.graphics.beginFill(0x08111e, 0.92);
            _panel.graphics.drawRoundRect(0, 0, w, h, 8, 8);
            _panel.graphics.endFill();
            _panel.graphics.lineStyle(1, 0x3d7fd6, 0.5);
            _panel.graphics.moveTo(8, top - 4);
            _panel.graphics.lineTo(w - 8, top - 4);

            _title = makeText("角色攻击力（F7 关闭）", 13, 0x9fd0ff, true, "left", w - 20);
            _title.x = 10;
            _title.y = 5;
            _title.mouseEnabled = true;
            _panel.addChild(_title);

            // 只保留攻击力一行
            var lab:TextField = makeText("攻击力", 12, 0x9fb4cc, false, "left", 70);
            lab.x = 14;
            lab.y = top;
            _panel.addChild(lab);
            var val:TextField = makeText("-", 13, 0xffffff, true, "right", w - 100);
            val.x = 88;
            val.y = top;
            _panel.addChild(val);
            _values.push(val);

            // 按键功能介绍
            var help:TextField = makeText(HELP_LINES.join("\n"), 10, 0x7f9fc0, false, "left", w - 20);
            help.x = 10;
            help.y = top + rowH + 4;
            help.height = helpH;
            help.multiline = true;
            help.wordWrap = false;
            _panel.addChild(help);

            _status = makeText("F4 释放加攻技能　F6 本地模拟　Shift+F6 GM1321", 10, 0x7f9fc0, false, "left", w - 20);
            _status.x = 10;
            _status.y = top + rowH + helpH + 6;
            _status.wordWrap = true;
            _status.multiline = true;
            _status.height = logH;
            _status.mouseEnabled = false;
            _panel.addChild(_status);

            _panel.addEventListener(MouseEvent.MOUSE_DOWN, onDragStart);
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

        private function refresh():void
        {
            if (!_panel)
            {
                return;
            }
            if (_panel.parent === stage && stage.getChildIndex(_panel) < stage.numChildren - 1)
            {
                stage.addChild(_panel);
            }
            _title.text = "角色攻击力（F7 关闭）";
            subscribe();
            _values[0].text = readAttack();
        }

        // 读角色物理攻击力：buffType 5/15/18-22 的加攻 buff 客户端不写 physicsAttack
        // （BuffChangeProperty 只刷 UI，属性靠服务端 1292/1312 回包），这里自己按 propBuff 配置补算
        private function readAttack():String
        {
            try
            {
                var gdc:* = def("data.GameData");
                var me:* = gdc ? gdc["me"] : null;
                if (!me)
                {
                    return "等待进入游戏…";
                }
                var base:int = int(me["physicsAttack"]);
                var fx:Object = currentAtkBuffEffect();
                if (fx.add == 0 && fx.mul <= 0)
                {
                    return String(base);
                }
                var pred:int = int((base + fx.add) * (fx.mul > 0 ? fx.mul : 1));
                return base + "→≈" + pred;
            }
            catch (err:Error)
            {
            }
            return "-";
        }

        // 当前 buff 栏里所有加攻 buff 的合计（本地模拟加的那些不重复算）
        private function currentAtkBuffEffect():Object
        {
            var o:Object = { add: 0, mul: 0 };
            try
            {
                ensureBuffMap();
                var gdc:* = def("data.GameData");
                var me:* = gdc ? gdc["me"] : null;
                var bc:* = me ? me["buffContainer"] : null;
                var all:* = bc ? bc["getAllBuff"]() : null;
                if (!all)
                {
                    return o;
                }
                for each (var b:* in all)
                {
                    var d:* = b ? b["data"] : null;
                    if (!d)
                    {
                        continue;
                    }
                    var bid:int = int(d["id"]);
                    if (_localAtkIds[bid])
                    {
                        continue;
                    }
                    var e:Object = buffEntry(bid);
                    if (!e || !isAtkBuffType(int(e.type)))
                    {
                        continue;
                    }
                    if (String(e.values).toUpperCase().indexOf("ATK") < 0)
                    {
                        continue;
                    }
                    var fx:Object = parseAtkEffect(String(e.values));
                    o.add += fx.add;
                    o.mul += fx.mul;
                }
            }
            catch (err:Error)
            {
            }
            return o;
        }

        private function subscribe():void
        {
            if (_subscribed)
            {
                return;
            }
            try
            {
                var g:* = def("cfg.Global");
                if (!g)
                {
                    return;
                }
                var bus:* = g["g_LocalEvents"];
                if (!bus)
                {
                    return;
                }
                bus["addEventListener"]("SOUL_EQUIP_CHANGED", onSoulEvent);
                bus["addEventListener"]("SOUL_LEVEL_CHANGED", onSoulEvent);
                bus["addEventListener"]("SOUL_CHANGE", onSoulEvent);
                bus["addEventListener"]("SOUL_LIST_CHANGED", onSoulEvent);
                _subscribed = true;
            }
            catch (e:Error)
            {
            }
        }

        private function onSoulEvent(e:Event):void
        {
            if (_shown)
            {
                refresh();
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
