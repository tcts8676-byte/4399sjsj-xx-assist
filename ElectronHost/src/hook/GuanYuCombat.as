package
{
    // F1-F4 统一攻击引擎（2026-10-23 用户口径，任意武魂共用；神孙策仅多蓄力）：
    //   * I 就绪（CD=0、蓝够）且有屏内目标 → 立即按 I；空房不甩 I；
    //   * I 空档期 → 经 JChainBridge 虚拟按住 J 连段，追着锁定目标高频追打
    //     （60-140ms/刀；出手保护窗 900ms 内不按 J；被障碍物挡住同样用 J 攻击）；
    //   * 只躲"在飞且判定带≥0.8屏"的整屏飞行陷阱（FlyingTrapDodge）；
    //   * 传送门：服务器推开的门或无目标时直接走，不等 I CD。
    // Boss优先：视野内有 MonBossType=1 的 Boss 时目标锁定为最近 Boss，其余交给 J 追打。
    public final class GuanYuCombat
    {
        // 过图卡住判定：目标点没变、自身位移小于 STUCK_EPS 且持续 STUCK_MS。
        private static const STUCK_MS:int = 1200;
        private static const FORCE_MS:int = 1000;   // 卡住后强制换轴的尝试窗口
        private static const STUCK_EPS:Number = 2;

        // 技能出手后抑制J追打的保护窗：J连段的连发按键会 killSkillAct 顶掉技能动作、
        // 且会清掉 curSkillID(=刚放的技能) 的CD/读条 → 出手后静默一会让技能放完。
        private static const J_CAST_SUPPRESS_MS:int = 900;

        private var _resolve:Function;
        private var _log:Function;
        private var _moves:Array = [];
        private var _held:int = 0;
        private var _releaseAt:int = 0;
        private var _pressedAt:int = 0;
        private var _attemptAt:int = -10000;
        private var _map:int = -1;
        private var _passId:int = 0;
        private var _lastLog:int = -10000;
        private var _ignoredClasses:Object = {};
        private var _trap:FlyingTrapDodge;      // 整屏飞行陷阱逃逸（判定+状态共用）

        // 走路卡住检测状态
        private var _walkTargetX:Number = 0;
        private var _walkTargetY:Number = 0;
        private var _walkX:Number = 0;
        private var _walkY:Number = 0;
        private var _walkAt:int = -10000;
        private var _forceAxis:int = 0;          // 0=自动 1=先走X 2=先走Y
        private var _forceUntil:int = -10000;
        private var _lastAxis:int = 0;           // 上一拍实际走的轴（卡住时据此换轴）

        private var _skillCastAt:int = -10000;   // 上次按I的时间（J追打保护窗起点）

        public var status:String = "等待进入副本";

        public function GuanYuCombat(resolve:Function, log:Function)
        {
            _resolve = resolve; _log = log;
            _trap = new FlyingTrapDodge(resolve, log);
        }

        public function reset():void
        {
            release(); move(0, 0);
            _map = -1; _passId = 0;
            _ignoredClasses = {};
            clearWalk();
            _trap.reset();
            _skillCastAt = -10000;
            JChainBridge.clear();
            status = "已停止按键";
        }

        public function get holding():Boolean { return _held > 0; }

        public function suspend():void
        {
            release(); move(0, 0);
            JChainBridge.clear();
            clearWalk(); // 加载/切图暂停后重新计时，避免用暂停前的时间戳误判卡住
            _trap.suspend();
        }

        // 攻击怪物和自动前往下一关封装为一个入口；只由F3战斗阶段按100ms调用。
        public function attackAndAdvance(now:int, passId:int, serverPortal:int = -1):void
        {
            var gd:* = _resolve("data.GameData");
            var me:* = gd ? gd["me"] : null;
            if (!me || Number(me["HP"]) <= 0)
            { reset(); return; }
            var kc:* = _resolve("control.KeyControl");
            if (!kc) return;
            if (_map != int(me["mapID"]))
            {
                reset(); _map = int(me["mapID"]);
                _attemptAt = -10000;
                _log("[关羽场景] pass=" + passId + " map=" + _map);
            }
            _passId = passId;
            var control:* = _resolve("control.player.me.SkillMeActControl")["getInstance"]();
            // 每拍先松开J追打：甩技能/走门/闪避/无目标等所有提前返回的分支都保持释放，
            // 只有下方"I空档期追打目标"的分支会重新按住。
            JChainBridge.hold(false);

            var iKey:int = int(kc["gAttack_2Code"]) > 0 ? int(kc["gAttack_2Code"]) : 73;

            var targets:Array = BattleTargets.collect(_resolve, me, true, logIgnoredSceneObject);
            var target:Object = BattleTargets.nearest(targets, me,
                BattleTargets.blockedOnRoute(_resolve, me, BattleTargets.nearest(targets, me)));
            // Boss优先（用户要求）：视野内有MonBossType=1的Boss时目标锁定为最近的Boss，
            // I与CD期J追打都围着它打，小怪交给I顺路清。
            var bossTarget:Object = BattleTargets.nearestBoss(targets);
            if (bossTarget) target = bossTarget;

            if (_held > 0)
            {
                if (!kc["state"][_held]) { _held = 0; _releaseAt = 0; }
                else if (_releaseAt > 0 && now >= _releaseAt) release();
                else if (_releaseAt == 0 && now - _pressedAt >= 1000
                    && int(control["KeepDelayBuffKeyCode"]) != _held) release();
            }

            var portal:Object = visiblePortal(me, passId, serverPortal);

            // 走位前先闪避：整屏飞行陷阱逃逸优先于甩I/传送门/追目标。
            if (dodgeMove(now, me)) return;

            var iSkill:* = readySkill(control, gd, me, iKey);
            // I就绪即按I（统一口径2026-10-23）：CD=0、蓝够且有屏内目标才甩
            // （空房进图直接走门/等待，不把领域丢在空房间里）。
            // cast传false：I不刷新共用出手间隔(_attemptAt)。
            if (_held == 0 && iSkill && target)
            {
                cast(kc, iKey, iSkill, now, false);
                show("I就绪即放 技能=" + iSkill["id"], now);
                return;
            }

            if (portal && (serverPortal == int(portal.id) || !target))
            {
                release(); goTo(now, me, Number(portal.x), Number(portal.y), 8, 6);
                show("前往下一关 " + portal.id, now);
                return;
            }
            if (target)
            {
                // I空档期统一追打（2026-10-23）：有锁定目标且I不可用（CD/未就绪）→
                // 虚拟按住J连段高频追打（60-140ms/刀），边追边打、没有距离门槛；
                // 被障碍物挡住同样用J攻击（目标不变，blockedOnRoute优先锁定挡路者）。
                // 出手保护窗(900ms)内不按J，避免连发按键顶掉刚放的技能。
                var jFill:Boolean = _held == 0 && iSkill == null
                    && now - _skillCastAt >= J_CAST_SUPPRESS_MS;
                JChainBridge.hold(jFill);
                goTo(now, me, Number(target.x), Number(target.y), 70, 20);
                var targetInfo:* = target.monsterInfo;
                show((jFill ? "J连段追打 目标=" : "追进目标=") + target.id
                    + " classID=" + target.role["classID"]
                    + (targetInfo ? " 分类=" + targetInfo["bossType"] + " 名称=" + targetInfo["name"] : "")
                    + (jFill ? " J高频连击中" : " 追进中"), now);
            }
            else { move(0, 0); show("等待怪物或下一关传送门", now); }
        }

        // —— 整屏飞行陷阱逃逸 ——
        //
        // 口径（2026-10-23 用户确认）：只躲"在飞且判定带≥0.8屏"的敌方击倒弹，
        // 其余小弹/落点陷阱一律不躲；判定与逃逸状态共用 FlyingTrapDodge 实例，
        // 这里只负责走位与状态展示。返回true表示本拍走位已交给闪避处理。
        private function dodgeMove(now:int, me:*):Boolean
        {
            var d:Object = _trap.escapeTarget(now, me);
            if (d)
            {
                goTo(now, me, Number(d["x"]), Number(d["y"]), 16, 16);
                show("躲避陷阱/飞行道具", now);
                return true;
            }
            return false;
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
            return readyFromIds(gd, me, ids);
        }

        private function readyFromIds(gd:*, me:*, ids:*):*
        {
            for (var i:int = 0; ids && i < ids.length; i++)
            {
                var skill:* = gd["g_skillList"]["getSkill"](int(ids[i]));
                if (skill && Boolean(skill["castByKey"]) && Number(skill["coolTime"]) <= 0
                    && DailyCombatRules.affordable(skill, me)) return skill;
            }
            return null;
        }

        // touchGate=false 时刷新不了共用出手间隔(_attemptAt)：用于I这种“冷却即按、不能拖累别的技能节奏”的键。
        private function cast(kc:*, key:int, skill:*, now:int, touchGate:Boolean = true):void
        {
            var hold:int = DailyCombatRules.holdTime(skill);
            _held = key; _pressedAt = now;
            _skillCastAt = now;   // J追打保护窗从出手时刻起算
            if (touchGate) _attemptAt = now;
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

        // 走到目标点。
        //
        // 只按一根轴：斜向同时按左右+上下时，游戏通常只处理其中一个方向；另一轴被墙挡住
        // 就会原地顶死（实测此时只要单独按Y轴向下就能脱困）。默认与共用核心
        // FarmFight.moveToPortal、神孙策保持一致：Y 显著时先走Y，否则先走X。
        private function goTo(now:int, me:*, x:Number, y:Number, stopX:Number, stopY:Number):void
        {
            var px:Number = Number(me["x"]), py:Number = Number(me["y"]);
            var dx:Number = x - px, dy:Number = y - py;
            var adx:Number = Math.abs(dx), ady:Number = Math.abs(dy);
            if (adx <= stopX && ady <= stopY) { clearWalk(); move(0, 0); return; }

            var wantX:int = adx > stopX ? (dx > 0 ? 1 : -1) : 0;
            var wantY:int = ady > stopY ? (dy > 0 ? 1 : -1) : 0;
            var auto:int = (wantY != 0 && ady >= adx * 0.4) ? 2 : (wantX != 0 ? 1 : 2);
            var reedge:Boolean = trackWalk(now, px, py, x, y);

            var axis:int = auto;
            if (_forceAxis != 0 && now < _forceUntil
                && stepOf(_forceAxis, wantX, wantY, dy) != 0) axis = _forceAxis;
            var dir:int = stepOf(axis, wantX, wantY, dy);
            if (dir == 0)
            {
                axis = axis == 1 ? 2 : 1;
                dir = stepOf(axis, wantX, wantY, dy);
            }
            if (dir == 0) { clearWalk(); move(0, 0); return; }

            // 前面格子不可走 → 换另一根轴绕开（横向顶着墙时先沿Y走，纵向顶着时先沿X走）
            if (axisBlocked(px, py, axis, dir))
            {
                var other:int = axis == 1 ? 2 : 1;
                var otherDir:int = stepOf(other, wantX, wantY, dy);
                if (otherDir != 0 && !axisBlocked(px, py, other, otherDir))
                { axis = other; dir = otherDir; }
            }

            if (reedge)
            {
                move(0, 0); // 先全部松开再按下，重新形成一次按键边沿
                _log("[关羽走路] 卡住换轴 axis=" + axis + " dx=" + dx.toFixed(1)
                    + " dy=" + dy.toFixed(1) + " map=" + _map);
            }
            _lastAxis = axis;
            move(axis == 1 ? dir : 0, axis == 2 ? dir : 0);
        }

        // 1=X，2=Y。Y 允许在容差内微调方向（卡住时靠它单独走一轴脱困）。
        private function stepOf(axis:int, wantX:int, wantY:int, dy:Number):int
        {
            if (axis == 1) return wantX;
            if (wantY != 0) return wantY;
            if (dy != 0) return dy > 0 ? 1 : -1;
            return 0;
        }

        // 目标点没变、位置长时间不动 → 标记卡住：换到没试过的那根轴，并返回 true 让调用方重新下发按键。
        private function trackWalk(now:int, px:Number, py:Number, tx:Number, ty:Number):Boolean
        {
            if (_walkTargetX != tx || _walkTargetY != ty)
            {
                _walkTargetX = tx; _walkTargetY = ty;
                _walkX = px; _walkY = py; _walkAt = now;
                _forceAxis = 0; _forceUntil = -10000;
                return false;
            }
            if (Math.abs(px - _walkX) > STUCK_EPS || Math.abs(py - _walkY) > STUCK_EPS)
            {
                _walkX = px; _walkY = py; _walkAt = now;
                if (now >= _forceUntil) _forceAxis = 0;
                return false;
            }
            if (now - _walkAt < STUCK_MS || now < _forceUntil) return false;
            _forceAxis = _lastAxis == 1 ? 2 : 1;
            _forceUntil = now + FORCE_MS;
            _walkAt = now;
            return true;
        }

        private function clearWalk():void
        {
            _walkTargetX = 0; _walkTargetY = 0;
            _walkX = 0; _walkY = 0;
            _walkAt = -10000;
            _forceAxis = 0; _forceUntil = -10000;
            _lastAxis = 0;
        }

        private function axisBlocked(px:Number, py:Number, axis:int, dir:int):Boolean
        {
            if (dir == 0) return false;
            var blocked:Boolean = false;
            try
            {
                var cls:* = _resolve("control.map.MapGridControl");
                var grid:* = cls ? cls["getInstance"]() : null;
                if (grid && grid["m_mapGridBtd"])
                {
                    var tx:Number = axis == 1 ? px + dir * 22 : px;
                    var ty:Number = axis == 2 ? py + dir * 18 : py;
                    blocked = !grid["checkCanMove"](tx, ty);
                }
            }
            catch (e:Error) { blocked = false; }
            return blocked;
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
