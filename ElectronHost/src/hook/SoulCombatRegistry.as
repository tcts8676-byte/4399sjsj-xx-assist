package
{
    // F1/F2/F3/F4 共用策略表。新增武魂只需实现相同接口并在这里注册。
    // 策略接口：status、holding、reset()、suspend()、attackAndAdvance(now, passId, portal)。
    public final class SoulCombatRegistry
    {
        private static const TYPES:Object = {"10501":GuanYuCombat, "10217":SunCeCombat};

        public static function supports(soulID:int):Boolean
        {
            return TYPES[String(soulID)] != null;
        }

        public static function create(soulID:int, resolve:Function, log:Function):Object
        {
            var type:Class = TYPES[String(soulID)] as Class;
            return type ? new type(resolve, log) : null;
        }
    }
}
