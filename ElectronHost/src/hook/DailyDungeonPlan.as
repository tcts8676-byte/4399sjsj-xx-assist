package
{
    // 用户指定的每日额度；已使用次数必须来自服务器刷新后的限制组累计值。
    // F3 支持多套武魂分支：
    //   10501 无双关羽 - 原有分支，I 冷却即续放 + L/U 二段斩杀
    //   10217 神孙策   - 新增分支，I 前三次蓄力 3 秒，蓝量不足用 J 积攒；
    //                    跳过 280032 副本。
    public final class DailyDungeonPlan
    {
        public static const SOUL:int = 10501;                       // 旧常量，向后兼容
        public static const SOUL_GUANYU:int = 10501;                // 无双关羽
        public static const SOUL_SUNCE:int = 10217;                 // 神孙策
        public static const PASSES:Array = [700003, 710003, 730002, 181082, 280032];
        public static const SUNCE_SKIPPED_PASSES:Array = [280032];  // 神孙策分支跳过的副本

        public static function limit(passId:int):int
        {
            if (passId == 700003 || passId == 710003) return 4;
            return passId == 730002 ? 3 : 0;
        }

        public static function remaining(passId:int, used:int, serverRemaining:int):int
        {
            if (used < 0 || serverRemaining < 0) throw new Error("副本次数数据无效");
            // 700003 的4次只用来判断是否已消耗过；本流程最多需要完成1次。
            if (passId == 700003) return used == 0 && serverRemaining >= limit(passId) ? 1 : 0;
            var cap:int = limit(passId);
            // 新增固定本和动态活动不猜上限，使用原生剩余次数。
            return cap > 0 ? Math.max(0, Math.min(cap - used, serverRemaining)) : serverRemaining;
        }

        public static function shouldEnter(passId:int, used:int, serverRemaining:int):Boolean
        {
            // 700003 只要求当日有一次消耗，不因重启脚本重复刷。
            return remaining(passId, used, serverRemaining) > 0;
        }

        public static function isSupported(soulID:int):Boolean
        {
            return SoulCombatRegistry.supports(soulID);
        }

        // 是否为神孙策分支
        public static function isSunCe(soulID:int):Boolean
        {
            return soulID == SOUL_SUNCE;
        }

        // 是否为无双关羽分支
        public static function isGuanYu(soulID:int):Boolean
        {
            return soulID == SOUL_GUANYU;
        }

        // 该副本是否被当前分支跳过
        public static function isSkippedFor(soulID:int, passId:int):Boolean
        {
            return isSunCe(soulID) && SUNCE_SKIPPED_PASSES.indexOf(passId) >= 0;
        }

        public static function jobs(model:*, activities:Array):Array
        {
            var result:Array = [], seen:Object = {};
            for each (var id:int in PASSES)
            {
                var ad:* = model ? model["getDataById"](id) : null;
                var passId:int = ad && int(ad["passId"]) > 0 ? int(ad["passId"]) : id;
                result.push({id:id, passId:passId, name:ad ? String(ad["title"]) + " " + String(ad["passName"]) : String(id), source:"fixed"});
                seen["id" + id] = true; seen["pass" + passId] = true;
            }
            for each (var job:Object in activities)
            {
                if (!job || int(job.id) <= 0 || seen["id" + job.id] || seen["pass" + job.passId]) continue;
                seen["id" + job.id] = true; seen["pass" + job.passId] = true;
                result.push(job);
            }
            return result;
        }

        // 读取刷新5377后的模型；入场id与实际PassID分开使用，兼容活动别名。
        public static function quota(game:*, model:*, room:*, job:Object, completed:int = 0):Object
        {
            var ad:* = model["getDataById"](int(job.id));
            var pass:* = game["g_passKeyBox"]["getValue"](int(job.passId));
            if (!pass) pass = game["g_passKeyBox"]["getValue"](int(job.id));
            if (!ad || !pass) return null;
            var passId:int = int(pass["id"]) > 0 ? int(pass["id"]) : int(job.passId);
            var group:* = int(pass["limitGroup"]) > 0
                ? game["g_limitGroupBox"]["getValue"](int(pass["limitGroup"])) : null;
            if (int(pass["limitGroup"]) > 0 && !group) throw new Error("缺少副本限制组：" + pass["limitGroup"]);
            var vip:Boolean = int(game["me"]["vipStatus"]) == 1 || int(game["me"]["vipStatus"]) == 3;
            var counts:Array = ad["countList"] as Array;
            var limited:Boolean = group != null || (counts && counts.length > 1) || int(pass["cycleCount"]) > 0;
            var used:int = 0, total:int = 0;
            if (group)
            {
                for each (var id:int in group["passIdArr"]) used += int(game["g_comPassList"]["getPassComCount"](id));
                total = int(group["maxCnt"]) + (vip ? int(group["gpExtra"]) : 0)
                    + (Boolean(game["holiday"]) ? int(group["holidayExtra"]) : 0);
            }
            else
            {
                used = int(game["g_comPassList"]["getPassComCount"](passId));
                total = counts && counts.length ? int(counts[0]) : int(pass["cycleCount"]);
                if (vip && counts && counts.length > 1) total += int(counts[1]);
                if (Boolean(game["holiday"]) && counts && counts.length > 2) total += int(counts[2]);
            }
            var serverRemaining:int = limited ? Math.max(0, total - used) : 0;
            if (group) serverRemaining = Math.max(0, int(room["getAdventuneTime"](passId)));
            var todo:int = limited ? remaining(int(job.id), used, serverRemaining) : (completed > 0 ? 0 : 1);
            return {entryId:int(job.id), passId:passId, used:used, total:total, limited:limited,
                serverRemaining:serverRemaining, remaining:todo, group:int(pass["limitGroup"])};
        }
    }
}
