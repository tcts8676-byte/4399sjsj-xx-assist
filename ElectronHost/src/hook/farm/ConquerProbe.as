        // ================================================================
        // Ctrl+F7 过关斩将探查：只读打印配置/次数/协议注册，不进本、不改客户端。
        // —— Hook.as 的片段文件。由 Hook.as 中的
        //     include "farm/ConquerProbe.as";
        // 编译期内联进 Hook 类。
        // ================================================================

        // ===== Ctrl+F7 过关斩将探查：只读配置/次数/场景，不进本、不改客户端 =====
        private var _cqProbeOn:Boolean = false;
        private var _cqProbeId:int = 0;
        private var _cqProbeLogAt:int = 0;
        private static const CQ_PASS:int = 900001;

        private function conquerProbeToggle():void
        {
            if (!_cqProbeOn)
            {
                _cqProbeOn = true;
                _cqProbeId = 0;
                _cqProbeLogAt = 0;
                conquerProbeDump("[过关斩将] 探查开启");
                return;
            }
            _cqProbeOn = false;
            conquerProbeDump("[过关斩将] 探查停止");
        }

        // 把「过关斩将」的配置、剩余次数、协议注册和当前场景打到日志。
        private function conquerProbeDump(reason:String):void
        {
            try
            {
                var gd:* = def("data.GameData");
                var me:* = gd ? gd["me"] : null;
                var cfg:* = def("control.conquer.ConquerControl");
                var inst:* = cfg ? cfg["getInstance"]() : null;
                var box:* = gd ? gd["g_passKeyBox"] : null;
                var pass:* = box ? box["getValue"](CQ_PASS) : null;
                var cfgObj:* = inst ? inst["config"] : null;
                var data:* = inst ? inst["m_data"] : null;
                var boxList:* = null;
                try { boxList = gd["g_comPassList"]; } catch (e0:Error) { boxList = null; }
                logLine(reason + " mapID=" + (me ? int(me["mapID"]) : -1)
                    + " scene=" + (me ? int(me["sceneID"]) : -1)
                    + " inConquer=" + (inst ? String(inst["m_inConquer"]) : "?")
                    + " type=" + (cfg ? int(cfg["m_type"]) : -1)
                    + " cfgReady=" + (cfgObj ? "Y" : "N")
                    + " conquerLevel=" + (data ? int(data["conquerLevel"]) : -1)
                    + " complete=" + (data ? String(data["complete"]) : "?"));
                logLine("[过关斩将] 副本900001 剩余=" + (pass ? int(pass["cycleCount"]) : -1)
                    + " 已用=" + (boxList && pass ? String(boxList["getPassComCount"](CQ_PASS)) : "?")
                    + " isPass=" + (pass ? String(pass["isPass"]) : "?"));
                for (var t:int = 1; t <= 3; t++)
                {
                    var op:* = cfgObj ? cfgObj["getOneConquerPassBYidAndType"](1, t) : null;
                    if (!op) { logLine("[过关斩将] type=" + t + " 第1关 配置缺失"); continue; }
                    logLine("[过关斩将] type=" + t + " 第1关 passID=" + int(op["passID"])
                        + " sceneId=" + int(op["sceneId"])
                        + " bossId=" + int(op["bossId"])
                        + " bossName=" + String(op["bossName"])
                        + " soulID=" + int(op["soulID"]));
                }
                var regs:Array = [];
                var gw:* = def("net.Gateway");
                for each (var pid:int in [5424, 5427, 5430, 5433, 5434, 5435, 5436, 5442, 5444])
                {
                    var fn:* = null;
                    try { fn = gw["register"][pid]; } catch (e1:Error) { fn = null; }
                    regs.push(pid + "=" + (fn ? "Y" : "N"));
                }
                logLine("[过关斩将] 协议 " + regs.join(" "));
            }
            catch (err:Error)
            {
                logLine("[过关斩将] 探查异常 " + err.message);
            }
        }

        private function conquerProbeTick(now:int):void
        {
            if (!_cqProbeOn) return;
            if (now - _cqProbeLogAt < 5000) return;
            _cqProbeLogAt = now;
            _cqProbeId = CQ_PASS;
            conquerProbeDump("[过关斩将] 心跳");
        }
