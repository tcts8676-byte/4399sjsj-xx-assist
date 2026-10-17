package
{
    import flash.display.DisplayObject;
    import flash.display.DisplayObjectContainer;
    import flash.display.Stage;
    import flash.events.Event;
    import flash.events.IOErrorEvent;
    import flash.events.SecurityErrorEvent;
    import flash.net.URLLoader;
    import flash.net.URLRequest;
    import flash.net.URLRequestMethod;
    import flash.text.TextField;
    import flash.utils.clearInterval;
    import flash.utils.getDefinitionByName;
    import flash.utils.getQualifiedClassName;
    import flash.utils.getTimer;
    import flash.utils.setInterval;

    // 校场 1V1 一键循环：进频道 -> 建房 -> 匹配 -> 战斗 -> 下一场。
    public class mythkF9
    {
        private static const NORMAL_ATTACK:int = 74; // J
        private static const TICK_MS:int = 25;
        private static const DEFAULT_DISTANCE:Number = 45;
        private static const X_TOLERANCE:Number = 12;
        private static const Y_TOLERANCE:Number = 12;
        private static const PK_ROOT:int = 1;   // 1V1频道
        private static const PK_SUB:int = 2;    // 第2项
        private static const PK_ROOM_TYPE:int = 2; // 副本编号2 = 初级频道
        private static const MATCH_TIMEOUT:int = 90000;
        private static const CREATE_TIMEOUT:int = 30000;
        private var _stage:Stage;
        private var _on:Boolean = false;
        private var _tick:int = -1;
        private var _gd:*;
        private var _kc:*;
        private var _pm:*;
        private var _cfg:*;
        private var _skill:*;
        private var _loading:*;
        private var _move:*;
        private var _rc:*;
        private var _cm:*;
        private var _cvc:*;
        private var _me:*;
        private var _enemy:*;
        private var _map:int;
        private var _moveKey:int;
        private var _attackKey:int;
        private var _attackReleaseAt:int;
        private var _nextAttackAt:int;
        private var _turnUntil:int;
        private var _skillCursor:int;
        private var _chosenSkill:*;
        private var _retry:Object = {};
        private var _distance:Number = DEFAULT_DISTANCE;
        private var _yOffset:Number = 0;
        private var _jCombo:int = 0;
        private var _soul:int;
        private var _statusChanged:Function;
        private var _inFight:Boolean = false;
        private var _message:String = "已关闭";
        private var _renderAt:int;
        private var _nextActionAt:int = 0;
        private var _matchSince:int = 0;
        private var _createAt:int = 0;
        private var _guideScanAt:int = 0;
        private var _closeEvaluateAt:int = 0;
        private var _eventHooked:Boolean = false;
        private var _matchCount:int = 0;
        private var _evalFound:Boolean = false;
        private var _evalSince:int = 0;
        private var _leaveAt:int = 0;
        private var _leaveRetryAt:int = 0;
        private var _leaveTries:int = 0;
        private var _idleSince:int = 0;
        private var _log:Function;
        private var _showLogAt:int = -10000;

        public function mythkF9(stage:Stage, statusChanged:Function = null, log:Function = null)
        {
            _stage = stage;
            _statusChanged = statusChanged;
            _log = log;
            _stage.addEventListener(Event.DEACTIVATE, onDeactivate);
        }

        public function get running():Boolean { return _on; }

        public function get statusText():String
        {
            var extra:String = _matchCount > 0 ? "　已开" + _matchCount + "场" : "";
            if (_enemy) extra += "　目标：" + int(_enemy["id"]);
            return _message + extra;
        }

        public function togglePK():void
        {
            if (_on) { stop("已关闭"); return; }
            _on = true;
            _inFight = false;
            _me = _enemy = null;
            _retry = {};
            _skillCursor = 0;
            _jCombo = 0;
            _turnUntil = _nextAttackAt = 0;
            _nextActionAt = _matchSince = _createAt = _closeEvaluateAt = _guideScanAt = 0;
            _evalSince = 0;
            _evalFound = false;
            _leaveAt = _leaveRetryAt = _idleSince = 0;
            _leaveTries = 0;
            _matchCount = 0;
            if (_tick < 0) _tick = setInterval(tick, TICK_MS);
            hookEvaluateEvent();
            status("已开启，自动进入校场1V1初级频道");
        }

        private function resolve():Boolean
        {
            if (!_gd) _gd = def("data.GameData");
            if (!_kc) _kc = def("control.KeyControl");
            if (!_pm) _pm = def("data.player.PlayerModel");
            if (!_cfg) _cfg = def("cfg.staticCFG");
            var cls:*;
            if (!_skill)
            {
                cls = def("control.player.me.SkillMeActControl");
                if (cls) _skill = cls["getInstance"]();
            }
            if (!_loading)
            {
                cls = def("ui.loading.FightLoadingControl");
                if (cls) _loading = cls["getInstance"]();
            }
            if (!_move)
            {
                cls = def("control.player.me.KeyMoveMeControl");
                if (cls) _move = cls["getInstance"]();
            }
            if (!_rc)
            {
                cls = def("control.room.RoomControl");
                if (cls) _rc = cls["getInstance"]();
            }
            if (!_cm)
            {
                cls = def("control.compete.CompeteModule");
                if (cls) _cm = cls["getInstance"]();
            }
            return _gd && _kc && _pm && _cfg && _skill && _loading && _move;
        }

        private function tick():void
        {
            try { update(); }
            catch (error:Error) { status("运行异常: " + error.message); }
        }

        private function update():void
        {
            if (!_on || !resolve()) return;
            var now:int = getTimer();
            if (!_eventHooked) hookEvaluateEvent();
            killGuideOverlay(now);
            if (_attackKey && now >= _attackReleaseAt) releaseAttack();
            if (_closeEvaluateAt && now >= _closeEvaluateAt)
            {
                _closeEvaluateAt = 0;
                closeEvaluatePanel();
            }
            if (_leaveAt && now >= _leaveAt)
            {
                _leaveAt = 0;
                _leaveTries++;
                _leaveRetryAt = now + 10000;
                sendCompeteLeave();
            }
            else if (_leaveRetryAt && now >= _leaveRetryAt)
            {
                _leaveRetryAt = 0;
                if (Boolean(_cfg["isPkMode"]))
                {
                    if (_leaveTries >= 6)
                    {
                        stop("多次离开竞技场失败，请手动退出");
                        return;
                    }
                    _leaveTries++;
                    _leaveRetryAt = now + 10000;
                    try { if (_rc) _rc["requestLeaveRoom"](); } catch (error:Error) { }
                    status("再次离开竞技场(第" + _leaveTries + "次)");
                }
            }
            var me:* = _gd["me"];
            var inFight:Boolean = Boolean(_cfg["isPkMode"]) && me != null
                && Boolean(_loading["checkLoadingComplete"]());
            if (inFight)
            {
                if (!_inFight)
                {
                    _inFight = true;
                    _matchCount++;
                    _idleSince = 0;
                    status("进入战斗");
                }
                if (dead(me))
                {
                    releaseKeys();
                    show("已阵亡，等待结算");
                    bumpIdle(now, true);
                    return;
                }
                fightTick(now, me);
                if (!_enemy) bumpIdle(now, false);
                else _idleSince = 0;
                return;
            }
            if (_inFight)
            {
                _inFight = false;
                clearTarget();
                _nextActionAt = now + 1500;
                _matchSince = 0;
                _leaveAt = _leaveRetryAt = 0;
                _leaveTries = 0;
                _idleSince = 0;
                status("本场结束，准备下一场");
            }
            lobbyTick(now);
        }

        // 战斗卡死（长时间没有可打目标）时主动离开竞技场，避免循环停摆
        private function bumpIdle(now:int, deadFlag:Boolean):void
        {
            // 阵亡可能只是回合间歇，给更长的容忍时间。
            var limit:int = deadFlag ? 45000 : 20000;
            if (!_idleSince) _idleSince = now;
            else if (now - _idleSince > limit)
            {
                _idleSince = 0;
                scheduleLeave(now, 0);
            }
        }

        private function scheduleLeave(now:int, delay:int):void
        {
            if (_leaveAt || _leaveRetryAt) return;
            _leaveAt = now + delay;
        }

        private function sendCompeteLeave():void
        {
            var sent:Boolean = false;
            try
            {
                if (!_cm)
                {
                    var cls:* = def("control.compete.CompeteModule");
                    if (cls) _cm = cls["getInstance"]();
                }
                if (_cm) { _cm["requestLeave"](); sent = true; }
            }
            catch (error:Error) { }
            if (!sent)
            {
                try { if (_rc) _rc["requestLeaveRoom"](); } catch (error2:Error) { }
            }
            status("离开竞技场(第" + _leaveTries + "次)");
        }

        // ===== 大厅循环 =====
        private function lobbyTick(now:int):void
        {
            if (!_rc) return;
            var sd:* = _rc["stateData"];
            if (!sd) return;
            if (Boolean(sd["isStartMatch"]))
            {
                if (!_matchSince) _matchSince = now;
                if (now - _matchSince > MATCH_TIMEOUT)
                {
                    _matchSince = 0;
                    try { _rc["requestStopMatch"](); } catch (error:Error) { }
                    _nextActionAt = now + 4000;
                    status("匹配超时，重新开始");
                    return;
                }
                show("匹配中…");
                return;
            }
            _matchSince = 0;
            if (Boolean(sd["nowIsInRoom"]) || Boolean(sd["isInRoom"]))
            {
                if (!Boolean(sd["isInRoom"]))
                {
                    if (!_createAt) _createAt = now;
                    if (now - _createAt > CREATE_TIMEOUT)
                    {
                        try { sd["isInRoom"] = false; } catch (error2:Error) { }
                        _createAt = 0;
                        _nextActionAt = now + 5000;
                        status("建房超时，重新尝试");
                        return;
                    }
                    show("等待建房确认");
                    return;
                }
                _createAt = 0;
                if (now < _nextActionAt) { show("房间就绪"); return; }
                if (Boolean(sd["isRoomOwner"]))
                {
                    if (_cm && !Boolean(_cm["isPKOpen"]))
                    {
                        show("校场维护中，等待开放");
                        return;
                    }
                    if (!canEnterChannel())
                    {
                        show("擂台等级不符合该频道");
                        return;
                    }
                    try { _rc["requestStartMatch"](); } catch (error3:Error) { }
                    _nextActionAt = now + 4000;
                    status("已开始匹配");
                    return;
                }
                _nextActionAt = now + 3000;
                show("等待房主开始");
                return;
            }
            if (now < _nextActionAt) { show("准备进入校场"); return; }
            if (!canEnterChannel())
            {
                show("擂台等级不符合初级频道");
                return;
            }
            _nextActionAt = now + 6000;
            try
            {
                _rc["openAllPkRoomListPanel"](PK_ROOT, PK_SUB);
                _rc["setRoomType"](PK_ROOM_TYPE);
                _rc["requestCreatRoom"](PK_ROOM_TYPE, String(_gd["me"]["name"]) + "的房间", "");
            }
            catch (error4:Error) { }
            status("创建初级频道房间(副本" + PK_ROOM_TYPE + ")");
        }

        private function canEnterChannel():Boolean
        {
            var cls:* = def("control.compete.CompeteChannelDataControl");
            if (!cls) return true;
            var cdc:* = cls["getInstance"]();
            if (!cdc) return true;
            var ok:Boolean = true;
            try
            {
                if (!cdc["checkCanEnter"](PK_ROOM_TYPE)) ok = false;
                else if (!cdc["curSoulCanEnter"](PK_ROOM_TYPE)) ok = false;
            }
            catch (error:Error) { return true; }
            return ok;
        }

        private function hookEvaluateEvent():void
        {
            if (_eventHooked) return;
            var g:* = def("cfg.Global");
            if (!g) return;
            var bus:* = g["g_LocalEvents"];
            if (!bus) return;
            try
            {
                bus.addEventListener("EVALUATE_PANEL_OPEN", onEvaluateOpen);
                _eventHooked = true;
            }
            catch (error:Error) { }
        }

        private function onEvaluateOpen(event:Event):void
        {
            if (!_on) return;
            var now:int = getTimer();
            _closeEvaluateAt = now + 1500;
            scheduleLeave(now, 3500);
        }

        private function closeEvaluatePanel():void
        {
            try
            {
                if (!_cvc)
                {
                    var cls:* = def("control.compete.CompeteViewControl");
                    if (cls) _cvc = cls["getInstance"]();
                }
                if (_cvc) _cvc["hideCompeteEvaluate"]();
            }
            catch (error:Error) { }
        }

        // ===== 战斗 =====
        private function fightTick(now:int, me:*):void
        {
            if (_me !== me || _map != int(me["mapID"]) || _soul != int(me["soulID"]))
            {
                clearTarget();
                _me = me;
                _map = int(me["mapID"]);
                _soul = int(me["soulID"]);
                readAttackPosition();
            }
            if (_enemy && (_pm["m_playerList"]["getPlayer"](int(_enemy["id"])) !== _enemy ||
                dead(_enemy) || int(_enemy["mapID"]) != _map || int(_enemy["social"]) == int(me["social"])))
            {
                releaseKeys();
                _enemy = null;
                _jCombo = 0;
            }
            if (!_enemy) _enemy = nearestEnemy();
            if (!_enemy) { releaseKeys(); show("等待敌人"); return; }
            if (_attackKey) return;
            if (_turnUntil > now) return;
            if (_turnUntil) { setMove(0); _turnUntil = 0; }

            var mx:Number = Number(me["x"]);
            var my:Number = Number(me["y"]);
            var ex:Number = Number(_enemy["x"]);
            var ey:Number = Number(_enemy["y"]);
            var facing:int = ex > mx ? 1 : (ex < mx ? -1 : (Number(_enemy["panelDir"]) < 0 ? -1 : 1));
            var desiredX:Number = ex - facing * _distance;
            var desiredY:Number = ey - _yOffset;
            var dx:Number = desiredX - mx;
            var dy:Number = desiredY - my;
            if (Math.abs(dy) > Y_TOLERANCE)
            {
                setMove(int(_kc[dy > 0 ? "gMoveDownCode" : "gMoveUpCode"]));
                show("追进射程");
                return;
            }
            if (Math.abs(dx) > X_TOLERANCE)
            {
                setMove(int(_kc[dx > 0 ? "gMoveRightCode" : "gMoveLeftCode"]));
                show("追进射程");
                return;
            }
            setMove(0);
            var attackFacing:int = ex >= mx ? 1 : -1;
            if (int(me["panelDir"]) != attackFacing)
            {
                setMove(int(_kc[attackFacing > 0 ? "gMoveRightCode" : "gMoveLeftCode"]));
                setMove(0);
                _turnUntil = now + 35;
                show("朝向敌人");
                return;
            }
            if (now < _nextAttackAt) return;
            var key:int = readySkillKey(now);
            if (key)
            {
                _retry[key] = now + 600;
                pressAttack(key, now);
                _jCombo = 0;
                show("释放技能");
                return;
            }
            pressAttack(NORMAL_ATTACK, now);
            _jCombo++;
            if (_jCombo >= 4)
            {
                _jCombo = 0;
                _nextAttackAt += 140;
                show("J 普攻 4/4");
                return;
            }
            show("J 普攻 " + _jCombo + "/4");
        }

        private function nearestEnemy():*
        {
            var best:* = null;
            var distance:Number = Number.MAX_VALUE;
            for each (var player:* in _pm["m_playerList"]["values"])
            {
                if (player === _me || dead(player) || int(player["social"]) == int(_me["social"]) ||
                    int(player["mapID"]) != _map) continue;
                var dx:Number = Number(player["x"]) - Number(_me["x"]);
                var dy:Number = Number(player["y"]) - Number(_me["y"]);
                var len:Number = dx * dx + dy * dy;
                if (len < distance) { best = player; distance = len; }
            }
            return best;
        }

        private function readAttackPosition():void
        {
            _distance = DEFAULT_DISTANCE;
            _yOffset = 0;
            var ids:* = _skill["getSkillArrByKeyCode"](NORMAL_ATTACK, false);
            if (!ids) ids = _skill["getSkillArrByKeyCode"](int(_kc["gAttack_Code"]), false);
            if (!ids) return;
            for each (var id:int in ids)
            {
                var data:* = _gd["g_skillList"]["getSkill"](id);
                if (!data || int(data["hitTestMethod"]) != 1 || Number(data["rangeX"]) <= 0) continue;
                _distance = Math.max(18, Number(data["x"]) + Number(data["rangeX"]) / 2);
                _yOffset = Number(data["y"]) + Number(data["rangeY"]) / 2;
                break;
            }
        }

        private function readySkillKey(now:int):int
        {
            _chosenSkill = null;
            var fields:Array = ["gAttack_1Code", "gAttack_2Code", "gAttack_3Code", "gAttack_4Code", "gAttack_5Code", "gAttack_6Code"];
            for (var n:int = 0; n < fields.length; n++)
            {
                var index:int = (_skillCursor + n) % fields.length;
                var key:int = int(_kc[fields[index]]);
                if (key <= 0 || key == NORMAL_ATTACK || key == int(_kc["gAttack_Code"]) || Number(_retry[key]) > now) continue;
                var ids:* = _skill["getSkillArrByKeyCode"](key, false);
                if (!ids) continue;
                for each (var id:int in ids)
                {
                    var data:* = _gd["g_skillList"]["getSkill"](id);
                    if (usable(data))
                    {
                        _chosenSkill = data;
                        _skillCursor = (index + 1) % fields.length;
                        return key;
                    }
                }
            }
            return 0;
        }

        private function usable(data:*):Boolean
        {
            if (!data || !Boolean(data["castByKey"]) || Number(data["coolTime"]) > 0) return false;
            var action:int = int(read(_me, "buffActId", 0));
            if (!action) action = int(_me["actID"]);
            var forbidden:* = read(data, "forbidenAction", null);
            if (forbidden && forbidden.indexOf(int(_me["actID"])) >= 0) return false;
            var previous:* = read(data, "prevAction", null);
            if (previous && previous.length && previous.indexOf(action) < 0)
            {
                var skills:* = read(data, "prevSkill", null);
                if (previous.indexOf(0) < 0 || !skills || skills.indexOf(int(_me["curSkillID"])) < 0) return false;
            }
            if (Boolean(read(data, "onlyUseInNormal", false)) && int(_me["buffSoulId"]) > 0) return false;
            if (Boolean(read(data, "onlyUseInShapeChanged", false)) && int(_me["buffSoulId"]) == 0) return false;
            var buffs:* = read(data, "buffCheck", null);
            if (buffs && buffs.length && !_skill["releaseCheckBuff"](data)) return false;
            var cost:Number = Number(data["consumeMP"]);
            if (cost <= 0) return true;
            var resource:String = "MP";
            var type:int = int(data["consumeType"]);
            if (type == 1) resource = "iCurAMP";
            else if (type == 3) resource = "curCMP";
            else if (type == 5) resource = "iCurSPV";
            else if (type == 8) resource = "curEMP";
            else if (type == 9) resource = "curGMP";
            else if (type == 7) { resource = "HP"; cost = Math.ceil(cost / 10000 * Number(_me["maxHP"])); }
            var container:* = read(_me, "buffContainer", null);
            var less:* = container ? read(container, "skillLessCost", null) : null;
            var multiplier:* = less ? less[type == 1 ? 2 : 0] : null;
            if ((resource == "MP" || type == 1) && multiplier != null) cost = Math.ceil(cost * Number(multiplier));
            return Number(read(_me, resource, 0)) >= cost;
        }

        private function setMove(key:int):void
        {
            if (_moveKey == key) return;
            if (_moveKey) release(_moveKey);
            _moveKey = 0;
            if (key > 0 && !_kc["state"][key])
            {
                _moveKey = key;
                _kc["doKeyDown"](key);
                _move["key4DirectionMovePlayer"](key);
            }
        }

        private function pressAttack(key:int, now:int):void
        {
            if (_kc["state"][key]) return;
            var hold:int = 100;
            if (key != NORMAL_ATTACK && _chosenSkill && int(_chosenSkill["type"]) == 4)
            {
                var delay:int = int(_chosenSkill["hitDelay"]);
                hold = delay >= 500 ? Math.max(800, Math.min(4500, delay + 150)) : 3100;
            }
            _attackKey = key;
            _attackReleaseAt = now + hold;
            _nextAttackAt = _attackReleaseAt + 130;
            _kc["doKeyDown"](key);
        }

        private function releaseAttack():void
        {
            if (_attackKey) release(_attackKey);
            _attackKey = 0;
        }

        private function release(key:int):void
        {
            try { _kc["doKeyUp"](key); } catch (error:Error) { }
            try { _kc["state"][key] = false; } catch (error2:Error) { }
        }

        private function releaseKeys():void
        {
            setMove(0);
            releaseAttack();
            _turnUntil = 0;
        }

        private function clearTarget():void
        {
            releaseKeys();
            _me = _enemy = null;
            _retry = {};
            _jCombo = 0;
        }

        private function dead(player:*):Boolean { return Boolean(player["isDead"]) || Number(player["HP"]) <= 0; }

        // 隐藏“点击这里 返回神将世界哦！！”引导遮罩；同时兜底关闭结算面板
        private function killGuideOverlay(now:int):void
        {
            if (now < _guideScanAt) return;
            _guideScanAt = now + 700;
            _evalFound = false;
            try { scanGuide(_stage, 0); }
            catch (error:Error) { }
            if (_evalFound)
            {
                if (!_evalSince) _evalSince = now;
                else if (now - _evalSince > 1500)
                {
                    _evalSince = 0;
                    closeEvaluatePanel();
                    scheduleLeave(now, 2500);
                }
            }
            else
            {
                _evalSince = 0;
            }
        }

        private function scanGuide(node:DisplayObject, depth:int):Boolean
        {
            if (depth > 12) return false;
            if (!_evalFound && node && getQualifiedClassName(node) == "ui.compete::CompeteEvaluatePanel")
                _evalFound = true;
            if (node is TextField)
            {
                var tf:TextField = node as TextField;
                var txt:String = tf.text;
                if (txt && (txt.indexOf("返回神将世界") >= 0 || txt.indexOf("神将世界哦") >= 0))
                {
                    // 向上最多 3 层、且每层子节点不多的容器，避免误关整个界面层。
                    var target:DisplayObject = node;
                    var steps:int = 0;
                    while (steps < 3)
                    {
                        var p:DisplayObjectContainer = target.parent as DisplayObjectContainer;
                        if (!p || p == _stage || p.numChildren > 4) break;
                        target = p;
                        steps++;
                    }
                    if (target.visible && target.parent != null)
                    {
                        target.visible = false;
                        status("已隐藏引导遮罩");
                    }
                    return false;
                }
            }
            var c:DisplayObjectContainer = node as DisplayObjectContainer;
            if (c)
            {
                for (var i:int = 0; i < c.numChildren; i++)
                {
                    if (scanGuide(c.getChildAt(i), depth + 1)) return true;
                }
            }
            return false;
        }

        public function stop(message:String):void
        {
            _on = false;
            clearTarget();
            if (_tick >= 0) { clearInterval(_tick); _tick = -1; }
            status(message);
        }

        private function onDeactivate(event:Event):void { if (_on) stop("窗口失焦，已停止"); }

        private function show(message:String):void
        {
            _message = message;
            if (getTimer() >= _renderAt) { notifyStatus(); _renderAt = getTimer() + 250; }
            // 战斗中的高频状态最多 5 秒打一条，足够排查问题又不刷屏
            if (_log != null && getTimer() - _showLogAt > 5000)
            {
                _showLogAt = getTimer();
                _log("[F6校场] " + message + (enemyId() >= 0 ? "　目标=" + enemyId() : "")
                    + "　已开" + _matchCount + "场");
            }
        }

        private function enemyId():int
        {
            return _enemy ? int(read(_enemy, "id", -1)) : -1;
        }

        private function status(message:String):void
        {
            _message = message;
            notifyStatus();
            if (_log != null)
            {
                _log("[F6校场] " + message + "　已开" + _matchCount + "场");
                return;
            }
            try
            {
                var log:URLLoader = new URLLoader();
                log.addEventListener(IOErrorEvent.IO_ERROR, function(event:Event):void {});
                log.addEventListener(SecurityErrorEvent.SECURITY_ERROR, function(event:Event):void {});
                var request:URLRequest = new URLRequest("/www_sjsj/myt/hook-log");
                request.method = URLRequestMethod.POST;
                request.contentType = "text/plain;charset=UTF-8";
                request.data = "[一键PK] " + message + "\n";
                log.load(request);
            }
            catch (error:Error) { }
        }

        private function notifyStatus():void
        {
            if (_statusChanged != null) _statusChanged();
        }

        private function read(object:*, key:String, fallback:*):*
        {
            try { var value:* = object[key]; return value === undefined ? fallback : value; }
            catch (error:Error) { return fallback; }
        }

        private function def(name:String):*
        {
            try { return getDefinitionByName(name); } catch (error:Error) { return null; }
        }
    }
}
