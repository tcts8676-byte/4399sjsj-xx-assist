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
                testGuanYuIEnhance();
                testSunCeIEnhance();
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
            iSkill.coolTime = 1000;   // 无限释放：getIState 读取前把整组 CD 清零，不再等 CD
            sun.attackAndAdvance(3000, 710003, 1002);
            check(keys.state[68] && count(73) == 4,
                "SunCe walks into the portal immediately because the I group CD is cleared");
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
            check(count(73) == 1 && sun.holding,
                "cooling I still fires on room entry because the group CD is cleared");
            sun.reset();

            // 无限释放：I 组 CD 每拍清零；按键写入的 coolTime=2000 不再挡住下一发。
            setup(); me.soulID = 10217;   // 保留怪物：常规释放分支需要有目标
            sun = new SunCeCombat(resolve, log);
            sun.attackAndAdvance(1000, 710003);
            check(count(73) == 1 && sun.holding, "SunCe casts I on first room tick");
            sun.attackAndAdvance(4300, 710003);   // 蓄力松键后立即重按，不等 2000ms 冷却
            check(count(73) == 2, "I group cooldown is cleared so recasting needs no CD wait");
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
                setup(); delete enemies[2]; iSkill.castByKey = false; // 关闭I：本用例只验证场景物件过滤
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
            check(count(85) == 0 && count(76) == 1, "selected boss never casts U after L");
            combat.attackAndAdvance(2200, 710003);
            check(count(76) == 1 && count(85) == 0 && count(73) == 1, "boss L is not spammed while cooling down and U stays untouched");
            lSkill.coolTime = 0; combat.attackAndAdvance(2600, 710003);
            check(count(76) == 2, "L can be recast when ready while the boss remains selected");
            uSkill.coolTime = 0; combat.attackAndAdvance(3000, 710003);
            check(count(85) == 0, "U is never recast even when its cooldown is ready");

            setup(); enemies[2].classID = 999; iSkill.castByKey = false; combat.attackAndAdvance(1000, 710003);
            check(count(76) == 1, "boss monster metadata also triggers L");
            setup(); enemies[2].classID = 998; iSkill.castByKey = false; combat.attackAndAdvance(1000, 710003);
            check(count(76) == 1, "MonBossType one boss with native monType two triggers L");

            setup(); enemies[2].classID = 993; iSkill.castByKey = false; combat.attackAndAdvance(1000, 710003);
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

            setup(1002); delete enemies[2]; iSkill.castByKey = false;
            portals[1001] = {id:1001, x:50, y:100}; portals[1003] = {id:1003, x:600, y:100};
            combat.attackAndAdvance(1000, 710003);
            check(keys.state[68] && !keys.state[65], "automatic advancement ignores the backward portal");

            setup(); portals[1002] = {id:1002, x:600, y:100}; hidden[1002] = true;
            combat.attackAndAdvance(1000, 710003, 1002);
            check(count(73) == 1 && !keys.state[68], "hidden portals are not used");

            setup(); delete enemies[2]; iSkill.castByKey = false;
            enemies[-263856] = new FixtureMonster(-263856, 901, 1001, -100);
            combat.attackAndAdvance(1000, 730002);
            check(presses.length == 0, "scene-object classification excludes traps before chasing and boss detection");

            setup(); iSkill.castByKey = false;
            enemies[-263856] = new FixtureMonster(-263856, 900, 1001, -100);
            combat.attackAndAdvance(1000, 730002);
            check(keys.state[68] && !keys.state[65], "positive enemy is selected instead of a nearer negative trap");

            setup(); delete enemies[2]; iSkill.castByKey = false;
            enemies[-263856] = new FixtureMonster(-263856, 900, 1001, -100);
            portals[1002] = {id:1002, x:600, y:100};
            combat.attackAndAdvance(1000, 730002);
            check(keys.state[68] && count(73) == 0, "negative trap does not prevent automatic forward advancement");

            setup(); delete enemies[2]; iSkill.castByKey = false;
            enemies[-263855] = new FixtureMonster(-263855, 10, 1001, 1000);
            enemies[-263856] = new FixtureMonster(-263856, 900, 1001, -100);
            combat.attackAndAdvance(1000, 730002);
            check(keys.state[68] && !keys.state[65], "other negative monster IDs remain valid tracking targets");

            setup(); delete enemies[2]; iSkill.castByKey = false;
            enemies[-263855] = new FixtureMonster(-263855, 999, 1001, 1000);
            combat.attackAndAdvance(1000, 730002);
            check(count(76) == 1, "other negative boss IDs still trigger the L buff");

            setup(); delete enemies[2]; iSkill.castByKey = false;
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

            setup(); delete enemies[2]; iSkill.castByKey = false;
            enemies[-263856] = new FixtureMonster(-263856, 10, 1001, 1000);
            combat.attackAndAdvance(1000, 730002);
            check(keys.state[68], "the old fixed ID is trackable when its configuration is a normal monster");

            setup(); delete enemies[2]; iSkill.castByKey = false;
            enemies[-272228] = new FixtureMonster(-272228, 997, 1001, 1000);
            combat.attackAndAdvance(1000, 730002);
            check(keys.state[68], "negative elite-monster IDs are preserved");

            setup(); delete enemies[2]; iSkill.castByKey = false;
            enemies[12345] = new FixtureMonster(12345, 900, 1001, -100);
            combat.attackAndAdvance(1000, 730002);
            check(presses.length == 0, "positive-ID scene traps are also excluded by configuration");

            setup(); delete enemies[2]; iSkill.castByKey = false;
            enemies[-272228] = new FixtureMonster(-272228, 996, 1001, 1000);
            combat.attackAndAdvance(1000, 730002);
            check(keys.state[68], "missing configuration does not falsely discard an enemy");

            setup(); delete enemies[2]; iSkill.castByKey = false;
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
            check(count(85) == 0 && count(76) == 0, "low-HP boss never receives U and blocks nothing else");
            combat.attackAndAdvance(1400,710003);
            check(count(85) == 0 && int(game.g_KeyNextSkill[0][0]) == 0,
                "the native follow-up window is never opened because U is never pressed");

            setup(); enableCombo(); enemies[2].HP = 60;
            iSkill.castByKey = false;                // 先让出节奏给Boss技（I组CD已清零，改用禁用按键静默I）
            combat.attackAndAdvance(1000,710003); // L
            combat.attackAndAdvance(1400,710003); // 不按U
            check(count(85) == 0 && count(76) == 1 && count(73) == 0,
                "high-HP boss casts only L while I stays silent; U is skipped");
            iSkill.castByKey = true; iSkill.type = 4; iSkill.hitDelay = 10000;
            combat.attackAndAdvance(1800,710003); // I长按
            check(count(73) == 1 && keys.state[73], "persistent I starts and holds after boss L");
            enemies[2].HP = 20; combat.attackAndAdvance(2200,710003);
            check(count(85) == 0 && keys.state[73], "low-HP boss never preempts the held persistent I key with U");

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
            setup(); delete enemies[2]; iSkill.castByKey = false;
            portals[1002] = {id:1002, x:600, y:100};
            shootList.push({id:7001, lifecycle:600, showTime:0, sendPlayerID:2, social:2,
                rangeX:80, rangeY:60, rangeR:0, x:90, y:100, dir:1, speedX:0, speedY:0, hurtAction:0});
            combat.attackAndAdvance(1000, 710003, 1002);
            check(keys.state[68] && combat.status != "躲避陷阱/飞行道具",
                "a non-knockdown projectile overlapping the player does not trigger dodging");

            setup(); delete enemies[2]; iSkill.castByKey = false;
            portals[1002] = {id:1002, x:600, y:100};
            shootList.push({id:7002, lifecycle:600, showTime:0, sendPlayerID:2, social:2,
                rangeX:80, rangeY:60, rangeR:0, x:90, y:100, dir:1, speedX:0, speedY:0, hurtAction:8});
            combat.attackAndAdvance(1000, 710003, 1002);
            check(combat.status == "躲避陷阱/飞行道具",
                "a knockdown projectile overlapping the player still triggers dodging");
        }

        private function testGuanYuIEnhance():void
        {
            // 常驻增强（不依赖F3）：I本体保留CD，只清技能链后续段，每图dump一次链路配置。
            setup(); me.soulID = 10501;
            var resolve:Function = function(name:String):* { return registry[name]; };
            var log:Function = function(message:String):void { logs.push(message); };
            iSkill.coolTime = 5000;
            iSkill.nextSkill = [10501999];
            var pulse:Object = {id:10501999, castByKey:false, coolTime:3000, consumeMP:0,
                consumeType:0, type:0, nextSkill:[], nextSkillCtrl:[], nextSkillCtrlTime:2000};
            game.g_skillList.getSkill = function(id:int):*
            { return id == 1050102 ? iSkill : id == 10501999 ? pulse : id == 1050104
                ? lSkill : id == 1050101 ? uSkill : id == 10501011 ? uFollow : null; };
            var wu:GuanYuIEnhance = new GuanYuIEnhance(resolve, log);
            wu.tick(100);
            check(iSkill.coolTime == 5000 && pulse.coolTime == 0,
                "always-on enhance keeps the I skill CD but clears its chain segments");
            var text:String = logs.join("\n");
            check(text.indexOf("进图增强生效") >= 0, "enhance logs its map activation");
            check(text.split("[无双关羽I配置]").length - 1 == 2, "chain config is dumped once per chain skill per map");
            iSkill.coolTime = 1500; pulse.coolTime = 800; wu.tick(400);
            check(iSkill.coolTime == 1500 && pulse.coolTime == 0
                && logs.join("\n").split("[无双关羽I配置]").length - 1 == 2,
                "repeated ticks keep clearing chain CD without touching the I skill");
            // 换图后重新dump一次
            me.mapID = 1002; wu.tick(700);
            check(logs.join("\n").split("[无双关羽I配置]").length - 1 == 4,
                "map change dumps the chain config again");
            // 非10501武魂/死亡状态完全不生效
            pulse.coolTime = 4000; me.soulID = 10001;
            wu.tick(900);
            check(pulse.coolTime == 4000, "enhance never touches other souls");
            me.soulID = 10501; me.HP = 0;
            wu.tick(1100);
            check(pulse.coolTime == 4000, "enhance is silent while dead");
        }

        private function testSunCeIEnhance():void
        {
            // 常驻增强（不依赖F3）：神孙策进图即清I组CD。
            setup(); me.soulID = 10217;
            var resolve:Function = function(name:String):* { return registry[name]; };
            var log:Function = function(message:String):void { logs.push(message); };
            iSkill.coolTime = 3000;
            var sc:SunCeIEnhance = new SunCeIEnhance(resolve, log);
            sc.tick(100);
            check(iSkill.coolTime == 0, "always-on enhance clears the SunCe I group CD without F3");
            check(logs.join("\n").indexOf("神孙策I] 进图增强生效") >= 0, "SunCe enhance logs its map activation");
            iSkill.coolTime = 4000; me.soulID = 10501;
            sc.tick(400);
            check(iSkill.coolTime == 4000, "SunCe enhance never touches other souls");
            me.soulID = 10217; me.HP = 0;
            sc.tick(700);
            check(iSkill.coolTime == 4000, "SunCe enhance is silent while dead");
        }

        private function testJChainFilter():void
        {
            // —— J高速连击辅助 v3（src/util/JChainFilter）：伤害是时间制结算
            //    （StateSkillRelease.hitDelay 倒数到点即结算，与动画帧无关），
            //    所以清 CD/读条/伤害延迟 + 按键同帧强写 stiff 即可安全极限攻速 ——
            var ups:Array = [];
            var downs:Array = [];
            var paused:Boolean = false;
            var chatFocused:Boolean = false;
            var commonArea:Boolean = false;
            var stageActive:Boolean = true;
            var player:Object = {HP:100, stiff:true, pauseTime:0, curSkillID:0};
            var kc:Object = null;
            var skills:Object = null;
            var boxArr:Array = null;
            var filter:JChainFilter = null;
            var resolve:Function = function(name:String):*
            {
                if (name == "control.KeyControl") return kc;
                if (name == "data.GameData") return {
                    me:player,
                    g_skillList:{getSkill:function(id:int):* { return skills[id] || null; }},
                    g_skillKeyBox:{getValue:function(box:int):Array { return boxArr; }}
                };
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
            var reset:Function = function(attack:int = 74):void
            {
                ups = []; downs = [];
                kc = {gAttack_Code:attack, gAttack_boxid:3, keyDown:false, nowKeyDownCode:-1, state:{}};
                kc.doKeyUp = function(key:int):void
                { ups.push(key); kc.state[key] = false; kc.keyDown = false; };
                kc.doKeyDown = function(key:int):void
                { downs.push(key); kc.state[key] = true; kc.keyDown = true; kc.nowKeyDownCode = key; };
                player = {HP:100, stiff:true, pauseTime:0, curSkillID:0, soulID:10501};
                skills = {
                    7101:{coolTime:500, prepareTime:200, hitDelay:150, hitStop:250,
                          attackActions:[11], attackMoveLens:[[120,0,0],[0,80,0]]},
                    7102:{coolTime:0, prepareTime:0, hitDelay:80, hitStop:600,
                          attackActions:[12], attackMoveLens:[[60,40,0]]},
                    9901:{coolTime:300, prepareTime:100, hitDelay:50, hitStop:0,
                          attackActions:[21], attackMoveLens:[[50,0,0]]}
                };
                boxArr = [7101, 7102];
                paused = false; chatFocused = false; commonArea = false; stageActive = true;
                filter = new JChainFilter(resolve,
                    function(message:String):void {},
                    function():Boolean { return paused; });
                filter.toggleEnabled();   // 真机默认关闭、Ctrl+F1 开启；测试直接开
            };
            // 模拟玩家物理按下：游戏自己先做了 doKeyDown（state=true）；记录清空交给用例。
            var physicalDown:Function = function(t:int):void
            {
                filter.noteKeyDown(74, t);
                kc.state[74] = true; kc.keyDown = true; kc.nowKeyDownCode = 74;
                ups = []; downs = [];
            };

            // 1. 无攻击意图 → 完全静默
            reset();
            filter.tick(1000);
            check(downs.length == 0 && ups.length == 0,
                "j-assist stays idle without any attack input");

            // 2. 按住 → 立即出边沿（state 为 true 先松再按），并强写 stiff
            reset(); physicalDown(2000);
            filter.tick(2040);
            check(ups.length == 1 && downs.length == 1 && downs[0] == 74 && player.stiff === true,
                "held attack key fires one synthetic edge immediately and forces stiff");

            // 3. 节拍下限内不连发
            filter.tick(2080);
            check(downs.length == 1, "no second edge inside the rapid cadence gap");

            // 4. 节拍到了再补一刀
            filter.tick(2130);
            check(downs.length == 2, "next edge fires once the rapid gap has passed");

            // 5. 前摇中（stiff=false）也照打 —— 同帧强写过闸
            filter.tick(2180);
            player.stiff = false;
            filter.tick(2240);
            check(downs.length == 3 && player.stiff === true,
                "edges fire during the wind-up because stiff is forced in the same frame");

            // 6. 每 tick 清连招链 CD/读条/伤害延迟 + 小顿帧
            reset(); player.curSkillID = 9901; player.pauseTime = 120; physicalDown(3000);
            filter.tick(3040);
            check(skills[7101].coolTime == 0 && skills[7101].prepareTime == 0
                && skills[7101].hitDelay == 0 && skills[7102].hitDelay == 0
                && skills[7101].hitStop == 0 && skills[7102].hitStop == 0
                && skills[9901].coolTime == 0 && player.pauseTime == 0
                && skills[7101].attackMoveLens[0][0] == 0
                && skills[7101].attackMoveLens[1][1] == 0
                && skills[7102].attackMoveLens[0][1] == 0,
                "chain skill timers/hit-stop are cleared and attack move tweens are canceled");

            // 7. 大顿帧（buff 冻结 9999）绝不触碰
            reset(); player.pauseTime = 9999; physicalDown(4000);
            filter.tick(4040);
            check(player.pauseTime == 9999, "the 9999ms buff freeze is never cleared");

            // 8. 挂机脚本运行 → 自动暂停
            reset(); paused = true; physicalDown(5000);
            filter.tick(5040);
            check(downs.length == 0, "running farm scripts pause the assist");

            // 9. 攻击键改绑 88 → 按新键码出边沿
            reset(88);
            filter.noteKeyDown(88, 6000);
            kc.state[88] = true; kc.keyDown = true; kc.nowKeyDownCode = 88;
            ups = []; downs = [];
            filter.tick(6040);
            check(ups.length == 1 && downs.length == 1 && downs[0] == 88 && ups[0] == 88,
                "remapped attack key pulses under its own keycode");

            // 10. 血量为 0 / 无角色 → 不按键
            reset(); physicalDown(7000);
            player.HP = 0;
            filter.tick(7040);
            check(downs.length == 0, "zero HP does not press");
            reset(); physicalDown(8000);
            player = null;
            filter.tick(8040);
            check(downs.length == 0, "missing player data does not press");

            // 11. 聊天输入 / 大厅 / 窗口未激活 → 不按键
            reset(); physicalDown(8500); chatFocused = true;
            filter.tick(8540);
            check(downs.length == 0, "chat input focus blocks the assist");
            reset(); physicalDown(8600); commonArea = true;
            filter.tick(8640);
            check(downs.length == 0, "common area (hall) blocks the assist");
            reset(); physicalDown(8700); stageActive = false;
            filter.tick(8740);
            check(downs.length == 0, "inactive stage blocks the assist");

            // 12. 松手且那一下已落地 → 彻底停火
            reset(); physicalDown(9000);
            filter.tick(9040);
            player.stiff = false;               // 出招成功（渲染镜像会覆盖强写值）
            filter.noteKeyUp(74);
            kc.state[74] = false;
            filter.tick(9130);
            filter.tick(9200);
            check(downs.length == 1, "releasing after a landed attack stops all firing");

            // 13. 连续被吞（stiff 卡在 true）→ 欠按下封顶 2，节拍不乱
            reset(); player.stiff = true; physicalDown(10000);
            filter.tick(10040);                 // 边沿 1
            filter.tick(10120);                 // 复查被吞 → 记欠（封顶）
            filter.tick(10250);                 // 边沿 2
            filter.tick(10380);                 // 边沿 2 复查 → 欠仍封顶
            filter.tick(10520);                 // 边沿 3
            check(downs.length == 3 && filter.owedCount <= 2,
                "owed presses stay capped at two while edges keep being swallowed");

            // 14. 重击段换装（顿帧规则）：不删段，只把最重段的动作换成轻击动作
            reset(); boxArr = [7101, 7102, 7103, 7104];
            skills[7103] = {coolTime:0, prepareTime:0, hitDelay:60, hitStop:100, attackActions:[31]};
            skills[7104] = {coolTime:0, prepareTime:0, hitDelay:200, hitStop:700, attackActions:[41,42]};
            physicalDown(11000);
            filter.tick(11040);
            check(boxArr.length == 4 && skills[7104].attackActions.length == 2
                && skills[7104].attackActions[0] == 11 && skills[7103].attackActions[0] == 31,
                "the heaviest segment keeps its place in the chain but gets the light action");

            // 15. 重击段换装（位置规则）：9位段末位=连击位次，末位4换轻击动作
            reset(); boxArr = [215011001, 215011002, 215011003, 215011004];
            skills[215011001] = {coolTime:0, prepareTime:0, hitDelay:60, hitStop:0, attackActions:[51]};
            skills[215011002] = {coolTime:0, prepareTime:0, hitDelay:60, hitStop:0, attackActions:[52]};
            skills[215011003] = {coolTime:0, prepareTime:0, hitDelay:60, hitStop:0, attackActions:[53]};
            skills[215011004] = {coolTime:0, prepareTime:0, hitDelay:200, hitStop:0, attackActions:[61]};
            physicalDown(12000);
            filter.tick(12200);
            check(boxArr.length == 4 && skills[215011004].attackActions[0] == 51
                && skills[215011003].attackActions[0] == 53,
                "position-four segment (id%10==4) is dressed with the light action");

            // 16. 两段小盒也照换（不删段就没有"候选<2"的断链问题了）
            reset(); boxArr = [7301, 7304];
            skills[7301] = {coolTime:0, prepareTime:0, hitDelay:60, hitStop:0, attackActions:[11]};
            skills[7304] = {coolTime:0, prepareTime:0, hitDelay:200, hitStop:700, attackActions:[21]};
            physicalDown(13000);
            filter.tick(13200);
            check(boxArr.length == 2 && skills[7304].attackActions[0] == 11,
                "a two-skill box still keeps both and dresses the heavy one");

            // 17. 游戏重建技能数据（动作被打回原样）后，下个 tick 自动再换
            reset(); boxArr = [7101, 7102, 7104];
            skills[7104] = {coolTime:0, prepareTime:0, hitDelay:200, hitStop:700, attackActions:[41]};
            physicalDown(14000);
            filter.tick(14200);
            skills[7104].attackActions = [41];              // 模拟重建后动作被打回
            filter.tick(14400);
            check(skills[7104].attackActions[0] == 11 && boxArr.length == 3,
                "a rebuilt skill data has the heavy segment dressed again next tick");

            // 18. 远程/突进技保护：位移是"必经路径"的技能不清 Lens（清了人物到不了
            //     服务器校验的落点 → 人物消失），普通技能照清
            reset(); boxArr = [7401, 7415, 7412, 7420, 7430];
            skills[7401] = {coolTime:0, prepareTime:0, hitDelay:60, hitStop:0,
                            attackActions:[11], attackMoveLens:[[90,0,0]], type:1};
            skills[7415] = {coolTime:0, prepareTime:0, hitDelay:60, hitStop:0,
                            attackActions:[12], attackMoveLens:[[90,30,0]], type:15};
            skills[7412] = {coolTime:0, prepareTime:0, hitDelay:60, hitStop:0,
                            attackActions:[12], attackMoveLens:[[70,0,0]], type:1,
                            frontKeyCode:[3,12]};
            skills[7420] = {coolTime:0, prepareTime:0, hitDelay:60, hitStop:0,
                            attackActions:[12], attackMoveLens:[[80,0,0]], type:1,
                            isMoveTween:true};
            skills[7430] = {coolTime:0, prepareTime:0, hitDelay:60, hitStop:0,
                            attackActions:[12], attackMoveLens:[[60,20,0,1]], type:1};
            physicalDown(15000);
            filter.tick(15200);
            check(skills[7415].attackMoveLens[0][0] == 90
                && skills[7412].attackMoveLens[0][0] == 70
                && skills[7420].attackMoveLens[0][0] == 80
                && skills[7430].attackMoveLens[0][0] == 60
                && skills[7401].attackMoveLens[0][0] == 0,
                "ranged/dash skills keep their mandatory move lenses; plain ones are canceled");

            // 19. 切武魂 → 动作参照重取：新武魂的重击段用它自己的轻击动作换装，
            //     绝不拿上一个武魂的动作 id（实测会让人物渲染异常/消失）
            reset(); boxArr = [7101, 7104];
            skills[7104] = {coolTime:0, prepareTime:0, hitDelay:200, hitStop:700, attackActions:[41]};
            physicalDown(16000);
            filter.tick(16200);
            var dressedFirst:Boolean = (skills[7104].attackActions[0] == 11);
            player.soulID = 10217;                  // 切换到另一个武魂
            boxArr = [7901, 7904];
            skills[7901] = {coolTime:0, prepareTime:0, hitDelay:60, hitStop:0, attackActions:[91]};
            skills[7904] = {coolTime:0, prepareTime:0, hitDelay:200, hitStop:700, attackActions:[94]};
            filter.tick(16600);
            check(dressedFirst && skills[7904].attackActions[0] == 91,
                "a soul switch re-captures the light action from the new soul's box");

            // 20. 盒序规则（规则C）：新武魂 id 短（A不中）、各段顿帧全0（B不中）
            //     → 直接认定盒下标3为"第4下"换装（用户实测切武魂后第4下没提速的场景）
            reset(); boxArr = [7501, 7502, 7503, 7504];
            skills[7501] = {coolTime:0, prepareTime:0, hitDelay:60, hitStop:0, attackActions:[11]};
            skills[7502] = {coolTime:0, prepareTime:0, hitDelay:60, hitStop:0, attackActions:[12]};
            skills[7503] = {coolTime:0, prepareTime:0, hitDelay:60, hitStop:0, attackActions:[13]};
            skills[7504] = {coolTime:0, prepareTime:0, hitDelay:60, hitStop:0, attackActions:[14]};
            physicalDown(17000);
            filter.tick(17200);
            check(boxArr.length == 4 && skills[7504].attackActions[0] == 11
                && skills[7503].attackActions[0] == 13,
                "box-order rule dresses the 4th entry even when id/stop rules fail");

            // 21. _origStop 跨切武魂保留：切走再切回时，各段 hitStop 早被清成0，
            //     只靠首次记录的原值还能认出重击段并重新换装
            reset(); boxArr = [7104, 7101, 7102, 7103];
            skills[7103] = {coolTime:0, prepareTime:0, hitDelay:60, hitStop:0, attackActions:[13]};
            skills[7104] = {coolTime:0, prepareTime:0, hitDelay:200, hitStop:700, attackActions:[41]};
            physicalDown(18000);
            filter.tick(18200);                      // 首访：记录原值700并换装
            player.soulID = 10217;                   // 切走
            boxArr = [7901, 7902, 7903, 7904];
            filter.tick(18500);
            player.soulID = 10501;                   // 切回（字段已是0、动作被重建打回）
            boxArr = [7104, 7101, 7102, 7103];
            skills[7104].attackActions = [41];
            filter.tick(18900);
            check(skills[7104].attackActions[0] == 11 && boxArr.length == 4,
                "switching back still recognizes the heavy from remembered original hitStop");

            // 22. 远程后摇处理：失手锁标记 hasMiss 每拍清false；自身顿帧上限提到
            //     1500ms（远程子弹顿帧来自子弹数据、>300曾拦住施放露出后摇）
            reset(); player.hasMiss = true; player.pauseTime = 800;
            physicalDown(19000);
            filter.tick(19200);
            check(player.hasMiss == false && player.pauseTime == 0,
                "whiff lockout flag and 800ms self hit-stop are cleared while held");

            // 23. 盒序规则扩展：重击位次不固定（用户实测第5/6下也有带控制普攻）
            //     → 盒下标>=3 全部换轻击动作，前3下保持原样
            reset(); boxArr = [7601, 7602, 7603, 7604, 7605, 7606];
            skills[7601] = {coolTime:0, prepareTime:0, hitDelay:60, hitStop:0, attackActions:[11]};
            skills[7602] = {coolTime:0, prepareTime:0, hitDelay:60, hitStop:0, attackActions:[12]};
            skills[7603] = {coolTime:0, prepareTime:0, hitDelay:60, hitStop:0, attackActions:[13]};
            skills[7604] = {coolTime:0, prepareTime:0, hitDelay:200, hitStop:0, attackActions:[14]};
            skills[7605] = {coolTime:0, prepareTime:0, hitDelay:200, hitStop:0, attackActions:[15]};
            skills[7606] = {coolTime:0, prepareTime:0, hitDelay:200, hitStop:0, attackActions:[16]};
            physicalDown(20000);
            filter.tick(20200);
            check(boxArr.length == 6 && skills[7603].attackActions[0] == 13
                && skills[7604].attackActions[0] == 11
                && skills[7605].attackActions[0] == 11
                && skills[7606].attackActions[0] == 11,
                "every box entry from the 4th press on is dressed; first three keep own actions");

            // 24. 实测出招次序观察：会话内第4个及以后才出现的不同出招id判重击换装
            //     （覆盖盒序够不着的前排重击/不走盒的act驱动段——"看着没生效"场景）
            reset(); boxArr = [7701, 7702];
            skills[7701] = {coolTime:0, prepareTime:0, hitDelay:60, hitStop:0, attackActions:[11]};
            skills[7702] = {coolTime:0, prepareTime:0, hitDelay:60, hitStop:0, attackActions:[12]};
            skills[7703] = {coolTime:0, prepareTime:0, hitDelay:60, hitStop:0, attackActions:[31]};
            skills[7704] = {coolTime:0, prepareTime:0, hitDelay:200, hitStop:0, attackActions:[41]};
            physicalDown(21000);
            player.curSkillID = 7701; filter.tick(21200);   // 出招#1 保持原动作
            player.curSkillID = 7702; filter.tick(21400);   // 出招#2 保持
            player.curSkillID = 7703; filter.tick(21600);   // 出招#3 保持（盒外段）
            player.curSkillID = 7704; filter.tick(21800);   // 出招#4 → 判重击换装
            check(skills[7703].attackActions[0] == 31
                && skills[7704].attackActions[0] == 11
                && skills[7701].attackActions[0] == 11,
                "the 4th distinct observed cast is dressed even outside the box");

            // 25. Ctrl+F1 总开关：关闭期间物理按下不产生意图/边沿；重开后按住即恢复
            reset();
            var edgesOff:int = filter.edgeCount;
            filter.toggleEnabled();                 // 关（reset 里已开）
            physicalDown(22000);
            filter.tick(22200);
            check(filter.edgeCount == edgesOff && filter.owedCount == 0,
                "toggle-off J assist ignores physical presses");
            filter.toggleEnabled();                 // 重新开启
            filter.tick(22400);
            check(filter.edgeCount > edgesOff,
                "toggle-on resumes the chain on the currently held key");

            // 26. 关闭开关 = 全量还原：被清零的频率字段（冷却/前摇/首帧）、被换装的
            //     重击动作、被取消的攻击位移全部写回原值（用户实测：只停连发没还原频率）
            reset();
            boxArr = [7801, 7802, 7803, 7804];
            skills[7801] = {coolTime:300, prepareTime:150, hitDelay:90, hitStop:0,
                            attackActions:[11], attackMoveLens:[[100,20,0]]};
            skills[7802] = {coolTime:0, prepareTime:0, hitDelay:80, hitStop:0, attackActions:[12]};
            skills[7803] = {coolTime:0, prepareTime:0, hitDelay:80, hitStop:0, attackActions:[13]};
            skills[7804] = {coolTime:250, prepareTime:120, hitDelay:70, hitStop:0,
                            attackActions:[99], attackMoveLens:[[80,0,0]]};
            physicalDown(23000);
            filter.tick(23200);
            check(skills[7801].coolTime == 0 && skills[7801].attackMoveLens[0][0] == 0
                && skills[7804].coolTime == 0 && skills[7804].attackActions[0] == 11
                && skills[7804].attackMoveLens[0][0] == 0,
                "assist zeroes timers/move and dresses the 4th segment while on");
            filter.toggleEnabled();
            check(skills[7801].coolTime == 300 && skills[7801].hitDelay == 90
                && skills[7801].attackMoveLens[0][0] == 100
                && skills[7801].attackMoveLens[0][1] == 20
                && skills[7804].coolTime == 250 && skills[7804].attackActions[0] == 99
                && skills[7804].attackMoveLens[0][0] == 80,
                "toggle-off restores timers, dressed action and attack move");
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
    public var iCurAMP:Number = 100;
    public var stiff:Boolean = true;
    public var curSkillID:int = 0;
    public var buffContainer:Object = null;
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
