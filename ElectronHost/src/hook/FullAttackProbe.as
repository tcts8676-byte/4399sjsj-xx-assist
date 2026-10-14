package
{
    import flash.utils.ByteArray;

    // Wire formats from net.protocol.fight.CallbackReceiver. Decode a private
    // copy: malformed/version-mismatched packets must never disrupt the game.
    public final class FullAttackProbe
    {
        public static function decode(source:ByteArray, pid:int):Object
        {
            var b:ByteArray = new ByteArray();
            b.endian = source.endian;
            b.writeBytes(source, source.position, source.bytesAvailable);
            b.position = 0;
            var result:Object = {pid:pid, attacker:b.readInt(), hits:[], misses:[]};
            var count:int;
            if (pid == 36865)
            {
                result.source = b.readInt();
                result.dir = b.readByte();
                result.playerHP = Number(b.readUTF());
                result.playerMP = b.readInt();
                result.allDead = b.readInt();
                result.hitTotal = b.readByte();
                count = readCount(b);
            }
            else if (pid == 36872)
            {
                result.source = b.readShort();
                result.allDead = b.readInt();
                count = readCount(b);
            }
            else throw new Error("Unsupported damage protocol " + pid);
            for (var i:int = 0; i < count; i++)
            {
                var hit:Object = {id:b.readInt(), x:b.readShort(), y:b.readShort(), h:b.readShort()};
                if (pid == 36865)
                {
                    hit.moveX = b.readShort();
                    hit.moveY = b.readShort();
                    hit.moveH = b.readShort();
                }
                hit.damage = b.readInt();
                hit.mpDamage = b.readInt();
                hit.action = b.readByte();
                hit.crit = b.readByte();
                hit.finalHP = Number(b.readUTF());
                hit.finalX = b.readInt();
                hit.finalY = b.readInt();
                if (pid == 36872)
                {
                    hit.extra1 = b.readInt();
                    hit.extra2 = b.readInt();
                }
                if (b.readBoolean()) hit.moveTime = b.readInt();
                if (b.readBoolean()) hit.blockMove = [b.readInt(), b.readInt(), b.readInt()];
                result.hits.push(hit);
            }
            count = readCount(b);
            for (i = 0; i < count; i++) result.misses.push({id:b.readInt(), code:b.readByte()});
            result.trailingBytes = b.bytesAvailable;
            if (b.bytesAvailable != 0) throw new Error("Unexpected trailing bytes: " + b.bytesAvailable);
            return result;
        }

        private static function readCount(b:ByteArray):int
        {
            var count:int = b.readShort();
            if (count < 0 || count > 512) throw new Error("Invalid target count " + count);
            return count;
        }

        public static function widen(target:Array, x:Number, y:Number):Array
        {
            var out:Array = target.concat();
            // Width/height are signed ints in both target records. Cover the
            // attack origin with a small margin; never change live role data.
            out[4] = Math.max(Number(out[4]), Math.ceil(Math.abs(Number(out[1]) - x) * 2 + 64));
            out[5] = Math.max(Number(out[5]), Math.ceil(Math.abs(Number(out[2]) - y) * 2 + 64));
            return out;
        }

        public static function project(target:Array, x:Number, y:Number):Array
        {
            var out:Array = target.concat();
            out[1] = int(x);
            out[2] = int(y);
            return out;
        }

        public static function envelope(source:Object, targets:Array):Object
        {
            var out:Object = {};
            for (var key:String in source) out[key] = source[key];
            if (!targets.length) return out;
            var minX:Number = Number(source.x);
            var maxX:Number = minX;
            var minY:Number = Number(source.y);
            var maxY:Number = minY;
            var minH:Number = Number(source.h);
            var maxH:Number = Math.max(0, minH);
            for each (var t:Array in targets)
            {
                minX = Math.min(minX, Number(t[1])); maxX = Math.max(maxX, Number(t[1]));
                minY = Math.min(minY, Number(t[2])); maxY = Math.max(maxY, Number(t[2]));
                minH = Math.min(minH, Number(t[3])); maxH = Math.max(maxH, Number(t[3]));
            }
            out.x = int(source.dir) < 0 ? Math.ceil(maxX + 64) : Math.floor(minX - 64);
            out.y = Math.ceil(maxY + 64);
            out.h = Math.ceil(maxH + 64);
            out.xRange = Math.max(Number(source.xRange), Math.ceil(maxX - minX + 128));
            out.yRange = Math.max(Math.abs(Number(source.yRange)), Math.ceil(maxY - minY + 128));
            out.zRange = Math.max(Number(source.zRange), Math.ceil(maxH - minH + 128));
            for each (key in ["x", "y", "h", "xRange", "yRange", "zRange"])
                if (!isFinite(Number(out[key])) || Number(out[key]) < -32768 || Number(out[key]) > 32767)
                    throw new Error("Reported geometry exceeds signed-short limit: " + key);
            return out;
        }

        // build.sh deliberately targets SWF 11. Native JSON is gated to SWF 13,
        // even under a newer Flash player; keep diagnostics compatible.
        public static function format(value:*):String
        {
            if (value == null) return "null";
            if (value is String) return quote(String(value));
            if (value is Boolean) return value ? "true" : "false";
            if (value is Number || value is int || value is uint)
                return isFinite(Number(value)) ? String(value) : "null";
            var parts:Array = [];
            if (value is Array)
            {
                for each (var item:* in value) parts.push(format(item));
                return "[" + parts.join(",") + "]";
            }
            for (var key:String in value) parts.push(quote(key) + ":" + format(value[key]));
            return "{" + parts.join(",") + "}";
        }

        private static function quote(value:String):String
        {
            var out:String = "\"";
            for (var i:int = 0; i < value.length; i++)
            {
                var code:int = value.charCodeAt(i);
                if (code == 34 || code == 92) out += "\\" + value.charAt(i);
                else if (code < 32) out += "\\u" + ("0000" + code.toString(16)).substr(-4);
                else out += value.charAt(i);
            }
            return out + "\"";
        }
    }
}
