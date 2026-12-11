# 任务 12 · 合规打磨与出包

**依赖**：全部 ｜ **产出**：整体合规修正 + 《上架自检对照表》

## A. 对照官方规则逐条修

### A1. 权限与隐私（对应 `docs/feasibility.md` 第二节）

- [ ] `module.json5` 只有 MICROPHONE + ACCELEROMETER，且都有 `reason` + `usedScene`
- [ ] 首启先弹隐私弹窗；同意前不申请任何权限
- [ ] 应用内隐私政策内容与开发者中心提交的 URL 内容一致（主体名、应用名、权限项）
- [ ] 隐私政策里如实描述：麦克风（音量感知 + 录音）、加速度计（翻面判断）、照片/视频（仅本地）、**不收集不联网**

### A2. 应用信息合规

- [ ] 全仓与截图里**不出现** `iOS` / `iPhone` / `App Store` / `安卓` 等字样
- [ ] 文案里没有「最」「第一」「国家级」等广告法禁用词
- [ ] 应用名「声波蜡烛」不与软著/证书名称冲突（三处一致）
- [ ] 所有文字对比度达标（正文 ≥ 4.5:1，标题/图标 ≥ 3:1）
- [ ] 底部按钮避开系统导航条

### A3. UX 与稳定性

- [ ] 深色模式下显示正常（页面本身全深色）
- [ ] 冷启动到首页 ≤ 2 秒（首屏不做重活）
- [ ] 无「开发中」「敬请期待」占位内容
- [ ] 后台切换回来状态正常（倒计时按时间戳重算，不要靠累加）
- [ ] 退出页面时定时器/传感器/播放器都已清理

### A4. 打包与签名

- [ ] DevEco Studio 切到 **Release** 构建
- [ ] 产出可上传的 `.app` 包

> ⚠️ **签名不需要真机**：IDE 的「自动签名」需要连接设备才能生成 Profile，但**手动签名**完全不需要设备。
> 本机没有真机，走下面的手动流程：
>
> 🚨 **本节的 `signingConfigs` 片段已被实测推翻（2026-12-12），别照抄。**
> 正确做法见 `harmony/docs/appgallery-checklist.md` 第六节：DevEco 26.0 的 hvigor 要求
> 口令是 IDE 加密过的十六进制串 + 私有 `material` 目录，命令行走不通；
> 本仓库改用官方 `hap-sign-tool` 直接签（`harmony/tools/sign-release.sh`），已端到端验证。
> 原片段的两处错：`"type": "store"` 应为 `"HarmonyOS"`；`material` 里必须补 `keyPassword`。

**第 1 步 · 本地生成密钥库与 CSR**

```bash
cd /Users/ola/github-fengyong/enlightenme/harmony
# 用 IDE 自带工具生成 .p12（私钥）与 .csr
"/Applications/DevEco-Studio.app/Contents/tools/hap-sign-tool" --help
# 或在 IDE 里：Build > Generate Key and CSR
#   Key Store File: harmony/signing/mykey.p12   ← 含私钥，**不要提交 git**
#   CSR File:       harmony/signing/mykey.csr
```

**第 2 步 · 在 AGC 申请证书与 Profile**

1. AGC 控制台 →「证书、APP ID 和 Profile」
2. 新建 **APP ID**：包名 `com.ord.enlightenme`
3. 新建 **证书**：上传上一步的 `.csr` → 下载 `.cer`
4. 新建 **Profile**：选择上面的 APP ID + 证书 → 下载 `.p7b`
   - Profile 里的包名必须与 `bundleName` 完全一致，否则安装报签名校验失败

**第 3 步 · 配置签名**

在 `harmony/build-profile.json5` 的 `signingConfigs` 里配置：

```json5
"signingConfigs": [
  {
    "name": "default",
    "type": "store",
    "material": {
      "storeFile": "./signing/mykey.p12",
      "storePassword": "********",
      "signAlg": "SHA256withECDSA",
      "profile": "./signing/mykey.p7b",
      "certpath": "./signing/mykey.cer",
      "keyAlias": "mykey"
    }
  }
]
```

**第 4 步 · 确认密钥文件不进仓库**

`.gitignore` 已忽略 `*.p12` / `*.cer` / `*.p7b` / `*.csr`。提交前用 `git status` 再确认一次——**私钥泄露是不可逆事故**。

**第 5 步 · 出包**

