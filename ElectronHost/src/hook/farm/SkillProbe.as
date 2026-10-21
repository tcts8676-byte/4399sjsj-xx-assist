// ===== SkillProbe：进入地图后自动 dump 技能绑定/技能表结构 =====
// 用途：为“不手动执行、进入副本后自动把无双关羽 I 技能赋给当前出战武魂”收集运行时信息。
// 输出全部写入 hook-log：
//   阶段1（soul=0/大厅）：SkillMeActControl 方法与字段、各攻击键绑定、g_soulKeyBox(10501) 配置
//   阶段2（出战后/换图换魂）：键位方案(curSkillSuit/curSkillGroup/skillLimits)、
//         activeSkills 技能对象全字段、g_skillList 学习情况、直接释放入口测试
// 换图或换武魂会再次触发，最多 6 次（关键对象未加载时重试最多 10 次×3秒）。
private var _skillProbeState:int = 0;      // 0=等待/重试 1=本次已完成
private var _skillProbeAt:int = -10000;
private var _skillProbeRetries:int = 0;
private var _skillProbeRuns:int = 0;
private var _skillProbeKey:String = "";
private var _buffDumpAt:int = 0;   // 释放武圣之境后延迟 dump buff 的时间点

private function skillProbeTick():void
{
    // 释放测试后延迟回读 buff/属性
    if (_buffDumpAt > 0 && getTimer() >= _buffDumpAt)
    {
        _buffDumpAt = 0;
        try { spDumpBuffs(); }
        catch (eB:Error) { logLine("[技能探测] buff回读失败: " + eB.toString()); }
    }
    if (_skillProbeRuns >= 6) return;
    var now:int = getTimer();
    if (now - _skillProbeAt < 3000) return;
    try
    {
        var gd:* = def("data.GameData");
        var me:* = gd ? gd["me"] : null;
        if (!gd || !me || int(me["mapID"]) <= 0) return;
        var key:String = String(int(me["soulID"])) + "_" + String(int(me["mapID"]));
        if (_skillProbeState == 1 && key == _skillProbeKey) return;
        var scCls:* = def("control.player.me.SkillMeActControl");
        var sc:* = scCls ? scCls["getInstance"]() : null;
        var box:* = gd["g_soulKeyBox"];
        if (!sc || !box)
        {
            _skillProbeAt = now;
            _skillProbeRetries++;
            if (_skillProbeRetries >= 10)
            {
                _skillProbeState = 1;
                logLine("[技能探测] 关键对象未就绪(sc=" + (sc != null) + " box=" + (box != null)
                    + ")，放弃重试");
            }
            return;
        }
        _skillProbeAt = now;
        _skillProbeState = 1;
        _skillProbeKey = key;
        _skillProbeRuns++;
        logLine("[技能探测#" + _skillProbeRuns + "] soul=" + int(me["soulID"])
            + " map=" + int(me["mapID"]) + "，开始 dump 技能结构");
        probeSkillStructures(gd, me, sc, box);
    }
    catch (err:Error)
    {
        logLine("[技能探测] tick异常: " + err.toString());
        _skillProbeState = 1;
    }
}

