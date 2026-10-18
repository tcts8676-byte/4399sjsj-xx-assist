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
            presses = []; logs = []; enemies = {}; neutrals = {}; portals = {}; hidden = {}; comboEnabled = false;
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
                g_KeyNextSkill:[[0,0]]};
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
            check(count(76) == 1 && count(73) == 0 && count(85) == 0, "selected MonBossType one target casts L first");
            combat.attackAndAdvance(1400, 710003);
            check(count(85) == 1 && count(73) == 0, "selected boss also casts U after L");
            combat.attackAndAdvance(1800, 710003);
            check(count(73) == 1, "persistent I resumes after boss L and U");
            combat.attackAndAdvance(2200, 710003);
            check(count(76) == 1 && count(85) == 1, "boss L and U are not spammed while cooling down");
            lSkill.coolTime = 0; combat.attackAndAdvance(2600, 710003);
            check(count(76) == 2, "L can be recast when ready while the boss remains selected");
            uSkill.coolTime = 0; combat.attackAndAdvance(3000, 710003);
            check(count(85) == 2, "U can be recast when ready while the boss remains selected");

            setup(); enemies[2].classID = 999; combat.attackAndAdvance(1000, 710003);
            check(count(76) == 1, "boss monster metadata also triggers L");
            setup(); enemies[2].classID = 998; combat.attackAndAdvance(1000, 710003);
            check(count(76) == 1, "MonBossType one boss with native monType two triggers L");

            setup(); enemies[2].classID = 993; combat.attackAndAdvance(1000, 710003);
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
            check(keys.state[68] && count(73) == 0, "server-opened forward portal has priority over attacks");

            setup(1002); delete enemies[2];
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

            setup(); delete enemies[2];
            enemies[-263856] = new FixtureMonster(-263856, 900, 1001, -100);
            portals[1002] = {id:1002, x:600, y:100};
            combat.attackAndAdvance(1000, 730002);
            check(keys.state[68] && count(73) == 0, "negative trap does not prevent automatic forward advancement");

            setup(); delete enemies[2]; iSkill.coolTime = 1000;
            enemies[-263855] = new FixtureMonster(-263855, 10, 1001, 1000);
            enemies[-263856] = new FixtureMonster(-263856, 900, 1001, -100);
            combat.attackAndAdvance(1000, 730002);
            check(keys.state[68] && !keys.state[65], "other negative monster IDs remain valid tracking targets");

            setup(); delete enemies[2];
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
            iSkill.type = 4; iSkill.hitDelay = 10000;
            combat.attackAndAdvance(1000,710003); // L
            combat.attackAndAdvance(1400,710003); // U一段
            combat.attackAndAdvance(1800,710003); // I长按
            check(count(85) == 1 && keys.state[73], "high-HP boss reserves U follow-up while persistent I continues");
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
    }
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
