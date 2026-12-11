#!/bin/bash
# 生成上架签名用的本地密钥库（.p12）与证书签名请求（.csr）。
#
# 用法：
#   cd harmony && ./tools/gen-signing.sh
#
# 产物（全部在 harmony/signing/ 下，已被 .gitignore 忽略）：
#   mykey.p12               私钥库，含私钥 —— 绝不提交 git，务必离线备份
#   mykey.csr               证书签名请求，上传到 AGC 换取 .cer
#   keystore-password.txt   密钥库口令
#
# 之后在 AGC 控制台「证书、APP ID 和 Profile」里：
#   1) 新建 APP ID，包名必须与 bundleName 完全一致：com.ord.enlightenme
#   2) 新建证书，上传 mykey.csr → 下载 mykey.cer，放进本目录
#   3) 新建 Profile，选上面的 APP ID + 证书 → 下载 mykey.p7b，放进本目录
# 最后跑 ./tools/sign-release.sh 出 Release 包。
set -e

HERE="$(cd "$(dirname "$0")/.." && pwd)"
SIGN_DIR="$HERE/signing"
JAVA="/Applications/DevEco-Studio.app/Contents/jbr/Contents/Home/bin/java"
SIGN_TOOL="/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/lib/hap-sign-tool.jar"
KEY_ALIAS="enlightenme"
# CSR 的 subject。**建议改成与你在华为开发者联盟实名认证一致的信息**，
# 否则 AGC 签发的证书主体名可能与你的开发者主体对不上。
# 用法：CSR_SUBJECT="C=CN,O=你的组织,OU=你的部门,CN=你的姓名" ./tools/gen-signing.sh
SUBJECT="${CSR_SUBJECT:-C=CN,O=Personal,OU=Personal,CN=ord}"

if [ ! -f "$SIGN_TOOL" ]; then
  echo "❌ 找不到签名工具：$SIGN_TOOL"
  echo "   请确认已安装 DevEco Studio。"
  exit 1
fi

mkdir -p "$SIGN_DIR"

if [ -f "$SIGN_DIR/mykey.p12" ]; then
  echo "⚠️  $SIGN_DIR/mykey.p12 已存在，不覆盖。"
  echo "   如需重新生成，先手动删掉该文件（注意：换密钥后 AGC 侧要重新申请证书）。"
  exit 1
fi

if [ ! -f "$SIGN_DIR/keystore-password.txt" ]; then
  PWD_PLAIN="$(openssl rand -hex 16)"
  printf '%s' "$PWD_PLAIN" > "$SIGN_DIR/keystore-password.txt"
  chmod 600 "$SIGN_DIR/keystore-password.txt"
  echo "▶ 已生成密钥库口令 → signing/keystore-password.txt"
else
  PWD_PLAIN="$(cat "$SIGN_DIR/keystore-password.txt")"
  echo "▶ 复用已有密钥库口令"
fi

echo "▶ 生成密钥库 mykey.p12（ECC / NIST-P-256）…"
"$JAVA" -jar "$SIGN_TOOL" generate-keypair \
  -keyAlias "$KEY_ALIAS" \
  -keyPwd "$PWD_PLAIN" \
  -keyAlg ECC \
  -keySize NIST-P-256 \
  -keystoreFile "$SIGN_DIR/mykey.p12" \
  -keystorePwd "$PWD_PLAIN" 2>&1 | tail -3

echo "▶ 生成证书签名请求 mykey.csr …"
"$JAVA" -jar "$SIGN_TOOL" generate-csr \
  -keyAlias "$KEY_ALIAS" \
  -keyPwd "$PWD_PLAIN" \
  -subject "$SUBJECT" \
  -signAlg SHA256withECDSA \
  -keystoreFile "$SIGN_DIR/mykey.p12" \
  -keystorePwd "$PWD_PLAIN" \
  -outFile "$SIGN_DIR/mykey.csr" 2>&1 | tail -3

echo
echo "✅ 完成。产物："
ls -l "$SIGN_DIR"
echo
echo "下一步（需要你的华为开发者账号，我做不了）："
echo "  1. AGC 控制台 → 证书、APP ID 和 Profile → 新建 APP ID"
echo "     包名必须逐字为 com.ord.enlightenme（多一个字符都装不上）"
echo "  2. 新建证书：上传 signing/mykey.csr → 下载 mykey.cer，放到 signing/ 下"
echo "     注意：AGC 下发的 .cer 是**证书链**（叶证书+子CA+根CA），不要自己拆成单张"
echo "  3. 新建 Profile：选上面的 APP ID + 证书 → 下载 mykey.p7b，放到 signing/ 下"
echo "  4. cd harmony && ./tools/sign-release.sh   ← 出已签名的 Release .hap + .app"
echo
echo "当前 CSR 的 subject：$SUBJECT"
if [ "$SUBJECT" = "C=CN,O=Personal,OU=Personal,CN=ord" ]; then
  echo "  ⚠️ 这是占位 subject。若 AGC 对证书主体名有要求，"
  echo "     请删掉 mykey.p12 与 mykey.csr，用 CSR_SUBJECT 环境变量带上你的真实信息重新生成。"
fi
echo
echo "⚠️  请把整个 signing/ 目录（含 mykey.p12 与 keystore-password.txt）离线备份一份。"
echo "    私钥一旦丢失，后续版本更新无法用同一证书签名。"
