package
{
    import flash.display.DisplayObject;
    import flash.display.DisplayObjectContainer;
    import flash.display.Loader;
    import flash.display.Sprite;
    import flash.events.Event;
    import flash.events.IOErrorEvent;
    import flash.events.KeyboardEvent;
    import flash.events.MouseEvent;
    import flash.net.URLLoader;
    import flash.net.URLLoaderDataFormat;
    import flash.net.URLRequest;
    import flash.net.URLRequestMethod;
    import flash.system.ApplicationDomain;
    import flash.system.LoaderContext;
    import flash.text.TextField;
    import flash.text.TextFormat;
    import flash.ui.Keyboard;
    import flash.utils.ByteArray;
    import flash.utils.clearInterval;
    import flash.utils.describeType;
    import flash.utils.getDefinitionByName;
    import flash.utils.getQualifiedClassName;
    import flash.utils.getTimer;
    import flash.utils.setInterval;

    [SWF(width="1000", height="560", backgroundColor="#000000", frameRate="29")]
    public class Hook extends Sprite
    {

        include "farm/Support.as";

        include "farm/BootLoader.as";

        include "farm/HudPanel.as";

        include "farm/ProtoBridge.as";

        include "farm/AIBattle.as";

        include "farm/ManualCapture.as";

        include "farm/CampaignFarm.as";

        include "farm/TianMingFarm.as";

        include "farm/FriendshipTree.as";

        include "farm/DailyFarm.as";

        include "farm/DailySettlement.as";


        // ===== 基础设施（按键状态 / 脚本实例 / 帧率控制） =====
        private var _t0:int = -1;
        private var _heldKeys:Object = {};
        private var _mythk:mythkF5;
        private var _pk:mythkF9;
        private var _farm:FarmFight;
        private var _frameRateControl:FrameRateControl;
        private var _jChain:JChainFilter;
        private var _jChainTick:int = -1;

        public function Hook()
        {
            super();
            addEventListener(Event.ADDED_TO_STAGE, onAdded);
        }

        private function onAdded(e:Event):void
        {
            removeEventListener(Event.ADDED_TO_STAGE, onAdded);
            _t0 = getTimer();
            stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown, true, 500);
            stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown, false, 500);
            stage.addEventListener(KeyboardEvent.KEY_UP, onKeyUp, true, 500);
            stage.addEventListener(KeyboardEvent.KEY_UP, onKeyUp, false, 500);
            stage.addEventListener(Event.DEACTIVATE, dailyDeactivate);
            stage.addEventListener(Event.ACTIVATE, demoActivate);
            stage.addEventListener(MouseEvent.CLICK, demoClick, true);
            stage.addEventListener(MouseEvent.MOUSE_MOVE, onDragMove);
            stage.addEventListener(MouseEvent.MOUSE_UP, onDragEnd);
            postLog("###CLEAR###\n===== Hook 启动 =====\n");
            logLine("[快捷键] F1城池 F2天命兽 F3日常 F4星魂石 F5魂器 F6校场 "
                + "F9采集 F10帧率 F11 AI辅助 F12帮助 Ctrl+F1开J连");
            logLine("[后台学习] 默认关闭，按 F9 开始采集");
            _frameRateControl = new FrameRateControl(stage, logLine, fpsExtraText);
            // J连段辅助：模块常驻加载但默认关闭，Ctrl+F1 开启/关闭，挂机脚本运行时自动暂停；
            // F1/F2/F3/F4 运行期间由各脚本自动开启，战斗策略经 JChainBridge 虚拟按住驱动。
            _jChain = new JChainFilter(def, logLine, jChainPaused);
            _jChainTick = setInterval(tickJChain, 40);
            JChainBridge.filter = _jChain;
            logLine("[J连段] 辅助已加载（默认关闭，按 Ctrl+F1 开启）：按住J高速连击（清CD/跳前摇/首帧结算伤害）；F1/F2/F3/F4运行期间自动开启（技能空档期追打J），采集/AI托管时自动暂停");
            // Boss 攻击规避（2026-10-24，启动即安装；取代实测无效的怪物静默方案）：
            // 监听服务器 Boss 出手信号（协议 36870/36866），按 SkillData 命中几何
            // 预判地面危险区，战斗策略提前走出命中框（伤害由服务器结算，但玩家坐标
            // 是客户端上报的，所以提前走位能真免伤）。本宿主要先 boot() 加载游戏本体
            // （BootLoader.as:36 载入当前 ApplicationDomain），此时类定义还不存在，
            // 真正的打补丁由 tickJChain 每 40ms 重试直到成功。
            aiStart();
            boot();
        }

        // ===== 按键 =====
        private function onKeyDown(e:KeyboardEvent):void
        {
            var key:int = int(e.keyCode);
            if (key == Keyboard.F1 && e.ctrlKey && !e.altKey && !e.shiftKey)
            {
                e.preventDefault(); e.stopImmediatePropagation();
                var c1:String = "ctrl-f1";
                if (_heldKeys[c1]) return;
                _heldKeys[c1] = true;
                if (_jChain) _jChain.toggleEnabled();
                hudUpdate();
                return;
            }
            if (e.ctrlKey || e.altKey || e.shiftKey || !isScriptKey(key))
            {
                if (!e.ctrlKey && !e.altKey && !e.shiftKey && _jChain) _jChain.noteKeyDown(key);
                demoKey(e, true);
                return;
            }
            e.preventDefault();
            e.stopImmediatePropagation();
            if (_heldKeys[key]) return;
            _heldKeys[key] = true;
            if (key == Keyboard.F12) { logLine("[按键] F12 触发 → 快捷键帮助"); toggleHelp(); return; }
            if (key == Keyboard.F9) { logLine("[按键] F9 触发 → 采集上报"); toggleDemo(); return; }
            if (key == Keyboard.F11) { aiToggle(); hudUpdate(); return; }
            var gd:* = def("data.GameData");
            if (!gd || !gd["me"] || Number(gd["me"]["maxHP"]) <= 0)
            {
                logLine("[快捷键] 请进入游戏后再启动脚本");
                return;
            }
            switch (key)
            {
                case Keyboard.F1:
                    logLine("[按键] F1 触发 → 城池征战（" + (_zcOn ? "停止" : "启动") + "）");
                    if (!_zcOn) stopOtherScripts("campaign");
                    toggleCampaign(); break;
                case Keyboard.F2:
                    logLine("[按键] F2 触发 → 天命兽剧情副本（" + (_tmOn && !_starOn ? "停止" : "启动") + "）");
                    if (_starOn) tmStop("切换到天命兽剧情副本");
                    if (!_tmOn) stopOtherScripts("tm");
                    toggleTM(); break;
                case Keyboard.F3:
                    logLine("[按键] F3 触发 → 刷日常本（" + (_dailyOn ? "停止" : "启动") + "）");
                    if (!_dailyOn) stopOtherScripts("daily");
                    toggleDaily(); break;
                case Keyboard.F4:
                    logLine("[按键] F4 触发 → 刷星魂石（" + (_starOn ? "停止" : "启动") + "）");
                    if (!_starOn) stopOtherScripts("star");
                    toggleTM(true); break;
                case Keyboard.F5:
                    logLine("[按键] F5 触发 → 魂器捕捉");
                    if (!_mythk || !_mythk.capturing) stopOtherScripts("capture");
                    ensureMythk().toggleCapture(); break;
                case Keyboard.F6:
                    logLine("[按键] F6 触发 → 校场PK");
                    if (!_pk || !_pk.running) stopOtherScripts("pk");
                    ensurePK().togglePK(); break;
            }
            hudUpdate();
        }

        private function isScriptKey(key:int):Boolean
        {
            return key == Keyboard.F1 || key == Keyboard.F2 || key == Keyboard.F3 || key == Keyboard.F4
                || key == Keyboard.F5 || key == Keyboard.F6 || key == Keyboard.F9 || key == Keyboard.F11
                || key == Keyboard.F12;
        }

        private function stopOtherScripts(next:String):void
        {
            if (_demoOn) demoStop("自动脚本运行，暂停手动采集");
            if (next != "campaign" && _zcOn) zcStop("切换脚本");
            if (next != "tm" && _tmOn) tmStop("切换脚本");
            if (next != "daily" && _dailyOn) dailyStop("切换脚本");
            if (next != "capture" && _mythk && _mythk.capturing) _mythk.stopCapture("切换脚本");
            if (next != "pk" && _pk && _pk.running) _pk.stop("切换脚本");
        }

        private function ensureMythk():mythkF5
        {
            if (!_mythk)
            {
                _mythk = new mythkF5(stage, hudUpdate, logLine);
            }
            return _mythk;
        }

        private function ensurePK():mythkF9
        {
            if (!_pk) _pk = new mythkF9(stage, hudUpdate, logLine);
            return _pk;
        }

        // ===== J连段辅助（常驻、按住攻击键生效；挂机运行时自动暂停） =====
        private function tickJChain():void
        {
            if (_jChain) _jChain.tick();
            // Boss 规避补丁：游戏本体加载完成前类定义不存在，install() 返回 false；
            // 装成功后每次调用直接返回 true（幂等）。
            BossDodge.install(def, logLine);
        }

        private function jChainPaused():Boolean
        {
            // F1/F2/F3/F4 运行期间不暂停：各脚本会自动开启 J连段，由战斗策略虚拟
            // 按住驱动（技能空档期追打J）；采集/PK/AI托管照旧暂停。
            return Boolean(_demoOn
                || (_mythk && _mythk.capturing) || (_pk && _pk.running) || aiOwnsCombat());
        }

        // F1/F2/F3/F4 共用的离线刷图战斗核心（技能CD/怪物位置/传送门 异步感知 + 优先级仲裁）
        private function farm():FarmFight
        {
            if (!_farm) _farm = new FarmFight(def, logLine, stage);
            return _farm;
        }

        private function onKeyUp(e:KeyboardEvent):void
        {
            delete _heldKeys[e.keyCode];
            if (_jChain) _jChain.noteKeyUp(int(e.keyCode));
            if (int(e.keyCode) == Keyboard.F1) delete _heldKeys["ctrl-f1"];
            if (!e.ctrlKey && !e.altKey && !e.shiftKey && isScriptKey(int(e.keyCode)))
            {
                e.preventDefault();
                e.stopImmediatePropagation();
            }
            else demoKey(e, false);
        }
    }
}
