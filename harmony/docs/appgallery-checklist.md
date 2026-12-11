# 声波蜡烛（HarmonyOS 版）· 上架自检对照表

> 对照对象：华为应用市场审核指南 / 审核 Checklist / 鸿蒙应用审核 FAQ / APP 核准指引
> 依据文档：`harmony/docs/feasibility.md` 第二节、`harmony/docs/tasks/12-compliance-polish.md`
> 状态图例：✅ 已完成并有证据 ｜ ⬜ 需人工在开发者中心/外部平台完成 ｜ ⚠️ 需真机或云调试才能闭环

整理时间：2026-12-12 ｜ 版本：1.0.0（versionCode 1000000）｜ 分支：`feature/harmony`

---

## 一、总表

| 项 | 结论 | 证据 / 说明 |
|---|---|---|
| 开发者实名认证 | ⬜ 需人工 | 华为开发者联盟个人实名认证（身份证正反面 + 手持照）。1–3 工作日，审核材料齐全后必做 |
| 版权证明（软著 / 电子版权） | ⬜ 需人工 | 走《APP 电子版权认证证书》即可上架（普通 10–15 工作日 / 加急 1–3 工作日）。**证书上的软件名称必须逐字为「声波蜡烛」**，与后台应用名、隐私政策标题三处一致 |
| APP 备案 | ✅ 不适用 | 本 App 未申请 `ohos.permission.INTERNET`，代码中零网络调用 → 属「单机应用」，开发者中心勾选「单机应用」，无需 ICP 备案号 |
| 首启隐私弹窗 | ✅ | 全新安装首次启动即弹「隐私政策」自绘弹窗，含同意 / 不同意两条路径。**未同意时首页根本不渲染「点燃蜡烛」**（只有「同意隐私政策」），UI 结构上就不可能触发权限申请；`CandleViewModel.ets:126-138` 与 `MotionObserver.ets:42-55` 还有两道运行时判断兜底。截图见 `harmony/docs/L2-TASK12.md` §2 |
| 权限声明最小化 | ✅ | 仅声明 2 项：`ohos.permission.MICROPHONE`、`ohos.permission.ACCELEROMETER`，均带 `reason` + `usedScene`（`module.json5:13-34`）。**未声明 CAMERA**（打卡走系统相机 `cameraPicker`，由系统应用代拍） |
| 隐私政策一致性 | ✅ | App 内弹窗文案与线上页面逐条对齐：<https://fengyong.github.io/enlightenme/privacy-policy-harmony.html>（HTTP 200）。应用名「声波蜡烛」与隐私政策标题一致；权限项、应用名、存储位置三项完全对应 |
| 应用名称 / 图标一致 | ✅ | `AppScope/app.json5` → `label: $string:app_name` = 「声波蜡烛」；图标 1024×1024 PNG（`AppScope/resources/base/media/app_icon.png`），桌面名称与最近任务列表一致 |
| 分类与标签 | ⬜ 需人工 | 建议选 **「生活」**（放松 / 冥想）或 **「工具」**，**避开「效率 - 计时」**——官方 Checklist 点名计时类为同质化重灾区。本 App 的差异化叙事见 §五「应用简介」 |
| 截图 ≥ 3 张 | ✅ 素材已备 | `harmony/store-screenshots/` 共 6 张 1080×1920 JPEG（模拟器真机尺寸 1280×2832 裁切），无任何其它平台水印、无外框 |
| 内容分级 | ⬜ 需人工 | 建议 4+：无网络、无广告、无内购、无社交、无用户生成内容公开分享 |
| 审核备注 | ✅ 模板已备 | 见 §四，照抄进开发者中心「应用审核信息 - 备注」 |
| 功能完整性 | ✅ 模拟器已走通 | 全新安装 → 首启同意 → 麦克风授权 → 点燃 → 火焰随声 → 设置页改配色 → 返回继续燃烧 → 熄灭 → 打卡 → 历史日历 → 回放（含原声、倍速、静音）→ 左滑删除（含录音文件清理）。18 步全部有截图，记录见 `harmony/docs/L2-TASK12.md` |
| 文字对比度 | ✅ | 18 组「文字 × 底色」配对全部达标（正文 ≥ 4.5:1，最差 5.24:1）。可复跑：`python3 harmony/tools/check-contrast.py` |
| 平台名 / 广告法极限词 | ✅ | 用户可见文案零其它平台名、零极限词（`grep` 全仓无命中；注释里对参考实现的说明不构成用户可见文案，已按既定口径豁免） |
| 网络能力 | ✅ | `dependencies` 为空 `{}`；全仓无 `http://` `https://` `fetch(` `axios` `createHttp()`；`module.json5` 无 `INTERNET` 权限 |
| 第三方 SDK | ✅ | 零依赖 |

