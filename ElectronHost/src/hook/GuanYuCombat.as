package
{
    // 10501专用：I持续技冷却即续放，选中的目标为MonBossType=1时按冷却施放L/U。
    public final class GuanYuCombat
    {
        private var _resolve:Function;
        private var _log:Function;
        private var _moves:Array = [];
        private var _held:int = 0;
        private var _releaseAt:int = 0;
        private var _pressedAt:int = 0;
        private var _attemptAt:int = -10000;
        private var _lAttemptAt:int = -10000;
        private var _uAttemptAt:int = -10000;
        private var _executeAt:int = -10000;
        private var _map:int = -1;
        private var _passId:int = 0;
        private var _lastLog:int = -10000;
        private var _ignoredClasses:Object = {};
        public var status:String = "等待进入副本";

        public function GuanYuCombat(resolve:Function, log:Function)
        {
            _resolve = resolve; _log = log;
        }

        public function reset():void
        {
            release(); move(0, 0);
            _map = -1; _passId = 0;
            _ignoredClasses = {};
            status = "已停止按键";
        }

        public function get holding():Boolean { return _held > 0; }

        public function suspend():void
        {
            release(); move(0, 0);
        }

        // 攻击怪物和自动前往下一关封装为一个入口；只由F3战斗阶段按100ms调用。
        public function attackAndAdvance(now:int, passId:int, serverPortal:int = -1):void
        {
            var gd:* = _resolve("data.GameData");
            var me:* = gd ? gd["me"] : null;
            if (!me || int(me["soulID"]) != DailyDungeonPlan.SOUL_GUANYU || Number(me["HP"]) <= 0)
            { reset(); return; }
            var kc:* = _resolve("control.KeyControl");
            if (!kc) return;
            if (_map != int(me["mapID"]))
            {
                reset(); _map = int(me["mapID"]);
                _attemptAt = -10000; _lAttemptAt = -10000; _uAttemptAt = -10000; _executeAt = -10000;
                _log("[关羽场景] pass=" + passId + " map=" + _map);
            }
            _passId = passId;
            var control:* = _resolve("control.player.me.SkillMeActControl")["getInstance"]();
            if (_held > 0)
            {
                if (!kc["state"][_held]) { _held = 0; _releaseAt = 0; }
                else if (_releaseAt > 0 && now >= _releaseAt) release();
                else if (_releaseAt == 0 && now - _pressedAt >= 1000
                    && int(control["KeepDelayBuffKeyCode"]) != _held) release();
            }

            var targets:Array = BattleTargets.collect(_resolve, me, true, logIgnoredSceneObject);
            var target:Object = BattleTargets.nearest(targets, me,
                BattleTargets.blockedOnRoute(_resolve, me, BattleTargets.nearest(targets, me)));
            var portal:Object = visiblePortal(me, passId, serverPortal);
            if (portal && (serverPortal == int(portal.id) || !target))
            {
                release(); goTo(me, Number(portal.x), Number(portal.y), 8, 6);
                show("前往下一关 " + portal.id, now);
                return;
            }

            var boss:Boolean = target && !target.neutral && target.monsterInfo
                && int(target.monsterInfo["bossType"]) == 1;
            var iKey:int = int(kc["gAttack_2Code"]) > 0 ? int(kc["gAttack_2Code"]) : 73;
            var lKey:int = int(kc["gAttack_4Code"]) > 0 ? int(kc["gAttack_4Code"]) : 76;
            var uKey:int = int(kc["gAttack_1Code"]) > 0 ? int(kc["gAttack_1Code"]) : 85;
            var iSkill:* = readySkill(control, gd, me, iKey);
            var lSkill:* = boss ? readySkill(control, gd, me, lKey) : null;
            var uPhase:Object = boss ? GuanYuSkillRules.uPhase(gd,
                control["getSkillArrByKeyCode"](uKey, false), new Date().time) : {ids:[], followUp:false};
            var uSkill:* = boss ? readyFromIds(gd, me, uPhase.ids, Boolean(uPhase.followUp)) : null;
            var execute:Boolean = boss && GuanYuSkillRules.executeTarget(target);
            if (execute && uPhase.followUp && uSkill && now - _executeAt >= 350 && now - _attemptAt >= 350)
            {
                // 二段窗口已由引擎确认；优先结束本脚本的长按，形成新的U按下沿。
                release(); move(0, 0); _executeAt = now; _uAttemptAt = now;
                cast(kc, uKey, uSkill, now);
                show("尝试U二段斩杀 目标=" + target.id + " HP=" + target.role["HP"]
                    + "/" + target.role["maxHP"], now);
                return;
            }
            if (execute && !uPhase.followUp && uSkill && (_held == 0 || _held == iKey)
                && now - _uAttemptAt >= 1000 && now - _attemptAt >= 350)
            {
                release(); move(0, 0); _uAttemptAt = now;
                cast(kc, uKey, uSkill, now);
                show("Boss低于25%，先施放U一段开启斩杀窗口 目标=" + target.id, now);
                return;
            }
            if (_held == 0 && lSkill && now - _lAttemptAt >= 1000 && now - _attemptAt >= 350)
            {
                move(0, 0);
                _lAttemptAt = now;
                cast(kc, lKey, lSkill, now);
                show("选中Boss施放L 目标=" + target.id + " MonBossType=1", now);
                return;
            }
            // 高于斩杀线时保留原生二段窗口，不能把第二次U作为普通技能提前消耗。
            if (_held == 0 && uSkill && !uPhase.followUp && now - _uAttemptAt >= 1000 && now - _attemptAt >= 350)
            {
                move(0, 0);
                _uAttemptAt = now;
                cast(kc, uKey, uSkill, now);
                show("选中Boss施放U 目标=" + target.id + " MonBossType=1", now);
                return;
            }
            if (_held == 0 && iSkill && now - _attemptAt >= 350)
            {
                // 10501的I是持续周身攻击：冷却好立即续放，随后在持续期间贴近敌人。
                // 不能先追到目标身边才按I，否则跑图过程中会空出整段攻击效果。
                cast(kc, iKey, iSkill, now);
                show("续放I持续攻击 技能=" + iSkill["id"], now);
                return;
            }
            if (target)
            {
                goTo(me, Number(target.x), Number(target.y), 70, 20);
                var targetInfo:* = target.monsterInfo;
                show("I持续期间贴近攻击 目标=" + target.id + " classID=" + target.role["classID"]
                    + (targetInfo ? " 分类=" + targetInfo["bossType"] + " 名称=" + targetInfo["name"] : ""), now);
            }
            else { move(0, 0); show("等待怪物或下一关传送门", now); }
        }

        private function logIgnoredSceneObject(target:Object):void
        {
            var role:* = target.role;
            var info:* = target.monsterInfo;
            var key:String = String(int(role["classID"]));
            if (!_ignoredClasses[key])
            {
                _ignoredClasses[key] = true;
                _log("[关羽忽略场景对象] pass=" + _passId + " map=" + _map
                    + " id=" + target.id + " classID=" + key + " MonBossType=3 名称=" + info["name"]);
            }
        }

        private function readySkill(control:*, gd:*, me:*, key:int):*
        {
            var ids:* = control["getSkillArrByKeyCode"](key, false);
            return readyFromIds(gd, me, ids, false);
        }

        private function readyFromIds(gd:*, me:*, ids:*, followUp:Boolean):*
        {
            for (var i:int = 0; ids && i < ids.length; i++)
            {
                var skill:* = gd["g_skillList"]["getSkill"](int(ids[i]));
                if (skill && (followUp || Boolean(skill["castByKey"])) && Number(skill["coolTime"]) <= 0
                    && DailyCombatRules.affordable(skill, me)) return skill;
            }
            return null;
        }

        private function cast(kc:*, key:int, skill:*, now:int):void
        {
            var hold:int = DailyCombatRules.holdTime(skill);
            _held = key; _pressedAt = now; _attemptAt = now;
            _releaseAt = hold < 0 ? 0 : now + hold;
            kc["doKeyDown"](key);
            _log("[关羽按键] key=" + key + " skill=" + skill["id"] + " cool=" + skill["coolTime"]
                + " hold=" + hold + " map=" + _map);
        }

        private function release():void
        {
            var kc:* = _resolve("control.KeyControl");
            if (kc && _held > 0) kc["doKeyUp"](_held);
            _held = 0; _releaseAt = 0;
        }

        private function visiblePortal(me:*, passId:int, requested:int):Object
        {
            var cls:* = _resolve("control.map.MapTransportControl");
            var control:* = cls ? cls["getInstance"]() : null;
            if (!control || !control["enableSwitch"]) return null;
            var gd:* = _resolve("data.GameData");
            var pass:* = gd["g_passKeyBox"]["getValue"](passId);
            var scenes:Array = pass ? pass["sceneIds"] as Array : null;
            var index:int = scenes ? scenes.indexOf(int(me["mapID"])) : -1;
            var next:int = scenes && index >= 0 && index + 1 < scenes.length ? int(scenes[index + 1]) : -1;
            var best:Object = null;
            var distance:Number = Number.MAX_VALUE;
            for each (var td:* in control["m_transportDatas"])
            {
                if (!td || control["isTransportHide"](int(td.id))) continue;
                if (int(td.id) == requested || int(td.id) == next) return {id:int(td.id), x:td.x, y:td.y};
                // 不主动返回已走过的房间；可见的前进门才作为兜底。
                if (scenes && scenes.indexOf(int(td.id)) >= 0 && scenes.indexOf(int(td.id)) <= index) continue;
                var d:Number = Math.abs(Number(td.x) - Number(me["x"])) + Math.abs(Number(td.y) - Number(me["y"]));
                if (d < distance) { distance = d; best = {id:int(td.id), x:td.x, y:td.y}; }
            }
            return best;
        }

        private function goTo(me:*, x:Number, y:Number, stopX:Number, stopY:Number):void
        {
            var dx:Number = x - Number(me["x"]), dy:Number = y - Number(me["y"]);
            if (Math.abs(dx) <= stopX && Math.abs(dy) <= stopY) { move(0, 0); return; }
            var mx:int = Math.abs(dx) > stopX ? (dx > 0 ? 1 : -1) : 0;
            var my:int = Math.abs(dy) > stopY ? (dy > 0 ? 1 : -1) : 0;
            move(mx, my);
        }

        private function move(dx:int, dy:int):void
        {
            var kc:* = _resolve("control.KeyControl");
            if (!kc) return;
            var next:Array = [];
            if (dx) next.push(int(kc[dx > 0 ? "gMoveRightCode" : "gMoveLeftCode"]));
            if (dy) next.push(int(kc[dy > 0 ? "gMoveDownCode" : "gMoveUpCode"]));
            for each (var key:int in _moves) if (next.indexOf(key) < 0) kc["doKeyUp"](key);
            for each (key in next)
                if (key > 0 && (_moves.indexOf(key) < 0 || !kc["state"][key])) kc["doKeyDown"](key);
            _moves = next;
        }

        private function show(value:String, now:int):void
        {
            if (value != status || now - _lastLog > 5000)
            { status = value; _lastLog = now; _log("[关羽战斗] " + value); }
        }
    }
}
