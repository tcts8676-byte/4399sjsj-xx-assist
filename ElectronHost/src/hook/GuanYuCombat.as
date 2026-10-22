package
{
    // 10501专用：I无消耗冷却即按(零等待)，陷阱/飞行道具闪避，选中的目标为MonBossType=1时按冷却施放L（不放U）。
    public final class GuanYuCombat
    {
        // 过图卡住判定：目标点没变、自身位移小于 STUCK_EPS 且持续 STUCK_MS。
        private static const STUCK_MS:int = 1200;
        private static const FORCE_MS:int = 1000;   // 卡住后强制换轴的尝试窗口
        private static const STUCK_EPS:Number = 2;

        // 陷阱闪避：站桩超时横移 & 危险弹道矩形逃逸
        private static const STANDSTILL_MS:int = 1500;  // 连续站桩多久后强制挪位
        private static const STEP_MS:int = 420;         // 每次挪位按键持续时间
        private static const DODGE_MARGIN:Number = 34;  // 危险矩形判定边距(px)
        private static const DODGE_ESCAPE:Number = 64;  // 逃逸点超出危险边的距离(px)
        private static const DODGE_AHEAD:int = 180;     // 并入判定的预判弹道时长(ms)
        private static const DODGE_TIMEOUT:int = 1500;  // 单次逃逸超时(ms)
        private static const DODGE_COOLDOWN:int = 3000; // 逃逸失败后的冷却(ms)

        // 无双关羽I（武圣之境）：本体保留CD（用户要求），此开关仅在挂机路径清CD时使用。
        // 重铸门 I_REALM_MS 防止按键连打（重复施放只会重置动作），≈领域时长。
        private static const CLEAR_I_CD:Boolean = false;
        private static const I_REALM_MS:int = 4800;

        // 全局技能ID缓存：用于让其他武魂也能使用关羽的I技能
        private static var _cachedSkillIDs:Object = {};  // soulID -> {iKey: [skillIds]}
        private static var _cachedISkillID:int = 0;      // 关羽I技能ID缓存

        public static function getCachedISkillID():int
        {
            return _cachedISkillID;
        }

        public static function cacheISkillID(id:int):void
        {
            _cachedISkillID = id;
        }

        // 静态方法：其他武魂可调用此方法释放关羽的I技能。
        // 返回 true 表示已找到并准备释放（由调用方触发按键）。
        public static function prepareISkill(resolve:Function, log:Function):Object
        {
            if (_cachedISkillID <= 0) return null;
            try
            {
                var gd:* = resolve("data.GameData");
                var skill:* = gd ? gd["g_skillList"]["getSkill"](_cachedISkillID) : null;
                if (!skill) return null;
                // 检查冷却和蓝量
                if (Number(skill["coolTime"]) > 0) return null;
                var me:* = resolve("control.player.me.SkillMeActControl");
                me = me ? me["getInstance"]() : null;
                var role:* = resolve("control.player.me.RoleMeControl");
                role = role ? role["getInstance"]() : null;
                if (role && !DailyCombatRules.affordable(skill, role)) return null;
                // 返回技能对象供调用方按键释放
                return skill;
            }
            catch (err:Error) { return null; }
            return null;
        }

        private var _resolve:Function;
        private var _log:Function;
        private var _moves:Array = [];
        private var _held:int = 0;
        private var _releaseAt:int = 0;
        private var _pressedAt:int = 0;
        private var _attemptAt:int = -10000;
        private var _lAttemptAt:int = -10000;
        private var _map:int = -1;
        private var _passId:int = 0;
        private var _lastLog:int = -10000;
        private var _ignoredClasses:Object = {};

        // 站桩挪位状态：长时间待在原地会被天降火球类落点陷阱盯上
        private var _stillX:Number = 0;
        private var _stillY:Number = 0;
        private var _stillAt:int = -10000;
        private var _stepUntil:int = -10000;
        private var _stepAxis:int = 1;            // 1=横移 2=纵移
        private var _stepDir:int = 1;             // 每次触发换向
        private var _stepMoved:Boolean = false;
        private var _stepFail:int = 0;            // 连续挪不动的次数(顶墙换轴)

        // 危险弹道逃逸状态
        private var _escapeX:Number = 0;
        private var _escapeY:Number = 0;
        private var _escapeEnd:int = 0;           // 0=未在逃逸
        private var _escapeId:int = 0;            // 当前逃逸的弹道id(超时记入放弃名单)
        private var _dodgeCool:int = 0;           // 逃逸失败后的冷却截止时间
        private var _dodgeGaveUp:Object = {};     // 逃不出去的弹道id(本图内不再尝试)

        // 走路卡住检测状态
        private var _walkTargetX:Number = 0;
        private var _walkTargetY:Number = 0;
        private var _walkX:Number = 0;
        private var _walkY:Number = 0;
        private var _walkAt:int = -10000;
        private var _forceAxis:int = 0;          // 0=自动 1=先走X 2=先走Y
        private var _forceUntil:int = -10000;
        private var _lastAxis:int = 0;           // 上一拍实际走的轴（卡住时据此换轴）

        // I无缝续放状态 + 武圣之境探针状态
        private var _iCastAt:int = -10000;       // 上次按I的时间（重铸门）
        private var _iDumpedMap:int = -1;        // 每张图只dump一次I配置
        private var _iSnapUntil:int = 0;         // I释放后的状态快照窗口
        private var _iSnapAt:int = -10000;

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
            clearWalk();
            _escapeEnd = 0; _escapeId = 0; _dodgeCool = 0; _dodgeGaveUp = {};
            _stepUntil = -10000; _stepFail = 0; _stepMoved = false; _stillAt = -10000;
            _iCastAt = -10000; _iSnapUntil = 0;
            status = "已停止按键";
        }

        public function get holding():Boolean { return _held > 0; }

        public function suspend():void
        {
            release(); move(0, 0);
            clearWalk(); // 加载/切图暂停后重新计时，避免用暂停前的时间戳误判卡住
            _escapeEnd = 0; _escapeId = 0;
            _stepUntil = -10000; _stepMoved = false; _stillAt = -10000;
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
                _attemptAt = -10000; _lAttemptAt = -10000;
                _log("[关羽场景] pass=" + passId + " map=" + _map);
            }
            _passId = passId;
            // 武圣之境探针：I释放后6秒内每秒快照Buff/技能act/自有弹道，定位持续攻击的驱动源。
            if (_iSnapUntil > now && now - _iSnapAt >= 1000) { _iSnapAt = now; snapIState(gd); }
            var control:* = _resolve("control.player.me.SkillMeActControl")["getInstance"]();

            var iKey:int = int(kc["gAttack_2Code"]) > 0 ? int(kc["gAttack_2Code"]) : 73;
            var lKey:int = int(kc["gAttack_4Code"]) > 0 ? int(kc["gAttack_4Code"]) : 76;

            var targets:Array = BattleTargets.collect(_resolve, me, true, logIgnoredSceneObject);
            var target:Object = BattleTargets.nearest(targets, me,
                BattleTargets.blockedOnRoute(_resolve, me, BattleTargets.nearest(targets, me)));

            if (_held > 0)
            {
                if (!kc["state"][_held]) { _held = 0; _releaseAt = 0; }
                else if (_releaseAt > 0 && now >= _releaseAt) release();
                else if (_releaseAt == 0 && now - _pressedAt >= 1000
                    && int(control["KeepDelayBuffKeyCode"]) != _held) release();
            }

            var portal:Object = visiblePortal(me, passId, serverPortal);

            var boss:Boolean = target && !target.neutral && target.monsterInfo
                && int(target.monsterInfo["bossType"]) == 1;
            // 无限释放：I组技能CD每拍清零（客户端CD只是 SkillData.coolTime 字段，
            // 唯一拦截点 isSkillAlowToCast 的 coolTime>0 判定）。
            if (CLEAR_I_CD) clearGroupCD(control, gd, iKey);
            var iSkill:* = readySkill(control, gd, me, iKey);
            if (iSkill && iSkill["id"] && _cachedISkillID == 0)
            {
                _cachedISkillID = int(iSkill["id"]);
                _log("[关羽] I技能ID已缓存: " + _cachedISkillID);
            }
            // 重铸门（仅清CD开启时需要）：领域约5s，期间重复按键只会重置动作/动画。
            if (CLEAR_I_CD && iSkill && now - _iCastAt < I_REALM_MS) iSkill = null;
            var lSkill:* = boss ? readySkill(control, gd, me, lKey) : null;

            // 10501的I无消耗：冷却即按（CD已清零→实为领域到点即续），不排在传送门/Boss技/走位后面。
            // cast传false：I不刷新共用出手间隔(_attemptAt)，保证I永远不会拖慢L的节奏。
            if (_held == 0 && iSkill)
            {
                _iCastAt = now;
                if (_iDumpedMap != _map) { _iDumpedMap = _map; dumpIConfig(gd); }
                _iSnapUntil = now + 6000; _iSnapAt = now - 1000; // 下一拍开始快照
                cast(kc, iKey, iSkill, now, false);
                show("I领域续放 技能=" + iSkill["id"], now);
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
            // 走位前先闪避：危险弹道逃逸/站桩挪位优先于传送门与追目标。
            if (dodgeMove(now, me, portal)) return;

            if (portal && (serverPortal == int(portal.id) || !target))
            {
                release(); goTo(now, me, Number(portal.x), Number(portal.y), 8, 6);
                show("前往下一关 " + portal.id, now);
                return;
            }
            if (target)
            {
                goTo(now, me, Number(target.x), Number(target.y), 70, 20);
                var targetInfo:* = target.monsterInfo;
                show("I持续期间贴近攻击 目标=" + target.id + " classID=" + target.role["classID"]
                    + (targetInfo ? " 分类=" + targetInfo["bossType"] + " 名称=" + targetInfo["name"] : ""), now);
            }
            else { move(0, 0); show("等待怪物或下一关传送门", now); }
        }

        // —— 陷阱闪避 ——
        //
        // 1) 危险弹道逃逸：飞行道具/落点火球在客户端都是 ShootData(GameData.g_shootList)，
        //    判定带算法与 RoleBulletControl.checkExitShootBlockArea、HitTestMath.hitTest 一致，
        //    再把一小段剩余弹道并入做预判。发现自己在敌方危险矩形里就往最近且不被墙挡住的边逃。
        // 2) 站桩挪位：长时间待在原地会招来天降火球类落点陷阱，定时小幅横移打断站桩。
        // 返回true表示本拍走位已交给闪避处理。
        private function dodgeMove(now:int, me:*, portal:Object):Boolean
        {
            var px:Number = Number(me["x"]), py:Number = Number(me["y"]);
            if (Math.abs(px - _stillX) > STUCK_EPS || Math.abs(py - _stillY) > STUCK_EPS)
            {
                _stillX = px; _stillY = py; _stillAt = now; _stepMoved = true;
            }

            var d:Object = dangerPoint(me, px, py);
            if (d) _escapeId = int(d["id"]);
            if (_escapeEnd > 0 && now >= _escapeEnd)
            {
                // 逃不出去：多半是被墙或系统禁移区(子弹blockArea拒绝进出)挡住了。
                // 记入放弃名单+冷却，否则会一直空耗走位打不了怪。
                if (_escapeId > 0) _dodgeGaveUp[String(_escapeId)] = true;
                _escapeEnd = 0; _escapeId = 0;
                _dodgeCool = now + DODGE_COOLDOWN;
                _log("[关羽闪避] 逃逸超时放弃 map=" + _map);
            }
            else if (_escapeEnd > 0 && !d)
            {
                _escapeEnd = 0; _escapeId = 0; // 危险已消失(弹道飞过/被打掉)→照常走位
            }
            else if (_escapeEnd > 0)
            {
                _escapeX = Number(d["x"]); _escapeY = Number(d["y"]);
                goTo(now, me, _escapeX, _escapeY, 16, 16);
                show("躲避陷阱/飞行道具", now);
                return true;
            }
            else if (d && now >= _dodgeCool)
            {
                _escapeX = Number(d["x"]); _escapeY = Number(d["y"]);
                _escapeEnd = now + DODGE_TIMEOUT;
                goTo(now, me, _escapeX, _escapeY, 16, 16);
                show("躲避陷阱/飞行道具", now);
                return true;
            }

            // 站桩挪位（贴着传送门时不乱动，避免走出传送判定）
            var atPortal:Boolean = portal != null
                && Math.abs(px - Number(portal["x"])) <= 90
                && Math.abs(py - Number(portal["y"])) <= 90;
            if (!atPortal && now >= _stepUntil && now - _stillAt >= STANDSTILL_MS)
            {
                if (_stepMoved) _stepFail = 0; else _stepFail++;
                if (_stepFail >= 2) { _stepAxis = _stepAxis == 1 ? 2 : 1; _stepFail = 0; }
                _stepDir = -_stepDir;
                _stepUntil = now + STEP_MS;
                _stepMoved = false;
            }
            if (now < _stepUntil)
            {
                move(_stepAxis == 1 ? _stepDir : 0, _stepAxis == 2 ? _stepDir : 0);
                show("站桩挪位躲避落点陷阱", now);
                return true;
            }
            return false;
        }

        // 扫描敌方弹道，返回最近危险矩形的逃逸点；安全时返回null。
        private function dangerPoint(me:*, px:Number, py:Number):Object
        {
            try
            {
                var gd:* = _resolve("data.GameData");
                var list:* = gd ? gd["g_shootList"] : null;
                var vals:Array = list ? list["getValues"]() : null;
                if (!vals) return null;
                var myId:int = int(me["id"]);
                var mySocial:int = int(me["social"]);
                var best:Object = null;
                var bestD:Number = Number.MAX_VALUE;
                for (var i:int = 0; i < vals.length; i++)
                {
                    var sd:* = vals[i];
                    if (!sd) continue;
                    // 只躲带击倒性质的(击飞8/9、倒地12)：普通掉血弹道、无击倒的
                    // 常驻陷阱(showTime>0但lifecycle<=0)一律不躲，避免空房间/无害
                    // 配置的ShootData把状态误切成"躲避陷阱/飞行道具"卡住过图。
                    if (!DodgeFilter.isKnockdownShoot(sd)) continue;
                    var id:int = int(sd["id"]);
                    if (_dodgeGaveUp[String(id)]) continue;
                    if (Number(sd["lifecycle"]) <= 0 && Number(sd["showTime"]) <= 0) continue;
                    if (int(sd["sendPlayerID"]) == myId) continue;      // 自己的弹道
                    if (mySocial != 0 && int(sd["social"]) == mySocial) continue; // 己方阵营
                    var rx:Number = Number(sd["rangeX"]);
                    var ry:Number = Number(sd["rangeY"]);
                    var rr:Number = Number(sd["rangeR"]);
                    if (rx == 0 && ry == 0 && rr <= 0) continue;

                    var y:Number = Number(sd["y"]);
                    var x0:Number, x1:Number, yLo:Number, yHi:Number;
                    if (rx == 0 && ry == 0)
                    {
                        // 圆形判定(rangeR)按外接方框处理
                        x0 = Number(sd["x"]) - rr; x1 = Number(sd["x"]) + rr;
                        yLo = y - rr; yHi = y + rr;
                    }
                    else
                    {
                        x0 = Number(sd["x"]);
                        x1 = x0 + rx * (int(sd["dir"]) < 0 ? -1 : 1);
                        yLo = Math.min(y, y - ry);
                        yHi = Math.max(y, y - ry);
                        if (x0 > x1) { var tx:Number = x0; x0 = x1; x1 = tx; }
                    }
                    // 预判一小段剩余弹道：把矩形沿速度方向外扩(HitTestMath.hitTest的判定带)
                    var life:int = int(sd["lifecycle"]);
                    if (life > 0)
                    {
                        var lead:int = life < DODGE_AHEAD ? life : DODGE_AHEAD;
                        var sx:Number = Number(sd["speedX"]) * lead * (int(sd["dir"]) < 0 ? -1 : 1);
                        var sy:Number = Number(sd["speedY"]) * lead;
                        if (sx < 0) x0 += sx; else x1 += sx;
                        if (sy < 0) yLo += sy; else yHi += sy;
                    }
                    x0 -= DODGE_MARGIN; x1 += DODGE_MARGIN;
                    yLo -= DODGE_MARGIN; yHi += DODGE_MARGIN;
                    if (px < x0 || px > x1 || py < yLo || py > yHi) continue;

                    var e:Object = escapeEdge(px, py, x0, x1, yLo, yHi);
                    var dist:Number = Math.abs(px - Number(sd["x"])) + Math.abs(py - y);
                    if (!best || dist < bestD)
                    {
                        bestD = dist;
                        best = {x:e.x, y:e.y, id:id};
                    }
                }
                return best;
            }
            catch (err:Error) { }
            return null;
        }

        // 4条边按到自身的距离排序，挑第一条前方不被墙挡住的作为逃逸方向。
        private function escapeEdge(px:Number, py:Number, x0:Number, x1:Number, yLo:Number, yHi:Number):Object
        {
            var cands:Array = [
                {d:px - x0, x:x0 - DODGE_ESCAPE, y:py, axis:1, dir:-1},
                {d:x1 - px, x:x1 + DODGE_ESCAPE, y:py, axis:1, dir:1},
                {d:py - yLo, x:px, y:yLo - DODGE_ESCAPE, axis:2, dir:-1},
                {d:yHi - py, x:px, y:yHi + DODGE_ESCAPE, axis:2, dir:1}
            ];
            for (var n:int = 1; n < 4; n++)
            {
                var o:Object = cands[n];
                var m:int = n - 1;
                while (m >= 0 && Number(cands[m]["d"]) > Number(o["d"]))
                { cands[m + 1] = cands[m]; m--; }
                cands[m + 1] = o;
            }
            for (var k:int = 0; k < 4; k++)
                if (!axisBlocked(px, py, int(cands[k]["axis"]), int(cands[k]["dir"])))
                    return {x:Number(cands[k]["x"]), y:Number(cands[k]["y"])};
            return {x:Number(cands[0]["x"]), y:Number(cands[0]["y"])};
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

        // 无限释放：把按键组全部技能的客户端 CD 清零。
        // CD 只是 SkillData.coolTime 字段，客户端唯一拦截点是
        // isSkillAlowToCast(SkillMeActControl.as:841) 的 coolTime>0 判定。
        private function clearGroupCD(control:*, gd:*, key:int):void
        {
            try
            {
                var ids:* = control["getSkillArrByKeyCode"](key, false);
                for (var i:int = 0; ids && i < ids.length; i++)
                {
                    var skill:* = gd["g_skillList"]["getSkill"](int(ids[i]));
                    if (skill) skill["coolTime"] = 0;
                }
            }
            catch (e:Error) {}
        }

        // —— 探针：武圣之境及其后续段的运行时配置 ——
        // 每张图第一次按I时dump一次，用于确认"持续攻击周围敌人"的驱动方
        // （nextSkill链/buff interval/repeatAction/弹道），决定频率能否客户端上调。
        private function dumpIConfig(gd:*):void
        {
            try
            {
                var ids:Array = [_cachedISkillID];
                var first:* = gd["g_skillList"]["getSkill"](_cachedISkillID);
                var ns:* = first ? first["nextSkill"] : null;
                if (ns && ns.length > 0) ids.push(int(ns[0]));
                for (var i:int = 0; i < ids.length; i++)
                {
                    var s:* = gd["g_skillList"]["getSkill"](ids[i]);
                    if (!s) { _log("[关羽I配置] id=" + ids[i] + " 不存在"); continue; }
                    _log("[关羽I配置] id=" + s["id"] + " name=" + s["name"]
                        + " type=" + s["type"] + " cool=" + s["cool"]
                        + " hitDelay=" + s["hitDelay"] + " prepareTime=" + s["prepareTime"]
                        + " attackActions=" + s["attackActions"]
                        + " nextSkill=" + s["nextSkill"] + " repeatAction=" + s["repeatAction"]
                        + " nextSkillCtrl=" + s["nextSkillCtrl"]
                        + " nextSkillCtrlTime=" + s["nextSkillCtrlTime"]
                        + " nextSkillCtrlType=" + s["nextSkillCtrlType"]
                        + " buffSkill=" + s["buffSkill"] + " hasBuffId=" + s["hasBuffId"]
                        + " buffCheck=" + s["buffCheck"] + " keepDelay=" + s["isKeepDelayBuff"]
                        + " lockTimeNew=" + s["lockTimeNew"]
                        + " completeTime=" + s["completeTime"] + " releaseTime=" + s["releaseTime"]
                        + " autoCast=" + s["autoCast"] + " completeAutoSkill=" + s["completeAutoSkill"]
                        + " rangeX=" + s["rangeX"] + " rangeY=" + s["rangeY"]
                        + " rangeR=" + s["rangeR"] + " targetType=" + s["targetType"]
                        + " sendCastSkillId=" + s["sendCastSkillId"]
                        + " castByServer=" + s["castByServer"] + " map=" + _map);
                }
            }
            catch (e:Error) { _log("[关羽I配置] dump异常 " + e.message); }
        }

        // I释放后6秒内每秒快照：自身Buff列表(含时长)、当前技能act、自有弹道id。
        private function snapIState(gd:*):void
        {
            try
            {
                var me:* = gd["me"];
                var buffs:Array = [];
                var bc:* = me ? me["buffContainer"] : null;
                var dict:* = bc ? bc["getAllBuff"]() : null;
                if (dict)
                {
                    for (var k:* in dict)
                    {
                        var b:* = dict[k];
                        var d:* = b ? b["data"] : null;
                        if (d) buffs.push(int(d["id"]) + "/" + Number(d["time"]));
                    }
                }
                var actCls:* = _resolve("control.skill.SkillActControl");
                var act:* = actCls && me ? actCls["getInstance"]()["getActSkill"](me["id"]) : null;
                var actId:int = act && act["skillData"] ? int(act["skillData"]["id"]) : 0;
                var myId:int = int(me["id"]);
                var shoots:Array = [];
                var sl:* = gd["g_shootList"];
                var vals:* = sl ? sl["getValues"]() : null;
                for (var i:int = 0; vals && i < vals.length; i++)
                {
                    var sd:* = vals[i];
                    if (sd && int(sd["sendPlayerID"]) == myId) shoots.push(int(sd["id"]));
                }
                _log("[关羽I状态] buffs=" + (buffs.length ? buffs.join(",") : "无")
                    + " act=" + actId + " 自有弹道=" + (shoots.length ? shoots.join(",") : "无")
                    + " curCMP=" + Number(me["curCMP"]) + " map=" + _map);
            }
            catch (e:Error) { _log("[关羽I状态] 快照异常 " + e.message); }
        }

        // touchGate=false 时刷新不了共用出手间隔(_attemptAt)：用于I这种“冷却即按、不能拖累别的技能节奏”的键。
        private function cast(kc:*, key:int, skill:*, now:int, touchGate:Boolean = true):void
        {
            var hold:int = DailyCombatRules.holdTime(skill);
            _held = key; _pressedAt = now;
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
