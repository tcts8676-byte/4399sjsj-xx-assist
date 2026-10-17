package
{
    public class BattleTargets
    {
        public static function collect(resolve:Function, me:*, includeNeutral:Boolean = true):Array
        {
            var result:Array = [], seen:Object = {};
            var camp:* = resolve("control.skill.HitTestCampManage");
            if (camp)
            {
                var maps:Array = camp["getEnemyMap"](int(me.social));
                // getEnemyMap returns a reused scratch array: consume before any other camp lookup.
                for (var i:int = 0; i < maps.length; i++) append(result, seen, maps[i], me, false);
                if (includeNeutral) append(result, seen, camp["getNeutralMap"](), me, true);
            }
            else
            {
                var gd:* = resolve("data.GameData");
                if (gd && gd["g_monsterList"]) append(result, seen, gd["g_monsterList"]["map"], me, false);
                var model:* = resolve("data.player.PlayerModel");
                if (model && model["m_playerList"]) append(result, seen, model["m_playerList"]["map"], me, false);
            }
            return result;
        }

        private static function append(result:Array, seen:Object, map:*, me:*, neutral:Boolean):void
        {
            if (!map) return;
            var content:* = "content" in map ? map["content"] : map;
            for each (var role:* in content)
            {
                if (!DailyCombatRules.targetAllowed(role, me, neutral) || seen[int(role.id)]) continue;
                seen[int(role.id)] = true;
                var dx:Number = Number(role.x) - Number(me.x), dy:Number = Number(role.y) - Number(me.y);
                result.push({id:int(role.id), x:Number(role.x), y:Number(role.y), dist:Math.sqrt(dx * dx + dy * dy),
                             role:role, neutral:neutral});
            }
        }

        public static function nearest(targets:Array, me:*, blockedAhead:Boolean = false):Object
        {
            var enemy:Object = null, obstacle:Object = null;
            for (var i:int = 0; i < targets.length; i++)
            {
                var item:Object = targets[i];
                if (!item.neutral && (!enemy || item.dist < enemy.dist)) enemy = item;
                if (item.neutral && (!obstacle || item.dist < obstacle.dist)) obstacle = item;
            }
            if (!enemy) return obstacle;
            if (obstacle && obstacle.dist < 340 && (blockedAhead || DailyCombatRules.bodyOnRoute(me, enemy.role, obstacle.role))) return obstacle;
            return enemy;
        }

        // True when the map grid stops movement before the target, i.e. a destructible blocker is in the way.
        public static function blockedOnRoute(resolve:Function, me:*, target:Object):Boolean
        {
            if (!target) return false;
            var cls:* = resolve != null ? resolve("control.map.MapGridControl") : null;
            var grid:* = cls ? cls["getInstance"]() : null;
            if (!grid || !grid["m_mapGridBtd"]) return false;
            var dx:Number = Number(target.x) - Number(me.x), dy:Number = Number(target.y) - Number(me.y);
            var len:Number = Math.sqrt(dx * dx + dy * dy);
            if (len < 50) return false;
            var steps:int = Math.max(2, Math.min(12, Math.floor(len / 22)));
            for (var i:int = 1; i <= steps; i++)
            {
                var t:Number = i / (steps + 1);
                if (!grid["checkCanMove"](Number(me.x) + dx * t, Number(me.y) + dy * t)) return true;
            }
            return false;
        }
    }
}