```bash
./hvigorw --mode module -p product=default -p module=entry@default assembleHap --no-daemon
# 需要 .app 时用 assembleApp
```

产物：`entry/build/default/outputs/default/entry-default-signed.hap`（**signed**，不再是 unsigned）。

## B. 输出《上架自检对照表》

新建 `harmony/docs/appgallery-checklist.md`，按下面表格逐条填写（结论 + 证据）：

| 项 | 结论 | 证据/说明 |
|---|---|---|
| 开发者实名认证 | ✅/❌ | |
| 版权证明（软著/电子版权） | ✅/❌ | 证书名称是否与「声波蜡烛」一致 |
| APP 备案 | ✅/❌/不适用 | 单机应用 → 开发者中心勾选「单机应用」 |
| 首启隐私弹窗 | ✅/❌ | 截图 |
| 权限声明最小化 | ✅/❌ | 列出实际声明的权限 |
| 隐私政策一致性 | ✅/❌ | URL 与 App 内内容 |
| 应用名称/图标一致 | ✅/❌ | 最近任务列表截图 |
| 分类与标签 | ✅/❌ | 选择「生活」或「工具」类，避开「效率-计时」 |
| 截图 ≥3 张 | ✅/❌ | 1080p 以上，无其它平台水印 |
| 内容分级 | ✅/❌ | 4+ |
| 审核备注 | ✅/❌ | 写清「点燃蜡烛即可看到主功能；历史记录需先完成一次燃烧」 |
| 功能完整性 | ✅/❌ | 点燃/暂停/熄灭/翻面/打卡/回放 逐项截图 |

## C. 审核备注模板（填到开发者中心「应用审核信息-备注」）

```
本 App 无账号、无登录、无内购、无网络请求，不收集任何个人信息。

• 麦克风：感知环境音量驱动烛火动画，并在燃烧期间录制原声；录音只写入本机沙盒。
• 加速度计：判断设备是否翻面朝下，以自动暂停燃烧（用户拒绝授权时该功能自动关闭，其余功能不受影响）。
• 相机：仅在用户主动点击「打卡」时调用系统相机拍照或录像，媒体保存在系统相册与应用内记录中。

演示方式：启动后点击「点燃蜡烛」即可看到全部主功能；「回放记录」需先完成一次燃烧后才会出现。
```

## D. 自检

```bash
cd harmony
grep -rnE "iOS|iPhone|App Store|Android|安卓" entry/src/main/ets || echo "OK 无平台名"
grep -rn "国家级\|最佳\|第一" entry/src/main/ets || echo "OK 无极限词"
grep -n "ohos.permission" entry/src/main/module.json5
grep -rnE "\bany\b|as any" entry/src/main/ets || echo "OK 无 any"
grep -rnE "https?://" entry/src/main/ets | grep -v "privacy-policy" || echo "OK 仅隐私政策外链"
```

## E. L1 / L2

- L1：Release 构建成功，产出已签名 `.app`
- L2：全新安装一台设备，完整走一遍「点燃 → 声音驱动 → 翻面暂停 → 燃尽打卡 → 历史回放 → 删除记录」，录屏留存

---

## 可粘贴给执行模型的提示词

```
你是一个只会用 ArkTS/ArkUI 写 HarmonyOS 应用的开发助手。请执行「任务 12 · 合规打磨与出包」。

必读：
- harmony/docs/feasibility.md（第二节是本次要逐条对照的门槛）
- harmony/docs/ACCEPTANCE.md（全局静态检查清单）
- harmony/docs/tasks/12-compliance-polish.md

硬约束：
1. 本任务主要是「修」而不是「加」：只做合规修正与文案调整，不新增功能。
2. 文案必须去掉所有其它平台名称与广告法极限词。
3. 文字对比度：正文不低于 rgba(255,255,255,0.75)，标题不低于 0.85。
4. 后台回来后倒计时要按时间戳重算，不能靠定时器累加。
5. 所有定时器/传感器/播放器必须在页面销毁时清理。
6. 禁止 any / as any。

完成后输出：
- 逐条修改清单（文件:行号 → 改了什么 → 为什么）
- 《上架自检对照表》的完整内容（写入 harmony/docs/appgallery-checklist.md）
- Release 构建输出
- 自检命令输出
- 仍需人工完成的事项（如实名认证、软著、签名证书、截图）
```
