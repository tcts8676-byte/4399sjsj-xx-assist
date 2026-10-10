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
    import flash.net.FileReference;
    import flash.net.URLRequest;
    import flash.system.ApplicationDomain;
    import flash.system.LoaderContext;
    import flash.text.TextField;
    import flash.text.TextFormat;
    import flash.ui.Keyboard;
    import flash.utils.ByteArray;
    import flash.utils.clearInterval;
    import flash.utils.getDefinitionByName;
    import flash.utils.getTimer;
    import flash.utils.setInterval;

    [SWF(width="1000", height="560", backgroundColor="#000000", frameRate="29")]
    public class Hook extends Sprite
    {
        // ===== 按键功能介绍（F7 面板内显示） =====
        // 注意：伤害数字由服务端计算（客户端只上报命中，36872 下发伤害），
        // 只有服务端加的 buff 才会真实改变伤害；本地模拟只影响面板/图标。
        private static const HELP_LINES:Array = [
            "F4  加 buff111「一点点攻击力」：本地 + 发1321请求服务端（伤害看服务端是否认）",
            "F6  本地模拟加攻击 buff（仅本地面板/图标，不改伤害）",
            "Shift+F6  只请求服务端加攻击 buff（真实改伤害的唯一路径）",
            "F7  开关本面板　　F8  propBuff 全量列表",
            "F9  导出全量列表 txt　　面板可拖拽移动"
        ];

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
        private var _logLines:Array = [];
        private var _buffIds:Array = [];
        private var _buffIdx:int = 0;
        private var _watchId:int = -1;
        private var _watchTries:int = 0;
        private var _watchPoll:int = -1;
        private var _buffScanned:Boolean = false;
        private var _replyHooked:Boolean = false;
        private var _traceHooked:Boolean = false;
        private var _saw1322:Boolean = false;
        private var _saw1297:Boolean = false;
        private var _saw1298:Boolean = false;
        private var _awaitId:int = -1;
        private var _awaitTries:int = 0;
        private var _awaitPoll:int = -1;
        private var _sawUnknown:Array = [];
        private var _sentAt:int = -1;
        private var _lastSendId:int = -1;
        private var _pushHooked:Boolean = false;
        private var _allBuffs:Array = [];
        private var _listPanel:Sprite;
        private var _listText:TextField;
        private var _listTitle:TextField;
        private var _listShown:Boolean = false;

        private static const PROP_TYPES:Object = { 5: 1, 15: 1, 18: 1, 19: 1, 20: 1, 21: 1, 22: 1, 33: 1 };
        private static const LOG_LINES:int = 7;

        // ===== F6 本地模拟加 buff 可自定义项 =====
        // 攻击倍率：100 = 最终攻击 = (当前攻击 + 配置ADD加成) × 100
        private static const ATK_MULT:Number = 100;
        // buff 持续时间（毫秒）：1800000 = 30 分钟；设为 0 则用 propBuff 配置里的 time
        private static const BUFF_TIME_MS:int = 1800000;

        private var _t0:int = -1;

        public function Hook()
        {
            super();
            addEventListener(Event.ADDED_TO_STAGE, onAdded);
        }

        private function onAdded(e:Event):void
        {
            removeEventListener(Event.ADDED_TO_STAGE, onAdded);
            _t0 = getTimer();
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
            hookTrace();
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
            if (e.keyCode == Keyboard.F4)
            {
                addFixedAttackBuff();
            }
            else if (e.keyCode == Keyboard.F7)
            {
                togglePanel();
            }
            else if (e.keyCode == Keyboard.F8)
            {
                toggleBuffList();
            }
            else if (e.keyCode == Keyboard.F9)
            {
                saveBuffList();
            }
            else if (e.keyCode == Keyboard.F6)
            {
                if (e.shiftKey)
                {
                    requestAttackBuff();
                }
                else
                {
                    simulateAttackBuff();
                }
            }
        }

        // F4：本地模拟加固定 buff 111「一点点攻击力」(values=ADD,ATK,999999, buffType=5)
        private function addFixedAttackBuff():void
        {
            var e:Object = findBuffById(111);
            if (!e)
            {
                // 配置未加载时用离线 propBuff 表查到的 111 数据兜底
                e = { id: 111, name: "一点点攻击力", time: 600000, values: "ADD,ATK,999999" };
            }
            // 用该 buff 配置自带时长（111: time=600 秒）
            var ms:int = int(e.time) > 0 ? int(e.time) : 600000;
            localAddBuff(e, 1, ms, "");
            // 伤害是服务端算的：本地加完再请求服务端也加这个 buff，伤害才会真实变
            requestServerBuff(111);
        }

        // 按 id 在 propBuff 配置里找 buff（找不到返回 null）
        private function findBuffById(buffId:int):Object
        {
            try
            {
                var cfg:* = getBuffCfg();
                if (!cfg)
                {
                    return null;
                }
                for (var k:String in cfg)
                {
                    var e:* = cfg[k];
                    if (!e)
                    {
                        continue;
                    }
                    var id:int = int(e["id"] == undefined ? int(k) : e["id"]);
                    if (id == buffId)
                    {
                        return {
                            id: id,
                            name: String(e["name"] == undefined ? "" : e["name"]),
                            time: int(Number(e["time"] == undefined ? 0 : e["time"]) * 1000),
                            values: String(e["values"] == undefined ? "" : e["values"])
                        };
                    }
                }
            }
            catch (err:Error)
            {
            }
            return null;
        }

        // F6：本地模拟加一个"加攻击" buff（不走服务端，每按一次加一次）
        private function simulateAttackBuff():void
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
            // BUFF_TIME_MS 自定义时长；为 0 时退回配置 time，再退回 30 秒
            var ms:int = BUFF_TIME_MS > 0 ? BUFF_TIME_MS : (int(e.time) > 0 ? int(e.time) : 30000);
            localAddBuff(e, ATK_MULT, ms, "(" + _buffIdx + "/" + _buffIds.length + ")");
        }

        // 本地模拟调用 BuffControl.addBuff() 加攻击 buff（不走服务端）
        // mult=1 用配置原值（F4）；mult=ATK_MULT 用自定义倍率（F6）；ms 为持续毫秒；tag 附加到状态消息
        private function localAddBuff(e:Object, mult:Number, ms:int, tag:String):void
        {
            try
            {
                var gdc:* = def("data.GameData");
                var me:* = gdc ? gdc["me"] : null;
                if (!me)
                {
                    setStatus("未取到 GameData.me（未进入游戏）");
                    return;
                }
                var myId:int = int(gdc["g_id"]);
                var base:int = int(me["physicsAttack"]);
                var fx:Object = parseAtkEffect(String(e.values));
                // ADD 加成先加上再乘倍率（F4 时 mult=1，即配置原值）
                var newAtk:int = int((base + fx.add) * mult);
                if (newAtk <= base)
                {
                    newAtk = fx.add > 0 ? base + fx.add : base + int(mult > 1 ? mult : 100);
                }
                var delta:int = newAtk - base;
                var bc:* = def("control.buff.BuffControl");
                if (!bc)
                {
                    setStatus("找不到 control.buff.BuffControl");
                    return;
                }
                // addBuff(buffId, roleId, effectPropertyID, effectValue, time, senderId, changeValue, skinId)
                // effectPropertyID 7 = 物理攻击（PropertyUtils / BuffChangePropertyForever 的 case 3）
                bc["getInstance"]()["addBuff"](int(e.id), myId, fx.propId, delta, ms, 0, 0, 0);
                // BuffChangeProperty/Forever 只刷新 UI，属性靠服务端回包；这里补上属性同步，模拟服务端 push
                me["physicsAttack"] = newAtk;
                var rim:* = def("ui.profile.RoleInfoManager");
                if (rim)
                {
                    rim["updateRole"](me);
                }
                setStatus("本地模拟加 buff " + e.id + "「" + e.name + "」攻击 " + base + "→" + newAtk
                    + "（×" + mult + "，" + (ms / 60000) + "分钟）" + tag);
                watchBuff(int(e.id));
            }
            catch (err:Error)
            {
                setStatus("模拟加 buff 失败：" + err.message);
            }
        }

        // 解析 buff 配置 values："ADD,ATK,100;MUL,ATK,0.1" 或纯数字 "100"
        private function parseAtkEffect(raw:String):Object
        {
            var o:Object = { add: 0, mul: 0, propId: 7, ok: false };
            if (!raw)
            {
                return o;
            }
            var segs:Array = raw.split(";");
            for (var i:int = 0; i < segs.length; i++)
            {
                var p:Array = String(segs[i]).split(",");
                if (p.length < 1 || String(p[0]).length == 0)
                {
                    continue;
                }
                if (isNaN(Number(p[0])))
                {
                    // 属性词条：OP,ATTR,value
                    var op:String = String(p[0]).toUpperCase();
                    var at:String = p.length > 1 ? String(p[1]).toUpperCase() : "";
                    if (at.indexOf("ATK") < 0)
                    {
                        continue;
                    }
                    if (p.length < 3 || isNaN(Number(p[2])))
                    {
                        continue;
                    }
                    o.propId = at.indexOf("MAT") == 0 ? 6 : 7;
                    if (op == "ADD")
                    {
                        o.add += int(Number(p[2]));
                    }
                    else if (op == "MUL")
                    {
                        o.mul += Number(p[2]);
                    }
                    o.ok = true;
                }
                else if (!o.ok)
                {
                    // 纯数字型 values（buffType 15/18-22 等走 parseToIntArray）
                    o.add = int(Number(p[0]));
                    o.ok = o.add != 0;
                }
            }
            if (!o.ok && o.add == 0 && o.mul == 0)
            {
                o.add = 100;
            }
            return o;
        }

        // Shift+F6：只请求服务端加一个"加攻击" buff（PT_PLUG_IN_ADD_BUFF = 1321）
        // 不做本地模拟 → 容器里出现该 buff 就证明是服务端加的
        private function requestAttackBuff():void
        {
            hookTrace();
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
            requestServerBuff(int(e.id));
            setStatus("Shift+F6 请求服务端 buff " + e.id + "「" + e.name + "」(" + _buffIdx + "/" + _buffIds.length + ") 房间=" + inRoom());
            watchBuff(int(e.id));
        }

        // 向服务端请求加 buff（1321）并轮询服务端是否真的加了（1322回包 / 1297推送 / 1298加buff推送）
        private function requestServerBuff(buffId:int):void
        {
            hookTrace();
            try
            {
                var send:* = def("net.protocol.fight.Send");
                if (!send)
                {
                    setStatus("找不到 net.protocol.fight.Send");
                    return;
                }
                _saw1322 = false;
                _saw1297 = false;
                _saw1298 = false;
                _sawUnknown = [];
                _lastSendId = buffId;
                _sentAt = getTimer();
                hookReply();
                send["plug_in_add_buff"](buffId);
                setStatus("已发1321 buffId=" + buffId + " 房间=" + inRoom() + "　等服务端回包…");
                awaitServerReply(buffId);
            }
            catch (err:Error)
            {
                setStatus("发送失败：" + err.message);
            }
        }

        // 轮询服务端是否接受（500ms × 10 次 = 5 秒）
        private function awaitServerReply(buffId:int):void
        {
            if (_awaitPoll >= 0)
            {
                clearInterval(_awaitPoll);
            }
            _awaitId = buffId;
            _awaitTries = 0;
            _awaitPoll = setInterval(checkServerReply, 500);
        }

        private function checkServerReply():void
        {
            _awaitTries++;
            if (_saw1322 || _saw1297 || _saw1298)
            {
                stopAwait();
                var src:String = _saw1298 ? "1298加buff推送" : (_saw1322 ? "1322回包" : "1297推送");
                setStatus("服务端已接受 buff " + _awaitId + "（" + src + "）→ 伤害由服务端计算，攻击力真实生效");
                if (_shown)
                {
                    refresh();
                }
                return;
            }
            if (_awaitTries >= 10)
            {
                stopAwait();
                setStatus("服务端无响应：1321 没回 1322/1297/1298（GM接口未开放？）→ 伤害不会变，仅本地面板属性已改"
                    + " | 房间=" + inRoom()
                    + (_sawUnknown.length > 0 ? " | 未注册协议=" + _sawUnknown.join("/") : ""));
            }
        }

        private function stopAwait():void
        {
            if (_awaitPoll >= 0)
            {
                clearInterval(_awaitPoll);
                _awaitPoll = -1;
            }
            _awaitId = -1;
        }

        private function inRoom():String
        {
            try
            {
                var rc:* = def("control.room.RoomControl");
                if (!rc)
                {
                    return "?";
                }
                return rc["getInstance"]()["isInRoom"] ? "是" : "否";
            }
            catch (err:Error)
            {
            }
            return "?";
        }

        // 取 propBuff 配置表（资源未加载时返回 null）
        private function getBuffCfg():*
        {
            try
            {
                var g:* = def("cfg.Global");
                if (!g)
                {
                    return null;
                }
                var rm:* = g["g_ResourcesManager"];
                if (!rm)
                {
                    return null;
                }
                return rm["getResXMLObject"]("propBuff");
            }
            catch (err:Error)
            {
            }
            return null;
        }

        // F8：全量扫描 propBuff，所有 buff 进 _allBuffs
        private function scanAllBuffs():void
        {
            var cfg:* = getBuffCfg();
            if (!cfg)
            {
                setStatus("propBuff 配置未加载（需先载入游戏）");
                return;
            }
            _allBuffs = [];
            for (var k:String in cfg)
            {
                var e:* = cfg[k];
                if (!e)
                {
                    continue;
                }
                _allBuffs.push({
                    id: int(e["id"] == undefined ? int(k) : e["id"]),
                    type: int(e["buffType"]),
                    name: String(e["name"] == undefined ? "" : e["name"]),
                    desc: String(e["Desc"] == undefined ? "" : e["Desc"]),
                    time: int(Number(e["time"] == undefined ? 0 : e["time"]) * 1000),
                    values: String(e["values"] == undefined ? "" : e["values"])
                });
            }
            _allBuffs.sortOn("id", Array.NUMERIC);
        }

        // 扫描 propBuff 配置，挑出"名字/描述/values 含攻击"且为属性增益类型的 buff
        private function scanPropBuff():void
        {
            try
            {
                var cfg:* = getBuffCfg();
                if (!cfg)
                {
                    return;
                }
                _buffScanned = true;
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
                    var vs:String = String(e["values"] == undefined ? "" : e["values"]);
                    var atkInValues:Boolean = vs.toUpperCase().indexOf("ATK") >= 0;
                    var hit:Boolean = nm.indexOf("攻击") >= 0 || ds.indexOf("攻击") >= 0 || atkInValues;
                    if (!hit)
                    {
                        continue;
                    }
                    var sc:int = 0;
                    if (atkInValues)
                    {
                        sc += 4;
                    }
                    if (nm.indexOf("攻击") >= 0)
                    {
                        sc += 2;
                    }
                    if (bt == 5)
                    {
                        sc += 1;
                    }
                    _buffIds.push({
                        id: int(e["id"] == undefined ? int(k) : e["id"]),
                        name: nm,
                        type: bt,
                        time: int(Number(e["time"] == undefined ? 0 : e["time"]) * 1000),
                        values: vs,
                        score: sc
                    });
                }
                _buffIds.sortOn("score", Array.NUMERIC | Array.DESCENDING);
            }
            catch (err:Error)
            {
            }
        }

        // F8：打开/关闭全量 buff 列表面板
        private function toggleBuffList():void
        {
            if (_listShown)
            {
                if (_listPanel && _listPanel.parent)
                {
                    _listPanel.parent.removeChild(_listPanel);
                }
                _listShown = false;
                return;
            }
            scanAllBuffs();
            if (_allBuffs.length == 0)
            {
                return;
            }
            if (!_listPanel)
            {
                buildListPanel();
            }
            _listText.text = buffListText();
            _listTitle.text = "propBuff 全量列表（共 " + _allBuffs.length + " 条）　F8 关闭　F9 存 txt　滚轮翻页";
            _listPanel.x = int((stage.stageWidth - _listPanel.width) / 2);
            _listPanel.y = int((stage.stageHeight - _listPanel.height) / 2);
            stage.addChild(_listPanel);
            _listText.scrollV = 1;
            _listShown = true;
            logLine("已列出全部 buff：" + _allBuffs.length + " 条");
        }

        private function buildListPanel():void
        {
            var w:int = 780;
            var h:int = 500;
            _listPanel = new Sprite();
            _listPanel.graphics.lineStyle(1, 0x3d7fd6, 0.9);
            _listPanel.graphics.beginFill(0x08111e, 0.95);
            _listPanel.graphics.drawRoundRect(0, 0, w, h, 8, 8);
            _listPanel.graphics.endFill();
            _listTitle = makeText("", 13, 0x9fd0ff, true, "left", w - 20);
            _listTitle.x = 10;
            _listTitle.y = 6;
            _listPanel.addChild(_listTitle);
            _listText = new TextField();
            _listText.defaultTextFormat = new TextFormat(null, 11, 0xd8e6f5);
            _listText.x = 10;
            _listText.y = 28;
            _listText.width = w - 20;
            _listText.height = h - 38;
            _listText.multiline = true;
            _listText.wordWrap = false;
            _listText.selectable = true;
            _listText.mouseEnabled = true;
            _listPanel.addChild(_listText);
            _listText.addEventListener(MouseEvent.MOUSE_WHEEL, onListWheel);
        }

        private function onListWheel(e:MouseEvent):void
        {
            var v:int = _listText.scrollV + (e.delta > 0 ? -3 : 3);
            if (v < 1)
            {
                v = 1;
            }
            if (v > _listText.maxScrollV)
            {
                v = _listText.maxScrollV;
            }
            _listText.scrollV = v;
        }

        // 列表正文：id | buffType | 名称 | 时长秒 | values | 描述
        private function buffListText():String
        {
            var out:String = "# id | buffType | 名称 | 时长(秒) | values | 描述\n";
            for (var i:int = 0; i < _allBuffs.length; i++)
            {
                var b:Object = _allBuffs[i];
                out += b.id + " | " + b.type + " | " + b.name + " | " + (b.time / 1000)
                    + " | " + b.values + (b.desc ? " | " + b.desc : "") + "\n";
            }
            return out;
        }

        // F9：把全量列表导出成 txt
        private function saveBuffList():void
        {
            if (_allBuffs.length == 0)
            {
                scanAllBuffs();
            }
            if (_allBuffs.length == 0)
            {
                setStatus("无 buff 数据可导出（配置未加载）");
                return;
            }
            try
            {
                var ba:ByteArray = new ByteArray();
                ba.writeUTFBytes(buffListText());
                var fr:FileReference = new FileReference();
                fr.save(ba, "propBuff_list.txt");
                setStatus("已弹出保存框：propBuff_list.txt（" + _allBuffs.length + " 条）");
            }
            catch (err:Error)
            {
                setStatus("导出失败：" + err.message);
            }
        }

        // 包装协议回调：NetData.register 重复注册会抛错，且 g_msgDic 是公开静态字典，
        // 这里直接替换字典项 —— 有游戏原回调时"我们先记录，再交给游戏"，不会打断游戏逻辑
        private function hookProto(pid:int, fn:Function):String
        {
            var ret:String = "未执行";
            try
            {
                var nd:* = def("signal.NetData");
                var dic:* = nd ? nd["g_msgDic"] : null;
                if (!dic)
                {
                    ret = "找不到signal.NetData";
                }
                else
                {
                    var orig:* = dic[pid];
                    if (orig == null)
                    {
                        dic[pid] = fn;
                        ret = "已注册";
                    }
                    else
                    {
                        dic[pid] = function(b:*):void
                        {
                            fn(b);
                            orig(b);
                        };
                        ret = "已包装游戏回调";
                    }
                }
            }
            catch (err:Error)
            {
                ret = "失败:" + err.message;
            }
            return ret;
        }

        // 挂 1322 ST_PLUG_IN_ADD_BUFF 回包 + 1297 ST_ADD_BUFF 推送 + 1298 ST_OBJ_ADD_BUFF（服务端加buff，游戏已注册→包装）
        private function hookReply():void
        {
            if (_replyHooked)
            {
                return;
            }
            logLine("1322 " + hookProto(1322, onPlugInBuffReply)
                + " | 1297 " + hookProto(1297, onAddBuffPush)
                + " | 1298 " + hookProto(1298, onServerAddBuff));
            _replyHooked = true;
        }

        // 协议号 → 名字（Msg.MSG_MAP）
        private function protoName(pid:int):String
        {
            try
            {
                var m:* = def("net.protocol.Msg");
                var map:* = m ? m["MSG_MAP"] : null;
                if (map && map[pid] != undefined)
                {
                    return String(map[pid]);
                }
            }
            catch (err:Error)
            {
            }
            return "";
        }

        // 监听 SignalManager.siLogTrace：游戏把"未处理的协议号"打到这个 Signal，
        // 用来抓服务端下发但我们（或游戏）没注册的协议（典型：1297）
        private function hookTrace():void
        {
            if (_traceHooked)
            {
                return;
            }
            try
            {
                var sm:* = def("signal.SignalManager");
                if (!sm)
                {
                    return;
                }
                var sig:* = sm["siLogTrace"];
                if (!sig)
                {
                    return;
                }
                sig["add"](onTraceMsg);
                _traceHooked = true;
                logLine("已监听 siLogTrace（未处理协议号）");
            }
            catch (err:Error)
            {
                logLine("siLogTrace 挂载失败: " + err.message);
            }
        }

        private function onTraceMsg(msg:String):void
        {
            if (!msg)
            {
                return;
            }
            var key:String = "未处理的协议号";
            var i:int = msg.indexOf(key);
            if (i < 0)
            {
                return;
            }
            var hexs:String = String(msg.substr(i + key.length)).replace(/^[\s:：=]*/, "");
            var pid:int = parseInt(hexs, 16);
            if (isNaN(pid))
            {
                return;
            }
            if (_sawUnknown.length < 12)
            {
                _sawUnknown.push("0x" + pid.toString(16));
            }
            if (_watchId < 0 && (_sentAt < 0 || getTimer() - _sentAt > 15000))
            {
                return;
            }
            logLine("未注册协议 0x" + pid.toString(16) + " (id " + pid + (protoName(pid) ? " " + protoName(pid) : "") + ") 服务端下发被丢弃");
        }

        // 读 b 全部字节为 hex（读完复位 position，不影响后续 readInt）
        private function dumpBytes(b:*):String
        {
            var pos:int = -1;
            var out:String = "";
            try
            {
                pos = int(b["position"]);
                var n:int = 0;
                while (b["bytesAvailable"] > 0 && n < 32)
                {
                    var v:int = int(b["readUnsignedByte"]());
                    out += (v < 16 ? "0" : "") + v.toString(16) + " ";
                    n++;
                }
                b["position"] = pos;
            }
            catch (err:Error)
            {
            }
            return out;
        }

        // 读 b 中的 int 序列（复位 position）
        private function dumpInts(b:*):Array
        {
            var parts:Array = [];
            var pos:int = -1;
            try
            {
                pos = int(b["position"]);
                var n:int = 0;
                while (b["bytesAvailable"] >= 4 && n < 8)
                {
                    parts.push(int(b["readInt"]()));
                    n++;
                }
                b["position"] = pos;
            }
            catch (err:Error)
            {
            }
            return parts;
        }

        private function onPlugInBuffReply(b:*):void
        {
            _saw1322 = true;
            var dt:int = _sentAt >= 0 ? (getTimer() - _sentAt) : -1;
            logLine("回 1322 (+" + dt + "ms) hex=[" + dumpBytes(b) + "] int=[" + dumpInts(b).join(",") + "]");
        }

        private function onAddBuffPush(b:*):void
        {
            _saw1297 = true;
            var dt:int = _sentAt >= 0 ? (getTimer() - _sentAt) : -1;
            logLine("推 1297 (+" + dt + "ms) hex=[" + dumpBytes(b) + "] int=[" + dumpInts(b).join(",") + "]");
        }

        // 1298 ST_OBJ_ADD_BUFF：服务端下发"给某角色加buff"（游戏自己也要处理，我们只旁听）
        private function onServerAddBuff(b:*):void
        {
            var ids:Array = peekBuffPush(b);
            var dt:int = _sentAt >= 0 ? (getTimer() - _sentAt) : -1;
            var hit:Boolean = _awaitId >= 0 && ids.indexOf(_awaitId) >= 0;
            if (hit)
            {
                _saw1298 = true;
            }
            logLine("推 1298 加buff ids=[" + ids.join(",") + "]" + (hit ? " ←含目标buff" : "") + " (+" + dt + "ms)");
        }

        // 只窥 1298 的 buffId 列表，读完复位 position，不影响游戏自己的解析
        // 结构：int roleId, short count, { int buffId, int time, int n, n×int, int a, int b, int c }
        private function peekBuffPush(b:*):Array
        {
            var out:Array = [];
            var pos:int = -1;
            try
            {
                pos = int(b["position"]);
                b["readInt"]();
                var n:int = int(b["readShort"]());
                if (n > 0 && n < 64)
                {
                    for (var i:int = 0; i < n; i++)
                    {
                        out.push(int(b["readInt"]()));
                        b["readInt"]();
                        var k:int = int(b["readInt"]());
                        if (k < 0)
                        {
                            k = 0;
                        }
                        if (k > 64)
                        {
                            k = 64;
                        }
                        for (var j:int = 0; j < k; j++)
                        {
                            b["readInt"]();
                        }
                        b["readInt"]();
                        b["readInt"]();
                        b["readInt"]();
                    }
                }
                b["position"] = pos;
            }
            catch (err:Error)
            {
                try
                {
                    if (pos >= 0)
                    {
                        b["position"] = pos;
                    }
                }
                catch (err2:Error)
                {
                }
            }
            return out;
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
                setStatus("buff " + _watchId + " 已挂在角色buff栏"
                    + (_saw1298 || _saw1322 || _saw1297 ? "（服务端有下发）" : "（仅本地可见，服务端未下发）"));
                if (_shown)
                {
                    refresh();
                }
                return;
            }
            if (_watchTries >= 12)
            {
                stopWatch();
                setStatus("buff " + _watchId + " 6秒未挂上 | 1322回包=" + (_saw1322 ? "有" : "无")
                    + " 1297推送=" + (_saw1297 ? "有" : "无")
                    + " 1298推送=" + (_saw1298 ? "有" : "无")
                    + " | 未注册协议=" + (_sawUnknown.length > 0 ? _sawUnknown.join("/") : "无")
                    + " | 房间=" + inRoom());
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

        // 多行滚动日志（7 行），避免后到的消息覆盖先到的诊断
        private function logLine(msg:String):void
        {
            var ts:String = _t0 < 0 ? "" : ((getTimer() - _t0) / 1000).toFixed(1) + "s ";
            _logLines.push(ts + msg);
            while (_logLines.length > LOG_LINES)
            {
                _logLines.shift();
            }
            if (_status)
            {
                _status.text = _logLines.join("\n");
            }
        }

        private function setStatus(msg:String):void
        {
            logLine(msg);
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
            var w:int = 340;
            var rowH:int = 20;
            var top:int = 28;
            var helpH:int = HELP_LINES.length * 13 + 6;
            var logH:int = LOG_LINES * 13 + 4;
            var h:int = top + rowH + helpH + logH + 14;
            _panel = new Sprite();
            _panel.graphics.lineStyle(1, 0x3d7fd6, 0.9);
            _panel.graphics.beginFill(0x08111e, 0.92);
            _panel.graphics.drawRoundRect(0, 0, w, h, 8, 8);
            _panel.graphics.endFill();
            _panel.graphics.lineStyle(1, 0x3d7fd6, 0.5);
            _panel.graphics.moveTo(8, top - 4);
            _panel.graphics.lineTo(w - 8, top - 4);

            _title = makeText("角色攻击力（F7 关闭）", 13, 0x9fd0ff, true, "left", w - 20);
            _title.x = 10;
            _title.y = 5;
            _title.mouseEnabled = true;
            _panel.addChild(_title);

            // 只保留攻击力一行
            var lab:TextField = makeText("攻击力", 12, 0x9fb4cc, false, "left", 70);
            lab.x = 14;
            lab.y = top;
            _panel.addChild(lab);
            var val:TextField = makeText("-", 13, 0xffffff, true, "right", w - 100);
            val.x = 88;
            val.y = top;
            _panel.addChild(val);
            _values.push(val);

            // 按键功能介绍
            var help:TextField = makeText(HELP_LINES.join("\n"), 10, 0x7f9fc0, false, "left", w - 20);
            help.x = 10;
            help.y = top + rowH + 4;
            help.height = helpH;
            help.multiline = true;
            help.wordWrap = false;
            _panel.addChild(help);

            _status = makeText("F4 一点点攻击力　F6 模拟加 buff　Shift+F6 请求服务端", 10, 0x7f9fc0, false, "left", w - 20);
            _status.x = 10;
            _status.y = top + rowH + helpH + 6;
            _status.wordWrap = true;
            _status.multiline = true;
            _status.height = logH;
            _status.mouseEnabled = false;
            _panel.addChild(_status);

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
            _title.text = "角色攻击力（F7 关闭）";
            subscribe();
            _values[0].text = readAttack();
        }

        // 只读角色物理攻击力（F4/F6 本地加 buff 后会同步 me.physicsAttack）
        private function readAttack():String
        {
            try
            {
                var gdc:* = def("data.GameData");
                var me:* = gdc ? gdc["me"] : null;
                if (!me)
                {
                    return "等待进入游戏…";
                }
                return String(int(me["physicsAttack"]));
            }
            catch (err:Error)
            {
            }
            return "-";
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
