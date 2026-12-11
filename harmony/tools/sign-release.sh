#!/bin/bash
# 出已签名的 Release 包（.hap + .app）。
#
# 用法：
#   cd harmony && ./tools/sign-release.sh
#
# 前置条件（AGC 控制台申请的三个文件放到 harmony/signing/ 下）：
#   mykey.p12   私钥库（由 tools/gen-signing.sh 生成）
#   mykey.cer   AGC 下发的证书
#   mykey.p7b   AGC 下发的 Profile（包名必须与 bundleName 完全一致）
#
# 口令只存在 signing/keystore-password.txt。
# 构建期间临时把签名配置写进 build-profile.json5，构建结束（含失败）自动还原，
# 因此口令永远不进版本库。
set -e

HERE="$(cd "$(dirname "$0")/.." && pwd)"
SIGN_DIR="$HERE/signing"
PROFILE_FILE="$HERE/build-profile.json5"
DEVECO_APP="/Applications/DevEco-Studio.app"
SDK_LINK_DIR="$HOME/.harmony-sdk"
SDK_REAL="$DEVECO_APP/Contents/sdk/default"
SDK_VERSION="HarmonyOS-26.0.1"

for f in mykey.p12 mykey.cer mykey.p7b keystore-password.txt; do
  if [ ! -f "$SIGN_DIR/$f" ]; then
    echo "❌ 缺少 $SIGN_DIR/$f"
    echo "   先跑 ./tools/gen-signing.sh 生成密钥库，再到 AGC 申请证书与 Profile。"
    exit 1
  fi
done

STORE_PWD="$(cat "$SIGN_DIR/keystore-password.txt")"

mkdir -p "$SDK_LINK_DIR"
ln -sfn "$SDK_REAL" "$SDK_LINK_DIR/$SDK_VERSION"
export JAVA_HOME="$DEVECO_APP/Contents/jbr/Contents/Home"
export DEVECO_SDK_HOME="$SDK_LINK_DIR"
export PATH="$PATH:$DEVECO_APP/Contents/sdk/default/openharmony/toolchains"

# ---- 临时写入签名配置（失败也会还原）----
BACKUP="$(mktemp)"
cp "$PROFILE_FILE" "$BACKUP"
restore() {
  cp "$BACKUP" "$PROFILE_FILE"
  rm -f "$BACKUP"
}
trap restore EXIT INT TERM

python3 - "$PROFILE_FILE" "$STORE_PWD" <<'PY'
import sys
path, pwd = sys.argv[1], sys.argv[2]
text = open(path, encoding='utf-8').read()
block = '''"signingConfigs": [
    {
      "name": "default",
      "type": "store",
      "material": {
        "storeFile": "./signing/mykey.p12",
        "storePassword": "%s",
        "signAlg": "SHA256withECDSA",
        "profile": "./signing/mykey.p7b",
        "certpath": "./signing/mykey.cer",
        "keyAlias": "enlightenme"
      }
    }
  ]''' % pwd
if '"signingConfigs": []' not in text:
    sys.exit("build-profile.json5 里找不到空的 signingConfigs，请手工检查")
open(path, 'w', encoding='utf-8').write(text.replace('"signingConfigs": []', block))
PY

echo "▶ 构建已签名 Release HAP …"
"$DEVECO_APP/Contents/tools/hvigor/bin/hvigorw" \
  --mode module -p product=default -p module=entry@default -p buildMode=release \
  assembleHap --no-daemon

echo "▶ 构建已签名 Release APP 包 …"
"$DEVECO_APP/Contents/tools/hvigor/bin/hvigorw" \
  --mode project -p product=default -p buildMode=release \
  assembleApp --no-daemon

echo
echo "▶ 产物："
ls -lh "$HERE/entry/build/default/outputs/default/"*.hap 2>/dev/null || true
find "$HERE" -maxdepth 5 -name "*.app" -not -path "*/node_modules/*" -exec ls -lh {} \; 2>/dev/null || true
echo
echo "✅ 完成。build-profile.json5 已还原（口令未入库）。"
