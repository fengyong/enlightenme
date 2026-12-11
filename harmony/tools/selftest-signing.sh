#!/bin/bash
# 自签链路自测：证明 tools/sign-release.sh 真的能出「已签名」的包。
#
# 用法：
#   cd harmony && ./tools/selftest-signing.sh
#
# 做法：用官方 hap-sign-tool 自建一条完整链路
#   根 CA → 应用签名 CA → 应用证书(.cer)     （hap-sign-tool generate-ca / generate-app-cert）
#   根 CA → Profile 签名 CA → Profile 证书    （hap-sign-tool generate-profile-cert）
#   应用证书 + Profile JSON → mykey.p7b        （hap-sign-tool sign-profile）
# 然后用 SIGN_DIR 指向这个临时目录跑 sign-release.sh，最后核对
# build-profile.json5 被自动还原（git diff 为空）。
#
# ⚠️ 自签证书只能用于本地验证打包链路，**不能**用于应用市场提审。
#    真正上架必须用 AGC 控制台下发的 mykey.cer + mykey.p7b。
set -e
set -o pipefail

HERE="$(cd "$(dirname "$0")/.." && pwd)"
# 自签材料放在 harmony/signing/.selftest/ 下（harmony/signing/ 已被 gitignore）
DIR="${SELFTEST_DIR:-$HERE/signing/.selftest}"
JAVA="/Applications/DevEco-Studio.app/Contents/jbr/Contents/Home/bin/java"
SIGN_TOOL="/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/lib/hap-sign-tool.jar"
TEMPLATE="/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/lib/UnsgnedReleasedProfileTemplate.json"
P12="$DIR/selftest.p12"
# hvigor 的硬要求：口令长度 ≥32 且必须是偶数
PWD_PLAIN="selftest-signing-local-only-0000000000000000"

ROOT_CA_SUBJ="C=CN,O=SelfTest,OU=SelfTest,CN=Root CA"
APP_CA_SUBJ="C=CN,O=SelfTest,OU=SelfTest,CN=Application Release Signature Service CA"
PROF_CA_SUBJ="C=CN,O=SelfTest,OU=SelfTest,CN=Provision Profile Release Signature Service CA"
APP_SUBJ="C=CN,O=SelfTest,OU=SelfTest,CN=EnlightenMe Release"
PROF_SUBJ="C=CN,O=SelfTest,OU=SelfTest,CN=Provision Profile Release"

rm -rf "$DIR"
mkdir -p "$DIR"

echo "▶ 生成 5 个密钥别名 …"
gen_key() { # alias alg size
  "$JAVA" -jar "$SIGN_TOOL" generate-keypair -keyAlias "$1" -keyPwd "$PWD_PLAIN" \
    -keyAlg "$2" -keySize "$3" -keystoreFile "$P12" -keystorePwd "$PWD_PLAIN" 2>&1 | tail -1
}
gen_key oh-root-ca-key-v1            RSA 2048
gen_key oh-app-sign-srv-ca-key-v1    RSA 2048
gen_key oh-profile-sign-srv-ca-key-v1 RSA 2048
gen_key oh-app1-key-v1               ECC NIST-P-256
gen_key oh-profile-key-v1            ECC NIST-P-256

echo "▶ 生成根 CA …"
"$JAVA" -jar "$SIGN_TOOL" generate-ca -keyAlias oh-root-ca-key-v1 -keyPwd "$PWD_PLAIN" -keyAlg RSA -keySize 2048 \
  -subject "$ROOT_CA_SUBJ" -validity 3650 -signAlg SHA256withRSA \
  -keystoreFile "$P12" -keystorePwd "$PWD_PLAIN" -outFile "$DIR/root-ca.cer" 2>&1 | tail -1

echo "▶ 生成应用签名 CA 与应用证书 …"
"$JAVA" -jar "$SIGN_TOOL" generate-ca -keyAlias oh-app-sign-srv-ca-key-v1 -keyPwd "$PWD_PLAIN" -keyAlg RSA -keySize 2048 \
  -issuer "$ROOT_CA_SUBJ" -issuerKeyAlias oh-root-ca-key-v1 -issuerKeyPwd "$PWD_PLAIN" \
  -subject "$APP_CA_SUBJ" -validity 3650 -signAlg SHA256withRSA \
  -keystoreFile "$P12" -keystorePwd "$PWD_PLAIN" \
  -issuerKeystoreFile "$P12" -issuerKeystorePwd "$PWD_PLAIN" -outFile "$DIR/sub-app-ca.cer" 2>&1 | tail -1

"$JAVA" -jar "$SIGN_TOOL" generate-app-cert -keyAlias oh-app1-key-v1 -keyPwd "$PWD_PLAIN" \
  -issuer "$APP_CA_SUBJ" -issuerKeyAlias oh-app-sign-srv-ca-key-v1 -issuerKeyPwd "$PWD_PLAIN" \
  -subject "$APP_SUBJ" -validity 1095 -signAlg SHA256withECDSA \
  -keystoreFile "$P12" -keystorePwd "$PWD_PLAIN" \
  -issuerKeystoreFile "$P12" -issuerKeystorePwd "$PWD_PLAIN" \
  -rootCaCertFile "$DIR/root-ca.cer" -subCaCertFile "$DIR/sub-app-ca.cer" \
  -outForm certChain -outFile "$DIR/app-release.cer" 2>&1 | tail -1

