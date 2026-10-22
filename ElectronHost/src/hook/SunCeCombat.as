package
{
    // 10217 神孙策专用战斗控制器。
    //
    // I 技能特性：
    //   * 全屏伤害 —— 只需与怪物同屏即可命中，无需贴近或朝向。
    //   * 蓄力 —— 使用前 3 次释放需要按住 I 键蓄力 3 秒，之后可以直接瞬发。
    //   * 消耗 curCMP 蓝量 —— 蓝量不足时用 J 普通攻击积攒。
    //
    // 节奏策略：
    //   * I 组技能 CD 每拍清零（进本直接加载，无限释放），实际频率受蓄力按住时长、
    //     350ms 节拍与蓝量自然限制；
    //   * 进入新房间检测到怪物立即释放 I 技能；
    //   * 蓄力期间不移动、不走门、不用 J 打断；
    //   * 最后房间选中 Boss 时每秒优先穿插 L，不使用 U。
    public final class SunCeCombat
    {
        private static const CHARGE_HOLD_MS:int = 3000;   // 前三次蓄力时长 3 秒
        private static const CHARGE_THRESHOLD:int = 3;    // 蓄力所需累计释放次数
        private static const CAST_GAP_MS:int = 350;       // 两次按 I 的最小间隔
        private static const VERIFY_MS:int = 80;          // 按键后确认技能是否真正启动的窗口
        private static const VERIFY_FAIL_MAX:int = 20;    // 连续未生效上限（保险栓：异常版本退回原行为）
        private static const J_GAP_MS:int = 250;          // J 攻击最小间隔
        private static const BAND_MIN:Number = 130;       // 1/3 屏距离带下限
        private static const BAND_MAX:Number = 470;       // 上限
        private static const SWAY_MS:int = 300;           // 上下摆动周期
        private static const CLEAR_CD:Boolean = true;     // 进本直接加载：I 组技能清 CD 无限释放

        private var _resolve:Function;
        private var _log:Function;
        private var _moves:Array = [];
        private var _held:int = 0;
        private var _releaseAt:int = 0;
        private var _pressedAt:int = 0;
        private var _attemptAt:int = -10000;
        private var _jAttemptAt:int = -10000;
        private var _lAttemptAt:int = -10000;
        private var _map:int = -1;
        private var _passId:int = 0;
        private var _lastLog:int = -10000;
        private var _iCastCount:int = 0;     // I 技能累计释放次数（决定是否需要蓄力）
        private var _side:int = 1;
        private var _swayAt:int = 0;
        private var _lastMapAt:int = 0;      // 进入新房间的时间戳（用于优先释放 I）
        private var _cdLogAt:int = -10000;
        private var _entryCastPending:Boolean = false;
        private var _verifySkill:* = null;    // 刚按下的技能，短窗口内确认是否真正启动
        private var _verifyCharge:Boolean = false; // 该次按下是否按蓄力计数（被吞要回退）
        private var _verifyFail:int = 0;      // 连续未生效次数（保险栓计数）
        public var status:String = "等待进入副本";

        public function SunCeCombat(resolve:Function, log:Function)
        {
            _resolve = resolve; _log = log;
        }

        public function reset():void
        {
            release(); move(0, 0);
            _map = -1; _passId = 0;
            _iCastCount = 0;
            _lAttemptAt = -10000;
            _entryCastPending = false;
            _verifySkill = null; _verifyCharge = false; _verifyFail = 0;
            status = "已停止按键";
        }

        public function get holding():Boolean { return _held > 0; }

        // 加载/换房只松键，不清除本次副本累计蓄力次数。
        public function suspend():void
        {
            release(); move(0, 0);
        }

        public function attackAndAdvance(now:int, passId:int, serverPortal:int = -1):void
        {
            var gd:* = _resolve("data.GameData");
            var me:* = gd ? gd["me"] : null;
            if (!me || int(me["soulID"]) != DailyDungeonPlan.SOUL_SUNCE || Number(me["HP"]) <= 0)
            { reset(); return; }
            var kc:* = _resolve("control.KeyControl");
            if (!kc) return;

            // 场景切换：只复位按键与时钟，不重置 _iCastCount —— "前 3 次蓄力"覆盖整个副本。
            if (_map != int(me["mapID"]))
            {
                release(); move(0, 0);
                _map = int(me["mapID"]);
                _attemptAt = -10000; _jAttemptAt = -10000; _lAttemptAt = -10000;
                _lastMapAt = now;  // 记录进入新房间的时间，用于优先释放 I
                _entryCastPending = true;
                _verifySkill = null; _verifyFail = 0; // 新房间重新确认按键生效
                _log("[神孙策场景] pass=" + passId + " map=" + _map);
            }
            _passId = passId;

            // 释放按钮状态机：引擎松手 / 到达松手时间 / KeepDelayBuff 结束。
            var control:* = _resolve("control.player.me.SkillMeActControl")["getInstance"]();
            if (_held > 0)
            {
                // 按键生效确认：换房瞬间或被控制时，游戏会吞掉按键（state 置位但技能不启动）。
                // 技能启动会同步写入 coolTime（>0），被吞则保持 0。确认失败立即松开、
                // 恢复进房待按并解除节拍门，下一拍(~50ms)就重按，不再空等整个蓄力时长。
                if (_verifySkill && _verifyFail < VERIFY_FAIL_MAX && now - _pressedAt >= VERIFY_MS)
                {
                    var started:* = _verifySkill;
                    _verifySkill = null;
                    if (Number(started["coolTime"]) <= 0)
                    {
                        if (_verifyCharge) _iCastCount--;
                        _verifyCharge = false;
                        _entryCastPending = true;
                        _attemptAt = -10000; _lAttemptAt = -10000;
                        _verifyFail++;
                        release();
                        _log("[神孙策按键] 按键被游戏吞掉，松开重按 map=" + _map
                            + " 连续失败=" + _verifyFail);
                    }
                    else _verifyFail = 0;
                }
                if (_held > 0)
                {
                    if (!kc["state"][_held]) { _held = 0; _releaseAt = 0; _verifySkill = null; }
                    else if (_releaseAt > 0 && now >= _releaseAt) release();
                    else if (_releaseAt == 0 && now - _pressedAt >= 1000
                        && int(control["KeepDelayBuffKeyCode"]) != _held) release();
                }
            }
            // 蓄力期间不能走门、移动或用 J 打断。
            if (_held > 0) { move(0, 0); show("保持技能按键 key=" + _held, now); return; }

            var iKey:int = int(kc["gAttack_2Code"]) > 0 ? int(kc["gAttack_2Code"]) : 73;
            var iState:Object = getIState(control, gd, iKey);
            var iSkill:* = iState.skill;
            var iReady:Boolean = iSkill != null && isFinite(Number(iState.cd)) && Number(iState.cd) <= 0;
            if (now - _cdLogAt >= 2000)
            {
                _cdLogAt = now;
                _log("[神孙策CD] map=" + _map + " skill=" + (iSkill ? iSkill["id"] : "-")
                    + " remainingMs=" + iState.cd + " ready=" + iReady + " group=" + iState.detail);
            }
            var iAffordable:Boolean = iSkill != null && DailyCombatRules.affordable(iSkill, me);
            var iCastNow:Boolean = iReady && iAffordable;

            // 共享技能：如果自身I技能未就绪，尝试释放关羽缓存的I技能
            if (!iCastNow)
            {
                var sharedSkill:* = GuanYuCombat.prepareISkill(_resolve, _log);
                if (sharedSkill)
                {
                    _log("[神孙策共享] 使用关羽I技能 id=" + sharedSkill["id"]);
                    castI(iKey, sharedSkill, now);
                    return;
                }
            }
            
            // 地图变化后首个可操作节拍直接按 I，不依赖怪物生成/目标扫描，也不等待固定秒数。
            if (_entryCastPending && iCastNow)
            {
                move(0, 0);
                _log("[神孙策进房I] map=" + _map + " 检测后延迟ms=" + (now - _lastMapAt));
                castI(iKey, iSkill, now);
                _entryCastPending = false;
                return;
            }

            var targets:Array = BattleTargets.collect(_resolve, me, true);
            var target:Object = BattleTargets.nearest(targets, me,
                BattleTargets.blockedOnRoute(_resolve, me, BattleTargets.nearest(targets, me)));
            var portal:Object = visiblePortal(me, passId, serverPortal);

            // [1 传送门] 有门 → 等 I CD 就绪再走（全屏伤害，蓝量不够可以进新房间用 J 积攒）
            if (!_entryCastPending && portal && (serverPortal == int(portal.id) || !target))
            {
                if (iReady)
                {
                    release();
                    moveToPortal(me, portal);
                    show("传送门(I就绪) → 门=" + portal.id, now);
                    return;
                }
                move(0, 0);
                show("等I技能CD后传送 门=" + portal.id
                    + " CD(ms)=" + iState.cd
                    + " I累计=" + _iCastCount, now);
                return;
            }

            if (!target)
            {
                move(0, 0);
                show("等待怪物或下一关传送门", now);
                return;
            }

            // [2 蓝量不足] 前靠近并用 J 普攻积攒 curCMP
            if (iReady && !iAffordable)
            {
                approach(me, target);
                tapJ(kc, now);
                show("蓝量不足 J积攒 目标=" + target.id
                    + " curCMP=" + Number(me["curCMP"]), now);
                return;
            }

            // [2 最后房间Boss·L] I 组 CD 已清零、每拍都就绪；最后房间选中 Boss 时
            // 每秒优先穿插一次 L，否则下面的 I 分支永远先手、轮不到 L。
            if (isFinalRoomBoss(gd, me, passId, target)
                && now - _lAttemptAt >= 1000 && now - _attemptAt >= CAST_GAP_MS)
            {
                var lKey:int = int(kc["gAttack_4Code"]) > 0 ? int(kc["gAttack_4Code"]) : 76;
                var lSkill:* = readyLSkill(control, gd, me, lKey);
                if (lSkill)
                {
                    move(0, 0); faceTarget(me, target);
                    var hold:int = DailyCombatRules.holdTime(lSkill);
                    _lAttemptAt = now; _attemptAt = now; _pressedAt = now;
                    _held = lKey; _releaseAt = hold < 0 ? 0 : now + hold;
                    kc["doKeyDown"](lKey);
                    _verifySkill = lSkill; _verifyCharge = false;
                    _log("[神孙策按键] key=" + lKey + " skill=" + lSkill["id"]
                        + " cool=" + lSkill["coolTime"] + " hold=" + hold + " map=" + _map);
                    show("最后房间选中Boss施放L 目标=" + target.id + " MonBossType=1", now);
                    return;
                }
            }

            // [3 释放I技能] CD 已清零 → 蓝量足够且过了 350ms 节拍就释放（全屏伤害，不贴近）
            if (_held == 0 && iCastNow && now - _attemptAt >= CAST_GAP_MS)
            {
                move(0, 0);
                faceTarget(me, target);
                castI(iKey, iSkill, now);
                return;
            }

            // [4 CD期间] 保持约 1/3 屏距离带，上下摆动，不贴近
            keepDistance(me, target, now);
            show("CD走位(1/3屏) CD(ms)=" + iState.cd
                + " I累计=" + _iCastCount, now);
        }

        private function isFinalRoomBoss(gd:*, me:*, passId:int, target:Object):Boolean
        {
            if (!target || target.neutral || !target.monsterInfo
                || int(target.monsterInfo["bossType"]) != 1) return false;
            var pass:* = gd["g_passKeyBox"]["getValue"](passId);
            var scenes:Array = pass ? pass["sceneIds"] as Array : null;
            return scenes != null && scenes.length > 0
                && int(scenes[scenes.length - 1]) == int(me["mapID"]);
        }

        private function readyLSkill(control:*, gd:*, me:*, key:int):*
        {
            var ids:* = control["getSkillArrByKeyCode"](key, false);
            for (var i:int = 0; ids && i < ids.length; i++)
            {
                var skill:* = gd["g_skillList"]["getSkill"](int(ids[i]));
                if (skill && Boolean(skill["castByKey"]) && Number(skill["coolTime"]) <= 0
                    && DailyCombatRules.affordable(skill, me)) return skill;
            }
            return null;
        }

        private function castI(iKey:int, iSkill:*, now:int):void
        {
            var kc:* = _resolve("control.KeyControl");
            if (!kc) return;
            _attemptAt = now;
            _pressedAt = now;
            // 前 3 次蓄力 3 秒，之后走技能配置的默认时长（多为瞬发）。
            var hold:int;
            var charge:Boolean;
            if (_iCastCount < CHARGE_THRESHOLD)
            {
                hold = CHARGE_HOLD_MS;
                charge = true;
            }
            else
            {
                hold = DailyCombatRules.holdTime(iSkill);
                charge = false;
            }
            _held = iKey;
            _releaseAt = hold < 0 ? 0 : now + hold;
            kc["doKeyDown"](iKey);
            _iCastCount++;
            _verifySkill = iSkill; _verifyCharge = charge; // 下一拍确认技能是否真正启动
            _log("[神孙策按键] key=" + iKey + " skill=" + iSkill["id"] + " cool=" + iSkill["coolTime"]
                + " hold=" + hold + " 累计I=" + _iCastCount
                + " " + (charge ? "蓄力" + hold + "ms" : "瞬发") + " map=" + _map);
            show(charge ? "释放I(蓄力3s) 第" + _iCastCount + "次" : "释放I(瞬发) 第" + _iCastCount + "次", now);
        }

        private function tapJ(kc:*, now:int):void
        {
            var jKey:int = int(kc["gAttack_Code"]) > 0 ? int(kc["gAttack_Code"]) : 74;
            if (now - _jAttemptAt < J_GAP_MS) return;
            _jAttemptAt = now;
            kc["doKeyDown"](jKey);
            kc["doKeyUp"](jKey);
        }

        // 保持约 1/3 屏距离带；Y 对齐后上下小步摆动躲避弹道。
        private function keepDistance(me:*, target:Object, now:int):void
        {
            var want:Number = 960 / 3;
            if (want < BAND_MIN) want = BAND_MIN;
            if (want > BAND_MAX) want = BAND_MAX;
            var dx:Number = Number(target.x) - Number(me["x"]);
            var adx:Number = Math.abs(dx);
            if (adx < want * 0.7) { move(dx > 0 ? -1 : 1, 0); return; }
            if (adx > want * 1.35) { move(dx > 0 ? 1 : -1, 0); return; }
            var dy:Number = Number(target.y) - Number(me["y"]);
            if (Math.abs(dy) > 30) { move(0, dy > 0 ? 1 : -1); return; }
            if (now >= _swayAt) { _swayAt = now + SWAY_MS; _side = -_side; }
            move(0, _side);
        }

        // 靠近到普攻射程内；只对齐 Y 后水平推进。
        private function approach(me:*, target:Object):void
        {
            var dx:Number = Number(target.x) - Number(me["x"]);
            var dy:Number = Number(target.y) - Number(me["y"]);
            var adx:Number = Math.abs(dx), ady:Number = Math.abs(dy);
            if (adx < 40 && ady < 20) { move(0, 0); return; }
            if (ady > 20 && ady > adx * 0.4) { move(0, dy > 0 ? 1 : -1); return; }
            move(dx > 0 ? 1 : -1, 0);
        }

        private function faceTarget(me:*, t:Object):void
        {
            var face:int = Number(t.x) >= Number(me["x"]) ? 1 : -1;
            if (int(me["panelDir"]) == face) return;
            var kc:* = _resolve("control.KeyControl");
            if (!kc) return;
            var turn:int = int(kc[face > 0 ? "gMoveRightCode" : "gMoveLeftCode"]);
            kc["doKeyDown"](turn);
            var mover:* = _resolve("control.player.me.KeyMoveMeControl");
            if (mover) mover["getInstance"]()["key4DirectionMovePlayer"](turn);
            kc["doKeyUp"](turn);
        }

        private function moveToPortal(me:*, td:Object):void
        {
            var dx:Number = Number(td["x"]) - Number(me["x"]);
            var dy:Number = Number(td["y"]) - Number(me["y"]);
            var adx:Number = Math.abs(dx), ady:Number = Math.abs(dy);
            if (adx < 20 && ady < 16) { move(0, 0); return; }
            var kx:int = 0, ky:int = 0;
            if (ady > 6 && ady >= adx * 0.4) ky = dy > 0 ? 1 : -1;
            else if (adx > 4) kx = dx > 0 ? 1 : -1;
            else if (ady > 4) ky = dy > 0 ? 1 : -1;
            move(kx, ky);
        }

        // 一个按键对应多个技能（起手、蓄力、后续段）。不能用首个零 CD 子技能代表整键就绪。
        // 同时读取快捷栏 I 图标所用的技能及其运行时实例，保守等待整组冷却结束。
        private function getIState(control:*, gd:*, key:int):Object
        {
            var ids:* = control["getSkillArrByKeyCode"](key, false);
            var skills:Array = [], seen:Object = {}, selected:* = null;
            var quickClass:* = _resolve("control.QuickKeyControl");
            var icon:* = quickClass ? quickClass["getInstance"]()["quickKeys"]["getValue"](2) : null;
            if (icon && "coolTime" in icon)
            {
                skills.push(icon);
                selected = gd["g_skillList"]["getSkill"](int(icon["id"]));
                if (selected) skills.push(selected);
            }
            for (var i:int = 0; ids && i < ids.length; i++)
            {
                var skill:* = gd["g_skillList"]["getSkill"](int(ids[i]));
                if (!skill) continue;
                skills.push(skill);
                if (!selected && Boolean(skill["castByKey"])) selected = skill;
                var first:* = gd["g_skillList"]["getSkill"](int(skill["firstSkill"]));
                if (first) skills.push(first);
            }
            // 无限释放（进本直接加载）：读取前清零 I 组全部技能的客户端 CD。
            // CD 只是 SkillData.coolTime 字段，客户端唯一拦截点是
            // isSkillAlowToCast(SkillMeActControl.as:841) 的 coolTime > 0 判定；清零后整组永远就绪，
            // 实际释放频率由技能动作互顶、直放走位锁与蓝量自然限制。
            // 若服务端独立校验 CD（表现为有动作无伤害），把常量 CLEAR_CD 改回 false 重编译即可。
            if (CLEAR_CD)
            {
                for each (skill in skills) skill["coolTime"] = 0;
            }
            var cd:Number = 0, detail:Array = [];
            for each (skill in skills)
            {
                var value:Number = Number(skill["coolTime"]);
                if (!isFinite(value)) return {skill:selected, cd:NaN, detail:"invalid cooldown"};
                cd = Math.max(cd, value);
                var tag:String = skill["id"] + ":" + value;
                if (!seen[tag]) { detail.push(tag); seen[tag] = true; }
            }
            return {skill:selected, cd:selected ? cd : NaN, detail:detail.join(",")};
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
                if (scenes && scenes.indexOf(int(td.id)) >= 0 && scenes.indexOf(int(td.id)) <= index) continue;
                var d:Number = Math.abs(Number(td.x) - Number(me["x"])) + Math.abs(Number(td.y) - Number(me["y"]));
                if (d < distance) { distance = d; best = {id:int(td.id), x:td.x, y:td.y}; }
            }
            return best;
        }

        private function release():void
        {
            var kc:* = _resolve("control.KeyControl");
            if (kc && _held > 0) kc["doKeyUp"](_held);
            _held = 0; _releaseAt = 0;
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
            { status = value; _lastLog = now; _log("[神孙策战斗] " + value); }
        }
    }
}
