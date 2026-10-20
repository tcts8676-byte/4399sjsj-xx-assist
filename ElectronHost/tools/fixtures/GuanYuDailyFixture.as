package
{
    import flash.display.Sprite;
    import flash.external.ExternalInterface;

    // 在SWF11/实际Flash运行时执行生产类，使用假按键与假服务器状态，不登录账号。
    public class GuanYuDailyFixture extends Sprite
    {
        private var checks:Array = [];
        private var registry:Object;
        private var me:Object;
        private var keys:Object;
        private var iSkill:Object;
        private var lSkill:Object;
        private var uSkill:Object;
        private var uFollow:Object;
        private var comboEnabled:Boolean;
        private var game:Object;
        private var enemies:Object;
        private var neutrals:Object;
        private var portals:Object;
        private var hidden:Object;
        private var presses:Array;
        private var logs:Array;
        private var combat:GuanYuCombat;
        private var shootList:Array;   // 指向 game.g_shootList.getValues 的假弹道列表

        public function GuanYuDailyFixture()
        {
            var result:Object;
            try
            {
                testPlan();
                checks = checks.concat(new DailyPlanFixture().run());
                testSharedTargets();
                testCombat();
                testExecute();
                testSoulStrategies();
                testSoulSelectionFix();
                testDodgeFilter();
                testJChainFilter();
                var settlement:DailySettlementFixture = new DailySettlementFixture();
                addChild(settlement);
                checks = checks.concat(settlement.run());
                removeChild(settlement);
                result = {ok:true, passed:checks.length, checks:checks};
            }
            catch (error:Error) { result = {ok:false, error:error.toString(), checks:checks}; }
            if (ExternalInterface.available) ExternalInterface.call("reportGuanYuFixture", result);
        }

        private function check(value:Boolean, name:String):void
        {
            if (!value) throw new Error(name);
            checks.push(name);
        }

        private function testPlan():void
        {
            check(DailyDungeonPlan.remaining(700003, 0, 4) == 1, "700003 fresh quota requires only one run");
            check(!DailyDungeonPlan.shouldEnter(700003, 1, 3), "700003 already consumed once is skipped after restart");
            check(!DailyDungeonPlan.shouldEnter(700003, 0, 3), "700003 reduced remaining quota is not challenged");
            check(DailyDungeonPlan.remaining(710003, 0, 4) == 4, "710003 fresh quota is four runs");
            check(DailyDungeonPlan.remaining(710003, 2, 2) == 2, "710003 resumes only the two remaining runs");
            check(DailyDungeonPlan.remaining(730002, 0, 3) == 3, "730002 fresh quota is three runs");
            check(DailyDungeonPlan.remaining(730002, 2, 1) == 1, "730002 resumes the one remaining run");
            check(!DailyDungeonPlan.shouldEnter(710003, 4, 0)
                && !DailyDungeonPlan.shouldEnter(730002, 3, 0), "exhausted quotas never enter again");
            check(DailyDungeonPlan.remaining(710003, 0, 2) == 2, "server remaining quota takes precedence over configured maximum");
            check(DailyDungeonPlan.remaining(710003, 0, 6) == 4, "extra server quota does not exceed requested four runs");
            var invalid:Boolean = false;
            try { DailyDungeonPlan.remaining(710003, -1, 4); }
            catch (error:Error) { invalid = true; }
            check(invalid, "invalid quota is rejected");
            var schedule:Array = [];
            for each (var id:int in DailyDungeonPlan.PASSES)
            {
                var used:int = 0;
                while (DailyDungeonPlan.shouldEnter(id, used, DailyDungeonPlan.limit(id) - used))
                { schedule.push(id); used++; }
            }
            check(schedule.join(",") == "700003,710003,710003,710003,710003,730002,730002,730002",
                "fresh daily schedule is exactly one plus four plus three");
        }

        private function testSoulStrategies():void
        {
            setup();
            var resolve:Function = function(name:String):* { return registry[name]; };
            var log:Function = function(message:String):void { logs.push(message); };
            check(SoulCombatRegistry.create(10501, resolve, log) is GuanYuCombat
                && SoulCombatRegistry.create(10217, resolve, log) is SunCeCombat,
                "shared registry resolves both souls for all farm hotkeys");
            check(!SoulCombatRegistry.supports(99999) && DailyDungeonPlan.isSupported(10217),
                "daily support comes from shared registry");
            me.soulID = 10217;
            delete enemies[2];
            var sun:SunCeCombat = new SunCeCombat(resolve, log);
            sun.attackAndAdvance(1000, 710003);
            check(count(73) == 1 && sun.holding, "SunCe casts I on first room tick without monsters");
            sun.attackAndAdvance(2000, 710003);
            check(count(73) == 1 && keys.state[73], "SunCe first cast stays held for charge");
            sun.suspend();
            iSkill.coolTime = 0; me.mapID = 1002;
            sun.attackAndAdvance(2100, 710003);
            check(count(73) == 2, "SunCe immediately casts I after loading without target or 350ms wait");
            sun.suspend(); iSkill.coolTime = 0; me.mapID = 1003;
            sun.attackAndAdvance(2200, 710003);
            sun.suspend(); iSkill.coolTime = 0; me.mapID = 1001;
            sun.attackAndAdvance(2300, 710003);
            sun.attackAndAdvance(2500, 710003);
            check(!sun.holding && count(73) == 4,
                "loading suspend preserves charge count: fourth cast uses quick hold");

            portals[1002] = {id:1002,x:1850,y:100};
            iSkill.coolTime = 1000;
            sun.attackAndAdvance(3000, 710003, 1002);
            check(!keys.state[68], "SunCe does not move into portal while I is cooling down");
            iSkill.coolTime = 0;
            sun.attackAndAdvance(3100, 710003, 1002);
            check(keys.state[68] && count(73) == 4, "SunCe goes to portal with I ready without wasting it");
            sun.suspend();

            setup(1003); me.soulID = 10217; enemies[2].classID = 999;
            sun = new SunCeCombat(resolve, log);
            sun.attackAndAdvance(1000, 710003);
            check(count(73) == 1 && count(76) == 0, "SunCe room-entry I precedes boss L");
            sun.attackAndAdvance(4100, 710003);
            check(count(76) == 1 && count(85) == 0, "SunCe final-room boss gets L but never U");
            sun.reset();

            setup(); me.soulID = 10217; delete enemies[2];
            var child:Object = {id:1050103,castByKey:true,coolTime:0,firstSkill:1050102};
            iSkill.coolTime = 2000;
            game.g_skillList.getSkill = function(id:int):* { return id == 1050103 ? child : id == 1050102 ? iSkill : null; };
            registry["control.player.me.SkillMeActControl"] = {getInstance:function():Object
            { return {getSkillArrByKeyCode:function(key:int, ignored:Boolean):Array { return [1050103,1050102]; }}; }};
            registry["control.QuickKeyControl"] = {getInstance:function():Object
            { return {quickKeys:{getValue:function(slot:int):Object { return iSkill; }}}; }};
            sun = new SunCeCombat(resolve, log);
            sun.attackAndAdvance(1000, 710003);
            check(count(73) == 0, "zero-CD child never masks shortcut/root I cooldown on room entry");
            iSkill.coolTime = 0;
            sun.attackAndAdvance(1050, 710003);
            check(count(73) == 1, "pending entry I fires on first ready tick even without monsters");
            sun.reset();

            // 换房瞬间按键被游戏吞掉（state置位但技能不启动）：验证失败后立即松开重按，
            // 不再空等整个蓄力时长。
            setup(); me.soulID = 10217; delete enemies[2];
            var originalDown:Function = keys.doKeyDown;
            var swallowNext:Boolean = true;
            keys.doKeyDown = function(key:int):void
            {
                originalDown(key);
                if (key == 73 && swallowNext) { iSkill.coolTime = 0; swallowNext = false; }
            };
            sun = new SunCeCombat(resolve, log);
            sun.attackAndAdvance(1000, 710003);
            check(count(73) == 1 && sun.holding && iSkill.coolTime == 0,
                "swallowed entry I stays held during the verification window");
            sun.attackAndAdvance(1100, 710003);
            check(count(73) == 2 && sun.holding && iSkill.coolTime > 0,
                "swallowed press is released and re-pressed within one verification cycle");
            sun.attackAndAdvance(2000, 710003);
            check(count(73) == 2 && keys.state[73],
                "re-pressed entry I continues its charge hold without double-counting");
            sun.reset();

            var target:Object = {id:160121,passId:160121};
            var wrong:Object = {id:160111,passId:160111,title:"争夺元神（下）",passName:"争夺元神"};
            var model:Object = {getDataById:function(id:int):* { return null; }};
            check(StarSoulDungeon.find([wrong,target], model) === target,
                "F4 chooses only PassID 160121 regardless of names/order");
            check(StarSoulDungeon.find([wrong], model) == null
                && !StarSoulDungeon.isTarget({id:160121,passId:160111}),
                "F4 never falls back to same-name or wrong-PassID dungeons");
            check(StarSoulDungeon.find([target], model, function(item:*):Boolean { return false; }) == null,
                "F4 respects entry eligibility for exact target");
        }

        private function setup(map:int = 1001):void
        {
            presses = []; logs = []; enemies = {}; neutrals = {}; portals = {}; hidden = {};
            comboEnabled = false; shootList = [];
            me = new FixturePlayer(); me.mapID = map;
            iSkill = {id:1050102, castByKey:true, coolTime:0, consumeMP:0, consumeType:0, type:0};
            lSkill = {id:1050104, castByKey:true, coolTime:0, consumeMP:0, consumeType:0, type:0};
            uSkill = {id:1050101, castByKey:true, coolTime:0, consumeMP:0, consumeType:0, type:0};
            uFollow = {id:10501011, castByKey:false, coolTime:0, consumeMP:0, consumeType:0, type:0};
            enemies[2] = new FixtureMonster(2, 10, map, 1000);
            keys = {gAttack_1Code:85, gAttack_2Code:73, gAttack_4Code:76, gMoveUpCode:87,
                gMoveDownCode:83, gMoveLeftCode:65, gMoveRightCode:68, state:{}};
            keys.doKeyDown = function(key:int):void
            {
                keys.state[key] = true; presses.push(key);
                if (key == 73) iSkill.coolTime = 2000;
                if (key == 76) lSkill.coolTime = 5000;
                if (key == 85)
                {
                    if (comboEnabled && int(game.g_KeyNextSkill[0][0]) == 1050101)
                    { uFollow.coolTime = 5000; game.g_KeyNextSkill[0] = [0,0]; }
                    else
                    {
                        uSkill.coolTime = 5000;
                        if (comboEnabled) game.g_KeyNextSkill[0] = [1050101,new Date().time];
                    }
                }
            };
            keys.doKeyUp = function(key:int):void { keys.state[key] = false; };
            var control:Object = {KeepDelayBuffKeyCode:0};
            control.getSkillArrByKeyCode = function(key:int, ignored:Boolean):Array
            { return key == 73 ? [1050102] : key == 76 ? [1050104] : key == 85
                ? (comboEnabled ? [1050101,10501011] : [1050101]) : []; };
            var monsters:Object = {};
            monsters.getMonInfo = function(id:int):Object
            {
                if (id == 996) return null;
                return {monType:id == 999 || id == 901 || id == 994 ? 1 : id == 998 || id == 995 ? 2 : 0,
                    bossType:id == 900 || id == 901 ? 3 : id == 999 || id == 998 || id == 993 ? 1 : id == 997 || id == 994 ? 2 : 0,
                    name:id == 900 || id == 901 ? "scene trap" : "test monster"};
            };
            var transport:Object = {enableSwitch:true, m_transportDatas:portals};
            transport.isTransportHide = function(id:int):Boolean { return hidden[id] === true; };
            var skillList:Object = {};
            skillList.getSkill = function(id:int):Object { return id == 1050102 ? iSkill : id == 1050101
                ? uSkill : id == 10501011 ? uFollow : id == 1050104 ? lSkill : null; };
            var passes:Object = {};
            passes.getValue = function(id:int):Object { return {sceneIds:[1001,1002,1003]}; };
            var camp:Object = {};
            camp.getEnemyMap = function(social:int):Array { return [{content:enemies}]; };
            camp.getNeutralMap = function():Object { return {content:neutrals}; };
            game = {me:me, g_skillList:skillList, g_passKeyBox:passes, g_monsterList:{map:{content:enemies}},
                g_KeyNextSkill:[[0,0]],
                g_shootList:{getValues:function():Array { return shootList; }}};
            registry = {
                "data.GameData":game,
                "data.MonsterData":FixtureMonster,
                "control.KeyControl":keys,
                "control.player.me.SkillMeActControl":{getInstance:function():Object { return control; }},
                "control.data.DataMonsterControl":{getInstance:function():Object { return monsters; }},
                "control.map.MapTransportControl":{getInstance:function():Object { return transport; }},
                "control.skill.HitTestCampManage":camp
            };
            combat = new GuanYuCombat(function(name:String):* { return registry[name]; },
                function(message:String):void { logs.push(message); });
        }

        private function count(key:int):int
        {
            var result:int = 0;
            for each (var value:int in presses) if (value == key) result++;
            return result;
        }

        private function testSharedTargets():void
        {
            setup(); delete enemies[2];
            enemies[-11] = new FixtureMonster(-11, 10, 1001, 300);
            enemies[-12] = new FixtureMonster(-12, 999, 1001, 400);
            enemies[-13] = new FixtureMonster(-13, 997, 1001, 500);
            enemies[-14] = new FixtureMonster(-14, 900, 1001, 200);
            var resolve:Function = function(name:String):* { return registry[name]; };
            var targets:Array = BattleTargets.collect(resolve, me);
            var ids:Array = [];
            for each (var item:Object in targets) ids.push(item.id);
            check(ids.length == 3 && ids.indexOf(-11) >= 0 && ids.indexOf(-12) >= 0 && ids.indexOf(-13) >= 0,
                "shared target collection keeps progress monsters and excludes scene objects for every caller");
            targets = BattleTargets.collect(resolve, me, false);
            check(targets.length == 3, "enemy-only collection also excludes scene objects");
            targets = BattleTargets.collect(resolve, me, true, function(ignored:Object):void { throw new Error("broken diagnostics"); });
            check(targets.length == 3, "excluded-target diagnostic failures do not affect shared filtering");

            neutrals[-21] = new FixtureMonster(-21, 900, 1001, 150); neutrals[-21].social = 0;
            neutrals[-22] = new FixtureMonster(-22, 10, 1001, 180); neutrals[-22].social = 0;
            targets = BattleTargets.collect(resolve, me);
            ids = [];
            for each (item in targets) ids.push(item.id);
            check(ids.length == 4 && ids.indexOf(-21) < 0 && ids.indexOf(-22) >= 0,
                "shared filtering excludes neutral scene traps but retains destructible blockers");
            delete registry["control.skill.HitTestCampManage"];
            targets = BattleTargets.collect(resolve, me);
            check(targets.length == 3, "fallback monster-list collection applies the same scene-object filter");

            for each (var passId:int in DailyDungeonPlan.PASSES)
            {
                setup(); delete enemies[2]; iSkill.coolTime = 1000;
                enemies[-100] = new FixtureMonster(-100, 900, 1001, -100);
                combat.attackAndAdvance(1000, passId);
                check(presses.length == 0, "scene traps are excluded in pass " + passId);
            }
        }

        private function testCombat():void
        {
            setup(); me.soulID = 10001; combat.attackAndAdvance(1000, 710003);
            check(presses.length == 0, "other souls never execute GuanYu combat");

            setup(); combat.attackAndAdvance(1000, 710003);
            check(count(73) == 1 && count(76) == 0 && count(85) == 0, "I starts immediately even while the enemy is far away");
            combat.attackAndAdvance(1200, 710003);
            check(count(73) == 1 && keys.state[68], "move toward enemies during the persistent I effect");
            combat.attackAndAdvance(1600, 710003);
            check(count(73) == 1, "I is not spammed while cooling down");
            iSkill.coolTime = 0; combat.attackAndAdvance(2100, 710003);
            check(count(73) == 2, "I is recast when its cooldown ends");
            check(count(74) == 0, "combat never falls back to ordinary J attacks");
            combat.reset();
            check(!keys.state[73] && !keys.state[68], "reset releases attack and movement keys");

            setup(1003); combat.attackAndAdvance(1000, 710003);
            check(count(73) == 1 && count(76) == 0 && count(85) == 0,
                "final room does not cast L or U when the selected target is not a boss");

            setup(); enemies[2].classID = 999; combat.attackAndAdvance(1000, 710003);
            check(count(73) == 1 && count(76) == 0 && count(85) == 0, "ready I fires first even when a boss is selected");
            combat.attackAndAdvance(1400, 710003);
            check(count(76) == 1 && count(73) == 1, "selected MonBossType one target casts L in the I cooldown gap");
            combat.attackAndAdvance(1800, 710003);
            check(count(85) == 1 && count(76) == 1, "selected boss also casts U after L");
            combat.attackAndAdvance(2200, 710003);
            check(count(76) == 1 && count(85) == 1 && count(73) == 1, "boss L and U are not spammed while cooling down");
            lSkill.coolTime = 0; combat.attackAndAdvance(2600, 710003);
            check(count(76) == 2, "L can be recast when ready while the boss remains selected");
            uSkill.coolTime = 0; combat.attackAndAdvance(3000, 710003);
            check(count(85) == 2, "U can be recast when ready while the boss remains selected");

            setup(); enemies[2].classID = 999; iSkill.coolTime = 1000; combat.attackAndAdvance(1000, 710003);
            check(count(76) == 1, "boss monster metadata also triggers L");
            setup(); enemies[2].classID = 998; iSkill.coolTime = 1000; combat.attackAndAdvance(1000, 710003);
            check(count(76) == 1, "MonBossType one boss with native monType two triggers L");

            setup(); enemies[2].classID = 993; iSkill.coolTime = 1000; combat.attackAndAdvance(1000, 710003);
            check(count(76) == 1, "MonBossType rather than render monType determines boss skill eligibility");
            setup(1003); enemies[2].classID = 995; combat.attackAndAdvance(1000, 710003);
            check(count(76) == 0 && count(85) == 0, "render boss type alone does not enable L or U");
            setup(1003); enemies[2].classID = 994; combat.attackAndAdvance(1000, 710003);
            check(count(76) == 0 && count(85) == 0, "MonBossType two elite target does not enable L or U");
            setup(); enemies[2].x = 180; enemies[3] = new FixtureMonster(3, 999, 1001, 1500);
            combat.attackAndAdvance(1000, 710003);
            check(count(76) == 0 && count(85) == 0, "an unselected boss elsewhere in the room does not enable L or U");
            setup(1003); delete enemies[2]; combat.attackAndAdvance(1000, 710003);
            check(count(76) == 0 && count(85) == 0, "no selected target does not enable boss skills even in the final room");
            setup(); enemies[2].classID = 999;
            neutrals[4] = new FixtureMonster(4, 999, 1001, 200); neutrals[4].social = 0;
            combat.attackAndAdvance(1000, 710003);
            check(count(76) == 0 && count(85) == 0, "selecting a neutral blocker instead of the boss does not enable L or U");

            setup(); portals[1002] = {id:1002, x:600, y:100};
            combat.attackAndAdvance(1000, 710003, 1002);
            check(count(73) == 1 && !keys.state[68], "ready I fires before walking even to the server-opened forward portal");
            combat.attackAndAdvance(1400, 710003, 1002);
            check(keys.state[68] && count(73) == 1, "the server-opened portal is walked to right after the I press releases");

            setup(1002); delete enemies[2]; iSkill.coolTime = 1000;
            portals[1001] = {id:1001, x:50, y:100}; portals[1003] = {id:1003, x:600, y:100};
            combat.attackAndAdvance(1000, 710003);
            check(keys.state[68] && !keys.state[65], "automatic advancement ignores the backward portal");

            setup(); portals[1002] = {id:1002, x:600, y:100}; hidden[1002] = true;
            combat.attackAndAdvance(1000, 710003, 1002);
            check(count(73) == 1 && !keys.state[68], "hidden portals are not used");

            setup(); delete enemies[2]; iSkill.coolTime = 1000;
            enemies[-263856] = new FixtureMonster(-263856, 901, 1001, -100);
            combat.attackAndAdvance(1000, 730002);
            check(presses.length == 0, "scene-object classification excludes traps before chasing and boss detection");

            setup(); iSkill.coolTime = 1000;
            enemies[-263856] = new FixtureMonster(-263856, 900, 1001, -100);
            combat.attackAndAdvance(1000, 730002);
            check(keys.state[68] && !keys.state[65], "positive enemy is selected instead of a nearer negative trap");

            setup(); delete enemies[2]; iSkill.coolTime = 1000;
            enemies[-263856] = new FixtureMonster(-263856, 900, 1001, -100);
            portals[1002] = {id:1002, x:600, y:100};
            combat.attackAndAdvance(1000, 730002);
            check(keys.state[68] && count(73) == 0, "negative trap does not prevent automatic forward advancement");

            setup(); delete enemies[2]; iSkill.coolTime = 1000;
            enemies[-263855] = new FixtureMonster(-263855, 10, 1001, 1000);
            enemies[-263856] = new FixtureMonster(-263856, 900, 1001, -100);
            combat.attackAndAdvance(1000, 730002);
            check(keys.state[68] && !keys.state[65], "other negative monster IDs remain valid tracking targets");

            setup(); delete enemies[2]; iSkill.coolTime = 1000;
            enemies[-263855] = new FixtureMonster(-263855, 999, 1001, 1000);
            combat.attackAndAdvance(1000, 730002);
            check(count(76) == 1, "other negative boss IDs still trigger the L buff");

            setup(); delete enemies[2]; iSkill.coolTime = 1000;
            enemies[-272228] = new FixtureMonster(-272228, 900, 1001, -100);
            combat.attackAndAdvance(1000, 730002);
            delete enemies[-272228];
            enemies[-290001] = new FixtureMonster(-290001, 900, 1001, -100);
            combat.attackAndAdvance(2000, 730002);
            check(presses.length == 0, "respawned traps with changing instance IDs remain excluded");
            var ignored:int = 0;
            for each (var message:String in logs)
                if (message.indexOf("MonBossType=3") >= 0) ignored++;
            check(ignored == 1, "trap diagnostics are emitted once per configuration class per room");

            setup(); delete enemies[2]; iSkill.coolTime = 1000;
            enemies[-263856] = new FixtureMonster(-263856, 10, 1001, 1000);
            combat.attackAndAdvance(1000, 730002);
            check(keys.state[68], "the old fixed ID is trackable when its configuration is a normal monster");

            setup(); delete enemies[2]; iSkill.coolTime = 1000;
            enemies[-272228] = new FixtureMonster(-272228, 997, 1001, 1000);
            combat.attackAndAdvance(1000, 730002);
            check(keys.state[68], "negative elite-monster IDs are preserved");

            setup(); delete enemies[2]; iSkill.coolTime = 1000;
            enemies[12345] = new FixtureMonster(12345, 900, 1001, -100);
            combat.attackAndAdvance(1000, 730002);
            check(presses.length == 0, "positive-ID scene traps are also excluded by configuration");

            setup(); delete enemies[2]; iSkill.coolTime = 1000;
            enemies[-272228] = new FixtureMonster(-272228, 996, 1001, 1000);
            combat.attackAndAdvance(1000, 730002);
            check(keys.state[68], "missing configuration does not falsely discard an enemy");

            setup(); delete enemies[2]; iSkill.coolTime = 1000;
            enemies[12345] = {id:12345, classID:900, HP:100, x:1000, y:100, mapID:1001, social:2};
            combat.attackAndAdvance(1000, 730002);
            check(keys.state[68], "non-monster roles are not misclassified through colliding configuration IDs");

            setup(); combat.attackAndAdvance(1000, 710003); me.HP = 0;
            combat.attackAndAdvance(1200, 710003);
            check(!keys.state[73] && count(73) == 1, "death releases held keys without casting again");
        }

        private function enableCombo():void
        {
            comboEnabled = true;
            uSkill.nextSkillCtrl = [[10501011]];
            uSkill.nextSkillCtrlTime = 5000;
            enemies[2].classID = 999;
        }

        private function testExecute():void
        {
            setup(); enableCombo();
            var target:Object = {role:enemies[2], neutral:false, monsterInfo:{bossType:1}};
            enemies[2].HP = 25;
            check(!GuanYuSkillRules.executeTarget(target), "exactly twenty-five percent is not below the execution threshold");
            enemies[2].HP = 24;
            check(GuanYuSkillRules.executeTarget(target), "selected live boss below twenty-five percent permits execution");
            enemies[2].HP = 0;
            check(!GuanYuSkillRules.executeTarget(target), "dead bosses never trigger execution");
            enemies[2].HP = 20; enemies[2].maxHP = 0;
            check(!GuanYuSkillRules.executeTarget(target), "invalid maximum HP never triggers execution");
            enemies[2].maxHP = 100; target.monsterInfo.bossType = 2;
            check(!GuanYuSkillRules.executeTarget(target), "elite targets are excluded from GuanYu execution");

            var phase:Object = GuanYuSkillRules.uPhase(game,[1050101,10501011],new Date().time);
            check(!phase.followUp && phase.ids.join(",") == "1050101", "U follow-up is removed from an unopened root skill group");
            game.g_KeyNextSkill[0] = [1050101,new Date().time];
            phase = GuanYuSkillRules.uPhase(game,[1050101,10501011],new Date().time);
            check(phase.followUp && phase.ids[0] == 10501011, "native combo window selects the actual U follow-up skill");
            game.g_KeyNextSkill[0] = [1050101,new Date().time-10000];
            phase = GuanYuSkillRules.uPhase(game,[1050101,10501011],new Date().time);
            check(!phase.followUp, "expired native U window is not forced open");

            setup(); enableCombo(); enemies[2].HP = 20;
            combat.attackAndAdvance(1000,710003);
            check(count(85) == 1 && count(76) == 0, "low-HP boss primes U before ordinary L or I casts");
            combat.attackAndAdvance(1400,710003);
            check(count(85) == 2 && uSkill.coolTime > 0 && int(game.g_KeyNextSkill[0][0]) == 0,
                "second U uses the native follow-up while first-stage cooldown is still running");
            var executeLog:Boolean = false;
            for each (var line:String in logs) if (line.indexOf("skill=10501011") >= 0) executeLog = true;
            check(executeLog, "execution logs the resolved follow-up skill rather than a fabricated skill ID");

            setup(); enableCombo(); enemies[2].HP = 60;
            iSkill.coolTime = 5000;                 // 先让出节奏给Boss技
            combat.attackAndAdvance(1000,710003); // L
            combat.attackAndAdvance(1400,710003); // U一段(开窗)
            check(count(85) == 1 && count(76) == 1 && count(73) == 0,
                "high-HP boss reserves L and U while I stays cooling");
            iSkill.coolTime = 0; iSkill.type = 4; iSkill.hitDelay = 10000;
            combat.attackAndAdvance(1800,710003); // I长按
            check(count(73) == 1 && keys.state[73], "persistent I starts and holds after boss L and U");
            enemies[2].HP = 20; combat.attackAndAdvance(2200,710003);
            check(count(85) == 2 && !keys.state[73], "low-HP execution preempts the script's held persistent I key");

            setup(); enableCombo(); enemies[2].HP = 25;
            game.g_KeyNextSkill[0] = [1050101,new Date().time]; uSkill.coolTime = 5000;
            combat.attackAndAdvance(1000,710003);
            check(count(85) == 0, "available follow-up is not spent at or above twenty-five percent HP");

            setup(); enableCombo(); enemies[2].HP = 20;
            game.g_KeyNextSkill[0] = [1050101,new Date().time-10000]; uSkill.coolTime = 5000;
            combat.attackAndAdvance(1000,710003);
            check(count(85) == 0 && uSkill.coolTime == 5000, "expired follow-up never bypasses real skill cooldown");

            setup(); enableCombo(); enemies[2].HP = 20; enemies[2].classID = 997;
            game.g_KeyNextSkill[0] = [1050101,new Date().time];
            combat.attackAndAdvance(1000,710003);
            check(count(85) == 0, "native U window does not allow execution of a non-boss selected target");

            setup(); enableCombo(); enemies[2].HP = 20;
            game.g_KeyNextSkill[0] = [1050101,new Date().time]; uFollow.consumeMP = 1000;
            combat.attackAndAdvance(1000,710003);
            check(count(85) == 0, "execution still respects the follow-up skill's native resource cost");

            setup(); enableCombo(); enemies[2].HP = 20; me.soulID = 10001;
            game.g_KeyNextSkill[0] = [1050101,new Date().time];
            combat.attackAndAdvance(1000,710003);
            check(presses.length == 0, "the entire execution strategy remains exclusive to soul 10501");
        }

        private function testSoulSelectionFix():void
        {
            // 魂力解放把面板选中切到备选槽：还原后 getCurSoulId 回到出战槽
            var mock:MockSoulSelectionModel = new MockSoulSelectionModel(1, 2);
            var defFunc:Function = function(name:String):*
            {
                if (name == "data.soul.SoulModel") return mock;
                if (name == "data.GameData") return {me:{slotID:1}};
                return null;
            };
            var logged:Array = [];
            var log:Function = function(msg:String):void { logged.push(msg); };
            check(SoulSelectionFix.restore(defFunc, log) && mock.selectedSlot == 1 && logged.length == 1,
                "soul selection polluted by liberation is restored to the deployed slot");
            check(!SoulSelectionFix.restore(defFunc, log) && logged.length == 1,
                "restoring an already-deployed selection is a no-op without logs");
            // 出战槽未知（slotID=0）时不做任何改动
            var mock2:MockSoulSelectionModel = new MockSoulSelectionModel(1, 3);
            var defFunc2:Function = function(name:String):*
            {
                if (name == "data.soul.SoulModel") return mock2;
                if (name == "data.GameData") return {me:{slotID:0}};
                return null;
            };
            check(!SoulSelectionFix.restore(defFunc2, null) && mock2.selectedSlot == 3,
                "unknown deployed slot leaves the selection untouched");
        }

        private function testDodgeFilter():void
        {
            // —— 单元：只认击倒性质的动作(击飞8/9、倒地12) ——
            check(DodgeFilter.isKnockdownShoot({hurtAction:8}),
                "fly-up knockdown action 8 counts as dodge-worthy");
            check(DodgeFilter.isKnockdownShoot({hurtAction:9}),
                "fly-down knockdown action 9 counts as dodge-worthy");
            check(DodgeFilter.isKnockdownShoot({hurtAction:12}),
                "lying knockdown action 12 counts as dodge-worthy");
            check(!DodgeFilter.isKnockdownShoot({hurtAction:0}),
                "shots without a forced hurt action are not dodged");
            check(!DodgeFilter.isKnockdownShoot({hurtAction:-1}),
                "super-armor hurt action -1 is not knockdown");
            check(!DodgeFilter.isKnockdownShoot({hurtAction:-2}),
                "no-hurt action -2 is not knockdown");
            check(!DodgeFilter.isKnockdownShoot({hurtAction:4}),
                "ordinary flinch actions are not knockdown");
            check(!DodgeFilter.isKnockdownShoot({}),
                "dynamic objects without hurtAction read as 0 and are skipped");
            check(DodgeFilter.isKnockdownShoot(new FixtureSealedNoHurtAction()),
                "sealed instances missing the field fall back to the old dodging behavior");

            // —— 集成：房间里的无害弹道不再把状态切成躲避 ——
            setup(); delete enemies[2]; iSkill.coolTime = 1000;
            portals[1002] = {id:1002, x:600, y:100};
            shootList.push({id:7001, lifecycle:600, showTime:0, sendPlayerID:2, social:2,
                rangeX:80, rangeY:60, rangeR:0, x:90, y:100, dir:1, speedX:0, speedY:0, hurtAction:0});
            combat.attackAndAdvance(1000, 710003, 1002);
            check(keys.state[68] && combat.status != "躲避陷阱/飞行道具",
                "a non-knockdown projectile overlapping the player does not trigger dodging");

            setup(); delete enemies[2]; iSkill.coolTime = 1000;
            portals[1002] = {id:1002, x:600, y:100};
            shootList.push({id:7002, lifecycle:600, showTime:0, sendPlayerID:2, social:2,
                rangeX:80, rangeY:60, rangeR:0, x:90, y:100, dir:1, speedX:0, speedY:0, hurtAction:8});
            combat.attackAndAdvance(1000, 710003, 1002);
            check(combat.status == "躲避陷阱/飞行道具",
                "a knockdown projectile overlapping the player still triggers dodging");
        }

        private function testJChainFilter():void
        {
            // —— J连段辅助（src/util/JChainFilter）：只在玩家物理按住攻击键时，
            //    修复被其它按键打断的全局旗标 keyDown/nowKeyDownCode ——
            var healKeys:Array = [];
            var paused:Boolean = false;
            var chatFocused:Boolean = false;
            var commonArea:Boolean = false;
            var stageActive:Boolean = true;
            var player:Object = {HP:100};
            var kc:Object = null;
            var resolve:Function = function(name:String):*
            {
                if (name == "control.KeyControl") return kc;
                if (name == "data.GameData") return {me:player};
                if (name == "cfg.staticCFG") return {
                    isStageActivate: stageActive,
                    isCommonArea: function():Boolean { return commonArea; }
                };
                if (name == "control.ui.ChatControl") return {
                    getInstance: function():Object {
                        return {isInputFocus: function():Boolean { return chatFocused; }};
                    }
                };
                return null;
            };
            var filter:JChainFilter = new JChainFilter(resolve,
                function(message:String):void {},
                function():Boolean { return paused; });

            // 与 KeyControl.doKeyDown 一致的假实现：调用即修 keyDown/nowKeyDownCode
            //（真实函数在 state 去重早退之前就写这两个旗标，KeyControl:352-353）。
            var reset:Function = function(keyDown:Boolean, code:int, attack:int = 74):void
            {
                healKeys = [];
                kc = {gAttack_Code:attack, keyDown:keyDown, nowKeyDownCode:code};
                kc.doKeyDown = function(key:int):void
                {
                    healKeys.push(key);
                    kc.keyDown = true;
                    kc.nowKeyDownCode = key;
                };
            };

            // 1. 没按住 → 完全静默
            reset(false, -1);
            filter.tick(1000);
            check(healKeys.length == 0,
                "j-assist stays idle while the attack key is not held");

            // 2. 按住但 keyDown 被别的键 doKeyUp 清断 → 补一次
            reset(false, -1);
            filter.noteKeyDown(74);
            filter.tick(1001);
            check(healKeys.length == 1 && healKeys[0] == 74,
                "held attack key with a broken keyDown flag gets one healing press");

            // 3. 旗标健康 → 不重复按（游戏自己的逐帧重试已在跑）
            reset(true, 74);
            filter.tick(1002);
            check(healKeys.length == 0,
                "healthy keyDown/nowKeyDownCode flags are left untouched");

            // 4. nowKeyDownCode 被方向键覆盖 → 修回攻击键
            reset(true, 65);
            filter.tick(1003);
            check(healKeys.length == 1 && kc.nowKeyDownCode == 74,
                "direction key clobbering nowKeyDownCode is repaired back to the attack key");

            // 5. 松开 → 立即停手
            reset(false, -1);
            filter.noteKeyUp(74);
            filter.tick(1004);
            check(healKeys.length == 0,
                "releasing the attack key stops the assist immediately");

            // 6. 挂机脚本运行 → 自动暂停
            paused = true;
            reset(false, -1);
            filter.noteKeyDown(74);
            filter.tick(1005);
            check(healKeys.length == 0,
                "running farm scripts pause the assist");
            paused = false;

            // 7. 攻击键被重绑定（gAttack_Code != 74）→ 按新键码补
            reset(false, -1, 88);
            filter.noteKeyDown(88);
            filter.tick(1006);
            check(healKeys.length == 1 && healKeys[0] == 88,
                "remapped attack key is healed under its own keycode");

            // 8. 血量为 0 → 不补
            reset(false, -1);
            filter.noteKeyDown(74);
            player = {HP:0};
            filter.tick(1007);
            check(healKeys.length == 0, "zero HP does not inject presses");
            player = {HP:100};

            // 9. 未进入游戏（无 me）→ 不补
            reset(false, -1);
            filter.noteKeyDown(74);
            player = null;
            filter.tick(1008);
            check(healKeys.length == 0, "missing player data does not inject presses");
            player = {HP:100};

            // 10. 聊天输入中 → 不补（避免打字时挥刀）
            reset(false, -1);
            filter.noteKeyDown(74);
            chatFocused = true;
            filter.tick(1009);
            check(healKeys.length == 0, "chat input focus blocks the assist");
            chatFocused = false;

            // 11. 大厅（common area）→ 不补
            reset(false, -1);
            filter.noteKeyDown(74);
            commonArea = true;
            filter.tick(1010);
            check(healKeys.length == 0, "common area (hall) blocks the assist");
            commonArea = false;

            // 12. 窗口未激活 → 不补（与 StateGamePlay 的 isStageActivate 闸一致）
            reset(false, -1);
            filter.noteKeyDown(74);
            stageActive = false;
            filter.tick(1011);
            check(healKeys.length == 0, "inactive stage blocks the assist");
            stageActive = true;

            // 13. 全程只有用例 2/4/7 补过 → healCount 恰为 3
            check(filter.healCount == 3,
                "heal counter totals only the presses the broken flags required");
        }
    }
}

