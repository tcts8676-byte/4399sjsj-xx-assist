package
{
    public class BattleTargets
    {
        public static function collect(resolve:Function, me:*, includeNeutral:Boolean = true,
            onExcluded:Function = null):Array
        {
            var result:Array = [], seen:Object = {};
            var camp:* = resolve("control.skill.HitTestCampManage");
            if (camp)
            {
                var maps:Array = camp["getEnemyMap"](int(me.social));
                // getEnemyMap returns a reused scratch array: consume before any other camp lookup.
                for (var i:int = 0; i < maps.length; i++) append(result, seen, maps[i], me, false, resolve, onExcluded);
                if (includeNeutral) append(result, seen, camp["getNeutralMap"](), me, true, resolve, onExcluded);
            }
            else
            {
                var gd:* = resolve("data.GameData");
                if (gd && gd["g_monsterList"]) append(result, seen, gd["g_monsterList"]["map"], me, false, resolve, onExcluded);
                var model:* = resolve("data.player.PlayerModel");
                if (model && model["m_playerList"]) append(result, seen, model["m_playerList"]["map"], me, false, resolve, onExcluded);
            }
            return result;
        }

        private static function append(result:Array, seen:Object, map:*, me:*, neutral:Boolean,
            resolve:Function, onExcluded:Function):void
        {
            if (!map) return;
            var content:* = "content" in map ? map["content"] : map;
            for each (var role:* in content)
            {
                if (!DailyCombatRules.targetAllowed(role, me, neutral) || seen[int(role.id)]) continue;
                seen[int(role.id)] = true;
                var info:* = monsterInfo(resolve, role);
                // 同原生isShowTransport/allBossBeKilled使用的怪物分类。
                // 类型3不计入清场；所有共用刷图调用方都应在选目标之前忽略它。
                if (info && int(info["bossType"]) == 3)
                {
                    if (onExcluded != null)
                    {
                        try { onExcluded({id:int(role.id), role:role, neutral:neutral, monsterInfo:info}); }
                        catch (ignored:Error) { } // 诊断不能改变目标筛选结果。
                    }
                    continue;
                }
                var dx:Number = Number(role.x) - Number(me.x), dy:Number = Number(role.y) - Number(me.y);
                result.push({id:int(role.id), x:Number(role.x), y:Number(role.y), dist:Math.sqrt(dx * dx + dy * dy),
                             role:role, neutral:neutral, monsterInfo:info});
            }
        }

        private static function monsterInfo(resolve:Function, role:*):*
        {
            if (!role || !("classID" in role)) return null;
            var monsterClass:* = resolve("data.MonsterData");
            if (monsterClass && !(role is monsterClass)) return null;
            var control:* = resolve("control.data.DataMonsterControl");
            return control ? control["getInstance"]()["getMonInfo"](int(role["classID"])) : null;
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

        // 最近的MonBossType=1 Boss（F3 Boss优先：L技能与CD期J补刀都围着它打）。
        // 场景物件(bossType=3)已在 collect 阶段排除；中立阻挡物不算Boss。
        public static function nearestBoss(targets:Array):Object
        {
            var best:Object = null;
            for (var i:int = 0; i < targets.length; i++)
            {
                var item:Object = targets[i];
                if (!item || item.neutral || !item.monsterInfo) continue;
                if (int(item.monsterInfo["bossType"]) != 1) continue;
                if (!best || item.dist < best.dist) best = item;
            }
            return best;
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
