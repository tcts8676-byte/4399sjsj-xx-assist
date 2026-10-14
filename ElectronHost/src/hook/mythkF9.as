package
{
    import flash.display.Sprite;
    import flash.display.Stage;
    import flash.events.Event;
    import flash.events.IOErrorEvent;
    import flash.events.SecurityErrorEvent;
    import flash.net.URLLoader;
    import flash.net.URLRequest;
    import flash.net.URLRequestMethod;
    import flash.text.TextField;
    import flash.text.TextFormat;
    import flash.utils.clearInterval;
    import flash.utils.getDefinitionByName;
    import flash.utils.getTimer;
    import flash.utils.setInterval;

    // Local one-key PK controller. Game classes are resolved after loading.
    public class mythkF9
    {
        private static const NORMAL_ATTACK:int = 74; // J
        private static const TICK_MS:int = 25;
        private static const DEFAULT_DISTANCE:Number = 45;
        private static const X_TOLERANCE:Number = 8;
        private static const Y_TOLERANCE:Number = 6;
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
        private var _soul:int;
        private var _panel:Sprite;
        private var _text:TextField;
        private var _message:String = "已关闭";
        private var _renderAt:int;

        public function mythkF9(stage:Stage)
        {
            _stage = stage;
            _stage.addEventListener(Event.DEACTIVATE, onDeactivate);
        }

        public function get running():Boolean { return _on; }

        public function togglePK():void
        {
            if (_on) { stop("已关闭"); return; }
            _on = true;
            _me = _enemy = null;
            _retry = {};
            _skillCursor = 0;
            _turnUntil = _nextAttackAt = 0;
            if (_tick < 0) _tick = setInterval(tick, TICK_MS);
            status("已开启，等待进入 PK");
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
            return _gd && _kc && _pm && _cfg && _skill && _loading && _move;
        }

        private function tick():void
        {
            try { update(); }
            catch (error:Error) { stop("运行异常: " + error.message); }
        }

        private function update():void
        {
            if (!_on || !resolve()) return;
            var now:int = getTimer();
            if (_attackKey && now >= _attackReleaseAt) releaseAttack();
            var me:* = _gd["me"];
            if (!me || !Boolean(_cfg["isPkMode"]) || !Boolean(_loading["checkLoadingComplete"]()) || dead(me))
            {
                clearTarget();
                show("等待进入 PK");
                return;
            }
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
            }
            if (!_enemy) _enemy = nearestEnemy();
            if (!_enemy) { releaseKeys(); show("等待敌人"); return; }
            if (_attackKey) return;
            if (_turnUntil > now) return;
            if (_turnUntil) { setMove(0); _turnUntil = 0; }

            // panelDir is facing (-1 left / +1 right); dir is a movement bitmask.
            var facing:int = Number(_enemy["panelDir"]) < 0 ? -1 : 1;
            var desiredX:Number = Number(_enemy["x"]) - facing * _distance;
            var desiredY:Number = Number(_enemy["y"]) + _yOffset;
            var dx:Number = desiredX - Number(me["x"]);
            var dy:Number = desiredY - Number(me["y"]);
            if (Math.abs(dy) > Y_TOLERANCE)
            {
                setMove(int(_kc[dy > 0 ? "gMoveDownCode" : "gMoveUpCode"]));
                show("跟随敌人后方");
                return;
            }
            if (Math.abs(dx) > X_TOLERANCE)
            {
                setMove(int(_kc[dx > 0 ? "gMoveRightCode" : "gMoveLeftCode"]));
                show("跟随敌人后方");
                return;
            }
            setMove(0);
            var attackFacing:int = Number(_enemy["x"]) >= Number(me["x"]) ? 1 : -1;
            if (int(me["panelDir"]) != attackFacing)
            {
                // Turn with normal movement input, retaining engine restrictions.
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
                _retry[key] = now + 600; // Failed casts must not starve J attacks.
                pressAttack(key, now);
                show("释放技能");
            }
            else
            {
                pressAttack(NORMAL_ATTACK, now);
                show("J 普攻");
            }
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
                var length:Number = dx * dx + dy * dy;
                if (length < distance) { best = player; distance = length; }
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
                // Aim near the centre of J's configured hit box, rather than at
                // the edge of its reach. Y includes the game's hit-test offset.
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
        }

        private function dead(player:*):Boolean { return Boolean(player["isDead"]) || Number(player["HP"]) <= 0; }

        private function stop(message:String):void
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
            if (getTimer() >= _renderAt) { render(); _renderAt = getTimer() + 250; }
        }

        private function status(message:String):void
        {
            _message = message;
            render();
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

        private function render():void
        {
            if (!_panel)
            {
                _panel = new Sprite();
                _panel.graphics.beginFill(0x08111e, 0.9);
                _panel.graphics.drawRect(0, 0, 970, 28);
                _panel.graphics.endFill();
                _panel.mouseEnabled = _panel.mouseChildren = false;
                _panel.x = 15;
                _panel.y = 28;
                _text = new TextField();
                _text.defaultTextFormat = new TextFormat(null, 12, 0x9fe0a0);
                _text.width = 950;
                _text.height = 25;
                _text.x = 8;
                _text.selectable = false;
                _panel.addChild(_text);
            }
            _text.text = "Ctrl+F6 一键PK | " + _message + (_enemy ? " | 目标 " + int(_enemy["id"]) : "");
            _stage.addChild(_panel);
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
