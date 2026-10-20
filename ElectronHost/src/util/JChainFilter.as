package
{
    import flash.utils.getTimer;

    // J键（普通攻击）连段辅助 —— “过滤前后摇”的实现（2026-10-20 需求，随 hook 启动
    // 常驻自动加载，无热键触发；按住攻击键才生效，挂机脚本运行时自动暂停）。
    //
    // 机制依据（sj-source 反编译源码）：
    //  - 出招唯一入口是 SkillMeActControl.keyDownToCastSkill，游戏对按键不排队：
    //    当前动作未过硬直帧（!GameData.me.stiff，判定见 CellGraphicsWrapper:206
    //    currentFrame >= m_dStiff-1）时，这一次按键直接被吞掉（SkillMeActControl
    //    :2362 起的闸门），不会补发。
    //  - 但 KeyControl.refresh 每帧被 SceneManager:128 调用（KeyControl:681-699）：
    //    只要全局旗标 keyDown==true && nowKeyDownCode==普攻键 && 技能 coolType==1
    //    && coolTime<=0，就会重新发起出招 —— 即“持键 = 每帧自动重试”。后摇时间
    //    计入 coolTime（DataSkillControl:141-144 的 releaseTime 加进 CD），所以
    //    后摇一结束、硬直帧一到，下一段普攻的第一帧就会打出来：游戏本身就自带
    //    “前摇吞键后逐帧重试 + 后摇结束即续段”。
    //  - 但这两个旗标是全局的、会被任何其它按键覆盖：
    //      · 任意键 doKeyDown 覆盖 nowKeyDownCode（KeyControl:353）
    //      · 任意键 doKeyUp 把 keyDown 清成 false（KeyControl:515，全局单标志）
    //      · 之后要靠系统的自动重复按键把它们修回来（doKeyDown:352-353 在 state
    //        去重早退 354-357 之前就修旗标），而系统重复可能被关闭、或有几百毫秒
    //        初始延迟。
    //    旗标一断，按住 J 的逐帧重试就永久停止，只能松开重按 —— 这就是玩家感受
    //    到的“前后摇吞键、连段断档”。
    //
    // 本模块做的事（按键辅助，不代替玩家）：
    //  - 只在【玩家物理按住攻击键】期间工作（Hook 转发物理 KEY_DOWN/KEY_UP，
    //    修饰键按下不算），松手立即停手；没按住时完全静默。
    //  - 每 40ms 检查 keyDown/nowKeyDownCode 是否被其它按键打断，打断才补一次
    //    KeyControl.doKeyDown(攻击键)。该调用与系统自动重复按键完全同路：
    //    state 为 true 时只修旗标就早退（KeyControl:354-357），为 false 时走完整
    //    路径（含游戏自己的 stiff/CD/受击判定）。绝不用 doKeyUp 合成按键边沿、
    //    不绕过游戏任何出招闸门 —— 对游戏来说等价于“系统自动重复按键始终健康”。
    //  - 挂机脚本（F1/F2/F3/F4/F5/F6 与 F11 AI 托管）运行时自动暂停，
    //    绝不干扰技能节奏（关羽长按 U、孙策蓄力 I 等）。
    //  - 前置条件与游戏物理按键一致：窗口激活（staticCFG.isStageActivate）、
    //    非大厅（!staticCFG.isCommonArea()）、聊天未输入（ChatControl.isInputFocus）、
    //    已进入游戏且存活（GameData.me.HP > 0）。
    //
    // 效果：按住 J 连段不断档 —— 前摇期间游戏内部逐帧重试吞掉的帧会继续重试，
    // 硬直帧/后摇结束的第一帧立刻出下一段；移动、点按其它键打断后 ≤40ms 自愈。
    //
    // 诚实边界：攻击动画本身（帧数）是游戏权威，脚本删不掉任何一帧；能做到的
    // 是让游戏自带的“最早可出帧重试”永不掉线，把人为/系统按键间隙清零。
    public class JChainFilter
    {
        private var _resolve:Function;
        private var _log:Function;
        private var _paused:Function;
        private var _phys:Object = {};   // 物理按住的键（玩家真实按键，按 keyCode 记）
        private var _heals:int = 0;      // 累计补旗标次数（测试/统计用）
        private var _wasPaused:Boolean = false;

        public function JChainFilter(resolve:Function, log:Function = null, paused:Function = null)
        {
            _resolve = resolve;
            _log = log;
            _paused = paused;
        }

        // 物理按下转发（由 Hook 的 KEY_DOWN 监听调用）。
        public function noteKeyDown(key:int):void
        {
            _phys[key] = true;
        }

        // 物理松开转发：无条件清除，即使带修饰键释放也要清，防止物理状态卡死。
        public function noteKeyUp(key:int):void
        {
            delete _phys[key];
        }

        // 累计补旗标次数。
        public function get healCount():int
        {
            return _heals;
        }

        // 每 40ms 由 Hook 调用；now<0 时取系统时钟（测试传固定值）。
        public function tick(now:int = -1):void
        {
            if (now < 0) now = getTimer();
            var isPaused:Boolean = false;
            if (_paused != null)
            {
                try { isPaused = Boolean(_paused()); } catch (ePaused:Error) { isPaused = false; }
            }
            if (isPaused != _wasPaused)
            {
                _wasPaused = isPaused;
                if (_log != null)
                {
                    _log(isPaused ? "[J连段] 挂机脚本运行中，辅助已暂停"
                                  : "[J连段] 挂机脚本结束，辅助已恢复");
                }
            }
            if (isPaused) return;
            var kc:* = null;
            try { kc = _resolve("control.KeyControl"); } catch (eKc:Error) { kc = null; }
            if (kc == null) return;
            var jKey:int = 0;
            try { jKey = int(kc["gAttack_Code"]); } catch (eKey:Error) { jKey = 0; }
            if (jKey <= 0) jKey = 74;   // 默认 J；配置未读到前 gAttack_Code 为 0
            if (!_phys[jKey]) return;   // 玩家没按住 → 完全静默（按键辅助语义）
            if (!contextAllows()) return;
            var gd:* = null;
            try { gd = _resolve("data.GameData"); } catch (eGd:Error) { gd = null; }
            var me:* = null;
            try { me = gd != null ? gd["me"] : null; } catch (eMe:Error) { me = null; }
            if (me == null || Number(me["HP"]) <= 0) return;
            // 旗标健康 → 游戏自己的每帧重试已经在跑，别碰。
            var healthy:Boolean = false;
            try { healthy = Boolean(kc["keyDown"]) && int(kc["nowKeyDownCode"]) == jKey; }
            catch (eFlags:Error) { return; }
            if (healthy) return;
            // 被其它按键打断 → 补一次（与系统自动重复按键同一条路径，早退或全路径都由游戏定）。
            try { kc["doKeyDown"](jKey); _heals++; } catch (eHeal:Error) {}
        }

        // 与游戏物理按键相同的前置条件：窗口激活 / 非大厅 / 聊天未输入。
        // 变量声明一律放在 try 之外（ASC 对 try 内声明+返回的组合有编译怪癖）。
        private function contextAllows():Boolean
        {
            var cfg:* = null;
            var chat:* = null;
            var ok:Boolean = true;
            try { cfg = _resolve("cfg.staticCFG"); } catch (eCfg:Error) { cfg = null; }
            try { chat = _resolve("control.ui.ChatControl"); } catch (eChat:Error) { chat = null; }
            if (cfg != null)
            {
                try
                {
                    if (!Boolean(cfg["isStageActivate"])) ok = false;
                    else if (Boolean(cfg["isCommonArea"]())) ok = false;
                }
                catch (eGate:Error) {}
            }
            if (ok && chat != null)
            {
                try
                {
                    if (Boolean(chat["getInstance"]()["isInputFocus"]())) ok = false;
                }
                catch (eInput:Error) {}
            }
            return ok;
        }
    }
}