private function probeSkillStructures(gd:*, me:*, sc:*, box:*):void
{
    var i:int;
    var soulId:int = int(me["soulID"]);

    // —— A. SkillMeActControl 相关方法（直接释放入口） ——
    try
    {
        var x:XML = describeType(sc);
        var meth:Array = [];
        for each (var m:XML in x.method)
        {
            var mn:String = String(m.@name).toLowerCase();
            if (mn.indexOf("skill") >= 0 || mn.indexOf("key") >= 0 || mn.indexOf("cast") >= 0
                || mn.indexOf("equip") >= 0 || mn.indexOf("bind") >= 0
                || mn.indexOf("set") >= 0 || mn.indexOf("add") >= 0 || mn.indexOf("use") >= 0)
                meth.push(String(m.@name));
        }
        logLine("[技能探测] SkillMeActControl 相关方法: " + (meth.length ? meth.join(", ") : "(无)"));
        // 直接释放入口的参数签名
        var sigs:Array = [];
        var watch:Array = ["castSkillFromServer", "keyDownToCastSkill", "actNextSkill",
            "setKeyNextSkill", "getSkillArrByKeyCode"];
        for each (var w:String in watch)
        {
            for each (var m2:XML in x.method)
            {
                if (String(m2.@name) != w) continue;
                var ps:Array = [];
                for each (var p:XML in m2.parameter)
                    ps.push(spShort(String(p.@type)) + (String(p.@optional) == "true" ? "?" : ""));
                sigs.push(w + "(" + ps.join(", ") + "):" + spShort(String(m2.@returnType)));
            }
        }
        if (sigs.length) logLine("[技能探测] 释放入口签名: " + sigs.join(" | "));
    }
    catch (e1:Error) { logLine("[技能探测] describeType(SkillMeActControl)失败: " + e1.toString()); }

    // —— B. 各攻击键当前绑定 ——
    try
    {
        var kc:* = def("control.KeyControl");
        var fields:Array = ["gAttack_Code", "gAttack_1Code", "gAttack_2Code",
            "gAttack_3Code", "gAttack_4Code", "gAttack_5Code", "gAttack_6Code"];
        var binds:Array = [];
        for (i = 0; i < fields.length; i++)
        {
            var key:int = kc ? int(kc[fields[i]]) : 0;
            if (key <= 0) continue;
            var ids:* = sc["getSkillArrByKeyCode"](key, false);
            binds.push(fields[i] + "(" + key + ")=" + spIds(ids));
        }
        logLine("[技能探测] 键位绑定: " + binds.join("  "));
    }
    catch (e3:Error) { logLine("[技能探测] 键绑定读取失败: " + e3.toString()); }

    // —— C. 键位方案字段（curSkillSuit/curSkillGroup/skillLimits） ——
    var mfields:Array = ["curSkillSuit", "curSkillGroup", "skillLimits", "curSkillID",
        "skillReleaseX", "skillReleaseY"];
    for (i = 0; i < mfields.length; i++)
    {
        try { logLine("[技能探测] me." + mfields[i] + " = " + spVal(me[mfields[i]], 0, 4)); }
        catch (eC:Error) { logLine("[技能探测] me." + mfields[i] + " 读取失败: " + eC.message); }
    }

    // —— D. 当前武魂与关羽的 activeSkills 技能对象 ——
    try
    {
        var seen:Object = {};
        spProbeActive(gd, box, 10501, "关羽10501", seen);
        if (soulId > 0 && soulId != 10501) spProbeActive(gd, box, soulId, "当前soul" + soulId, seen);
    }
    catch (eD:Error) { logLine("[技能探测] activeSkills失败: " + eD.toString()); }

    // —— E. g_skillList 学习情况 / g_skillAll 结构 ——
    try
    {
        var sl:* = gd["g_skillList"];
        var vals:* = sl ? sl["getValues"]() : null;
        logLine("[技能探测] g_skillList 已学技能数: " + (vals ? vals.length : "null"));
        var ids2:Array = [21660100, 21660200, 21660300, 21660400, 21660500];
        for (i = 0; i < ids2.length; i++)
        {
            var has:Boolean = sl ? Boolean(sl["contains"](ids2[i])) : false;
            var sk:* = sl ? sl["getSkill"](ids2[i]) : null;
            logLine("[技能探测] g_skillList contains(" + ids2[i] + ")=" + has
                + " getSkill=" + (sk ? "ok" : "null"));
        }
    }
    catch (eE:Error) { logLine("[技能探测] g_skillList失败: " + eE.toString()); }

    // —— F. g_soulKeyBox 当前武魂配置（键位/技能关联） ——
    try
    {
        if (soulId > 0)
            logLine("[技能探测] g_soulKeyBox(当前soul=" + soulId + ") activeKeys: "
                + spVal(box["getValue"](soulId), 0, 2));
        else
            logLine("[技能探测] 当前无出战武魂(soul=0)");
    }
    catch (e5:Error) { logLine("[技能探测] g_soulKeyBox失败: " + e5.toString()); }

    // —— G. me 上技能相关字段清单 ——
    try
    {
        var mx:XML = describeType(me);
        var mp:Array = [];
        for each (var mv:XML in mx.variable)
        {
            var mname:String = String(mv.@name).toLowerCase();
            if (mname.indexOf("skill") >= 0 || mname.indexOf("key") >= 0
                || mname.indexOf("soul") >= 0) mp.push(String(mv.@name));
        }
        logLine("[技能探测] me 技能/键位相关字段: " + (mp.length ? mp.join(", ") : "(无)"));
    }
    catch (e6:Error) {}

    // —— I. 深挖：键位绑定存储 + buff 注入入口 ——
    try { spProbeDeep(gd, me, sc); }
    catch (eDeep:Error) { logLine("[技能探测] 深挖失败: " + eDeep.toString()); }
    logLine("[技能探测#" + _skillProbeRuns + "] 完成");

    // —— H. 武圣之境(21660400)释放测试：castSkillFromServer 按对象直接释放 ——
    // 目标：即使当前武魂不是关羽，也把武圣之境 buff 挂到自己身上（验证可行性）
    if (soulId > 0)
    {
        try
        {
            var ws:* = null;
            var wsSrc:String = "";
            try { ws = sl["getSkill"](21660405); wsSrc = "g_skillList(21660405)"; } catch (eW1:Error) {}
            if (!ws)
            {
                try { ws = sl["getSkill"](21660400); wsSrc = "g_skillList(21660400)"; } catch (eW2:Error) {}
            }
            if (!ws)
            {
                try
                {
                    var all2:* = gd["g_skillAll"];
                    ws = all2 ? all2["getSkill"](21660400) : null;
                    wsSrc = "g_skillAll(21660400)";
                }
                catch (eW3:Error) {}
            }
            if (ws)
            {
                // 记录释放前关键属性快照便于对比
                var pre:Array = [];
                var preF:Array = ["HP", "maxHp", "MP", "maxMp", "atk", "speed", "iCurAMP"];
                for (var pi:int = 0; pi < preF.length; pi++)
                {
                    try { pre.push(preF[pi] + "=" + me[preF[pi]]); } catch (eP:Error) {}
                }
                logLine("[技能探测] 释放前 me 属性: " + pre.join("  "));
                var r:* = undefined;
                try { r = sc["castSkillFromServer"](ws); }
                catch (eW4:Error) { r = "异常:" + eW4.message; }
                logLine("[技能探测] castSkillFromServer(" + wsSrc + " id=" + int(ws["id"])
                    + ") 返回: " + r);
                // 3.5 秒后回读 buff 容器与属性
                _buffDumpAt = getTimer() + 3500;
            }
            else
            {
                logLine("[技能探测] 武圣之境技能对象取不到，跳过释放测试");
            }
        }
        catch (eW:Error) { logLine("[技能探测] 释放测试失败: " + eW.toString()); }
    }
}