echo "▶ 生成 Profile 签名 CA 与 Profile 证书 …"
"$JAVA" -jar "$SIGN_TOOL" generate-ca -keyAlias oh-profile-sign-srv-ca-key-v1 -keyPwd "$PWD_PLAIN" -keyAlg RSA -keySize 2048 \
  -issuer "$ROOT_CA_SUBJ" -issuerKeyAlias oh-root-ca-key-v1 -issuerKeyPwd "$PWD_PLAIN" \
  -subject "$PROF_CA_SUBJ" -validity 3650 -signAlg SHA256withRSA \
  -keystoreFile "$P12" -keystorePwd "$PWD_PLAIN" \
  -issuerKeystoreFile "$P12" -issuerKeystorePwd "$PWD_PLAIN" -outFile "$DIR/sub-profile-ca.cer" 2>&1 | tail -1

"$JAVA" -jar "$SIGN_TOOL" generate-profile-cert -keyAlias oh-profile-key-v1 -keyPwd "$PWD_PLAIN" \
  -issuer "$PROF_CA_SUBJ" -issuerKeyAlias oh-profile-sign-srv-ca-key-v1 -issuerKeyPwd "$PWD_PLAIN" \
  -subject "$PROF_SUBJ" -validity 365 -signAlg SHA256withECDSA \
  -keystoreFile "$P12" -keystorePwd "$PWD_PLAIN" \
  -issuerKeystoreFile "$P12" -issuerKeystorePwd "$PWD_PLAIN" \
  -rootCaCertFile "$DIR/root-ca.cer" -subCaCertFile "$DIR/sub-profile-ca.cer" \
  -outForm certChain -outFile "$DIR/profile-release.cer" 2>&1 | tail -1

echo "▶ 生成 Provision Profile JSON …"
python3 - "$TEMPLATE" "$DIR/app-release.cer" "$DIR/profile.json" <<'PY'
import json, re, sys, time, uuid
template, cert_chain, out = sys.argv[1], sys.argv[2], sys.argv[3]
pem = open(cert_chain, encoding='utf-8').read()
# 证书链是「叶证书 → 子 CA → 根 CA」三段拼接，Profile 里要的是叶证书（应用证书本身）。
leaf = re.search(r"-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----\s*", pem, re.S).group(0)
data = json.load(open(template, encoding='utf-8'))
now = int(time.time())
data['uuid'] = str(uuid.uuid4())
data['validity'] = {'not-before': now - 3600, 'not-after': now + 3 * 365 * 86400}
data['bundle-info']['developer-id'] = 'selftest'
data['bundle-info']['bundle-name'] = 'com.ord.enlightenme'
data['bundle-info']['apl'] = 'normal'
data['bundle-info']['app-feature'] = 'hos_normal_app'
data['bundle-info']['distribution-certificate'] = leaf
json.dump(data, open(out, 'w', encoding='utf-8'), indent=2, ensure_ascii=False)
print('bundle-name =', data['bundle-info']['bundle-name'])
PY

echo "▶ 签出 mykey.p7b …"
"$JAVA" -jar "$SIGN_TOOL" sign-profile -mode localSign -keyAlias oh-profile-key-v1 -keyPwd "$PWD_PLAIN" \
  -profileCertFile "$DIR/profile-release.cer" -inFile "$DIR/profile.json" \
  -signAlg SHA256withECDSA -keystoreFile "$P12" -keystorePwd "$PWD_PLAIN" \
  -outFile "$DIR/mykey.p7b" 2>&1 | tail -1

# hvigor/hap-sign-tool 要的是**证书链**（叶证书 + 子 CA + 根 CA），
# 只给单张叶证书会报「Profile cert must a cert chain」
cp "$DIR/app-release.cer" "$DIR/mykey.cer"
cp "$P12" "$DIR/mykey.p12"
printf '%s' "$PWD_PLAIN" > "$DIR/keystore-password.txt"

echo "▶ 跑 sign-release.sh（SIGN_DIR 指向临时目录）…"
cd "$HERE"
SIGN_DIR="$DIR" KEY_ALIAS="oh-app1-key-v1" ./tools/sign-release.sh

echo
echo "▶ 核对 build-profile.json5 是否已还原 …"
cd "$HERE/.."
if git diff --quiet -- harmony/build-profile.json5; then
  echo "✅ build-profile.json5 未被改动（口令没进版本库）"
else
  echo "❌ build-profile.json5 仍有改动："
  git diff -- harmony/build-profile.json5
  exit 1
fi

echo
echo "✅ 自签链路自测通过。产物在 $DIR/"
echo "   注意：自签包仅供本地验证，**提审必须换成 AGC 下发的 .cer / .p7b**。"
