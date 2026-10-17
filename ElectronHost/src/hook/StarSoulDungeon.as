package
{
    // F4 目标：渡口远航 → 昆仑丘/玄冥谷 分组的第 3 个剧情副本 = 争夺元神（下）。
    // 先按分组顺序（AdventureGroup 按 Level、id 排序）取第 3 个剧情副本，
    // 名称必须是 争夺元神 且不是（上）；否则回退到按名称匹配（上篇永不选中）。
    public class StarSoulDungeon
    {
        private static const PREFERRED_AREA:RegExp = /昆仑丘|玄冥谷/;

        public static function normalize(value:String):String
        {
            return value.replace(/[\s\u3000（）()【】\[\]·\-—_]/g, "");
        }

        public static function label(entry:*):String
        {
            if (!entry) return "";
            return String(entry["title"]) + " " + entry["passName"];
        }

        public static function isStory(entry:*):Boolean
        {
            if (!entry) return false;
            var pid:int = int(entry["passId"]);
            if (pid <= 0) pid = int(entry["id"]);
            return pid % 10 == 1;
        }

        // 是否为 F4 目标名：争夺元神（下）或纯名 争夺元神，排除（上）。
        public static function isTargetName(entry:*):Boolean
        {
            if (!entry) return false;
            var n:String = normalize(String(entry["title"]) + String(entry["passName"]));
            if (n.indexOf("争夺元神") < 0) return false;
            return n.indexOf("争夺元神上") < 0;
        }

        public static function find(entries:*, model:*, canEnter:Function = null, log:Function = null):*
        {
            var list:Array = [];
            if (entries)
            {
                for each (var e:* in entries)
                    if (e && int(e["id"]) > 0 && int(e["teamType"]) == 2) list.push(e);
            }
            if (!list.length) return null;
            if (log != null)
                for (var k:int = 0; k < list.length; k++)
                    log("[星魂石] 远航第" + (k + 1) + "项 id=" + int(list[k]["id"])
                        + " group=" + int(list[k]["groupId"])
                        + " 区域=" + groupName(model, list[k])
                        + " 名称=" + label(list[k])
                        + (isStory(list[k]) ? "（剧情）" : "（组队）"));

            var byGroup:* = pickByArea(list, model, canEnter, log);
            if (byGroup) return byGroup;

            var byName:* = pickByName(list, canEnter, "争夺元神下");
            if (!byName) byName = pickByName(list, canEnter, "争夺元神");
            if (byName) return byName;
            return null;
        }

        // 渡口远航-昆仑丘-玄冥谷：区域内第 3 个剧情副本。
        private static function pickByArea(list:Array, model:*, canEnter:Function, log:Function):*
        {
            var order:Array = [];
            var seen:Object = {};
            for each (var e:* in list)
            {
                var gid:int = int(e["groupId"]);
                if (gid <= 0 || seen[gid]) continue;
                seen[gid] = true;
                order.push(gid);
            }
            for each (var id:int in order)
            {
                var gname:String = groupNameOf(model, id);
                if (!PREFERRED_AREA.test(normalize(gname))) continue;
                var grp:* = null;
                try { grp = model["getGroupById"](id); } catch (err:Error) { grp = null; }
                var source:* = grp ? grp["getList"]() : null;
                var full:Array = [];
                if (source)
                    for (var i:int = 0; i < int(source["length"]); i++)
                        if (source[i]) full.push(source[i]);
                if (full.length < 3) continue;
                var story:Array = [];
                for each (var s:* in full) if (isStory(s)) story.push(s);
                var pool:Array = story.length >= 3 ? story : full;
                if (pool.length < 3) continue;
                var candidate:* = pool[2];
                if (log != null)
                    log("[星魂石] 区域 " + gname + " 共" + full.length + "个剧情副本，取第3个 id="
                        + int(candidate["id"]) + " 名称=" + label(candidate));
                if (!isTargetName(candidate)) continue;
                if (canEnter != null && !canEnter(candidate)) continue;
                return candidate;
            }
            return null;
        }

        private static function pickByName(list:Array, canEnter:Function, needle:String):*
        {
            var best:* = null;
            for each (var entry:* in list)
            {
                var title:String = normalize(String(entry["title"]));
                var name:String = normalize(String(entry["passName"]));
                if (title.indexOf(needle) < 0 && name.indexOf(needle) < 0
                    && (title + name).indexOf(needle) < 0) continue;
                if (needle == "争夺元神" && normalize(title + name).indexOf("争夺元神上") >= 0) continue;
                if (canEnter != null && !canEnter(entry)) continue;
                if (!best || (isStory(entry) && !isStory(best))
                    || (isStory(entry) == isStory(best)
                        && (int(entry["Level"]) < int(best["Level"])
                            || (int(entry["Level"]) == int(best["Level"]) && int(entry["id"]) < int(best["id"])))))
                    best = entry;
            }
            return best;
        }

        private static function groupName(model:*, entry:*):String
        {
            if (!entry) return "";
            return groupNameOf(model, int(entry["groupId"]));
        }

        private static function groupNameOf(model:*, groupId:int):String
        {
            var name:String = "";
            if (!model || groupId <= 0) return name;
            try
            {
                var grp:* = model["getGroupById"](groupId);
                if (grp) name = String(grp["groupName"]);
            }
            catch (e:Error)
            {
            }
            return name;
        }
    }
}