// 释放测试后回读：me 上的 buff 容器与属性变化
private function spDumpBuffs():void
{
    var gd:* = def("data.GameData");
    var me:* = gd ? gd["me"] : null;
    if (!me) { logLine("[技能探测] buff回读: me=null"); return; }
    var names:Array = ["buffContainer", "buffList", "buffs", "buffBox", "bufferList",
        "addBuffs", "myBuffs"];
    var i:int;
    for (i = 0; i < names.length; i++)
    {
        try
        {
            var v:* = me[names[i]];
            if (v != undefined)
                logLine("[技能探测] me." + names[i] + " = " + spVal(v, 0, 3));
        }
        catch (e1:Error) {}
    }
    // 属性对比
    var stats:Array = ["HP", "hp", "maxHp", "MP", "mp", "maxMp", "atk", "attack", "def",
        "speed", "moveSpeed", "crit", "critRate", "hitRate", "iCurAMP", "iMaxAMP"];
    var got:Array = [];
    for (i = 0; i < stats.length; i++)
    {
        try { got.push(stats[i] + "=" + me[stats[i]]); } catch (e2:Error) {}
    }
    if (got.length) logLine("[技能探测] buff回读 me 属性: " + got.join("  "));
    // 再确认一次键位绑定（释放后可能重建）
    try
    {
        var scCls:* = def("control.player.me.SkillMeActControl");
        var sc:* = scCls ? scCls["getInstance"]() : null;
        if (sc)
        {
            var ids:* = sc["getSkillArrByKeyCode"](73, false);
            logLine("[技能探测] buff回读 I键(73)绑定: " + spIds(ids));
        }
    }
    catch (e3:Error) {}
    logLine("[技能探测] buff回读完成");
}

