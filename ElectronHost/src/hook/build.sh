#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

MXMLC="${MXMLC:-$HOME/SDKs/flex416/bin/mxmlc}"
PLAYERGLOBAL="${PLAYERGLOBAL:-$HOME/SDKs/playerglobal32_0.swc}"

if [ ! -f "$MXMLC" ]; then
  echo "mxmlc not found: $MXMLC" >&2
  echo "安装 Apache Flex SDK 后设置 MXMLC=/path/to/mxmlc" >&2
  exit 1
fi
if [ ! -f "$PLAYERGLOBAL" ]; then
  echo "playerglobal not found: $PLAYERGLOBAL" >&2
  echo "下载 https://fpdownload.macromedia.com/get/flashplayer/updaters/32/playerglobal32_0.swc 后设置 PLAYERGLOBAL=" >&2
  exit 1
fi

mkdir -p dist
"$MXMLC" \
  -load-config= \
  -o dist/hook.swf \
  -swf-version=11 \
  -external-library-path+="$PLAYERGLOBAL" \
  -debug=false \
  -optimize=true \
  Hook.as

echo "built: $(pwd)/dist/hook.swf ($(wc -c < dist/hook.swf | tr -d ' ') bytes)"