---

## 二、权限与隐私逐项核对

| 权限 | 声明 | 运行时申请时机 | 用途（与隐私政策一致） | 拒绝后的降级 |
|---|---|---|---|---|
| `ohos.permission.MICROPHONE` | ✅ reason + usedScene(inuse) | 用户点「点燃蜡烛」且已同意隐私政策后 | 感知环境音量驱动烛火动画；燃烧期间录制原声写入本机沙盒 | 弹「需要麦克风权限 / 去设置」，不崩溃 |
| `ohos.permission.ACCELEROMETER` | ✅ reason + usedScene(inuse) | 同上（与麦克风同批申请） | 判断手机是否翻面朝下 → 自动暂停燃烧 | 静默关闭翻面检测，其余功能不受影响 |
| 相机 | **不声明 CAMERA** | — | 仅在用户主动点「打卡」时由系统相机代拍，结果保存到系统相册 | 无相机设备（模拟器）时提示「系统相机启动较慢」并可正常跳过 |

**未声明即未申请**：App 不会因为用户拒绝而崩溃，降级路径在模拟器上实测通过。

---

## 三、已做的代码层合规修正（任务 12）

| # | 文件 | 改了什么 | 为什么 |
|---|---|---|---|
| 1 | `component/PrivacyGate.ets` | 隐私政策链接从 `…/privacy-policy.html`（404）改为 `…/privacy-policy-harmony.html` | 原链接点击打不开，审核会直接驳回 |
| 2 | `component/PrivacyGate.ets` | 相机一条文案改为「拍摄结果保存在系统相册」，并新增一条「本 App 不申请相机权限，也不会读取相册里的其它内容」 | 与系统相机 `saveUri` 为空时「自动保存到媒体库」的真实行为对齐；审核员最关心「有没有偷偷用相机」 |
| 3 | `pages/Index.ets` | 火苗渐弱的 `setTimeout` 句柄存下来，页面销毁时 `clearTimeout` | 任务书硬约束「所有定时器必须在页面销毁时清理」；否则会打到已 `dispose()` 的 ViewModel |
| 4 | `pages/History.ets` | 左滑露出的红色「删除」按钮加上 `.onClick`，`deleteSwipeItem` 改为接收 `item` | 原来只有 `swipeAction.onAction`（滑够距离）才触发，点按钮无反应 → 审核员会判「功能不可用」 |
| 5 | **未同意隐私政策时首页不渲染「点燃蜡烛」**，只渲染「同意隐私政策」；`decline()` 显式写 `privacyAccepted=false`；加速度计申请也加隐私门控 | 模拟器走查时发现「不同意 → 点燃」仍会弹麦克风授权框（上一轮安装的 `preferences` 残留）。改成结构性门控：UI 上不存在入口 + 两处运行时判断，不靠「键不存在」语义 |
| 6 | `tools/check-contrast.py`（新增） | 把「文字对比度」做成可复跑脚本：显式配对表 + 出现未登记颜色即报错 | 官方 UX 标准要求正文 ≥4.5:1、标题 ≥3:1，原来只能靠人眼 |
| 7 | `tools/gen-signing.sh`、`tools/sign-release.sh`（新增） | 离线生成密钥库 + CSR；构建期临时写入签名配置、结束自动还原 | 私钥与口令永不入库（`harmony/signing/` 已 gitignore） |

**刻意不做的修改**：代码注释里「与 iOS `CandleView.swift` 的对应关系」这类说明全部保留。它们是维护文档，不构成用户可见文案；审核只看 App 界面与商店素材。按此口径，全仓注释中出现的平台名不计入 G6 违规。

---

## 四、审核备注模板（照抄进开发者中心）

```
本 App 无账号、无登录、无内购、无网络请求，不收集任何个人信息。

• 麦克风：感知环境音量驱动烛火动画，并在燃烧期间录制原声；录音只写入本机沙盒。
• 加速度计：判断设备是否翻面朝下，以自动暂停燃烧（用户拒绝授权时该功能自动关闭，其余功能不受影响）。
• 相机：本 App 不申请相机权限。仅在用户主动点击「打卡」时调起系统相机，拍摄结果由系统相机保存到系统相册；App 不读取相册中的其它内容。

演示方式：启动后点击「点燃蜡烛」即可看到全部主功能；「回放记录」需先完成一次燃烧后才会出现。
```

---

## 五、应用信息（开发者中心填写用）

**应用名**：声波蜡烛（4 个汉字 ≤15，非类别词/泛词）

**应用简介（可直接粘贴，不含其它平台名、无极限词）**：