// dump 某武魂配置的 activeSkills → 技能对象全字段；同 id 只 dump 一次
private function spProbeActive(gd:*, box:*, soulCfgId:int, label:String, seen:Object):void
{
    var cfg:* = null;
    try { cfg = box["getValue"](soulCfgId); } catch (e0:Error) {}
    if (!cfg) { logLine("[技能探测] " + label + " 配置=null"); return; }
    var acts:* = null;
    try { acts = cfg["activeSkills"]; } catch (e1:Error) {}
    logLine("[技能探测] " + label + " activeSkills=" + spIds(acts));
    var sl:* = gd["g_skillList"];
    var all:* = gd["g_skillAll"];
    if (!acts) return;
    for (var i:int = 0; i < acts.length; i++)
    {
        var id:int = int(acts[i]);
        var tag:String = label + "#" + i;
        var sk:* = null;
        try { sk = sl ? sl["getSkill"](id) : null; } catch (e2:Error) {}
        var skAll:* = null;
        try { skAll = all ? all["getSkill"](id) : null; } catch (e3:Error) {}
        if (!seen[String(id)])
        {
            seen[String(id)] = true;
            logLine("[技能探测] 技能 " + tag + " id=" + id
                + " 已学=" + (sk != null) + " 全表=" + (skAll != null)
                + " 字段: " + spDump(sk ? sk : skAll, 0, 3));
        }
        else
        {
            logLine("[技能探测] 技能 " + tag + " id=" + id + " 已学=" + (sk != null) + " (已dump过)");
        }
    }
}

