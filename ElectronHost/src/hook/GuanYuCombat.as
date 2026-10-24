package
{
    // F1-F4 统一攻击引擎（2026-10-23 用户口径，任意武魂共用；神孙策仅多蓄力）：
    //   * I 就绪（CD=0、蓝够）且有屏内目标 → 立即按 I；空房不甩 I；
    //   * I 空档期 → 经 JChainBridge 虚拟按住 J 连段，追着锁定目标高频追打
    //     （60-140ms/刀；出手保护窗 900ms 内不按 J；被障碍物挡住同样用 J 攻击）；
    //   * 只躲"在飞且判定带≥0.8屏"的整屏飞行陷阱（FlyingTrapDodge）；
    //   * 传送门：服务器推开的门或无目标时直接走，不等 I CD。
    // Boss优先：视野内有 MonBossType=1 的 Boss 时目标锁定为最近 Boss，其余交给 J 追打。
    // Boss 应对（2026-10-24）：选中目标是 Boss 时补放 L（所有武魂）；同时按服务器 Boss
    //   出手信号预判地面危险区并提前走出命中框（BossDodge）——真免伤，不是拦上报。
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
        private var _bossDodge:BossDodge;       // Boss 地面危险区逃逸（判定+状态共用）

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
        private var _noTargetAt:int = -10000;    // 上次"无目标"诊断日志时间（限频）

        public var status:String = "等待进入副本";

        public function GuanYuCombat(resolve:Function, log:Function)
        {
            _resolve = resolve; _log = log;
            _trap = new FlyingTrapDodge(resolve, log);
            _bossDodge = new BossDodge(resolve, log);
        }

        public function reset():void
        {
            release(); move(0, 0);
            _map = -1; _passId = 0;
            _ignoredClasses = {};
            clearWalk();
            _trap.reset();
            _bossDodge.reset();
            _skillCastAt = -10000;
            _noTargetAt = -10000;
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
            _bossDodge.suspend();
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
            // L（默认 keyCode 76 = gAttack_4Code）：Boss 应对专用（2026-10-24，所有武魂）。
            var lKey:int = int(kc["gAttack_4Code"]) > 0 ? int(kc["gAttack_4Code"]) : 76;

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

            // 走位前先闪避：整屏飞行陷阱 / Boss 地面危险区逃逸优先于甩I、传送门、追目标。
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

            // Boss 应对（2026-10-24，所有武魂）：选中目标是真Boss时补放 L。
            // I 优先（I 是主伤害技能），L 只在 I 不可用时补。同样受保护窗约束
            // （J_CAST_SUPPRESS_MS）——刚按完技能的 900ms 内再按别的技能键会
            // killSkillAct 顶掉技能动作，所以按住期与保护窗内都不补放。
            if (_held == 0 && bossTarget && now - _skillCastAt >= J_CAST_SUPPRESS_MS)
            {
                var lSkill:* = readySkill(control, gd, me, lKey);
                if (lSkill)
                {
                    cast(kc, lKey, lSkill, now, false);
                    show("Boss补放L 技能=" + lSkill["id"], now);
                    return;
                }
            }

            if (portal && (serverPortal == int(portal.id) || !target))
            {
                release(); goTo(now, me, Number(portal.x), Number(portal.y), 8, 6);
                show("前往下一关 " + portal.id, now);
                return;
            }
            if (target)
            {
                // I空档期统一追打（2026-10-23）+ 距离门槛（2026-10-24 用户点破根因）：
                // KeyMoveMeControl.key4DirectionMovePlayer 在 curSkillID!=0 时只有
                // checkdRunFrame()（动画尾部 currentFrame>=m_dRun-1）窗口才放行移动，
                // 否则直接 return 把移动按键静默吞掉。J 高频连段（60-140ms/刀）让
                // curSkillID 几乎永远非 0 → 移动全程被吞，角色原地只普工（实测：目标
                // 597px 外、[关羽走路] 卡住换轴连发三次）。
                // 所以：目标在攻击半径外 → 松开J专心赶路；进了半径内 → 才开J连段。
                // 被障碍物挡住时 nearest() 会把挡路者本身当目标（距离很近）→ 仍用J砸，
                // 原有"顶障碍物"行为保留。
                var jR:Number = jAttackRange();
                var inMelee:Boolean = target.dist <= jR + 30;
                var jFill:Boolean = _held == 0 && iSkill == null && inMelee
                    && now - _skillCastAt >= J_CAST_SUPPRESS_MS;
                JChainBridge.hold(jFill);
                goTo(now, me, Number(target.x), Number(target.y), 70, 20);
                var targetInfo:* = target.monsterInfo;
                show((jFill ? "J连段追打 目标=" : (inMelee ? "追进目标=" : "赶路目标=")) + target.id
                    + " classID=" + target.role["classID"]
                    + (targetInfo ? " 分类=" + targetInfo["bossType"] + " 名称=" + targetInfo["name"] : "")
                    + " 距离=" + target.dist.toFixed(0) + "/半径=" + jR.toFixed(0)
                    + (jFill ? " J高频连击中" : (inMelee ? " 追进中" : " 赶路中(J已松开)")), now);
            }
            else { move(0, 0); noTargetDiag(now, me, "等待怪物或下一关传送门"); }
        }

        // —— 闪避走位（整屏飞行陷阱 + Boss 地面危险区）——
        //
        // 整屏飞行陷阱口径（2026-10-23 用户确认）：只躲"在飞且判定带≥0.8屏"的敌方
        // 击倒弹，其余小弹/落点陷阱一律不躲；判定与逃逸状态共用 FlyingTrapDodge 实例。
        // Boss 地面危险区（2026-10-24）：按服务器 Boss 出手信号预判命中矩形，在危险
        // 窗口内把自己挪出框外——伤害由服务器结算但玩家坐标客户端上报，所以能真免伤。
        // 这里只负责走位与状态展示；返回true表示本拍走位已交给闪避处理。
        private function dodgeMove(now:int, me:*):Boolean
        {
            var boss:Object = _bossDodge.escapeTarget(now, me);
            var d:Object = boss != null ? boss : _trap.escapeTarget(now, me);
            if (d)
            {
                goTo(now, me, Number(d["x"]), Number(d["y"]), 16, 16);
                show(boss != null ? "规避Boss攻击" : "躲避陷阱/飞行道具", now);
                return true;
            }
            return false;
        }

        // 限频诊断（2026-10-24）：状态卡在"等待怪物"时把阵营表与排除原因打出来，
        // 否则只能看到"没目标"却看不到为什么没目标（用户实测：站着原地不动）。
        // 每 3 秒最多一条，日志里能直接读出该怪的 classID/social/xRange/mapID 等。
        private function noTargetDiag(now:int, me:*, status:String):void
        {
            if (now - _noTargetAt >= 3000)
            {
                _noTargetAt = now;
                _log("[目标诊断] pass=" + _passId + " map=" + _map + " " + BattleTargets.noTargetReason(_resolve, me));
            }
            show(status, now);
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
            return DailyCombatRules.readySkillByCode(control, gd, me, key);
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
        // J 普工的攻击半径，用于"远了赶路、近了连打"的距离门槛。
        // 2026-10-24 根因（用户点破）：KeyMoveMeControl.key4DirectionMovePlayer 在
        // curSkillID!=0 时只有 checkdRunFrame()（currentFrame >= m_dRun-1，动画尾部）
        // 才放行移动，否则 return 吞掉按键。J 高频连段让 curSkillID 几乎永远非 0，
        // 所以"没有距离门槛"的旧追打等于永远走不动。
        // SkillData 两种判定：圆形用 rangeR、矩形用 rangeX/rangeY，取较大者才是真实射程。
        // 读不到时兜底 2000（= 退回旧的无门槛行为），而不是编一个可能过小的数值把角色
        // 困在远处空摆——宁可退旧行为，也不要引入新的走不动。
        private function jAttackRange():Number
        {
            var r:Number = 0;
            try
            {
                var kc:* = _resolve("control.KeyControl");
                var code:int = int(kc["gAttack_Code"]);
                if (code > 0)
                {
                    var sc:* = _resolve("control.player.me.SkillMeActControl");
                    var inst:* = sc ? sc["getInstance"]() : null;
                    if (inst)
                    {
                        var arr:* = inst["getSkillArrByKeyCode"](code, false);
                        if (arr && int(arr.length) > 0)
                        {
                            var gd:* = _resolve("data.GameData");
                            var sd:* = gd && gd["g_skillAll"] ? gd["g_skillAll"]["getSkill"](int(arr[0])) : null;
                            if (sd)
                            {
                                r = Number(sd["rangeR"]);
                                var rx:Number = "rangeX" in sd ? Number(sd["rangeX"]) : 0;
                                if (rx > r) r = rx;
                            }
                        }
                    }
                }
            }
            catch (ignored:Error) { r = 0; }
            return r > 0 ? r : 2000;
        }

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
            var other:int = axis == 1 ? 2 : 1;
            var otherDir:int = stepOf(other, wantX, wantY, dy);
            // 候选步：当前轴正方向 -> 另一轴正方向 -> 沿目标相反方向退一步脱困。
            // 2026-10-24 用户实测"站着不动只普工"（目标 597px 外、卡住换轴连发）：原先两轴
            // 都被墙挡住时仍按住被挡方向反复顶墙，永远出不来。
            var triesX:Array = [axis, other, axis];
            var triesD:Array = [dir, otherDir, -dir];
            var pxStep:int = 0, pyStep:int = 0, usedBack:Boolean = false;
            for (var i:int = 0; i < triesX.length; i++)
            {
                var tAxis:int = int(triesX[i]), tDir:int = int(triesD[i]);
                if (tDir == 0 || axisBlocked(px, py, tAxis, tDir)) continue;
                pxStep = tAxis == 1 ? tDir : 0;
                pyStep = tAxis == 2 ? tDir : 0;
                usedBack = (i == 2);
                break;
            }
            if (pxStep == 0 && pyStep == 0)
            {
                // 三档全被挡：只能按住首选方向顶墙，同时把按键/格子状态打出来。
                pxStep = axis == 1 ? dir : 0;
                pyStep = axis == 2 ? dir : 0;
            }

            if (reedge)
            {
                move(0, 0); // 先全部松开再按下，重新形成一次按键边沿
                _log("[关羽走路] 卡住换轴 axis=" + axis + " dx=" + dx.toFixed(1)
                    + " dy=" + dy.toFixed(1) + " map=" + _map
                    + (usedBack ? " → 后退脱困" : ""));
                walkDiag(me, px, py, x, y);
            }
            _lastAxis = axis;
            move(pxStep, pyStep);
        }

        // 卡住诊断（2026-10-24）：J 与 I 都能正常出招、唯独走位不动时，把移动键码、我们
        // 实际按住的键、KeyControl.getDir()、buff 拦键、前/后方格子通行性一次打全，
        // 直接区分"楔死在障碍间"（格子全挡）与"按键根本没送进游戏"（我按住全 0）。
        private function walkDiag(me:*, px:Number, py:Number, x:Number, y:Number):void
        {
            var kc:* = _resolve("control.KeyControl");
            if (!kc) return;
            var up:int = int(kc["gMoveUpCode"]), down:int = int(kc["gMoveDownCode"]);
            var left:int = int(kc["gMoveLeftCode"]), right:int = int(kc["gMoveRightCode"]);
            var txt:String = "[走路诊断] 位置=(" + px.toFixed(1) + "," + py.toFixed(1) + ")"
                + " 目标=(" + x.toFixed(1) + "," + y.toFixed(1) + ")"
                + " 键 上=" + up + " 下=" + down + " 左=" + left + " 右=" + right
                + " 我按住{" + holdFlag(up) + "," + holdFlag(down) + ","
                + holdFlag(left) + "," + holdFlag(right) + "}";
            try { txt += " getDir=" + kc["getDir"](); }
            catch (ignored:Error) { }
            try
            {
                var buff:* = me["buffContainer"];
                if (buff) txt += " buff拦键{" + blockedFlag(buff, right) + ","
                    + blockedFlag(buff, down) + "}";
            }
            catch (ignored:Error) { }
            var grid:* = gridCtl();
            if (grid)
            {
                txt += " 前方格{" + passFlag(grid, px + 22, py) + ","
                    + passFlag(grid, px, py + 18) + "}"
                    + " 后方格{" + passFlag(grid, px - 22, py) + ","
                    + passFlag(grid, px, py - 18) + "}";
            }
            _log(txt);
        }

        private function holdFlag(code:int):String
        { return int(code) > 0 && _moves.indexOf(code) >= 0 ? "1" : "0"; }

        private function blockedFlag(buff:*, code:int):String
        { return int(code) > 0 && buff["blockKeyDown"](code) ? "1" : "0"; }

        private function passFlag(grid:*, x:Number, y:Number):String
        { return grid["checkCanMove"](x, y) ? "1" : "0"; }

        // 地图格子控制器（MapGridControl 实例且 m_mapGridBtd 就绪），否则 null。
        private function gridCtl():*
        {
            var cls:* = _resolve("control.map.MapGridControl");
            var grid:* = cls ? cls["getInstance"]() : null;
            return (grid && grid["m_mapGridBtd"]) ? grid : null;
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
                var grid:* = gridCtl();
                if (grid)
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
