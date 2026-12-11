#!/bin/bash
# 出已签名的 Release 包（.hap + .app）。
#
# 用法：
#   cd harmony && ./tools/sign-release.sh
#
# 需要放在 harmony/signing/ 下（已被 .gitignore 忽略，私钥与口令永不入库）：
#   mykey.p12               私钥库（tools/gen-signing.sh 生成）
#   mykey.cer               AGC 下发的应用证书 —— **必须是证书链**（叶证书+子CA+根CA）；
#                           只放单张叶证书会报「Profile cert must a cert chain」
#   mykey.p7b               AGC 下发的 Provision Profile（包名必须与 bundleName 完全一致）
#   keystore-password.txt   密钥库口令
#
# 为什么不用 hvigor 的 signingConfigs：
#   DevEco 26.0 的 hvigor 把 build-profile.json5 里的 storePassword 当作
#   「IDE 加密过的十六进制串」，要用 DevEco 私有的 material/{fd,ac,ce} 目录解密；
#   命令行拿不到那个 material 目录，走不通（实测报 ENOENT: .../material）。
#   所以这里直接用官方 hap-sign-tool 签，明文口令即可：
#     hvigorw assembleHap（未签名 Release HAP）
#       → hap-sign-tool sign-app
#       → 把签好的 HAP 换回 .app 包里
set -e
set -o pipefail

HERE="$(cd "$(dirname "$0")/.." && pwd)"
# 签名材料目录。默认 harmony/signing/；自签链路自测时用 SIGN_DIR 指向临时目录。
SIGN_DIR="${SIGN_DIR:-$HERE/signing}"
# 密钥库里的别名。
KEY_ALIAS="${KEY_ALIAS:-enlightenme}"
DEVECO_APP="/Applications/DevEco-Studio.app"
SDK_LINK_DIR="$HOME/.harmony-sdk"
SDK_REAL="$DEVECO_APP/Contents/sdk/default"
SDK_VERSION="HarmonyOS-26.0.1"
JAVA="$DEVECO_APP/Contents/jbr/Contents/Home/bin/java"
SIGN_TOOL="$SDK_REAL/openharmony/toolchains/lib/hap-sign-tool.jar"
OUT_DIR="$HERE/entry/build/default/outputs/default"
APP_DIR="$HERE/build/outputs/default"

for f in mykey.p12 mykey.cer mykey.p7b keystore-password.txt; do
  if [ ! -f "$SIGN_DIR/$f" ]; then
    echo "❌ 缺少 $SIGN_DIR/$f"
    echo "   先跑 ./tools/gen-signing.sh 生成密钥库，再到 AGC 申请证书与 Profile。"
    exit 1
  fi
done
if [ ! -f "$SIGN_TOOL" ]; then
  echo "❌ 找不到签名工具：$SIGN_TOOL"
  exit 1
fi

STORE_PWD="$(cat "$SIGN_DIR/keystore-password.txt")"
if [ "${#STORE_PWD}" -lt 8 ]; then
  echo "❌ 密钥库口令太短（${#STORE_PWD} 字符）。"
  exit 1
fi

# hap-sign-tool 要求证书**链**（叶证书 + 子 CA + 根 CA），单张叶证书会报
# 「Profile cert must a cert chain」。AGC 下发的 .cer 应当已经是链，这里先查一遍。
CERT_COUNT="$(grep -c 'BEGIN CERTIFICATE' "$SIGN_DIR/mykey.cer" 2>/dev/null || echo 0)"
if [ "$CERT_COUNT" -lt 2 ]; then
  echo "❌ $SIGN_DIR/mykey.cer 里只有 $CERT_COUNT 张证书。"
  echo "   hap-sign-tool 要求**证书链**（叶证书 + 子 CA + 根 CA），单张叶证书签不了。"
  echo "   AGC 下发的 .cer 正常就是链；请确认下载的是完整证书而不是单独一张。"
  exit 1
fi
echo "▶ 证书链含 $CERT_COUNT 张证书"

mkdir -p "$SDK_LINK_DIR"
ln -sfn "$SDK_REAL" "$SDK_LINK_DIR/$SDK_VERSION"
export JAVA_HOME="$DEVECO_APP/Contents/jbr/Contents/Home"
export DEVECO_SDK_HOME="$SDK_LINK_DIR"
export PATH="$PATH:$DEVECO_APP/Contents/sdk/default/openharmony/toolchains"

cd "$HERE"

echo "▶ 1/4 构建未签名 Release HAP …"
"$DEVECO_APP/Contents/tools/hvigor/bin/hvigorw" \
  --mode module -p product=default -p module=entry@default -p buildMode=release \
  assembleHap --no-daemon

echo "▶ 2/4 构建未签名 APP 包 …"
"$DEVECO_APP/Contents/tools/hvigor/bin/hvigorw" \
  --mode project -p product=default -p buildMode=release \
  assembleApp --no-daemon

echo "▶ 3/4 签名 HAP …"
UNSIGNED_HAP="$OUT_DIR/entry-default-unsigned.hap"
SIGNED_HAP="$OUT_DIR/entry-default-signed.hap"
if [ ! -f "$UNSIGNED_HAP" ]; then
  echo "❌ 没找到 $UNSIGNED_HAP"
  exit 1
fi
# 最低兼容 API 版本从包里读，避免手写常量
COMPAT_VERSION="$(python3 - "$UNSIGNED_HAP" <<'PY'
import json, sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
    data = json.loads(z.read('module.json'))
version = int(data['app']['minAPIVersion']) // 100000
print(version if version > 0 else 12)
PY
)"
echo "   最低兼容 API 版本：$COMPAT_VERSION"

"$JAVA" -jar "$SIGN_TOOL" sign-app \
  -mode localSign \
  -keyAlias "$KEY_ALIAS" \
  -keystoreFile "$SIGN_DIR/mykey.p12" \
  -keystorePwd "$STORE_PWD" \
  -keyPwd "$STORE_PWD" \
  -appCertFile "$SIGN_DIR/mykey.cer" \
  -profileFile "$SIGN_DIR/mykey.p7b" \
  -signAlg SHA256withECDSA \
  -inFile "$UNSIGNED_HAP" \
  -outFile "$SIGNED_HAP" \
  -compatibleVersion "$COMPAT_VERSION" \
  -signCode 1

echo "▶ 4/4 把签好的 HAP 换进 APP 包 …"
python3 - "$APP_DIR" "$SIGNED_HAP" <<'PY'
import os, sys, zipfile
app_dir, signed_hap = sys.argv[1], sys.argv[2]
src = None
for name in sorted(os.listdir(app_dir)):
    if name.endswith('-unsigned.app'):
        src = os.path.join(app_dir, name)
        break
if src is None:
    sys.exit(f'在 {app_dir} 里找不到 *-unsigned.app')
dst = src.replace('-unsigned.app', '-signed.app')
with zipfile.ZipFile(src) as zin, zipfile.ZipFile(dst, 'w', zipfile.ZIP_DEFLATED) as zout:
    for item in zin.infolist():
        if item.filename.endswith('.hap'):
            zout.write(signed_hap, item.filename)
        else:
            zout.writestr(item, zin.read(item.filename))
print('已生成', dst)
PY

echo
echo "✅ 产物："
ls -lh "$SIGNED_HAP" 2>/dev/null
ls -lh "$APP_DIR"/*.app 2>/dev/null
echo
echo "   上传应用市场用 *-signed.app；本地安装用 *-signed.hap。"