// ===== 深挖：SkillMeActControl 继承链私有字段 / buff 注入入口 / 技能 buff 字段全名 =====
private function spProbeDeep(gd:*, me:*, sc:*):void
{
    // —— I1. SkillMeActControl 继承链每一层的字段（找 getSkillArrByKeyCode 的数据源） ——
    try
    {
        var x:XML = describeType(sc);
        var curName:String = String(x.@name);
        var baseName:String = String(x.@baseType);
        var depth:int = 0;
        while (curName && depth < 8)
        {
            var vars:Array = [];
            var clsDef:* = null;
            try { clsDef = getDefinitionByName(curName); } catch (e0:Error) {}
            if (clsDef)
            {
                var cx:XML = describeType(clsDef);
                var traits:XML = (cx.factory && cx.factory.length()) ? cx.factory[0] : cx;
                for each (var v:XML in traits.variable)
                    vars.push(spShort(String(v.@type)) + " " + String(v.@name));
                for each (var a:XML in traits.accessor)
                    vars.push(spShort(String(a.@type)) + " " + String(a.@name)
                        + "(" + String(a.@access) + ")");
                // 找读键位/加技能相关方法签名
                var msig:Array = [];
                for each (var m:XML in traits.method)
                {
                    var mname:String = String(m.@name).toLowerCase();
                    if (mname.indexOf("key") >= 0 || mname.indexOf("skill") >= 0
                        || mname.indexOf("bind") >= 0 || mname.indexOf("add") >= 0
                        || mname.indexOf("equip") >= 0 || mname.indexOf("set") >= 0)
                    {
                        var ps:Array = [];
                        for each (var p:XML in m.parameter)
                            ps.push(spShort(String(p.@type)) + (String(p.@optional) == "true" ? "?" : ""));
                        msig.push(String(m.@name) + "(" + ps.join(", ") + "):" + spShort(String(m.@returnType)));
                    }
                }
                logLine("[技能探测] 类" + depth + " " + curName + " 字段: " + (vars.length ? vars.join(", ") : "(无)"));
                if (msig.length) logLine("[技能探测] 类" + depth + " 方法: " + msig.join(" | "));
            }
            curName = baseName;
            if (!curName || curName == "Object" || curName.indexOf("::") < 0) break;
            try { baseName = String(describeType(getDefinitionByName(curName)).@baseType); }
            catch (e1:Error) { break; }
            depth++;
        }
    }
    catch (eA:Error) { logLine("[技能探测] 继承链失败: " + eA.toString()); }

    // —— I2. buffContainer 的方法与类名（找 addBuff 入口） ——
    try
    {
        var bc:* = me["buffContainer"];
        if (bc)
        {
            logLine("[技能探测] buffContainer 类: " + spShort(getQualifiedClassName(bc)));
            var bx:XML = describeType(bc);
            var bmeth:Array = [];
            for each (var bm:XML in bx.method)
            {
                var bps:Array = [];
                for each (var bp:XML in bm.parameter)
                    bps.push(spShort(String(bp.@type)) + (String(bp.@optional) == "true" ? "?" : ""));
                bmeth.push(String(bm.@name) + "(" + bps.join(", ") + ")");
            }
            logLine("[技能探测] buffContainer 方法: " + (bmeth.length ? bmeth.join(" | ") : "(无)"));
            var bvars:Array = [];
            for each (var bv:XML in bx.variable) bvars.push(String(bv.@name));
            logLine("[技能探测] buffContainer 字段: " + (bvars.length ? bvars.join(", ") : "(无)"));
        }
    }
    catch (eB:Error) { logLine("[技能探测] buffContainer失败: " + eB.toString()); }

    // —— I3. GameData 上名字含 buff/skill/list/box 的成员（找 buff 总表） ——
    try
    {
        var gx:XML = describeType(gd);
        var gnames:Array = [];
        for each (var gv:XML in gx.variable)
        {
            var gn:String = String(gv.@name).toLowerCase();
            if (gn.indexOf("buff") >= 0 || gn.indexOf("skill") >= 0
                || gn.indexOf("list") >= 0 || gn.indexOf("box") >= 0 || gn.indexOf("all") >= 0)
                gnames.push(String(gv.@name));
        }
        logLine("[技能探测] GameData相关成员: " + (gnames.length ? gnames.join(", ") : "(无)"));
        // 对 buff 相关成员进一步 dump 方法
        for (var gi:int = 0; gi < gnames.length; gi++)
        {
            var gname:String = gnames[gi];
            if (gname.toLowerCase().indexOf("buff") < 0) continue;
            try
            {
                var gobj:* = gd[gname];
                if (!gobj) { logLine("[技能探测] gd." + gname + " = null"); continue; }
                var gxx:XML = describeType(gobj);
                var gmeth:Array = [];
                for each (var gm2:XML in gxx.method) gmeth.push(String(gm2.@name));
                logLine("[技能探测] gd." + gname + "(" + spShort(getQualifiedClassName(gobj))
                    + ") 方法: " + gmeth.join(", "));
            }
            catch (e2:Error) {}
        }
    }
    catch (eC:Error) { logLine("[技能探测] GameData成员失败: " + eC.toString()); }

    // —— I4. 武圣之境技能对象的完整字段名清单（找 buff 关联字段） ——
    try
    {
        var all:* = gd["g_skillAll"];
        var ws:* = all ? all["getSkill"](21660400) : null;
        if (!ws) ws = all ? all["getSkill"](21660405) : null;
        if (ws)
        {
            var sx:XML = describeType(ws);
            var allNames:Array = [];
            var buffNames:Array = [];
            for each (var sv:XML in sx.variable)
            {
                var svn:String = String(sv.@name);
                allNames.push(svn);
                if (svn.toLowerCase().indexOf("buff") >= 0) buffNames.push(svn);
            }
            logLine("[技能探测] 技能字段全名(" + allNames.length + "): " + allNames.join(","));
            logLine("[技能探测] 技能buff相关字段: " + buffNames.join(", "));
            // dump 每个 buff 字段的值
            for (var bi:int = 0; bi < buffNames.length; bi++)
            {
                try { logLine("[技能探测]   skill." + buffNames[bi] + " = " + spVal(ws[buffNames[bi]], 0, 3)); }
                catch (e3:Error) {}
            }
        }
    }
    catch (eD:Error) { logLine("[技能探测] 技能字段失败: " + eD.toString()); }

    // —— I5. me 的全部字段名（找 buff 数组/容器存放处） ——
    try
    {
        var mx:XML = describeType(me);
        var mnames:Array = [];
        for each (var mv:XML in mx.variable) mnames.push(String(mv.@name));
        logLine("[技能探测] me全部字段(" + mnames.length + "): " + mnames.join(","));
    }
    catch (eE:Error) {}
}

