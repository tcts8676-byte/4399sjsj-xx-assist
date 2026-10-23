package
{
    // 鐢ㄦ埛鎸囧畾鐨勬瘡鏃ラ搴︼紱宸蹭娇鐢ㄦ鏁板繀椤绘潵鑷湇鍔″櫒鍒锋柊鍚庣殑闄愬埗缁勭疮璁″€笺€?
    // F3 鏀寔澶氬姝﹂瓊鍒嗘敮锛?
    //   10501 鏃犲弻鍏崇窘 - 鍘熸湁鍒嗘敮锛孖 鍐峰嵈鍗崇画鏀?+ L/U 浜屾鏂╂潃
    //   10217 绁炲瓩绛?  - 鏂板鍒嗘敮锛孖 鍓嶄笁娆¤搫鍔?3 绉掞紝钃濋噺涓嶈冻鐢?J 绉敀锛?
    //           BLOCKED_PASSES=[182522] never entered (2026-10-23: all other pass skips lifted).
    public final class DailyDungeonPlan
    {
        public static const SOUL:int = 10501;                       // 鏃у父閲忥紝鍚戝悗鍏煎
        public static const SOUL_GUANYU:int = 10501;                // 鏃犲弻鍏崇窘
        public static const SOUL_SUNCE:int = 10217;                 // 绁炲瓩绛?
        public static const PASSES:Array = [700003, 710003, 730002, 181082, 280032, 290042, 290092, 290142];
        public static const BLOCKED_PASSES:Array = [182522];   // F3 blacklist (2026-10-23): the only kept pass restriction

        public static function limit(passId:int):int
        {
            if (passId == 700003 || passId == 710003) return 4;
            return passId == 730002 ? 3 : 0;
        }

        public static function remaining(passId:int, used:int, serverRemaining:int):int
        {
            if (used < 0 || serverRemaining < 0) throw new Error("鍓湰娆℃暟鏁版嵁鏃犳晥");
            // 700003 鐨?娆″彧鐢ㄦ潵鍒ゆ柇鏄惁宸叉秷鑰楄繃锛涙湰娴佺▼鏈€澶氶渶瑕佸畬鎴?娆°€?
            if (passId == 700003) return used == 0 && serverRemaining >= limit(passId) ? 1 : 0;
            var cap:int = limit(passId);
            // 鏂板鍥哄畾鏈拰鍔ㄦ€佹椿鍔ㄤ笉鐚滀笂闄愶紝浣跨敤鍘熺敓鍓╀綑娆℃暟銆?
            return cap > 0 ? Math.max(0, Math.min(cap - used, serverRemaining)) : serverRemaining;
        }

        public static function shouldEnter(passId:int, used:int, serverRemaining:int):Boolean
        {
            // 700003 鍙姹傚綋鏃ユ湁涓€娆℃秷鑰楋紝涓嶅洜閲嶅惎鑴氭湰閲嶅鍒枫€?
            return remaining(passId, used, serverRemaining) > 0;
        }

        public static function isSupported(soulID:int):Boolean
        {
            return SoulCombatRegistry.supports(soulID);
        }

        // 鏄惁涓虹瀛欑瓥鍒嗘敮
        public static function isSunCe(soulID:int):Boolean
        {
            return soulID == SOUL_SUNCE;
        }

        // 鏄惁涓烘棤鍙屽叧缇藉垎鏀?
        public static function isGuanYu(soulID:int):Boolean
        {
            return soulID == SOUL_GUANYU;
        }

        // Pass blacklist: F3 never enters a blocked pass (2026-10-23).
        public static function isBlocked(passId:int):Boolean
        {
            return BLOCKED_PASSES.indexOf(passId) >= 0;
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

        // 璇诲彇鍒锋柊5377鍚庣殑妯″瀷锛涘叆鍦篿d涓庡疄闄匬assID鍒嗗紑浣跨敤锛屽吋瀹规椿鍔ㄥ埆鍚嶃€?
        public static function quota(game:*, model:*, room:*, job:Object, completed:int = 0):Object
        {
            var ad:* = model["getDataById"](int(job.id));
            var pass:* = game["g_passKeyBox"]["getValue"](int(job.passId));
            if (!pass) pass = game["g_passKeyBox"]["getValue"](int(job.id));
            if (!ad || !pass) return null;
            var passId:int = int(pass["id"]) > 0 ? int(pass["id"]) : int(job.passId);
            var group:* = int(pass["limitGroup"]) > 0
                ? game["g_limitGroupBox"]["getValue"](int(pass["limitGroup"])) : null;
            if (int(pass["limitGroup"]) > 0 && !group) throw new Error("缂哄皯鍓湰闄愬埗缁勶細" + pass["limitGroup"]);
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

