#!/usr/bin/env bash
# 烛火渲染视觉校对：把 ArkTS 渲染器编译成 JS，在浏览器里渲染出画面。
#
# 用途：在没有模拟器/真机的情况下，先肉眼确认烛火场景（几何、配色、渐变、
# 各状态分支）是否正确，避免把明显的画面错误带到真机阶段才发现。
#
# 用法：
#   ./tools/preview.sh          # 编译 + 起服务（默认 8765 端口），打印访问地址
#   ./tools/preview.sh --check  # 只跑 tsc 类型检查，不起服务
#
# 原理：ArkTS 是 TypeScript 的严格子集，渲染器本身不依赖任何 ArkUI 状态，
# 所以能用 SDK 自带的 tsc 直接编译成浏览器可跑的 ES Module。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ETS="$ROOT/entry/src/main/ets"
WORK="${TMPDIR:-/tmp}/candle-preview"
PORT="${PORT:-8765}"

TSC="$(ls -d /Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/ets/build-tools/ets-loader/bin/ark/build-mac/legacy_api8/node_modules/typescript/bin/tsc 2>/dev/null || true)"
if [ -z "$TSC" ] || [ ! -f "$TSC" ]; then
  echo "找不到 SDK 内置 tsc，请先安装 DevEco Studio。" >&2
  exit 1
fi

rm -rf "$WORK"
mkdir -p "$WORK/src" "$WORK/out"

cp "$ETS/component/CandleRenderer.ets" "$WORK/src/CandleRenderer.ts"
cp "$ETS/component/CandleMath.ets" "$WORK/src/CandleMath.ts"
cp "$ETS/model/CandlePalette.ets" "$WORK/src/CandlePalette.ts"
cp "$ROOT/tools/preview/"*.html "$WORK/"

# 平铺目录后修正导入路径
python3 - "$WORK/src/CandleRenderer.ts" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read().replace("from '../model/CandlePalette'", "from './CandlePalette'")
open(p, 'w').write(s)
PY

node "$TSC" --target es2017 --lib es2017,dom --module es2015 \
  --outDir "$WORK/out" --skipLibCheck \
  "$WORK/src/CandleMath.ts" "$WORK/src/CandlePalette.ts" "$WORK/src/CandleRenderer.ts"

# 浏览器不认无后缀的相对导入，补上 .js
python3 - "$WORK/out" <<'PY'
import glob, os, re, sys
d = sys.argv[1]
for f in glob.glob(os.path.join(d, '*.js')):
    s = open(f).read()
    s2 = re.sub(r"(from\s+'\./[A-Za-z0-9_]+)'", r"\1.js'", s)
    if s2 != s:
        open(f, 'w').write(s2)
PY

echo "✔ 类型检查通过，渲染器已编译到 $WORK/out"

if [ "${1:-}" = "--check" ]; then
  exit 0
fi

cd "$WORK"
python3 -m http.server "$PORT" --bind 127.0.0.1 >/dev/null 2>&1 &
SERVER_PID=$!
trap 'kill $SERVER_PID 2>/dev/null || true' EXIT
echo "▶ 打开 http://127.0.0.1:$PORT/index.html  （场景总览）"
echo "▶ 打开 http://127.0.0.1:$PORT/states.html （状态分支：余烟/渐弱/暂停/燃尽）"
echo "  Ctrl+C 结束。"
wait $SERVER_PID