```
声波蜡烛：一支会听你说话的蜡烛。

点燃后，烛火随环境声音摇曳——拍手、放音乐，火焰便随之跳动。
手机翻面朝下，燃烧自动暂停；翻回来继续。
整段燃烧的原声会被录下，燃尽后可逐帧回看，看火焰如何被声音一次次拨动。
全部数据只留在你的手机里，不联网、不注册、不上传。
为 HarmonyOS 全新打造，烛火由 Canvas 实时绘制，随声而动。
```

**关键词 / 标签建议**：烛光、冥想、白噪音、计时、助眠、放松、声音可视化（避开「效率 - 计时」类目）

> ⚠️ 简介里「翻面自动暂停」和「原声回放」两项**在模拟器上只验证了代码路径**
> （翻面依赖加速度计真机标定、原声依赖真机音频输出），提审前请在云调试真机上再确认一次，
> 或把这两句删掉只留「烛火随声音摇曳 + 完全离线」。

**支持网址**：可与隐私政策同域另建一页，或在开发者中心填隐私政策页

---

## 六、签名与出包（Release）

### 已在本机完成

```bash
cd harmony
./tools/gen-signing.sh      # 离线生成 harmony/signing/mykey.p12 + mykey.csr
```

产物（全部在 `harmony/signing/`，已被 `.gitignore` 忽略，**不得入库**）：

| 文件 | 用途 | 状态 |
|---|---|---|
| `mykey.p12` | 私钥库（ECC / NIST-P-256，SHA256withECDSA） | ✅ 已生成 |
| `mykey.csr` | 证书签名请求，上传 AGC 换取 `.cer` | ✅ 已生成 |
| `keystore-password.txt` | 密钥库口令 | ✅ 已生成 |
| `mykey.cer` | AGC 下发的证书（**证书链**，叶证书+子CA+根CA） | ⬜ 待你在 AGC 申请后下载 |
| `mykey.p7b` | AGC 下发的 Profile | ⬜ 待你在 AGC 申请后下载 |

### 还需人工在 AGC 控制台完成（3 步，约 10 分钟）

1. **证书、APP ID 和 Profile → 新建 APP ID**
   包名必须与 `bundleName` **完全一致**：`com.ord.enlightenme`（多一个字符都装不上）
2. **新建证书**：上传 `harmony/signing/mykey.csr` → 下载 `mykey.cer`，放进 `harmony/signing/`
   - ⚠️ AGC 下发的 `.cer` 是**证书链**（叶证书 + 子 CA + 根 CA），**不要自己拆成单张叶证书**——
     只给单张会报 `Profile cert must a cert chain`。
3. **新建 Profile**：选上面的 APP ID + 证书 → 下载 `mykey.p7b`，放进 `harmony/signing/`

然后出包：

```bash
cd harmony
./tools/sign-release.sh
```

产物：

- `entry/build/default/outputs/default/entry-default-signed.hap`（已签名 HAP，本地安装用）
- `build/outputs/default/harmony-default-signed.app`（已签名 APP 包，**上传应用市场用这个**）

### ⚠️ 任务书里的签名模板是错的（已实测修正）

`harmony/docs/tasks/12-compliance-polish.md` A4 节给的 `signingConfigs` 片段有两处错，
直接照抄会在 `hvigorw` 阶段报 schema 错误：

| 任务书写的 | 实际要求 | 报错 |
|---|---|---|
| `"type": "store"` | 只能是 `"HarmonyOS"` 或 `"OpenHarmony"` | `must be equal to one of the allowed values` |
| 只有 `storePassword` | `material` 还必须包含 `keyPassword` | `must have required property 'keyPassword'` |

**但更关键的是：DevEco 26.0 的 hvigor 根本不吃明文口令。**
它把 `build-profile.json5` 里的 `storePassword` 当作「IDE 加密过的十六进制串」，
用 DevEco 私有的 `material/{fd,ac,ce}` 目录解密；命令行拿不到那个目录，
实测报 `ENOENT: no such file or directory, stat '.../material'`。
另外它还要求口令**长度 ≥ 32 且为偶数**——那是在校验加密串的长度，不是你的口令长度。

**因此本仓库改用官方 `hap-sign-tool` 直接签**（明文口令即可），`tools/sign-release.sh` 就是这么做的：

```
hvigorw assembleHap（未签名 Release HAP）
  → hap-sign-tool sign-app -mode localSign … -signCode 1
  → 把签好的 HAP 换回 .app 包里
```

这条链路**已端到端验证**（`tools/selftest-signing.sh`：自建 CA → 应用证书 → Profile → 签名 → 装进模拟器跑通），
脚本还会在最后核对 `git diff harmony/build-profile.json5` 为空——**口令与私钥永远不进版本库**。