private function spShort(t:String):String
{
    var i:int = t.lastIndexOf("::");
    return i >= 0 ? t.substring(i + 2) : t;
}

private function spIds(v:*):String
{
    if (v == null) return "null";
    try
    {
        if (v is Array || ("length" in v))
        {
            var a:Array = [];
            for (var i:int = 0; i < v.length; i++) a.push(String(v[i]));
            return a.length ? a.join(",") : "(空)";
        }
    }
    catch (e:Error) {}
    return String(v);
}

private function spDump(o:*, depth:int, maxDepth:int):String
{
    if (o == null) return "null";
    if (o is String) return "'" + o + "'";
    if (o is Number || o is int || o is uint || o is Boolean) return String(o);
    if (depth >= maxDepth) return "<" + spShort(getQualifiedClassName(o)) + ">";
    var out:String = "";
    try
    {
        if (o is Array)
        {
            var arr:Array = [];
            for (var i:int = 0; i < o.length && i < 20; i++) arr.push(spDump(o[i], depth + 1, maxDepth));
            out = "[" + arr.join(", ") + (o.length > 20 ? ", …共" + o.length : "") + "]";
        }
        else
        {
            var parts:Array = [];
            var count:int = 0;
            for (var k:String in o)
            {
                count++;
                if (count > 30) { parts.push("…"); break; }
                parts.push(k + "=" + spVal(o[k], depth + 1, maxDepth));
            }
            if (!count)
            {
                var x:XML = describeType(o);
                for each (var v:XML in x.variable)
                {
                    count++;
                    if (count > 40) { parts.push("…"); break; }
                    try { parts.push(String(v.@name) + "=" + spVal(o[String(v.@name)], depth + 1, maxDepth)); }
                    catch (e0:Error) { parts.push(String(v.@name) + "=<不可读>"); }
                }
                for each (var a2:XML in x.accessor)
                {
                    if (String(a2.@access) == "writeonly") continue;
                    count++;
                    if (count > 40) { parts.push("…"); break; }
                    try { parts.push(String(a2.@name) + "=" + spVal(o[String(a2.@name)], depth + 1, maxDepth)); }
                    catch (e1:Error) { parts.push(String(a2.@name) + "=<不可读>"); }
                }
            }
            out = "{" + parts.join(", ") + "}";
        }
    }
    catch (err:Error) { out = "<dump失败:" + err.message + ">"; }
    return out;
}

private function spVal(v:*, depth:int, maxDepth:int):String
{
    if (v == null) return "null";
    if (v is String) return "'" + v + "'";
    if (v is Number || v is int || v is uint || v is Boolean) return String(v);
    if (depth >= maxDepth) return "<" + spShort(getQualifiedClassName(v)) + ">";
    return spDump(v, depth, maxDepth);
}
