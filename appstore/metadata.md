# 声波蜡烛 · App Store 上架材料

只写代码里真实存在的功能，不写任何指向其他用途的词。

## 1. App Store Connect 字段

| 字段 | 内容 | 限制 |
|---|---|---|
| App 名称 | 声波蜡烛 | ≤30 字符 |
| 副标题 | 烛火随环境声摇曳的计时蜡烛 | ≤30 字符 |
| Bundle ID | `ord.enlightenme` | 建档后不可改 |
| SKU | `sound-candle-001` | 账号内唯一，不可改 |
| 主语言 | 简体中文（zh-Hans） | |
| 类别 | 主：生活；副：工具（可选） | |
| 定价 | 免费 | |
| 年龄分级 | 4+（问卷全部选「无」） | |

### 描述

```
声波蜡烛是一支放在手机里的蜡烛。

点燃之后，烛火会随你周围的声音轻轻摇曳：周围越安静，火苗越稳；声音越大，抖动越明显。设定好时长，它会安静地燃尽。

功能
• 点燃、暂停、熄灭，随时可控
• 燃烧时长可调（5–90 分钟）
• 烛火实时跟随环境音量变化，并显示当前声音强度
• 翻面朝下：自动暂停并允许熄屏；翻回后继续
• 燃烧全程可录音，结束后可在历史记录里回放
• 结束时可拍照或录一段短视频作为打卡留念
• 历史记录保存每次燃烧的时长、声音曲线、录音与打卡内容
• 回看页顶部有打卡日历，按天汇总并用蜡烛颜色标记
• 多种蜡体配色可选
• 全程离线：不联网、不注册、不上传任何数据

权限说明
• 麦克风：感知环境音量以驱动烛火，并在燃烧期间录音
• 相机：仅在你主动打卡时使用
• 运动与方向：判断手机是否翻面

录音、照片与视频只保存在你的手机本地，本 App 不会上传。
```

### 关键词（≤100 字符，含逗号）

```
蜡烛,计时器,定时,倒计时,声音,录音,打卡,回放,烛光,火苗,摇曳,夜晚,安静,离线
```

### App 隐私问卷

- 选择 **「未收集数据」**（Data Not Collected）。
- 依据：全仓无 `URLSession` 等网络调用、无第三方 SDK、无统计上报；录音/照片/视频只写入本机沙盒，从不离开设备。

### 出口合规

- 是否使用加密：**否**。

### 内容版权声明

- 不含第三方内容。

### 网址

- 隐私政策 URL（必填）：`https://fengyong.github.io/enlightenme/appstore/privacy-policy.html`
- 支持 URL（必填）：`https://fengyong.github.io/enlightenme/appstore/support.html`
- 营销 URL（可选）：留空

> 仓库 `fengyong/enlightenme` 是公开仓库，GitHub Pages 免费可用。
> 开启方式：仓库 Settings → Pages → Source 选「Deploy from a branch」→ 分支 `main`、目录 `/ (root)` → Save。
> 两个页面文件已在 `appstore/` 下（`privacy-policy.html`、`support.html`），需要先推到远端才会生效。

### 审核备注（App Review Notes）

```
本 App 无账号、无登录、无内购、无网络请求。

• 麦克风：感知环境音量驱动烛火动画，并在燃烧期间录音；录音只写入本机沙盒。
• 相机：仅在用户主动点击「打卡」时打开。
• 运动与方向：判断设备是否翻面，以自动暂停燃烧。
• 演示方式：点燃蜡烛即可看到全部主功能；历史记录需先完成一次燃烧后才会出现。
```

## 2. 截图

已生成 6 张，1320×2868（6.9″），在 `appstore/screenshots/`：

| 文件 | 画面 |
|---|---|
| `01-home-idle.png` | 首页未点燃 |
| `02-history.png` | 回放记录（顶部打卡日历 + 记录列表） |
| `03-playback.png` | 回放页（30:00 时间轴、含原声录音、倍率、查看打卡留念） |
| `04-burning.png` | 燃烧中 |
| `05-settings.png` | 燃烧设置（时长 + 配色） |
| `06-checkin.png` | 结束打卡页 |

- 只需 iPhone 一套（iPad 支持已砍掉）；6.5″ 可选，App Store Connect 会自动缩放。
- 采集方式：iPhone 18 Pro Max 模拟器 + 临时 UI 测试工程（`/tmp/em-shots`，不在仓库内），状态栏固定 9:41，系统语言简体中文。
- 截图里的历史记录是预置的演示数据（时长 30:00、含录音与一张打卡照片），界面与 App 完全一致，没有拼未实现的功能。

## 3. 归档、导出与上传（已实测跑通到上传前）

```bash
cd /Users/ola/drax-toolbox/enlightenme
xcodebuild archive \
  -project EnlightenMe.xcodeproj -scheme EnlightenMe -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath build/EnlightenMe.xcarchive

xcodebuild -exportArchive \
  -archivePath build/EnlightenMe.xcarchive \
  -exportOptionsPlist appstore/export-options.plist \
  -exportPath build/export
```

