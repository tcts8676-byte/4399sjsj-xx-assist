package
{
    import flash.display.DisplayObject;
    import flash.display.DisplayObjectContainer;
    import flash.display.MovieClip;
    import flash.display.Sprite;
    import flash.display.Stage;
    import flash.events.MouseEvent;
    import flash.net.URLLoader;
    import flash.net.URLLoaderDataFormat;
    import flash.net.URLRequest;
    import flash.net.URLRequestMethod;
    import flash.text.TextField;
    import flash.text.TextFormat;
    import flash.utils.clearInterval;
    import flash.utils.getDefinitionByName;
    import flash.utils.getTimer;
    import flash.utils.setInterval;

    public class mythkF5
    {
        // ===== 状态 =====
        private static const ST_SYNC:int = 0;      // 请求1128同步灵力/数据
        private static const ST_OPEN:int = 1;      // 打开捕捉面板
        private static const ST_SELECT:int = 2;    // 选魂并点进入
        private static const ST_WAITMAP:int = 3;   // 等待地图打开（1131回包）
        private static const ST_PLAY:int = 4;      // 地图内自动抓取
        private static const ST_EVAL:int = 5;      // 结算窗点击确认

        private static const TICK_MS:int = 50;
        private static const SCAN_MS:int = 250;
        private static const SYNC_WAIT:int = 1500;
        private static const OPEN_WAIT:int = 8000;
        private static const WAITMAP_TIMEOUT:int = 15000;
        private static const EVAL_TIMEOUT:int = 6000;
        private static const POWER_REQ_MS:int = 20000;
        private static const PRESS_MAX_MS:int = 3500;
        private static const BLOCK_LOG_MS:int = 15000;
        private static const SELECT_RETRY_MS:int = 3000;
        private static const POWER_ZERO_MS:int = 5000;
        private static const DEFAULT_LO:int = 350;
        private static const DEFAULT_HI:int = 650;
        private static const POWER_MAX:int = 5;

        private var _stage:Stage;
        private var _t0:int;
        private var _on:Boolean = false;
        private var _state:int = ST_SYNC;
        private var _since:int = 0;
        private var _tickId:int = -1;
        private var _lastScanAt:int = 0;
        private var _lastPowerRead:int = 0;
        private var _lastPowerReq:int = 0;
        private var _blockLogAt:int = 0;
        private var _selectHoldUntil:int = 0;
        private var _openLastTry:int = -OPEN_WAIT;
        private var _loadLogAt:int = 0;
        private var _evalSureAt:int = 0;
        private var _lastEvalClick:int = 0;
        private var _msg:String = "";
        private var _hooked:Boolean = false;

        // 扫描缓存的窗口
        private var _panel:* = null;
        private var _map:* = null;
        private var _evalWin:* = null;
        private var _appr:* = null;
        private var _prompt:* = null;

        // 类引用（延迟解析）
        private var _cPanel:* = null;
        private var _cMap:* = null;
        private var _cEval:* = null;
        private var _cAppr:* = null;
        private var _cPrompt:* = null;
        private var _cGodItem:* = null;
        private var _cEvEvent:* = null;
        private var _cSend:* = null;
        private var _cCtrl:* = null;

        // 次数统计
        private var _dayTotal:int = 0;
        private var _dayCatch:int = 0;
        private var _allCatch:int = 0;
        private var _stopReason:String = "";

        private var _power:int = 0;
        private var _powerZeroAt:int = 0;
        private var _lastHeartbeatAt:int = 0;
        private var _lastErrLogAt:int = 0;
        private var _lastCandKey:String = "";

        // 窗口出现跟踪（日志用）
        private var _lp:* = null;
        private var _lmap:* = null;
        private var _lev:* = null;
        private var _lapp:* = null;

        // 选魂
        private var _soulId:int = 0;
        private var _soulData:* = null;

        // 抓取
        private var _held:DisplayObject = null;
        private var _heldType:int = 0;
        private var _heldAt:int = 0;
        private var _winLo:int = DEFAULT_LO;
        private var _winHi:int = DEFAULT_HI;
        private var _winLocked:Boolean = false;
        private var _energyMC:DisplayObject = null;
        private var _mapPrev:Boolean = false;

        // F5 说明面板
        private var _hp:Sprite = null;
        private var _hpTitle:TextField = null;
        private var _hpStatus:TextField = null;
        private var _hpShown:Boolean = false;
        private var _hpPoll:int = -1;
        private var _hpDragging:Boolean = false;
        private var _hpDragX:Number = 0;
        private var _hpDragY:Number = 0;

        public function mythkF5(stage:Stage)
        {
            super();
            _stage = stage;
            _t0 = getTimer();
        }

        // ===== 开关 =====
        public function toggleCapture():void
        {
            if (_on)
            {
                stopByScript("手动关闭", false);
                return;
            }
            resolveClasses();
            mkInstallHooks();
            _on = true;
            _dayTotal = 0;
            _dayCatch = 0;
            _stopReason = "";
            _held = null;
            _soulData = null;
            _powerZeroAt = 0;
            _blockLogAt = 0;
            _selectHoldUntil = 0;
            _evalSureAt = 0;
            _lastEvalClick = 0;
            _openLastTry = -OPEN_WAIT;
            _lastScanAt = 0;
            _lastCandKey = "";
            _power = readPower();
            _lastPowerReq = getTimer();
            _lastPowerRead = getTimer();
            _lastHeartbeatAt = getTimer();
            setState(ST_SYNC);
            requestPower("启动");
            logLine("魂器捕捉已开启（灵力=" + _power + "）");
            _msg = "运行中";
            showPanel();
            if (_tickId < 0)
            {
                _tickId = setInterval(tick, TICK_MS);
            }
        }

        public function stopCapture(reason:String):void
        {
            stopByScript(reason, false);
        }

        public function get capturing():Boolean { return _on; }

        private function stopByScript(reason:String, keepPanel:Boolean):void
        {
            if (!_on)
            {
                return;
            }
            _on = false;
            if (_tickId >= 0)
            {
                clearInterval(_tickId);
                _tickId = -1;
            }
            if (_held)
            {
                releaseHeld("脚本停止");
            }
            _stopReason = reason;
            if (!keepPanel)
            {
                hideHelp();
            }
            else if (_hpShown)
            {
                refreshHelp();
            }
            logLine("魂器捕捉已停止：" + reason + "（累计 " + _dayTotal + " 轮 捕获 " + _dayCatch + " 次）");
            _msg = "已停止：" + reason;
        }

        public function showHelp():void
        {
            if (_hpShown)
            {
                hideHelp();
                return;
            }
            showPanel();
        }

        private function showPanel():void
        {
            if (!_hp)
            {
                buildHelp();
            }
            _hp.x = 560;
            _hp.y = 60;
            _stage.addChild(_hp);
            _hpShown = true;
            refreshHelp();
            if (_hpPoll < 0)
            {
                _hpPoll = setInterval(refreshHelp, 1000);
            }
            _stage.addEventListener(MouseEvent.MOUSE_MOVE, onHpDragMove);
            _stage.addEventListener(MouseEvent.MOUSE_UP, onHpDragEnd);
        }

        // ===== 主循环 =====
        private function tick():void
        {
            if (!_on)
            {
                return;
            }
            var now:int = getTimer();
            try
            {
                tickBody(now);
            }
            catch (err:Error)
            {
                if (now - _lastErrLogAt >= 5000)
                {
                    _lastErrLogAt = now;
                    _msg = "tick异常：" + err.message;
                    logLine(_msg);
                }
            }
        }

        private function tickBody(now:int):void
        {
            if (now - _lastScanAt >= SCAN_MS)
            {
                _lastScanAt = now;
                scan();
            }
            else
            {
                invalidate();
            }
            winLog();
            if (now - _lastPowerRead >= 1000)
            {
                _lastPowerRead = now;
                _power = readPower();
            }
            if (now - _lastPowerReq >= POWER_REQ_MS)
            {
                requestPower("周期同步");
            }
            if (now - _lastHeartbeatAt >= 60000)
            {
                _lastHeartbeatAt = now;
                logLine("♥ 心跳 状态=" + stName() + " 灵力=" + _power + " 地图=" + (_map ? "有" : "无") + " 面板=" + (_panel ? "有" : "无") + " 累计=" + _dayTotal + " 捕获=" + _dayCatch + (_msg ? (" " + _msg) : ""));
            }
            if (_prompt)
            {
                handlePrompt();
                return;
            }
            if (_appr)
            {
                closeWindow(_appr, "鉴定窗");
                return;
            }
            if (_evalWin)
            {
                handleEval(now);
                return;
            }
            if (_state == ST_EVAL)
            {
                _evalSureAt = 0;
                setState(ST_SYNC);
                logLine("结算完成→重新同步");
                return;
            }
            if (_map)
            {
                if (_state == ST_WAITMAP)
                {
                    countRound();
                    _mapPrev = true;
                    setState(ST_PLAY);
                    _msg = "捕捉进行中";
                }
                else if (_state == ST_PLAY)
                {
                    playTick(now);
                }
                else
                {
                    _mapPrev = true;
                    setState(ST_PLAY);
                    logLine("检测到进行中的捕捉地图→接管");
                }
                return;
            }
            if (_state == ST_WAITMAP)
            {
                if (now - _since >= WAITMAP_TIMEOUT)
                {
                    setState(ST_SYNC);
                    requestPower("进图超时");
                    logLine("进图超时 " + WAITMAP_TIMEOUT + "ms 未打开地图→重新同步");
                }
                return;
            }
            if (_state == ST_PLAY)
            {
                _held = null;
                _energyMC = null;
                setState(ST_SYNC);
                requestPower("地图关闭");
                logLine("地图已关闭→重新同步");
                return;
            }
            switch (_state)
            {
                case ST_SYNC:
                    stateSync(now);
                    break;
                case ST_OPEN:
                    stateOpen(now);
                    break;
                case ST_SELECT:
                    stateSelect(now);
                    break;
            }
        }

        private function winLog():void
        {
            if (_panel != _lp)
            {
                _lp = _panel;
                if (_panel)
                {
                    logLine("◈ 捕捉面板出现");
                }
            }
            if (_map != _lmap)
            {
                if (_map)
                {
                    logLine("◈ 捕捉地图出现");
                    _lastCandKey = "";
                }
                else
                {
                    logLine("◈ 捕捉地图消失");
                }
                _lmap = _map;
            }
            if (_evalWin != _lev)
            {
                _lev = _evalWin;
                if (_evalWin)
                {
                    logLine("◈ 结算窗出现");
                }
            }
            if (_appr != _lapp)
            {
                _lapp = _appr;
                if (_appr)
                {
                    logLine("◈ 鉴定窗出现");
                }
            }
        }

        private function stateSync(now:int):void
        {
            if (now - _since < SYNC_WAIT)
            {
                return;
            }
            _power = readPower();
            logLine("同步完成 灵力=" + _power);
            setState(ST_OPEN);
        }

        private function stateOpen(now:int):void
        {
            if (panelOpen())
            {
                setState(ST_SELECT);
                logLine("捕捉面板已打开→选魂");
                return;
            }
            if (now - _openLastTry >= OPEN_WAIT)
            {
                _openLastTry = now;
                openPanel();
            }
        }

        private function stateSelect(now:int):void
        {
            if (now < _selectHoldUntil)
            {
                return;
            }
            var p:* = getPanel();
            if (!p)
            {
                setState(ST_OPEN);
                return;
            }
            var begin:* = zcFindChildByName(p as DisplayObjectContainer, "fla_btnBegin");
            if (!begin)
            {
                if (now - _since > OPEN_WAIT && now - _loadLogAt >= OPEN_WAIT)
                {
                    _loadLogAt = now;
                    logLine("面板尚未加载完成，等待 fla_btnBegin");
                }
                return;
            }
            if (_power <= 0)
            {
                blockLog(now, "灵力不足(power=" + _power + ")，核查后仍为0则停止");
                if (_powerZeroAt == 0)
                {
                    _powerZeroAt = now;
                    requestPower("灵力为0核查");
                    return;
                }
                if (now - _powerZeroAt < POWER_ZERO_MS)
                {
                    if (now - _lastPowerReq >= 3000)
                    {
                        requestPower("灵力为0核查");
                    }
                    return;
                }
                _power = readPower();
                if (_power <= 0)
                {
                    stopByScript("灵力用尽(power=0)", true);
                    return;
                }
                _powerZeroAt = 0;
                blockLog(now, "灵力恢复 power=" + _power);
                return;
            }
            _powerZeroAt = 0;
            var data:* = pickSoul();
            if (!data)
            {
                blockLog(now, "没有可用的捕捉武魂（出战/备席/列表均无可捕捉）");
                return;
            }
            var soulId:int = int(data["itemId"]);
            try
            {
                if (_cEvEvent)
                {
                    p.dispatchEvent(new _cEvEvent("GodWeaponChange", data));
                }
                var ctrl:* = gcCtrl();
                if (ctrl)
                {
                    ctrl["iSeletedSoulId"] = soulId;
                    ctrl["iMapId"] = int(data["SenceID"]);
                }
            }
            catch (err:Error)
            {
                logLine("派发选魂事件异常：" + err.message);
                return;
            }
            if (ctrl && ctrl["isSendMsg"])
            {
                return;
            }
            begin.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true, false, 0, 0, null, false, false, false, false, 1));
            setState(ST_WAITMAP);
            _soulId = soulId;
            _soulData = data;
            _msg = "已请求进入 soulId=" + soulId;
            logLine("点击进入捕捉 soulId=" + soulId + " 名=" + String(data["GodName"]) + " 场景=" + int(data["SenceID"]));
        }

        // ===== 抓取 =====
        private function playTick(now:int):void
        {
            if (!_map)
            {
                return;
            }
            if (!_held)
            {
                tryPickGod(now);
                return;
            }
            var held:DisplayObject = _held;
            var godCls:* = _cGodItem;
            var alive:Boolean = held.parent != null;
            if (alive && godCls && (held is godCls))
            {
                try
                {
                    if (Boolean(held["isTimeOver"]()) || !Boolean(held["isShowLigthning"]()))
                    {
                        alive = false;
                    }
                }
                catch (err:Error)
                {
                    alive = false;
                }
            }
            if (!alive)
            {
                _held = null;
                return;
            }
            if (!_soulData)
            {
                refreshSoulData();
            }
            var pmc:MovieClip = findProgress(held);
            if (!pmc)
            {
                if (now - _heldAt > 2000)
                {
                    logLine("进度条消失，判定已松开 type=" + _heldType);
                    _held = null;
                }
                return;
            }
            if (!_winLocked)
            {
                var mk:Object = readMarkWindow(pmc);
                if (mk)
                {
                    _winLo = int(mk["min"]);
                    _winHi = int(mk["max"]);
                    _winLocked = true;
                    logLine("采用进度条标记窗口 [" + _winLo + "," + _winHi + "]");
                }
            }
            var res:Object = readValue(pmc, 1000);
            if (res && shouldRelease(res, _winLo, _winHi))
            {
                releaseHeld("命中 v=" + (int(res["exact"]) >= 0 ? String(int(res["exact"])) : ("~" + int(res["mid"]))));
                return;
            }
            if (now - _heldAt >= PRESS_MAX_MS)
            {
                releaseHeld("超时" + PRESS_MAX_MS + "ms");
            }
        }

        private function tryPickGod(now:int):void
        {
            var godCls:* = _cGodItem;
            var holder:* = zcFindChildByName(_map as DisplayObjectContainer, "fla_mcGod");
            if (!godCls || !holder)
            {
                return;
            }
            if (!_soulData)
            {
                refreshSoulData();
            }
            var container:DisplayObjectContainer = holder as DisplayObjectContainer;
            if (!container)
            {
                return;
            }
            var best:DisplayObject = null;
            var bestType:int = 0;
            var cands:Array = [];
            var n:int = container.numChildren;
            var i:int;
            var c:DisplayObject;
            var t:int;
            var inner:DisplayObject;
            for (i = 0; i < n; i++)
            {
                c = container.getChildAt(i);
                if (!(c is godCls))
                {
                    continue;
                }
                try
                {
                    if (Boolean(c["isTimeOver"]()))
                    {
                        continue;
                    }
                    inner = (c as DisplayObjectContainer).getChildAt(0);
                    t = inner is MovieClip ? MovieClip(inner).currentFrame : 0;
                }
                catch (err:Error)
                {
                    continue;
                }
                if (t < 2 || t > 5)
                {
                    continue;
                }
                cands.push(t);
                if (t > bestType)
                {
                    bestType = t;
                    best = c;
                }
            }
            if (cands.length > 1)
            {
                cands.sort(Array.NUMERIC);
                cands.reverse();
            }
            var candKey:String = cands.join(",");
            if (candKey != _lastCandKey)
            {
                _lastCandKey = candKey;
                logLine(candKey ? ("场上候选 type=" + candKey) : "场上无可抓候选");
            }
            if (!best)
            {
                return;
            }
            var row:Array = getRow(bestType);
            var minV:int = row ? int(row[1]) : DEFAULT_LO;
            var maxV:int = row ? int(row[2]) : DEFAULT_HI;
            var speed:int = row ? int(row[0]) : 0;
            var need:Number = (speed > 0 && minV > 0) ? (40.0 * minV / speed + 10000) : 30000;
            if (need > 55000)
            {
                need = 55000;
            }
            var e:Object = readEnergy();
            if (e)
            {
                var ev:Number = int(e["exact"]) >= 0 ? Number(e["exact"]) : Number(e["mid"]);
                if (ev < need)
                {
                    blockLog(now, "等待能量 " + int(ev) + "/" + int(need));
                    return;
                }
            }
            _held = best;
            _heldType = bestType;
            _winLo = minV;
            _winHi = maxV;
            _winLocked = row != null;
            _heldAt = now;
            best.dispatchEvent(new MouseEvent(MouseEvent.MOUSE_DOWN, true, false, 0, 0, null, false, false, false, false, 1));
            _msg = "按下 type=" + bestType + " 窗口[" + minV + "," + maxV + "]";
            logLine(_msg + (row ? "" : "（无配置，兜底窗口）"));
        }

        private function releaseHeld(reason:String):void
        {
            if (!_held)
            {
                return;
            }
            logLine("松开 type=" + _heldType + " 窗口[" + _winLo + "," + _winHi + "] 原因：" + reason);
            _held.dispatchEvent(new MouseEvent(MouseEvent.MOUSE_UP, true, false, 0, 0, null, false, false, false, false, 1));
            _held = null;
            _msg = "已松开(" + reason + ")";
        }

        private function findProgress(god:DisplayObject):MovieClip
        {
            var holder:DisplayObjectContainer = god.parent as DisplayObjectContainer;
            if (!holder)
            {
                return null;
            }
            var godCls:* = _cGodItem;
            var best:MovieClip = null;
            var bestD:Number = 1e18;
            var n:int = holder.numChildren;
            var i:int;
            var c:DisplayObject;
            var mc:MovieClip;
            var dx:Number;
            var dy:Number;
            var d:Number;
            for (i = 0; i < n; i++)
            {
                c = holder.getChildAt(i);
                if (godCls && (c is godCls))
                {
                    continue;
                }
                mc = c as MovieClip;
                if (!mc || !mc.visible)
                {
                    continue;
                }
                dx = mc.x - god.x;
                dy = mc.y - (god.y - 30);
                d = dx * dx + dy * dy;
                if (d < bestD)
                {
                    bestD = d;
                    best = mc;
                }
            }
            return best;
        }

        private function readValue(mc:MovieClip, maxValue:int):Object
        {
            try
            {
                if (mc.hasOwnProperty("fla_txtCount"))
                {
                    var tf:* = mc["fla_txtCount"];
                    if (tf is TextField)
                    {
                        var s:String = TextField(tf).text;
                        var idx:int = s.indexOf("/");
                        var head:String = idx >= 0 ? s.substring(0, idx) : s;
                        var v:Number = parseFloat(head);
                        if (!isNaN(v))
                        {
                            return { exact: int(v), lo: v, hi: v, mid: v };
                        }
                    }
                }
            }
            catch (err:Error)
            {
            }
            var totalFrames:int = mc.totalFrames;
            if (totalFrames < 1)
            {
                totalFrames = 1;
            }
            var frame:int = mc.currentFrame;
            var lo:Number = (frame <= 1) ? 0 : (frame * maxValue / totalFrames);
            var hi:Number = Math.min(maxValue, (frame + 1) * maxValue / totalFrames);
            return { exact: -1, lo: lo, hi: hi, mid: (lo + hi) / 2 };
        }

        private function shouldRelease(res:Object, minV:int, maxV:int):Boolean
        {
            var exact:int = int(res["exact"]);
            if (exact >= 0)
            {
                return exact >= minV && exact <= maxV;
            }
            var lo:Number = Number(res["lo"]);
            var hi:Number = Number(res["hi"]);
            var mid:Number = Number(res["mid"]);
            if (lo >= minV && hi <= maxV)
            {
                return true;
            }
            return mid >= minV && mid <= maxV;
        }

        private function readMarkWindow(pmc:MovieClip):Object
        {
            try
            {
                if (!pmc.hasOwnProperty("fla_mcMark"))
                {
                    return null;
                }
                var mark:* = pmc["fla_mcMark"];
                if (!mark)
                {
                    return null;
                }
                var mn:int = Math.round((Number(mark["x"]) - 13) / 0.18);
                var mx:int = Math.round(mn + Number(mark["width"]) / 0.167);
                if (mn < 0)
                {
                    mn = 0;
                }
                if (mx > 1000)
                {
                    mx = 1000;
                }
                if (mn > mx)
                {
                    return null;
                }
                return { min: mn, max: mx };
            }
            catch (err:Error)
            {
            }
            return null;
        }

        private function readEnergy():Object
        {
            if (!_map)
            {
                return null;
            }
            if (!_energyMC || _energyMC.stage == null)
            {
                _energyMC = zcFindChildByName(_map as DisplayObjectContainer, "fla_mcProgress");
            }
            var mc:MovieClip = _energyMC as MovieClip;
            if (!mc)
            {
                return null;
            }
            return readValue(mc, 60000);
        }

        private function getRow(type:int):Array
        {
            try
            {
                if (!_soulData)
                {
                    return null;
                }
                var prog:* = _soulData["Progress"];
                if (!prog)
                {
                    return null;
                }
                var row:* = prog[type - 1];
                if (!row)
                {
                    return null;
                }
                var sp:int = int(row[0]);
                var mn:int = int(row[1]);
                var mx:int = int(row[2]);
                if (mn < 0 || mx > 1000 || mn > mx)
                {
                    return null;
                }
                return [sp, mn, mx];
            }
            catch (err:Error)
            {
            }
            return null;
        }

        private function refreshSoulData():void
        {
            try
            {
                var ctrl:* = gcCtrl();
                if (ctrl)
                {
                    var d:* = ctrl["getCatchGodDataBySoulId"](int(ctrl["iSeletedSoulId"]));
                    if (d)
                    {
                        _soulData = d;
                    }
                }
            }
            catch (err:Error)
            {
            }
        }

        // ===== 选魂 =====
        private function pickSoul():*
        {
            try
            {
                var ctrl:* = gcCtrl();
                if (!ctrl)
                {
                    return null;
                }
                var list:* = ctrl["getList"]();
                if (!list)
                {
                    return null;
                }
                var eq:Array = equippedPickList();
                var pass:int;
                var ignoreOpen:Boolean;
                var d:*;
                var i:int;
                for (pass = 0; pass < 2; pass++)
                {
                    ignoreOpen = pass == 1;
                    for (i = 0; i < eq.length; i++)
                    {
                        d = findByItemIdEq(list, int(eq[i]["id"]), ignoreOpen);
                        if (d)
                        {
                            logLine("选魂来源=" + String(eq[i]["label"]) + " itemId=" + int(eq[i]["id"]));
                            return d;
                        }
                    }
                    d = findFirst(list, ignoreOpen);
                    if (d)
                    {
                        logLine("选魂来源=列表首个 itemId=" + int(d["itemId"]));
                        return d;
                    }
                }
            }
            catch (err:Error)
            {
                logLine("选魂异常：" + err.message);
            }
            return null;
        }

        private function equippedPickList():Array
        {
            var out:Array = [];
            try
            {
                var sm:* = def("data.soul.SoulModel");
                var gd:* = def("data.GameData");
                if (!sm || !gd)
                {
                    return out;
                }
                var inst:* = sm["getInstance"]();
                var battleSlot:int = int(gd["me"]["slotID"]);
                var slot:*;
                if (battleSlot > 0)
                {
                    slot = inst["getSoul"](battleSlot);
                    if (slot)
                    {
                        out.push({ id: int(slot["itemId"]), label: "出战(slot=" + battleSlot + ")" });
                    }
                }
                var s:int;
                for (s = 1; s <= 4; s++)
                {
                    if (s == battleSlot)
                    {
                        continue;
                    }
                    slot = inst["getSoul"](s);
                    if (slot)
                    {
                        out.push({ id: int(slot["itemId"]), label: "备战席(slot=" + s + ")" });
                    }
                }
            }
            catch (err:Error)
            {
                logLine("读取装备武魂异常：" + err.message);
            }
            return out;
        }

        private function soulValidEq(d:*, ignoreOpen:Boolean):Boolean
        {
            if (!d)
            {
                return false;
            }
            try
            {
                if (!ignoreOpen && int(d["IsOpen"]) != 1)
                {
                    return false;
                }
                var gd:* = def("data.GameData");
                if (!gd)
                {
                    return false;
                }
                var key:* = gd["g_soulKeyBox"]["getValue"](int(d["itemId"]));
                if (!key)
                {
                    return false;
                }
                return true;
            }
            catch (err:Error)
            {
            }
            return false;
        }

        private function soulValid(d:*, ignoreOpen:Boolean):Boolean
        {
            if (!d)
            {
                return false;
            }
            try
            {
                if (!ignoreOpen && int(d["IsOpen"]) != 1)
                {
                    return false;
                }
                var gd:* = def("data.GameData");
                if (!gd)
                {
                    return false;
                }
                var key:* = gd["g_soulKeyBox"]["getValue"](int(d["itemId"]));
                if (!key)
                {
                    return false;
                }
                var items:* = gd["g_goodsList"]["getAllItemsByItemId"](int(d["itemId"]));
                if (!items || int(items["length"]) <= 0)
                {
                    return false;
                }
                return true;
            }
            catch (err:Error)
            {
            }
            return false;
        }

        private function findByItemId(list:*, itemId:int, ignoreOpen:Boolean):*
        {
            var n:int = int(list["length"]);
            var i:int;
            var d:*;
            for (i = 0; i < n; i++)
            {
                d = list[i];
                if (int(d["itemId"]) == itemId && soulValid(d, ignoreOpen))
                {
                    return d;
                }
            }
            return null;
        }

        private function findByItemIdEq(list:*, itemId:int, ignoreOpen:Boolean):*
        {
            var n:int = int(list["length"]);
            var i:int;
            var d:*;
            for (i = 0; i < n; i++)
            {
                d = list[i];
                if (int(d["itemId"]) == itemId && soulValidEq(d, ignoreOpen))
                {
                    return d;
                }
            }
            return null;
        }

        private function findFirst(list:*, ignoreOpen:Boolean):*
        {
            var n:int = int(list["length"]);
            var i:int;
            var d:*;
            for (i = 0; i < n; i++)
            {
                d = list[i];
                if (soulValid(d, ignoreOpen))
                {
                    return d;
                }
            }
            return null;
        }

        // ===== 结算 / 弹窗 =====
        private function handleEval(now:int):void
        {
            setState(ST_EVAL);
            if (_evalSureAt == 0)
            {
                _evalSureAt = now;
            }
            var btn:* = zcFindChildByName(_evalWin as DisplayObjectContainer, "fla_btnSure");
            if (btn && now - _lastEvalClick >= 500)
            {
                _lastEvalClick = now;
                btn.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true, false, 0, 0, null, false, false, false, false, 1));
                logLine("已点击结算确认");
                return;
            }
            if (!btn && now - _evalSureAt > EVAL_TIMEOUT)
            {
                logLine("结算窗超时未找到按钮→关闭");
                closeWindow(_evalWin, "结算窗");
                _evalSureAt = 0;
            }
        }

        private function handlePrompt():void
        {
            try
            {
                var flags:int = 0;
                try
                {
                    flags = int(_prompt["buttonFlags"]);
                }
                catch (e0:Error)
                {
                }
                var names:Array;
                if (flags & 2)
                {
                    names = ["NO"];
                }
                else if (flags & 8)
                {
                    names = ["CANCEL"];
                }
                else if (flags & 4)
                {
                    names = ["OK"];
                }
                else if (flags & 1)
                {
                    names = ["YES"];
                }
                else
                {
                    names = ["NO", "CANCEL", "OK", "YES"];
                }
                var ptxt:String = promptText(_prompt as DisplayObjectContainer);
                var b:DisplayObject = null;
                var i:int;
                for (i = 0; i < names.length; i++)
                {
                    b = zcFindChildByName(_prompt as DisplayObjectContainer, String(names[i]));
                    if (b)
                    {
                        break;
                    }
                }
                if (b)
                {
                    logLine("自动关闭弹窗 按钮=" + b.name + (ptxt ? (" 文本=" + ptxt) : ""));
                    b.dispatchEvent(new MouseEvent(MouseEvent.CLICK, true, false, 0, 0, null, false, false, false, false, 1));
                }
                else
                {
                    logLine("关闭弹窗（无匹配按钮）" + (ptxt ? (" 文本=" + ptxt) : ""));
                    closeWindow(_prompt, "弹窗");
                }
            }
            catch (err:Error)
            {
                logLine("处理弹窗异常：" + err.message);
            }
            _prompt = null;
        }

        private function promptText(root:DisplayObjectContainer):String
        {
            var parts:Array = [];
            try
            {
                collectTexts(root, parts);
            }
            catch (err:Error)
            {
            }
            var s:String = parts.join(" ");
            s = s.replace(/\s+/g, " ");
            if (s.length > 80)
            {
                s = s.substring(0, 80) + "...";
            }
            return s;
        }

        private function collectTexts(c:DisplayObjectContainer, out:Array):void
        {
            if (!c)
            {
                return;
            }
            var n:int = c.numChildren;
            var i:int;
            var ch:DisplayObject;
            var t:String;
            for (i = 0; i < n; i++)
            {
                ch = c.getChildAt(i);
                if (ch is TextField)
                {
                    t = TextField(ch).text;
                    if (t && t.length > 0)
                    {
                        out.push(t);
                    }
                }
                else if (ch is DisplayObjectContainer)
                {
                    collectTexts(ch as DisplayObjectContainer, out);
                }
            }
        }

        private function closeWindow(w:*, label:String):void
        {
            try
            {
                w["windowClose"]();
                logLine("已关闭" + label);
            }
            catch (err:Error)
            {
                logLine("关闭" + label + "异常：" + err.message);
            }
        }

        // ===== 扫描 =====
        private function scan():void
        {
            resolveClasses();
            var found:Object = {};
            scanDFS(_stage as DisplayObjectContainer, found);
            _panel = found["p"];
            _map = found["m"];
            _evalWin = found["e"];
            _appr = found["a"];
            _prompt = found["q"];
            try
            {
                var gp:* = getPanel();
                if (gp)
                {
                    _panel = gp;
                }
            }
            catch (err:Error)
            {
            }
        }

        private function scanDFS(root:DisplayObjectContainer, found:Object):void
        {
            if (!root)
            {
                return;
            }
            var n:int = root.numChildren;
            var i:int;
            var c:DisplayObject;
            for (i = 0; i < n; i++)
            {
                c = root.getChildAt(i);
                if (!found["p"] && _cPanel && (c is _cPanel))
                {
                    found["p"] = c;
                    continue;
                }
                if (!found["m"] && _cMap && (c is _cMap))
                {
                    found["m"] = c;
                    continue;
                }
                if (!found["e"] && _cEval && (c is _cEval))
                {
                    found["e"] = c;
                    continue;
                }
                if (!found["a"] && _cAppr && (c is _cAppr))
                {
                    found["a"] = c;
                    continue;
                }
                if (!found["q"] && _cPrompt && (c is _cPrompt))
                {
                    found["q"] = c;
                    continue;
                }
                if (c is DisplayObjectContainer)
                {
                    scanDFS(c as DisplayObjectContainer, found);
                }
            }
        }

        private function invalidate():void
        {
            if (_panel && _panel.stage == null)
            {
                _panel = null;
            }
            if (_map && _map.stage == null)
            {
                _map = null;
                _energyMC = null;
                _held = null;
            }
            if (_evalWin && _evalWin.stage == null)
            {
                _evalWin = null;
            }
            if (_appr && _appr.stage == null)
            {
                _appr = null;
            }
            if (_prompt && _prompt.stage == null)
            {
                _prompt = null;
            }
        }

        private function resolveClasses():void
        {
            if (!_cPanel)
            {
                _cPanel = def("ui.godcatch.GodCatchPanel");
            }
            if (!_cMap)
            {
                _cMap = def("ui.godcatch.GodCatchMap");
            }
            if (!_cEval)
            {
                _cEval = def("ui.godcatch.CatchGodEvaluate");
            }
            if (!_cAppr)
            {
                _cAppr = def("ui.godcatch.CatchGodAppraisal");
            }
            if (!_cPrompt)
            {
                _cPrompt = def("ui.prompt.BasicPrompt");
            }
            if (!_cGodItem)
            {
                _cGodItem = def("ui.godcatch.GodItem");
            }
            if (!_cEvEvent)
            {
                _cEvEvent = def("ui.godcatch.GodCatchEvent");
            }
            if (!_cSend)
            {
                _cSend = def("net.protocol.godcatch.GodCatchSend");
            }
            if (!_cCtrl)
            {
                _cCtrl = def("ui.godcatch.GodCatchControl");
            }
        }

        // ===== 控制器 / 协议 =====
        private function gcCtrl():*
        {
            try
            {
                if (_cCtrl)
                {
                    return _cCtrl["instance"];
                }
            }
            catch (err:Error)
            {
            }
            return null;
        }

        private function getPanel():*
        {
            try
            {
                var ctrl:* = gcCtrl();
                if (ctrl)
                {
                    return ctrl["getGodCatchPanel"]();
                }
            }
            catch (err:Error)
            {
            }
            return null;
        }

        private function panelOpen():Boolean
        {
            var p:* = getPanel();
            return p != null && p.stage != null;
        }

        private function openPanel():void
        {
            try
            {
                var ctrl:* = gcCtrl();
                if (ctrl)
                {
                    ctrl["onOpenCatchPanel"]();
                    logLine("已请求打开捕捉面板");
                }
            }
            catch (err:Error)
            {
                logLine("打开捕捉面板异常：" + err.message);
            }
        }

        private function readPower():int
        {
            try
            {
                var ctrl:* = gcCtrl();
                if (ctrl)
                {
                    return int(ctrl["getPowerNum"]());
                }
            }
            catch (err:Error)
            {
            }
            return 0;
        }

        private function requestPower(reason:String):void
        {
            try
            {
                if (_cSend)
                {
                    _cSend["requestGodCatchData"]();
                    _lastPowerReq = getTimer();
                    logLine("请求器灵数据(1128)：" + reason);
                }
            }
            catch (err:Error)
            {
                logLine("请求1128异常：" + err.message);
            }
        }

        private function mkInstallHooks():void
        {
            if (_hooked)
            {
                return;
            }
            var r1:String = mkHook(1129, onMkPower);
            var r2:String = mkHook(1131, onMkEnter);
            var r3:String = mkHook(1133, onMkCatch);
            logLine("协议钩子 1129=" + r1 + " 1131=" + r2 + " 1133=" + r3);
            _hooked = true;
        }

        private function mkHook(pid:int, fn:Function):String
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

        private function onMkPower(b:*):void
        {
            if (!_on)
            {
                return;
            }
            var p:int = int(mkPeek(b, 1)[0]);
            if (p != _power)
            {
                logLine("灵力变化 " + _power + "→" + p);
                if (p > 0)
                {
                    _powerZeroAt = 0;
                }
            }
            _power = p;
        }

        private function onMkEnter(b:*):void
        {
            if (!_on)
            {
                return;
            }
            var ret:int = int(mkPeek(b, 1)[0]);
            if (ret == 0)
            {
                logLine("◀ 1131 服务器确认进入捕捉");
                return;
            }
            var reason:String = "未知";
            if (ret == 1)
            {
                reason = "武魂未开启天命神器";
            }
            else if (ret == 2)
            {
                reason = "灵力不足";
            }
            else if (ret == 3)
            {
                reason = "没捕获配置";
            }
            else if (ret == 4)
            {
                reason = "银两不足";
            }
            logLine("◀ 1131 进入失败 ret=" + ret + " " + reason);
            stopByScript("进入失败：" + reason, true);
        }

        private function onMkCatch(b:*):void
        {
            if (!_on)
            {
                return;
            }
            var a:Array = mkPeek(b, 2);
            var ret:int = int(a[0]);
            if (ret == 0)
            {
                _dayCatch++;
                _allCatch++;
                logLine("◀ 1133 捕获成功 消耗=" + int(a[1]) + " 本次=" + _dayCatch + " 总计=" + _allCatch + " 累计轮=" + _dayTotal);
                return;
            }
            var reason:String = "未知";
            if (ret == 1)
            {
                reason = "时间到，不能再捕捉";
            }
            else if (ret == 2)
            {
                reason = "捕捉太快";
            }
            else if (ret == 3)
            {
                reason = "没有这种品质的器灵";
            }
            else if (ret == 4)
            {
                reason = "该品质达数量上限";
            }
            logLine("◀ 1133 捕获失败 ret=" + ret + " " + reason);
        }

        private function mkPeek(b:*, n:int):Array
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

        // ===== 次数统计 =====
        private function countRound():void
        {
            _dayTotal++;
            _power = readPower();
            if (_power > 0)
            {
                _power--;
            }
            logLine("进入一轮 累计=" + _dayTotal + " 灵力≈" + _power);
        }

        private function blockLog(now:int, msg:String):void
        {
            if (now - _blockLogAt >= BLOCK_LOG_MS)
            {
                _blockLogAt = now;
                _msg = msg;
                logLine(msg);
            }
        }

        private function setState(st:int):void
        {
            if (_state != st)
            {
                var old:String = stName();
                _state = st;
                _since = getTimer();
                if (_on)
                {
                    logLine("状态 " + old + "→" + stName());
                }
            }
        }

        private function stName():String
        {
            switch (_state)
            {
                case ST_SYNC:
                    return "同步";
                case ST_OPEN:
                    return "开面板";
                case ST_SELECT:
                    return "选魂";
                case ST_WAITMAP:
                    return "进图";
                case ST_PLAY:
                    return "捕捉";
                case ST_EVAL:
                    return "结算";
            }
            return "?";
        }

        // ===== F5 说明面板 =====
        private function buildHelp():void
        {
            var w:int = 300;
            var top:int = 26;
            var statusH:int = 68;
            var h:int = top + statusH + 8;
            _hp = new Sprite();
            _hp.graphics.beginFill(0x050b16, 0.9);
            _hp.graphics.drawRect(0, 0, w, h);
            _hp.graphics.endFill();
            _hp.graphics.lineStyle(1, 0x3d7fd6, 0.85);
            _hp.graphics.moveTo(0.5, 0.5);
            _hp.graphics.lineTo(w - 0.5, 0.5);
            _hp.graphics.lineTo(w - 0.5, h - 0.5);
            _hp.graphics.lineTo(0.5, h - 0.5);
            _hp.graphics.lineTo(0.5, 0.5);
            _hp.graphics.moveTo(8, top - 5);
            _hp.graphics.lineTo(w - 8, top - 5);
            _hpTitle = makeText("魂器捕捉（可拖拽，F5 关闭）", 12, 0x9fd0ff, true, "left", w - 20);
            _hpTitle.x = 10;
            _hpTitle.y = 5;
            _hpTitle.mouseEnabled = true;
            _hp.addChild(_hpTitle);
            _hpStatus = makeText("", 12, 0xdfeeff, false, "left", w - 20);
            _hpStatus.x = 10;
            _hpStatus.y = top;
            _hpStatus.height = statusH;
            _hpStatus.multiline = true;
            _hpStatus.wordWrap = true;
            _hp.addChild(_hpStatus);
            _hp.addEventListener(MouseEvent.MOUSE_DOWN, onHpDragStart);
        }

        private function refreshHelp():void
        {
            if (!_hp || !_hpStatus)
            {
                return;
            }
            if (_hp.parent === _stage && _stage.getChildIndex(_hp) < _stage.numChildren - 1)
            {
                _stage.addChild(_hp);
            }
            var func:String = "捕捉器魂（";
            if (_on)
            {
                func += "运行中·" + stName();
            }
            else if (_stopReason)
            {
                func += "已停止：" + _stopReason;
            }
            else
            {
                func += "已停止";
            }
            func += "）";
            _hpStatus.text = "功能：" + func
                + "\n捕捉次数：" + _power + "/" + POWER_MAX
                + "\n捕捉总数量：" + _allCatch
                + "\n本次捕捉数量：" + _dayCatch;
        }

        private function hideHelp():void
        {
            if (_hp && _hp.parent)
            {
                _hp.parent.removeChild(_hp);
            }
            if (_hpPoll >= 0)
            {
                clearInterval(_hpPoll);
                _hpPoll = -1;
            }
            _hpShown = false;
            _hpDragging = false;
            _stage.removeEventListener(MouseEvent.MOUSE_MOVE, onHpDragMove);
            _stage.removeEventListener(MouseEvent.MOUSE_UP, onHpDragEnd);
        }

        private function onHpDragStart(e:MouseEvent):void
        {
            _hpDragging = true;
            _hpDragX = _stage.mouseX - _hp.x;
            _hpDragY = _stage.mouseY - _hp.y;
        }

        private function onHpDragMove(e:MouseEvent):void
        {
            if (!_hpDragging || !_hp)
            {
                return;
            }
            _hp.x = _stage.mouseX - _hpDragX;
            _hp.y = _stage.mouseY - _hpDragY;
        }

        private function onHpDragEnd(e:MouseEvent):void
        {
            _hpDragging = false;
        }

        // ===== 基础设施 =====
        private function logLine(msg:String):void
        {
            var ts:String = _t0 < 0 ? "" : ((getTimer() - _t0) / 1000).toFixed(1) + "s ";
            postLog(ts + "[魂捕捉] " + msg + "\n");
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
            var i:int;
            var c:DisplayObject;
            var hit:*;
            for (i = 0; i < n; i++)
            {
                c = root.getChildAt(i);
                hit = zcFindChild(c as DisplayObjectContainer, cls);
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
            var i:int;
            var c:DisplayObject;
            var hit:DisplayObject;
            for (i = 0; i < n; i++)
            {
                c = root.getChildAt(i);
                if (c.name == name)
                {
                    return c;
                }
                if (c is DisplayObjectContainer)
                {
                    hit = zcFindChildByName(c as DisplayObjectContainer, name);
                    if (hit)
                    {
                        return hit;
                    }
                }
            }
            return null;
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
