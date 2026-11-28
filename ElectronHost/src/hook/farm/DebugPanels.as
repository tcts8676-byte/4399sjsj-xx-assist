        // ================================================================
        // 调试面板（Hook.as 片段文件，由 include 内联）
        //
        // 对应 sj-source 中两处 GM 命令入口：
        //   main/scripts/scripts/debuge/GMCommand/ui/CommandIO.as:157
        //     -> CommandPanel（内含 CommandIO）输入框 @xxx 走 Send.sendGMCommand
        //   main/scripts/scripts/debuge/DebugView/DebugViewScript.as:70
        //     -> DebugPosition 的"脚本"页 DebugViewScript 输入框 @xxx 同上
        //
        // 启动时自动显示两个面板；F1 开关 GM 控制台，F2 开关脚本面板。
        // 面板挂在 stage 根层（不放 SceneManager/PopUpControl 层），避免
        // 登录/切场景时被游戏清掉。所有关键步骤写 hook-log 便于排查黑屏。
        // ================================================================

        private var _dbgPanelTick:int = -1;
        private var _dbgPanelTries:int = 0;
        private var _dbgCmdShown:Boolean = false;
        private var _dbgScriptShown:Boolean = false;
        private var _dbgCmdPanel:* = null;
        private var _dbgScriptPanel:* = null;
        private var _dbgDumpDone:Boolean = false;
        private var _dbgRespHooked:Boolean = false;
        private var _dbgLogLoader:URLLoader = null;
        private var _dbgF1At:int = -1000;
        private var _dbgF2At:int = -1000;

        // ===== 日志：POST 到 swf-proxy 的 hook-log（调试用） =====
        private function dbgLog(msg:String):void
        {
            try
            {
                var req:URLRequest = new URLRequest("/www_sjsj/myt/hook-log");
                req.method = URLRequestMethod.POST;
                req.data = "[DBGPANEL] " + msg + "\n";
                _dbgLogLoader = new URLLoader();
                _dbgLogLoader.load(req);
            }
            catch (e:Error) { }
        }

        // ===== GM 命令全量导出 =====
        // CommandConfigData.getSearchResult("") 返回"默认"分类的全部命令
        // （面板里的 8 页正是这个 Vector 按每页 8 条分页），逐条取字段，
        // 以 [GMCMD_JSON]<encodeURIComponent(json)> 写本地 hook-log。
        private function gmJsonStr(s:String):String
        {
            var out:String = "\"";
            for (var i:int = 0; i < s.length; i++)
            {
                var c:String = s.charAt(i);
                if (c == "\\") out += "\\\\";
                else if (c == "\"") out += "\\\"";
                else if (c == "\n") out += "\\n";
                else if (c == "\r") out += "\\r";
                else if (c == "\t") out += "\\t";
                else out += c;
            }
            return out + "\"";
        }

        private function dumpGmCommands():Boolean
        {
            try
            {
                var cls:* = def("debuge.GMCommand.data.CommandConfigData");
                if (!cls) { dbgLog("dump: CommandConfigData class not ready"); return false; }
                var data:* = cls["getInstance"]();
                if (!data) { dbgLog("dump: getInstance null"); return false; }
                var vec:* = data["getSearchResult"]("");
                if (!vec) { dbgLog("dump: command vector null"); return false; }

                var items:Array = [];
                for (var i:int = 0; i < vec.length; i++)
                {
                    var it:* = vec[i];
                    var pv:* = it["paramVec"];
                    var params:Array = [];
                    if (pv)
                    {
                        for (var j:int = 0; j < pv.length; j++) params.push(gmJsonStr(String(pv[j])));
                    }
                    items.push("{\"id\":" + int(it["id"]) +
                        ",\"title\":" + gmJsonStr(String(it["title"])) +
                        ",\"type\":" + gmJsonStr(String(it["type"])) +
                        ",\"disc\":" + gmJsonStr(String(it["disc"])) +
                        ",\"command\":" + gmJsonStr(String(it["command"])) +
                        ",\"needF5\":" + (Boolean(it["needF5"]) ? "true" : "false") +
                        ",\"params\":[" + params.join(",") + "]}");
                }
                var json:String = "{\"total\":" + items.length + ",\"items\":[" + items.join(",") + "]}";

                var req:URLRequest = new URLRequest("/www_sjsj/myt/hook-log");
                req.method = URLRequestMethod.POST;
                req.data = "[GMCMD_JSON]" + encodeURIComponent(json) + "\n";
                _dbgLogLoader = new URLLoader();
                _dbgLogLoader.load(req);
                dbgLog("dump OK: " + items.length + " commands -> hook-log");
                return true;
            }
            catch (e:Error)
            {
                dbgLog("dump error #" + e.errorID + ": " + e.message);
                return false;
            }
            return false;
        }

        // ===== GM 回包监听 =====
        // 服务器回协议 534 -> chat/CallbackReceiver.recvText2 -> 派发
        // LocalEvent("RECIVE_TEXT_MSG") -> CommandIO.onReciveTextMsg 追加到输出框。
        // 这里旁路监听同一事件，把实际收到的文本写 hook-log，便于判断"没响应"
        // 是服务器没回，还是回了但没进面板。
        private function hookGmResponseLog():void
        {
            if (_dbgRespHooked) return;
            try
            {
                var g:* = def("cfg.Global");
                var le:* = g ? g["g_LocalEvents"] : null;
                if (!le) return;
                le.addEventListener("RECIVE_TEXT_MSG", function(e:*):void
                {
                    var txt:String = "";
                    try { txt = String(e["Parameter"]); } catch (err:Error) { }
                    dbgLog("GM response: " + txt);
                });
                _dbgRespHooked = true;
                dbgLog("GM response listener installed (LocalEvent RECIVE_TEXT_MSG)");
            }
            catch (e:Error)
            {
                dbgLog("GM response hook error #" + e.errorID + ": " + e.message);
            }
        }

        // ===== 创建面板（F1/F2 与启动自动显示共用） =====
        private function createCmdPanel():Boolean
        {
            var cp:* = null;
            try
            {
                var cpCls:* = def("debuge.GMCommand.ui.CommandPanel");
                if (!cpCls) { dbgLog("F1/GM: CommandPanel class not ready"); return false; }
                var cpType:Class = cpCls as Class;
                cp = new cpType();
                cp["show"]();
                stage.addChild(cp);
                cp.x = 40;
                cp.y = 60;
                cp.visible = true;
                _dbgCmdPanel = cp;
                _dbgCmdShown = true;
                dbgLog("GM panel created+shown (stage children=" + stage.numChildren + ")");
                return true;
            }
            catch (e:Error)
            {
                dbgLog("GM panel error #" + e.errorID + ": " + e.message);
                if (cp && cp.parent) cp.parent.removeChild(cp);
                return false;
            }
            return false;
        }

        private function createScriptPanel():Boolean
        {
            var pos:* = null;
            try
            {
                var dpCls:* = def("debuge.DebugPosition");
                if (!dpCls) { dbgLog("F2/Debug: DebugPosition class not ready"); return false; }
                var dpType:Class = dpCls as Class;
                pos = new dpType();
                stage.addChild(pos);
                pos.visible = true;
                _dbgScriptPanel = pos;

                // 显式派发 ItemClickEvent 切到"脚本"页（DebugViewScript）。
                // m_viewArr 索引 3=脚本；TabBar.selectedIndex 有偏移，不用它。
                var tab:* = null;
                for (var i:int = 0; i < pos.numChildren; i++)
                {
                    var child:* = pos.getChildAt(i);
                    if (getQualifiedClassName(child) == "ui.base::XyTabBar")
                    {
                        tab = child;
                        break;
                    }
                }
                if (tab)
                {
                    var iceCls:* = def("wx.events.ItemClickEvent");
                    var iceType:Class = iceCls as Class;
                    var evt:* = new iceType("itemClick", false, false, null, 3);
                    tab.dispatchEvent(evt);
                }
                _dbgScriptShown = true;
                dbgLog("Debug panel created+shown, tab=" + (tab ? "found" : "null") + " (stage children=" + stage.numChildren + ")");
                return true;
            }
            catch (e:Error)
            {
                dbgLog("Debug panel error #" + e.errorID + ": " + e.message);
                if (pos && pos.parent) pos.parent.removeChild(pos);
                return false;
            }
            return false;
        }

        // ===== F1 / F2 开关 =====
        private function debugPanelKey(key:int):void
        {
            var now:int = getTimer();
            if (key == 112) // F1 -> GM 命令控制台
            {
                if (now - _dbgF1At < 350) return;
                _dbgF1At = now;
                if (_dbgCmdPanel && _dbgCmdPanel.parent == stage)
                {
                    stage.removeChild(_dbgCmdPanel);
                    dbgLog("F1: GM panel hidden");
                }
                else if (_dbgCmdPanel)
                {
                    stage.addChild(_dbgCmdPanel);
                    dbgLog("F1: GM panel shown");
                }
                else if (createCmdPanel())
                {
                    dbgLog("F1: GM panel created");
                }
            }
            else if (key == 113) // F2 -> 脚本调试面板
            {
                if (now - _dbgF2At < 350) return;
                _dbgF2At = now;
                if (_dbgScriptPanel && _dbgScriptPanel.parent == stage)
                {
                    stage.removeChild(_dbgScriptPanel);
                    dbgLog("F2: Debug panel hidden");
                }
                else if (_dbgScriptPanel)
                {
                    stage.addChild(_dbgScriptPanel);
                    dbgLog("F2: Debug panel shown");
                }
                else if (createScriptPanel())
                {
                    dbgLog("F2: Debug panel created");
                }
            }
        }

        private function debugPanelsBringToFront():void
        {
            dbgLog("game SWF ready: stage children=" + stage.numChildren);
            if (_dbgCmdPanel && _dbgCmdPanel.parent == stage)
            {
                stage.setChildIndex(_dbgCmdPanel, stage.numChildren - 1);
            }
            if (_dbgScriptPanel && _dbgScriptPanel.parent == stage)
            {
                stage.setChildIndex(_dbgScriptPanel, stage.numChildren - 1);
            }
        }

        private function debugPanelsStart():void
        {
            dbgLog("auto-show started");
            _dbgPanelTries = 0;
            _dbgPanelTick = setInterval(debugPanelsTick, 500);
        }

        private function debugPanelsTick():void
        {
            _dbgPanelTries++;

            if (!_dbgCmdShown) createCmdPanel();
            if (!_dbgScriptShown) createScriptPanel();
            hookGmResponseLog();

            // 导出全部 GM 命令（8 页）到 hook-log
            if (_dbgCmdShown && !_dbgDumpDone)
            {
                _dbgDumpDone = dumpGmCommands();
            }

            if ((_dbgCmdShown && _dbgScriptShown && _dbgDumpDone) || _dbgPanelTries >= 120)
            {
                clearInterval(_dbgPanelTick);
                _dbgPanelTick = -1;
                dbgLog("auto-show finished cmd=" + (_dbgCmdShown ? "OK" : "FAIL")
                    + " script=" + (_dbgScriptShown ? "OK" : "FAIL")
                    + " dump=" + (_dbgDumpDone ? "OK" : "FAIL")
                    + " tries=" + _dbgPanelTries);
            }
        }
