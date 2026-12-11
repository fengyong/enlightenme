#!/bin/bash
# 鸿蒙版一键构建脚本（验收方与执行模型共用同一条命令）
#
# 用法：
#   cd harmony && ./tools/build.sh
#
# 说明：
#   DEVECO_SDK_HOME 必须指向一个「内含版本命名子目录」的路径。
#   DevEco 内置 SDK 的实际结构是扁平的（sdk/default/openharmony、sdk/default/hms），
#   而 hvigor 期望 <SDK_HOME>/HarmonyOS-<版本>/... ，因此这里用软链接补一层。
set -e

DEVECO_APP="/Applications/DevEco-Studio.app"
SDK_LINK_DIR="$HOME/.harmony-sdk"
SDK_REAL="$DEVECO_APP/Contents/sdk/default"
SDK_VERSION="HarmonyOS-26.0.1"

if [ ! -d "$SDK_REAL" ]; then
  echo "❌ 找不到 DevEco SDK：$SDK_REAL"
  echo "   请先安装 DevEco Studio（ARM 版）"
  exit 1
fi

mkdir -p "$SDK_LINK_DIR"
ln -sfn "$SDK_REAL" "$SDK_LINK_DIR/$SDK_VERSION"

export JAVA_HOME="$DEVECO_APP/Contents/jbr/Contents/Home"
export DEVECO_SDK_HOME="$SDK_LINK_DIR"
export PATH="$PATH:$DEVECO_APP/Contents/sdk/default/openharmony/toolchains"

cd "$(dirname "$0")/.."

# 增量编译会跳过未改动的文件，可能掩盖旧文件里的编译错误。
# 改动面比较大或怀疑有陈旧错误时，用 ./tools/build.sh --clean 做一次全量编译。
if [ "$1" = "--clean" ]; then
  shift
  echo "▶ 清理构建产物 …"
  rm -rf entry/build .hvigor build
fi

echo "▶ 类型检查（tsc，比 ArkTS 编译器更严，能抓出返回值类型写错这类问题）…"
./tools/preview.sh --check >/dev/null
echo "  ✔ 通过"

echo "▶ 构建 entry HAP …"
"$DEVECO_APP/Contents/tools/hvigor/bin/hvigorw" \
  --mode module -p product=default -p module=entry@default \
  assembleHap --no-daemon "$@"

echo
echo "▶ 产物："
ls -lh entry/build/default/outputs/default/*.hap 2>/dev/null || echo "  （未找到 hap，请检查上方日志）"
