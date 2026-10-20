        // ================================================================
        // F12 快捷键帮助面板 + 统一运行状态条(HUD) + 面板拖拽 —— Hook.as 的片段文件。
        // 由 Hook.as 中的  include "farm/HudPanel.as";  在编译期内联进 Hook 类。
        // ================================================================


        // ===== F12 快捷键帮助 =====
        private static const BUILD_TIME:String = "2026-10-20 23:22:18";
        private static const HELP_LINES:Array = [
            "【副本操作】",
            "F1　城池征战　　　　　　开始 / 停止（自动刷城池）",
            "F2　天命兽剧情副本　　　开始 / 停止（自动进本打本）",
            "F3　刷日常本　　　　　　开始 / 停止（活动/秘境/试炼塔）",
            "F4　刷星魂石　　　　　　开始 / 停止（远航·渡口循环）",
            "",
            "【功能操作】",
            "F5　魂器捕捉",
            "F6　校场PK",
            "Ctrl+F7　过关斩将探查　　开始 / 停止（读副本配置）",
            "J连段辅助（常驻）　　　按住J自动维持连段，挂机脚本运行时暂停",
            "",
            "【登录器操作】",
            "F9　开启采集上报AI模型",
            "F10 帧率切换",
            "F11 AI战斗托管　　　　　开 / 关（默认关闭，端口不可用则关闭）",
            "F12 快捷键帮助（本面板）",
            "",
            "更新时间：" + BUILD_TIME
        ];

        private var _panel:Sprite;
        private var _title:TextField;
        private var _shown:Boolean = false;
        private var _pollId:int = -1;
        private var _dragging:Boolean = false;
        private var _dragX:Number = 0;
        private var _dragY:Number = 0;
        private var _hud:Sprite;
        private var _hudText:TextField;
        private var _hudPollId:int = -1;

        // ===== F12 帮助面板 =====
        private function toggleHelp():void
        {
            if (_shown)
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
            _panel.x = 8;
            _panel.y = 60;
            stage.addChild(_panel);
            _shown = true;
            refreshHelp();
            if (_pollId < 0)
            {
                _pollId = setInterval(refreshHelp, 1000);
            }
        }

        private function buildPanel():void
        {
            var w:int = 420;
            var helpH:int = HELP_LINES.length * 17 + 8;
            var top:int = 30;
            var h:int = top + helpH + 10;
            _panel = new Sprite();
            _panel.graphics.lineStyle(1, 0x3d7fd6, 0.9);
            _panel.graphics.beginFill(0x08111e, 0.93);
            _panel.graphics.drawRoundRect(0, 0, w, h, 8, 8);
            _panel.graphics.endFill();
            _panel.graphics.lineStyle(1, 0x3d7fd6, 0.5);
            _panel.graphics.moveTo(8, top - 6);
            _panel.graphics.lineTo(w - 8, top - 6);

            _panel.name = "mytShortcutHelp";
            _title = makeText("快捷键帮助（可拖拽）", 13, 0x9fd0ff, true, "left", w - 20);
            _title.x = 10;
            _title.y = 6;
            _title.mouseEnabled = true;
            _panel.addChild(_title);

            var help:TextField = makeText(HELP_LINES.join("\n"), 11, 0xc8dcf0, false, "left", w - 20);
            help.x = 10;
            help.y = top;
            help.height = helpH;
            help.multiline = true;
            help.wordWrap = true;
            _panel.addChild(help);

            _panel.addEventListener(MouseEvent.MOUSE_DOWN, onDragStart);
        }

        private function refreshHelp():void
        {
            if (!_panel)
            {
                return;
            }
            if (_panel.parent === stage && stage.getChildIndex(_panel) < stage.numChildren - 1)
            {
                stage.addChild(_panel);
            }
        }

        // ===== 统一运行状态条：仅脚本运行时显示，停止回调立即移除 =====
        private function hudUpdate():void
        {
            var active:Boolean = _tmOn || _zcOn || _dailyOn
                || (_mythk && _mythk.capturing) || (_pk && _pk.running);
            if (!active)
            {
                if (_hud && _hud.parent)
                {
                    _hud.parent.removeChild(_hud);
                    logLine("[脚本提示] 已关闭");
                }
                if (_hudPollId >= 0)
                {
                    clearInterval(_hudPollId);
                    _hudPollId = -1;
                }
                return;
            }
            if (!_hud)
            {
                _hud = new Sprite();
                _hud.name = "mytScriptStatus";
                _hud.y = 25;
                _hud.mouseEnabled = _hud.mouseChildren = false;
                _hud.graphics.beginFill(0x050b16, 0.85);
                _hud.graphics.drawRect(0, 0, 1000, 24);
                _hud.graphics.endFill();
                _hud.graphics.lineStyle(1, 0x3d7fd6, 0.8);
                _hud.graphics.moveTo(0, 23.5);
                _hud.graphics.lineTo(1000, 23.5);
                _hudText = makeText("", 12, 0xdfeeff, true, "left", 984);
                _hudText.x = 8;
                _hudText.y = 4;
                _hud.addChild(_hudText);
            }
            if (!_hud.parent)
            {
                stage.addChild(_hud);
            }
            if (stage.getChildIndex(_hud) < stage.numChildren - 1)
            {
                stage.addChild(_hud);
            }
            var funcName:String = _tmOn ? (_starOn ? "F4 刷星魂石" : "F2 天命兽剧情副本")
                : (_zcOn ? "F1 城池征战"
                : (_dailyOn ? "F3 日常副本" : "F11 AI辅助（未启动副本）"));
            var dungeon:String = "-";
            var clears:String = "-";
            var total:String = "0";
            if (_tmOn)
            {
                if (_tmDungeonList.length > 0)
                {
                    var idx:int = _tmDungeonIdx;
                    if (idx < 0 || idx >= _tmDungeonList.length)
                    {
                        idx = 0;
                    }
                    var did:int = int(_tmDungeonList[idx]);
                    var dname:String = "";
                    if (idx < _tmDungeonNames.length && _tmDungeonNames[idx])
                    {
                        dname = String(_tmDungeonNames[idx]);
                    }
                    dungeon = dname ? (dname + " (" + did + ")") : String(did);
                }
                else
                {
                    dungeon = "发现中…";
                }
                clears = _starOn ? String(_tmDungeonClears) + "（持续循环）" : _tmDungeonClears + "/" + TM_CLEARS_PER_DUNGEON;
                total = String(_tmRounds);
            }
            else
            {
                dungeon = "—";
                total = String(_zcRounds);
            }
            _hudText.text = "触发功能：" + funcName
                + "　进行中的副本：" + dungeon
                + "　当前副本次数：" + clears
                + "　总刷图次数：" + total
                + "　托管：" + aiModeName()
                + (_farm && _farm.action != FarmFight.ACT_NONE ? "　刷图：" + _farm.status : "");
            if (_dailyOn)
                _hudText.text = "F3 刷日常本"
                    + "　阶段：" + _dailyState + "　"
                    + (_dailyPassId > 0 ? "副本=" + _dailyPassId
                        : (_heartFriend ? _heartFriend["name"] + "(" + _heartFriend["id"] + ")" : "检查账号"))
                    + "　成功挂心：" + _heartCompleted + "　完成副本：" + _dailyCompleted
                    + (_dailyPassId > 0 && _dailyCombat ? "　" + _dailyCombat.status : "");
            if (_mythk && _mythk.capturing)
                _hudText.text = "F5 魂器捕捉　" + _mythk.statusText;
            if (_pk && _pk.running)
                _hudText.text = "F6 校场PK　" + _pk.statusText;
            if (_cqProbeOn)
                _hudText.text = "Ctrl+F7 过关斩将探查中（见日志）";
            conquerProbeTick(getTimer());
            if (_hudPollId < 0)
            {
                _hudPollId = setInterval(hudUpdate, 500);
            }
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