// 封闭类且没有 hurtAction 属性：bracket 访问应抛 ReferenceError，走 DodgeFilter 的兜底分支。
class FixtureSealedNoHurtAction
{
    public function FixtureSealedNoHurtAction() {}
    public var lifecycle:int = 600;
}

// 与生产PlayerData一样使用封闭类，以暴露不存在的属性访问，而不是让Object返回undefined。
class FixturePlayer
{
    public function FixturePlayer() {}
    public var id:int = 1;
    public var soulID:int = 10501;
    public var HP:Number = 100;
    public var MP:Number = 100;
    public var curCMP:Number = 100;
    public var panelDir:int = 1;
    public var x:Number = 100;
    public var y:Number = 100;
    public var mapID:int = 1001;
    public var social:int = 1;
}

class FixtureMonster
{
    public var id:int;
    public var classID:int;
    public var mapID:int;
    public var x:Number;
    public var y:Number = 100;
    public var HP:Number = 100;
    public var maxHP:Number = 100;
    public var social:int = 2;
    public var xRange:int = 40;
    public var yRange:int = 40;

    public function FixtureMonster(instanceId:int, configurationId:int, map:int, positionX:Number)
    {
        id = instanceId; classID = configurationId; mapID = map; x = positionX;
    }
}

// SoulSelectionFix 用的假 SoulModel：模拟魂力解放把面板选中切到备选槽后的还原行为。
// 生产 setter 只写 m_curShowSoul；置 null 后 getCurSoulId 回退 me.slotID（出战槽）。
class MockSoulSelectionModel
{
    public var selectedSlot:int;
    public var deployedSlot:int;

    public function MockSoulSelectionModel(deployed:int, selected:int)
    {
        deployedSlot = deployed;
        selectedSlot = selected;
    }

    public function getInstance():MockSoulSelectionModel { return this; }
    public function getCurSoulId():int { return selectedSlot; }
    public function set curShowSoul(value:*):void
    {
        if (value == null) selectedSlot = deployedSlot;
        else selectedSlot = 2;
    }
}
