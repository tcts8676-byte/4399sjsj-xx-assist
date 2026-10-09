package
{
    import flash.display.Loader;
    import flash.display.Sprite;
    import flash.events.Event;
    import flash.events.IOErrorEvent;
    import flash.events.KeyboardEvent;
    import flash.events.MouseEvent;
    import flash.net.URLLoader;
    import flash.net.URLLoaderDataFormat;
    import flash.net.URLRequest;
    import flash.system.ApplicationDomain;
    import flash.system.LoaderContext;
    import flash.text.TextField;
    import flash.text.TextFormat;
    import flash.ui.Keyboard;
    import flash.utils.ByteArray;
    import flash.utils.clearInterval;
    import flash.utils.getDefinitionByName;
    import flash.utils.setInterval;

    [SWF(width="1000", height="560", backgroundColor="#000000", frameRate="29")]
    public class Hook extends Sprite
    {
        private static const LABELS:Array = ["名字", "战力", "生命", "魔法", "攻击", "防御", "暴击", "格挡", "韧性", "命中"];

        private var _net:URLLoader;
        private var _game:Loader;
        private var _panel:Sprite;
        private var _title:TextField;
        private var _values:Array = [];
        private var _shown:Boolean = false;
        private var _subscribed:Boolean = false;
        private var _pollId:int = -1;
        private var _dragging:Boolean = false;
        private var _dragX:Number = 0;
        private var _dragY:Number = 0;
        private var _status:TextField;
        private var _buffIds:Array = [];
        private var _buffIdx:int = 0;
        private var _watchId:int = -1;
        private var _watchTries:int = 0;
        private var _watchPoll:int = -1;
        private var _buffScanned:Boolean = false;
        private var _replyHooked:Boolean = false;

        private static const PROP_TYPES:Object = { 5: 1, 15: 1, 18: 1, 19: 1, 20: 1, 21: 1, 22: 1, 33: 1 };

        public function Hook()
        {
            super();
            addEventListener(Event.ADDED_TO_STAGE, onAdded);
        }

        private function onAdded(e:Event):void
        {
            removeEventListener(Event.ADDED_TO_STAGE, onAdded);
            stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
            stage.addEventListener(MouseEvent.MOUSE_MOVE, onDragMove);
            stage.addEventListener(MouseEvent.MOUSE_UP, onDragEnd);
            boot();
        }

        private function boot():void
        {
            var params:Object = loaderInfo.parameters;
            var ver:String = params && params["version"] ? String(params["version"]) : "1.0.0.9527";
            var rv:String = params && params["resVersion"] ? String(params["resVersion"]) : "";
            var url:String = rv + "/Loading_" + ver.split(".").join("_") + ".swf";
            _net = new URLLoader();
            _net.dataFormat = URLLoaderDataFormat.BINARY;
            _net.addEventListener(Event.COMPLETE, onRawReady);
            _net.addEventListener(IOErrorEvent.IO_ERROR, onGameFail);
            _net.load(new URLRequest(url));
        }

        private function onRawReady(e:Event):void
        {
            _net.removeEventListener(Event.COMPLETE, onRawReady);
            _net.removeEventListener(IOErrorEvent.IO_ERROR, onGameFail);
            var raw:ByteArray = _net.data as ByteArray;
            _net = null;
            if (!raw)
            {
                onGameFail(null);
                return;
            }
            _game = new Loader();
            _game.contentLoaderInfo.addEventListener(Event.COMPLETE, onGameReady);
            _game.contentLoaderInfo.addEventListener(IOErrorEvent.IO_ERROR, onGameFail);
            _game.loadBytes(raw, new LoaderContext(false, ApplicationDomain.currentDomain));
        }

        private function onGameReady(e:Event):void
        {
            _game.contentLoaderInfo.removeEventListener(Event.COMPLETE, onGameReady);
            _game.contentLoaderInfo.removeEventListener(IOErrorEvent.IO_ERROR, onGameFail);
            stage.addChild(_game.content);
        }

        private function onGameFail(e:Event):void
        {
            var tf:TextField = makeText("游戏加载失败：原始 Loading.swf 不可用", 16, 0xff6666, true, "left", 600);
            tf.x = 120;
            tf.y = 270;
            addChild(tf);
        }

        private function onKeyDown(e:KeyboardEvent):void
        {
            if (e.keyCode == Keyboard.F7)
            {
                togglePanel();
            }
            else if (e.keyCode == Keyboard.F6)
            {
                requestAttackBuff();
            }
        }

        // F6：向服务端请求加一个"加攻击" buff（PT_PLUG_IN_ADD_BUFF = 1321）
        private function requestAttackBuff():void
        {
            if (!_buffScanned)
            {
                scanPropBuff();
            }
            if (_buffIds.length == 0)
            {
                setStatus("propBuff 未找到攻击类 buff（配置未加载？）");
                return;
            }
            var e:Object = _buffIds[_buffIdx % _buffIds.length];
            _buffIdx++;
            try
            {
                var send:* = def("net.protocol.fight.Send");
                if (!send)
                {
                    setStatus("找不到 net.protocol.fight.Send");
                    return;
                }
                hookReply();
                send["plug_in_add_buff"](int(e.id));
                setStatus("已发1321 buffId=" + e.id + "「" + e.name + "」(" + (_buffIdx) + "/" + _buffIds.length + ")");
                watchBuff(int(e.id));
            }
            catch (err:Error)
            {
                setStatus("发送失败：" + err.message);
            }
        }

        // 扫描 propBuff 配置，挑出"名字/描述含攻击"且为属性增益类型的 buff
        private function scanPropBuff():void
        {
            _buffScanned = true;
            try
            {
                var g:* = def("cfg.Global");
                if (!g)
                {
                    return;
                }
                var rm:* = g["g_ResourcesManager"];
                if (!rm)
                {
                    return;
                }
                var cfg:* = rm["getResXMLObject"]("propBuff");
                if (!cfg)
                {
                    return;
                }
                for (var k:String in cfg)
                {
                    var e:* = cfg[k];
                    if (!e)
                    {
                        continue;
                    }
                    var bt:int = int(e["buffType"]);
                    if (!PROP_TYPES[bt])
                    {
                        continue;
                    }
                    var nm:String = String(e["name"] == undefined ? "" : e["name"]);
                    var ds:String = String(e["Desc"] == undefined ? "" : e["Desc"]);
                    var hit:Boolean = nm.indexOf("攻击") >= 0 || ds.indexOf("攻击") >= 0;
                    if (!hit)
                    {
                        continue;
                    }
                    _buffIds.push({ id: int(e["id"] == undefined ? int(k) : e["id"]), name: nm });
                }
                _buffIds.sortOn("id", Array.NUMERIC);
            }
            catch (err:Error)
            {
            }
        }

        // 注册 1322 ST_PLUG_IN_ADD_BUFF 回包（游戏内未注册，不会重复）
        private function hookReply():void
        {
            if (_replyHooked)
            {
                return;
            }
            try
            {
                var gw:* = def("net.Gateway");
                if (!gw)
                {
                    return;
                }
                gw["register"](1322, onPlugInBuffReply);
                _replyHooked = true;
            }
            catch (err:Error)
            {
            }
        }

        private function onPlugInBuffReply(b:*):void
        {
            var parts:Array = [];
            try
            {
                var n:int = 0;
                while (b["bytesAvailable"] > 0 && n < 6)
                {
                    parts.push(b["readInt"]());
                    n++;
                }
            }
            catch (err:Error)
            {
            }
            setStatus("服务端回包1322: [" + parts.join(",") + "]");
        }

        // 发送后轮询自身 buffContainer，确认 buff 是否真的挂上
        private function watchBuff(id:int):void
        {
            if (_watchPoll >= 0)
            {
                clearInterval(_watchPoll);
                _watchPoll = -1;
            }
            _watchId = id;
            _watchTries = 0;
            _watchPoll = setInterval(checkWatch, 500);
        }

        private function checkWatch():void
        {
            _watchTries++;
            var found:Boolean = false;
            try
            {
                var gdc:* = def("data.GameData");
                var me:* = gdc ? gdc["me"] : null;
                var bc:* = me ? me["buffContainer"] : null;
                if (bc)
                {
                    var all:* = bc["getAllBuff"]();
                    if (all)
                    {
                        for each (var b:* in all)
                        {
                            if (b && b["data"] && int(b["data"]["id"]) == _watchId)
                            {
                                found = true;
                                break;
                            }
                        }
                    }
                }
            }
            catch (err:Error)
            {
            }
            if (found)
            {
                stopWatch();
                setStatus("buff " + _watchId + " 已生效（服务端认可）");
                if (_shown)
                {
                    refresh();
                }
                return;
            }
            if (_watchTries >= 12)
            {
                stopWatch();
                setStatus("buff " + _watchId + " 6秒内未生效，服务端可能拒绝该 id");
            }
        }

        private function stopWatch():void
        {
            if (_watchPoll >= 0)
            {
                clearInterval(_watchPoll);
                _watchPoll = -1;
            }
            _watchId = -1;
        }

        private function setStatus(msg:String):void
        {
            if (_status)
            {
                _status.text = msg;
            }
            try
            {
                var pc:* = def("ui.prompt.PromptControl");
                if (pc)
                {
                    pc["getInstance"]()["autoDestroyText"](msg);
                }
            }
            catch (err:Error)
            {
            }
        }

        private function togglePanel():void
        {            if (_shown)
            {
                if (_panel && _panel.parent)
                {
                    _panel.parent.removeChild(_panel);
                }
                if (_pollId >= 0)
                {
                    clearInterval(_pollId);
                    _pollId = -1;
                }
                _shown = false;
                return;
            }
            if (!_panel)
            {
                buildPanel();
            }
            _panel.x = stage.stageWidth - _panel.width - 8;
            _panel.y = 8;
            stage.addChild(_panel);
            _shown = true;
            refresh();
            if (_pollId < 0)
            {
                _pollId = setInterval(refresh, 1000);
            }
        }

        private function buildPanel():void
        {
            var w:int = 320;
            var rowH:int = 20;
            var top:int = 28;
            var h:int = top + LABELS.length * rowH + 40;
            _panel = new Sprite();
            _panel.graphics.lineStyle(1, 0x3d7fd6, 0.9);
            _panel.graphics.beginFill(0x08111e, 0.92);
            _panel.graphics.drawRoundRect(0, 0, w, h, 8, 8);
            _panel.graphics.endFill();
            _panel.graphics.lineStyle(1, 0x3d7fd6, 0.5);
            _panel.graphics.moveTo(8, top - 4);
            _panel.graphics.lineTo(w - 8, top - 4);

            _title = makeText("出战武魂属性（F7 关闭）", 13, 0x9fd0ff, true, "left", w - 20);
            _title.x = 10;
            _title.y = 5;
            _title.mouseEnabled = true;
            _panel.addChild(_title);

            _status = makeText("F6 请求攻击 buff（1321 plug_in_add_buff）", 11, 0x7f9fc0, false, "left", w - 20);
            _status.x = 10;
            _status.y = top + LABELS.length * rowH + 4;
            _status.wordWrap = true;
            _status.multiline = true;
            _status.height = 32;
            _panel.addChild(_status);

            for (var i:int = 0; i < LABELS.length; i++)
            {
                var lab:TextField = makeText(LABELS[i], 12, 0x9fb4cc, false, "left", 70);
                lab.x = 14;
                lab.y = top + i * rowH;
                _panel.addChild(lab);
                var val:TextField = makeText("-", 12, 0xffffff, i == 1, "right", w - 100);
                val.x = 88;
                val.y = top + i * rowH;
                _panel.addChild(val);
                _values.push(val);
            }
            _panel.addEventListener(MouseEvent.MOUSE_DOWN, onDragStart);
        }

        private function makeText(text:String, size:int, color:int, bold:Boolean, align:String, width:Number):TextField
        {
            var tf:TextField = new TextField();
            tf.defaultTextFormat = new TextFormat(null, size, color, bold, null, null, null, null, align);
            tf.text = text;
            tf.selectable = false;
            tf.mouseEnabled = false;
            tf.width = width;
            tf.height = size + 7;
            return tf;
        }

        private function onDragStart(e:MouseEvent):void
        {
            _dragging = true;
            _dragX = stage.mouseX - _panel.x;
            _dragY = stage.mouseY - _panel.y;
        }

        private function onDragMove(e:MouseEvent):void
        {
            if (!_dragging || !_panel)
            {
                return;
            }
            _panel.x = stage.mouseX - _dragX;
            _panel.y = stage.mouseY - _dragY;
        }

        private function onDragEnd(e:MouseEvent):void
        {
            _dragging = false;
        }

        private function refresh():void
        {
            if (!_panel)
            {
                return;
            }
            if (_panel.parent === stage && stage.getChildIndex(_panel) < stage.numChildren - 1)
            {
                stage.addChild(_panel);
            }
            _title.text = "出战武魂属性（F7 关闭）";
            subscribe();
            var d:Object = readSoul();
            if (!d)
            {
                for (var j:int = 0; j < _values.length; j++)
                {
                    _values[j].text = j == 0 ? "等待角色数据…" : "-";
                }
                return;
            }
            _values[0].text = d.name + "　Lv." + d.level + "　出战位" + d.slot;
            _values[1].text = String(d.combat);
            for (var i:int = 0; i < 8; i++)
            {
                _values[i + 2].text = String(d.attrs[i]);
            }
        }

        private function readSoul():Object
        {
            try
            {
                var smc:* = def("data.soul.SoulModel");
                var cac:* = def("data.soulAttrCalculater.SoulAttrCalculater");
                var gdc:* = def("data.GameData");
                if (!smc || !cac || !gdc)
                {
                    return null;
                }
                var me:* = gdc["me"];
                if (!me)
                {
                    return null;
                }
                var model:* = smc["getInstance"]();
                var slot:int = int(me["slotID"]);
                var slotData:* = model["getSoul"](slot);
                if (!slotData)
                {
                    return null;
                }
                var ball:* = slotData["ball"];
                if (!ball)
                {
                    return null;
                }
                var calc:* = cac["getInstance"]();
                calc["calcAttr"](ball);
                var o:Object = { name: "未命名", level: int(ball["soulBallLv"]), slot: slot, combat: 0, attrs: [] };
                try
                {
                    var xml:* = model["getAttrKeyBox"]()["getValue"](slotData["itemId"]);
                    if (xml)
                    {
                        o.name = String(xml["name"]);
                    }
                }
                catch (eName:Error)
                {
                }
                if (o.name == "未命名")
                {
                    try
                    {
                        o.name = String(ball["name"]);
                    }
                    catch (eBall:Error)
                    {
                    }
                }
                try
                {
                    o.combat = int(calc["combat"]);
                }
                catch (eCombat:Error)
                {
                }
                for (var i:int = 0; i < 8; i++)
                {
                    var v:int = 0;
                    try
                    {
                        v = int(calc["getFinalAttr"](i));
                    }
                    catch (eAttr:Error)
                    {
                    }
                    o.attrs.push(v);
                }
                return o;
            }
            catch (e:Error)
            {
            }
            return null;
        }

        private function subscribe():void
        {
            if (_subscribed)
            {
                return;
            }
            try
            {
                var g:* = def("cfg.Global");
                if (!g)
                {
                    return;
                }
                var bus:* = g["g_LocalEvents"];
                if (!bus)
                {
                    return;
                }
                bus["addEventListener"]("SOUL_EQUIP_CHANGED", onSoulEvent);
                bus["addEventListener"]("SOUL_LEVEL_CHANGED", onSoulEvent);
                bus["addEventListener"]("SOUL_CHANGE", onSoulEvent);
                bus["addEventListener"]("SOUL_LIST_CHANGED", onSoulEvent);
                _subscribed = true;
            }
            catch (e:Error)
            {
            }
        }

        private function onSoulEvent(e:Event):void
        {
            if (_shown)
            {
                refresh();
            }
        }

        private function def(name:String):*
        {
            try
            {
                return getDefinitionByName(name);
            }
            catch (e:Error)
            {
                return null;
            }
        }
    }
}
