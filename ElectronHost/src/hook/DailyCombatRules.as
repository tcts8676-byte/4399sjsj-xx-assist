package
{
    // Pure decisions shared by the live controller and source-executed regression fixtures.
    // 副本名单由 DungeonScan 按创建队伍列表位置决定，这里只保留战斗相关规则。
    public class DailyCombatRules
    {
        public static function quotaLimit(base:int, gp:int, holiday:int, vip:Boolean, nonGP:Boolean):int
        {
            return Math.max(0, base + holiday + (vip && !nonGP ? gp : 0));
        }

        public static function targetAllowed(role:*, me:*, neutral:Boolean):Boolean
        {
            if (!role || !me || int(role.id) == int(me.id)) return false;
            if (!isFinite(Number(role.x)) || !isFinite(Number(role.y))) return false;
            if (!("HP" in role) || !isFinite(Number(role.HP)) || Number(role.HP) <= 0) return false;
            if (("isDead" in role && role.isDead) || ("isDeath" in role && role.isDeath)) return false;
            if (("xRange" in role && Number(role.xRange) < 0) || ("yRange" in role && Number(role.yRange) < 0)) return false;
            if ("mapID" in role && int(role.mapID) > 0 && int(role.mapID) != int(me.mapID)) return false;
            if (neutral) return int(role.social) == 0;
            return int(role.social) != 0 && int(role.social) != int(me.social);
        }

        public static function affordable(skill:*, me:*):Boolean
        {
            if (!skill || !me || Number(me.HP) <= 0) return false;
            var cost:Number = Number(skill.consumeMP);
            if (!isFinite(cost)) return false;
            var kind:int = int(skill.consumeType);
            if (kind == 7) return Number(me.HP) - Math.ceil(cost / 10000 * Number(me.maxHP)) >= Number(me.maxHP) * .35;
            var field:String = kind == 1 ? "iCurAMP" : kind == 3 ? "curCMP" : kind == 5 ? "iCurSPV"
                : kind == 8 ? "curEMP" : kind == 9 ? "curGMP" : "MP";
            var available:Number = Number(me[field]);
            return isFinite(available) && available >= (kind == 3 || kind == 5 ? cost : Math.ceil(cost));
        }

        public static function holdTime(skill:*):int
        {
            // 自动蓄力技能由引擎在hitDelay后自动松开/释放，这里只等状态。
            if (Boolean(skill.accumulateSkillAuto) && Boolean(skill.isKeepDelayBuff)) return -1;
            if (int(skill.type) == 4) return Math.max(150, Number(skill.hitDelay) + 120);
            if (Boolean(skill.isKeepDelayBuff)) return Math.max(350, Number(skill.hitDelay) + 150);
            if (int(skill.type) == 10) return Math.max(200, Number(skill.prepareTime) + Number(skill.hitDelay) + 120);
            return 130;
        }

        public static function bodyOnRoute(me:*, target:*, obstacle:*):Boolean
        {
            var dx:Number = Number(target.x) - Number(me.x), dy:Number = Number(target.y) - Number(me.y);
            var length:Number = dx * dx + dy * dy;
            if (length <= 0) return false;
            var t:Number = ((Number(obstacle.x) - Number(me.x)) * dx + (Number(obstacle.y) - Number(me.y)) * dy) / length;
            if (t <= 0 || t >= 1) return false;
            var ox:Number = Number(obstacle.x) - Number(me.x) - t * dx;
            var oy:Number = Number(obstacle.y) - Number(me.y) - t * dy;
            return ox * ox + oy * oy <= Math.pow(Math.max(35, Number(obstacle.xRange) / 2 || 35), 2);
        }
    }
}