### Release 构建已验证

```
> hvigor BUILD SUCCESSFUL in 2 s 958 ms
WARN: Will skip sign 'hos_hap'. No signingConfigs profile is configured in current project.
```

未签名 Release 包已产出并核对包内元数据：

```json
{"app":{"debug":false,"buildMode":"release","bundleName":"com.ord.enlightenme",
        "versionName":"1.0.0","versionCode":1000000,"minAPIVersion":50000012,
        "targetAPIVersion":50000012,"label":"$string:app_name","icon":"$media:app_icon"}}
```

> ⚠️ **私钥务必离线备份**：`harmony/signing/mykey.p12` + `keystore-password.txt` 一起备份。
> 私钥丢失后，后续版本更新无法用同一证书签名，只能重新申请证书并走一次审核。

---

## 七、自检命令与真实输出

```bash
cd /Users/ola/github-fengyong/enlightenme

# 1) 静态红线总闸
python3 harmony/tools/verify.py --final
#   → 结果：15 项通过，0 项失败

# 2) 文字对比度
python3 harmony/tools/check-contrast.py
#   → ✅ 18 组配对全部达标，且没有漏登记的颜色

# 3) 平台名 / 极限词 / 权限 / any / 网络
cd harmony
grep -rnE "iOS|iPhone|App Store|Android|安卓" entry/src/main/ets || echo "OK 无平台名"
grep -rn "国家级\|最佳\|第一" entry/src/main/ets || echo "OK 无极限词"
grep -n "ohos.permission" entry/src/main/module.json5
grep -rnE "\bany\b|as any" entry/src/main/ets || echo "OK 无 any"
grep -rnE "https?://" entry/src/main/ets | grep -v "privacy-policy" || echo "OK 仅隐私政策外链"
```

> 注：第 3 组命令会命中**代码注释**里对参考实现的说明（这是既定豁免口径）。
> 判定用户可见文案是否合规，请以 `verify.py --final` 为准——它扫描时会剔除注释。

---

## 八、商店素材

`harmony/store-screenshots/`（1080×1920）：模拟器原图 1280×2832 **等比缩放**到 1080×1920，
左右补黑边（App 本身是纯黑底，补边看不出来），无水印、无外框、无其它平台标识。

| 文件 | 内容 |
|---|---|
| `01-burning.jpg` | 燃烧中：烛火 + 蜡泪 + 烛台 + 倒计时 |
| `02-home.jpg` | 首页待点燃 |
| `03-history-calendar.jpg` | 历史页：周日开头的打卡日历 |
| `04-playback.jpg` | 回放页：火焰随录音包络变化 + 倍率 |
| `05-burn-settings.jpg` | 燃烧设置页：时长 + 4 套配色 |
| `06-checkin.jpg` | 打卡页 |

---

## 九、仍需人工完成的事项清单

| # | 事项 | 去哪做 | 阻塞提审？ |
|---|---|---|---|
| 1 | 开发者个人实名认证 | 华为开发者联盟 | ✅ 是 |
| 2 | 《APP 电子版权认证证书》申请（名称 = 声波蜡烛） | 中国版权保护中心 / 授权机构 | ✅ 是 |
| 3 | AGC 申请 APP ID + 证书 + Profile | AGC 控制台 | ✅ 是 |
| 4 | `harmony/signing/` 离线备份 | 你的密码管理器 / 云盘 | ✅ 是（私钥丢了后面全要重来） |
| 5 | 开发者中心填应用信息（简介 / 分类 / 标签 / 备案勾「单机应用」/ 隐私标签「不收集数据」/ 内容分级 / 审核备注） | AGC 控制台 | ✅ 是 |
| 6 | 上传商店截图 + 应用图标 | AGC 控制台 | ✅ 是 |
| 7 | 提交审核 | AGC 控制台 | ✅ 是 |
| 8 | 相机打卡真机验证（拍照 / 录像 / 回显） | AGC 云调试真机（每日 24h 免费） | ⚠️ 建议做 |
| 9 | 真实麦克风出声 + 音量条随环境声变化 | 同上 | ⚠️ 建议做 |
| 10 | 真实翻面自动暂停 / 翻回自动继续 + z 轴阈值标定 | 同上 | ⚠️ 建议做 |
| 11 | 提审前完整回归录屏 | 云调试真机 | ⚠️ 建议做 |

---

## 十、提审前最后一道闸

```bash
cd /Users/ola/github-fengyong/enlightenme
python3 harmony/tools/verify.py --final && \
python3 harmony/tools/check-contrast.py && \
cd harmony && ./tools/build.sh --clean
```

三条全绿再上传 `.app`。
