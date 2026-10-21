package
{
    public class DailyPlanFixture
    {
        private var checks:Array = [];
        public function DailyPlanFixture() {}
        private function check(value:Boolean, label:String):void
        {
            if (!value) throw new Error(label);
            checks.push(label);
        }

        public function run():Array
        {
            check(DailyDungeonPlan.PASSES.join(",") == "700003,710003,730002,181082,280032,290042,290092,290142",
                "fixed queue includes all requested dungeons in order");
            var list:Array = [ad(500001,600001),ad(500002,600002),ad(500003,600003),ad(500004,600004),
                ad(500001,600001),ad(500005,600002),ad(181082,181082)];
            list[2].dateList = ["closed"];
            var flags:Object = {600004:1};
            var calls:Array = [];
            var model:Object = {};
            model.getTeamListByType = function(group:int):Array { calls.push(group); return list; };
            model.getDataById = function(id:int):Object { return ad(id,id); };
            var dates:Object = {checkActivityDateOpen:function(id:int, dates:Array):Boolean
                { return !dates.length || dates[0] != "closed"; }};
            var hidden:Object = {getValue:function(id:int):* { return flags[id]; }};
            var activities:Array = DungeonScan.activityJobs(model, dates, hidden);
            check(calls.join(",") == "4", "dynamic discovery reads exactly the native activity channel four");
            check(activities.length == 3 && activities[0].id == 500001 && activities[1].id == 500002,
                "dynamic activities respect open dates, hidden flags and duplicate aliases");
            check(activities[0].passId == 600001, "dynamic discovery preserves entry ID separately from actual PassID");
            var jobs:Array = DailyDungeonPlan.jobs(model, activities);
            var ids:Array = [];
            for each (var job:Object in jobs) ids.push(job.id);
            check(ids.join(",") == "700003,710003,730002,181082,280032,290042,290092,290142,500001,500002",
                "dynamic jobs append after fixed jobs without duplicating a fixed dungeon");
            list.shift(); flags[600002] = 1; list.push(ad(510001,610001));
            activities = DungeonScan.activityJobs(model, dates, hidden);
            ids = [];
            for each (job in activities) ids.push(job.id);
            check(calls.length == 2 && ids.indexOf(510001) >= 0 && ids.indexOf(500002) < 0,
                "new scans observe changed activity IDs and current visibility without caching names");

            var count:Object = {100:1,101:0,181082:1,280032:1,700003:0};
            var passData:Object = {
                600001:{id:600001,limitGroup:77,cycleCount:0},
                181082:{id:181082,limitGroup:0,cycleCount:0},
                280032:{id:280032,limitGroup:0,cycleCount:3},
                700003:{id:700003,limitGroup:0,cycleCount:4},
                610001:{id:610001,limitGroup:0,cycleCount:0}
            };
            var definitions:Object = {
                500001:ad(500001,600001),181082:ad(181082,181082),280032:ad(280032,280032),
                700003:ad(700003,700003),510001:ad(510001,610001)
            };
            definitions[181082].countList = [2,1,1];
            definitions[700003].countList = [4,0];
            var groups:Object = {77:{maxCnt:2,gpExtra:2,holidayExtra:1,passIdArr:[100,101]}};
            var game:Object = {me:{vipStatus:1},holiday:false,
                g_passKeyBox:{getValue:function(id:int):* { return passData[id]; }},
                g_limitGroupBox:{getValue:function(id:int):* { return groups[id]; }},
                g_comPassList:{getPassComCount:function(id:int):int { return int(count[id]); }}};
            var quotaModel:Object = {getDataById:function(id:int):* { return definitions[id]; }};
            var nativeRemaining:int = 3, nativeQuery:int = 0;
            var room:Object = {getAdventuneTime:function(id:int):int { nativeQuery=id;return nativeRemaining; }};
            job = {id:500001,passId:600001};
            var q:Object = DailyDungeonPlan.quota(game,quotaModel,room,job);
            check(q.used == 1 && q.total == 4 && q.remaining == 3 && nativeQuery == 600001,
                "dynamic limited jobs use the shared group and actual native PassID");
            count[101] = 1; nativeRemaining = 2;
            q = DailyDungeonPlan.quota(game,quotaModel,room,job);
            check(q.used == 2 && q.remaining == 2, "shared difficulty consumption reduces the current dynamic job quota");
            game.holiday = true; nativeRemaining = 3;
            q = DailyDungeonPlan.quota(game,quotaModel,room,job);
            check(q.total == 5 && q.remaining == 3, "dynamic group quota respects native holiday and GP extras");
            game.holiday = false;
            q = DailyDungeonPlan.quota(game,quotaModel,room,{id:181082,passId:181082});
            check(q.limited && q.total == 3 && q.remaining == 2,
                "181082 uses configured counts instead of a guessed fixed cap");
            game.holiday = true;
            q = DailyDungeonPlan.quota(game,quotaModel,room,{id:181082,passId:181082});
            check(q.total == 4 && q.remaining == 3, "non-group quota includes configured holiday counts");
            q = DailyDungeonPlan.quota(game,quotaModel,room,{id:280032,passId:280032});
            check(q.limited && q.remaining == 2, "280032 can read its own cycle count limit");
            q = DailyDungeonPlan.quota(game,quotaModel,room,{id:700003,passId:700003});
            check(q.remaining == 1, "legacy 700003 one-run policy remains intact with the expanded queue");
            count[700003] = 1;
            check(DailyDungeonPlan.quota(game,quotaModel,room,{id:700003,passId:700003}).remaining == 0,
                "legacy 700003 remains skipped after a consumed attempt");
            q = DailyDungeonPlan.quota(game,quotaModel,room,{id:510001,passId:610001});
            check(!q.limited && q.remaining == 1, "unlimited activity is scheduled exactly once per F3 run");
            q = DailyDungeonPlan.quota(game,quotaModel,room,{id:510001,passId:610001},1);
            check(q.remaining == 0, "unlimited activity does not loop when its server count stays unchanged");
            check(DailyDungeonPlan.quota(game,quotaModel,room,{id:999999,passId:999999}) == null,
                "missing dungeon configuration can be skipped without blocking the queue");
            return checks;
        }

        private function ad(id:int, passId:int):Object
        {
            return {id:id,passId:passId,title:"activity",passName:String(id),dateList:[],countList:[],vit:0};
        }
    }
}