- 导出用手动签名：分发证书 `Apple Distribution: yong feng (YC9UFHH73D)`，App Store 描述文件 `Sound Candle App Store`（已通过 API 建好并装进本机，资源 ID `GJ35AR4N27`）。
- 本机 Xcode 没有登录 Apple 账号，自动签名导出会报 `No Accounts`，所以固定用 `appstore/export-options.plist` 这份手动签名配置。

上传（复用探记那套已验证的凭据）：

```bash
set -a; source ~/.config/tanji/asc.env; set +a
xcrun altool --upload-app -f build/export/EnlightenMe.ipa --type ios \
  --api-key "$ASC_API_KEY" --api-issuer "$ASC_API_ISSUER" --p8-file-path "$ASC_PRIVATE_KEY_PATH"
```

- 实测：App 记录还没建时上传会报 `Unable to find Apple ID for Bundle ID 'ord.enlightenme'`（错误码 19）。App 记录建好后重跑同一条命令即可。
- 版本号：Marketing Version `1.0.0`，Build Number 每次上传必须递增（当前 `1`）。

## 4. 提交前自检

- [x] 主屏图标名与 App Store 名称一致（已在工程加 `INFOPLIST_KEY_CFBundleDisplayName: 声波蜡烛`，并重新生成工程）
- [x] 日期按中文渲染（工程加 `DEVELOPMENT_LANGUAGE: zh-Hans`；实测历史页显示「2026年12月6日 21:30」）
- [ ] 提交前重新核对描述里的功能数字（配色数量、时长范围等可能随开发变化）
- [x] 权限描述与实际行为一致：相册权限键已删除，现在只声明麦克风、相机、运动三项
- [x] 隐私政策里的联系邮箱已换成真实邮箱（`fengyong@ustc.edu`）
- [x] 隐私政策与 App 隐私问卷口径一致（已核对线上页面：不联网、不收集、不上传、无第三方 SDK、无统计上报）
- [x] 截图不含未实现的功能（6 张已生成并逐张核对）
- [x] 后台行为说明：未启用后台录音模式，不保证后台持续采集；切后台不会主动暂停燃烧计时，回到前台后按实际经过时间更新。翻面朝下才会自动暂停，不能把两者描述成同一种行为。

## 5. Apple 侧状态（2026-12-07 已提交审核）

App 记录 ID `6844104067`，版本 `1.0.0`（ID `6d122232-1814-43ac-8188-9ad6986b26d0`），状态「等待审核」（`WAITING_FOR_REVIEW`），发布方式「审核通过后手动发布」。

已填好：

- [x] App 记录：名称 声波蜡烛 / Bundle ID `ord.enlightenme` / SKU `sound-candle-001` / 简体中文（网页端建的，API Key 无 `apps` 的 CREATE 权限）
- [x] 版本号改成 `1.0.0`（建档默认是 `1.0`，与工程 `MARKETING_VERSION` 不一致会挂不上构建）
- [x] 版权：`2026 yong feng`
- [x] 副标题：烛火随环境声摇曳的计时蜡烛
- [x] 描述、关键词（43 字符）、支持 URL、隐私政策 URL
- [x] 类别：主「生活」/ 副「工具」
- [x] 年龄分级：全部选「无」，结果 4+
- [x] 内容版权声明：不含第三方内容
- [x] 定价：免费（价格点 0.0，基准地区美国）
- [x] 截图：6 张 1320×2868，截图集类型 `APP_IPHONE_67`（ASC 的枚举里没有 6.9″，实测这个类型接受 1320×2868，全部 COMPLETE 无报错）

还没填：

- [x] 审核备注 + 审核联系人（邮箱 `fengyong@ustc.edu`，电话已填进 App Store Connect，不写进公开仓库）
- [x] App 隐私问卷：用户已在网页端答「未收集数据」（ASC 没有公开 API，`appDataUsages` / `appDataUsagesPublishState` 四个路径实测均 404）
- [x] 上传构建：`1.0.0 (1)`（构建 ID `8443061b-fa67-48d8-8eb9-9fd226d8eb69`，对应提交 `cd4d5e6`），`processingState: VALID`，已声明「不使用加密」，已挂到版本 1.0.0 与内部测试组「内部测试」
- [x] GitHub Pages 已开启（`main` 分支、`/ (root)`），隐私政策与支持页两个 URL 实测均返回 200
- [x] TestFlight 真机自测：用户在 iPhone 15 Pro 测通（点燃 / 燃烧中改时长 / 打卡 / 回放 / 倍率 / 翻面暂停）
- [x] 提交审核：reviewSubmission `b05cdb55-56d4-474d-beef-dc402f9e7570`，提交时间 2026-12-07 15:51 UTC，状态 `WAITING_FOR_REVIEW`

审核通过后需要手动点「发布此版本」（版本 `releaseType` 是 `AFTER_APPROVAL`）。
