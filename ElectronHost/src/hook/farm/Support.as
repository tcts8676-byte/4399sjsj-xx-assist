        // ================================================================
        // 公共基础设施：日志 / 取类 / 文本控件 / FPS附加信息 —— Hook.as 的片段文件。
        // 由 Hook.as 中的  include "farm/Support.as";  在编译期内联进 Hook 类。
        // ================================================================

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

        // ===== 日志（只写本地文件，不在页面显示） =====
        private function logLine(msg:String):void
        {
            var ts:String = _t0 < 0 ? "" : ((getTimer() - _t0) / 1000).toFixed(1) + "s ";
            postLog(ts + msg + "\n");
        }

        private function postLog(text:String):void
        {
            try
            {
                var loader:URLLoader = new URLLoader();
                loader.dataFormat = URLLoaderDataFormat.TEXT;
                var req:URLRequest = new URLRequest("/www_sjsj/myt/hook-log");
                req.method = URLRequestMethod.POST;
                req.contentType = "text/plain;charset=UTF-8";
                req.data = text;
                loader.load(req);
            }
            catch (err:Error)
            {
            }
        }

        // FPS 面板追加：出战武魂编号 + 进行中的副本编号（房间 > 日常/F4 目标 > 0）。
        private function fpsExtraText():String
        {
            var soul:String = "-";
            var pass:String = "-";
            try
            {
                var gd:* = def("data.GameData");
                var me:* = gd ? gd["me"] : null;
                if (me) soul = String(int(me["soulID"]));
            }
            catch (e1:Error) { }
            try
            {
                var rc:* = def("control.room.RoomControl");
                var st:* = rc ? rc["getInstance"]()["stateData"] : null;
                var room:int = st ? int(st["roomType"]) : 0;
                if (room > 0) pass = String(room);
            }
            catch (e2:Error) { }
            if (pass == "-")
            {
                if (_tmOn && _tmDungeonList.length)
                    pass = String(int(_tmDungeonList[_tmDungeonIdx])) + "*";
            }
            return "  武魂=" + soul + " 副本=" + pass
                + (_aiAssist ? "　已开启AI托管战斗" : "")
                + (_aiConnecting ? "　正在连接AI战斗端口…" : "")
                + (getTimer() < _aiNoticeUntil ? "　" + _aiNotice : "");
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
