package
{
    import flash.display.Sprite;
    import flash.display.Stage;
    import flash.events.Event;
    import flash.events.KeyboardEvent;
    import flash.system.ApplicationDomain;
    import flash.text.TextField;
    import flash.text.TextFormat;
    import flash.ui.Keyboard;
    import flash.utils.getDefinitionByName;
    import flash.utils.getTimer;

    // Start at 60 after login; F10 cycles 30/60/120/180. Measure ENTER_FRAME updates,
    // not display presentation, and preserve the target across scene resets.
    public class FrameRateControl
    {
        private var _stage:Stage;
        private var _log:Function;
        private var _enabled:Boolean = false;
        private var _nextCheck:int = 0;
        private var _since:int;
        private var _frames:int = 0;
        private var _reportAt:int = -1;
        private var _target:int = 60;
        private var _held:Boolean = false;
        private var _actual:Number = -1;
        private var _overlay:Sprite;
        private var _text:TextField;
        private var _info:Function;

        // info 返回追加在 FPS 后面的文本（出战武魂编号 / 进行中的副本编号）。
        public function FrameRateControl(stage:Stage, log:Function, info:Function = null)
        {
            _stage = stage;
            _log = log;
            _info = info;
            stage.addEventListener(Event.ENTER_FRAME, onFrame, false, 1000);
            stage.addEventListener(Event.EXIT_FRAME, enforceRate);
            stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown, true, 1000);
            stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown, false, 1000);
            stage.addEventListener(KeyboardEvent.KEY_UP, onKeyUp, true, 1000);
            stage.addEventListener(KeyboardEvent.KEY_UP, onKeyUp, false, 1000);
            stage.addEventListener(Event.DEACTIVATE, resetSample);
            stage.addEventListener(Event.ACTIVATE, resetSample);
        }

        private function enforceRate(e:Event):void
        {
            if (_enabled && _stage.frameRate != _target) _stage.frameRate = _target;
        }

        private function onFrame(e:Event):void
        {
            var now:int;
            if (!_enabled)
            {
                now = getTimer();
                if (now < _nextCheck) return;
                _nextCheck = now + 250;
                try
                {
                    if (!ApplicationDomain.currentDomain.hasDefinition("data.GameData")) return;
                    var gd:* = getDefinitionByName("data.GameData");
                    if (!gd["me"] || Number(gd["me"]["maxHP"]) <= 0) return;
                }
                catch (ignored:Error) { return; }
                _enabled = true;
                _since = now;
                _reportAt = now + 3000;
                _stage.frameRate = _target;
                showRate();
                _log("[F10帧率] 进入游戏，已自动设为 60 FPS");
                return;
            }
            enforceRate(e);
            _frames++;
            now = getTimer();
            if (now - _since < 1000) return;
            _actual = _frames * 1000 / (now - _since);
            _frames = 0;
            _since = now;
            showRate();
            if (_reportAt >= 0 && now >= _reportAt)
            {
                _reportAt = -1;
                _log("[F10帧率采样] target=" + _target + " stage=" + _stage.frameRate
                    + " actual=" + _actual.toFixed(1));
            }
        }

        private function onKeyDown(e:KeyboardEvent):void
        {
            if (!_enabled || e.keyCode != Keyboard.F10 || e.ctrlKey || e.altKey || e.shiftKey) return;
            e.preventDefault();
            e.stopImmediatePropagation();
            if (_held) return;
            _held = true;
            _target = _target == 30 ? 60 : (_target == 60 ? 120 : (_target == 120 ? 180 : 30));
            _stage.frameRate = _target;
            _frames = 0;
            _since = getTimer();
            _actual = -1;
            _reportAt = _since + 3000;
            showRate();
            _log("[F10帧率切换] target=" + _target);
        }

        private function onKeyUp(e:KeyboardEvent):void
        {
            if (e.keyCode != Keyboard.F10) return;
            _held = false;
            if (!_enabled || e.ctrlKey || e.altKey || e.shiftKey) return;
            e.preventDefault();
            e.stopImmediatePropagation();
        }

        private function resetSample(e:Event):void
        {
            _held = false;
            _frames = 0;
            _since = getTimer();
            _actual = -1;
        }

        public function refresh():void
        {
            if (_enabled) showRate();
        }

        private function showRate():void
        {
            if (!_overlay)
            {
                _overlay = new Sprite();
                _overlay.name = "mytFrameRateOverlay";
                _overlay.x = 4;
                _overlay.y = 4;
                _overlay.mouseEnabled = false;
                _overlay.mouseChildren = false;
                _text = new TextField();
                _text.defaultTextFormat = new TextFormat("_sans", 11, 0xffffff);
                _text.x = 4;
                _text.y = 1;
                _text.height = 18;
                _text.selectable = false;
                _overlay.addChild(_text);
            }
            var extra:String = "";
            if (_info != null)
            {
                try { extra = String(_info()); }
                catch (e:Error) { extra = ""; }
            }
            _text.text = "FPS " + (_actual < 0 ? "--" : _actual.toFixed(1)) + " / " + _target + extra;
            _text.width = Math.ceil(_text.textWidth) + 8;
            _overlay.graphics.clear();
            _overlay.graphics.beginFill(0x000000, 0.22);
            _overlay.graphics.drawRoundRect(0, 0, _text.width + 8, 20, 4, 4);
            _overlay.graphics.endFill();
            if (_overlay.parent != _stage || _stage.getChildIndex(_overlay) != _stage.numChildren - 1)
                _stage.addChild(_overlay);
        }
    }
}
