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
• 燃烧时长可调（1–240 分钟）
• 烛火实时跟随环境音量变化，并显示当前声音强度
• 翻面朝下：自动暂停并允许熄屏；翻回后继续
• 燃烧全程可录音，结束后可在历史记录里回放
• 结束时可拍照或录一段短视频作为打卡留念
• 历史记录保存每次燃烧的时长、声音曲线、录音与打卡内容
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

- 隐私政策 URL（必填）：`https://fengyong.github.io/enlightenme/privacy-policy.html`
- 支持 URL（必填）：`https://fengyong.github.io/enlightenme/support.html`
- 营销 URL（可选）：留空

> 仓库 `fengyong/enlightenme` 是公开仓库，GitHub Pages 免费可用。

### 审核备注（App Review Notes）

```
本 App 无账号、无登录、无内购、无网络请求。

• 麦克风：感知环境音量驱动烛火动画，并在燃烧期间录音；录音只写入本机沙盒。
• 相机：仅在用户主动点击「打卡」时打开。
• 运动与方向：判断设备是否翻面，以自动暂停燃烧。
• 演示方式：点燃蜡烛即可看到全部主功能；历史记录需先完成一次燃烧后才会出现。
```

## 2. 截图

- 只需 iPhone 一套（iPad 支持已砍掉）。
- 尺寸按 App Store Connect 页面上列出的必填项来，通常是 6.9″（1320×2868）；6.5″ 可选，会被自动缩放。
- 建议 4–5 张：首页未点燃 / 燃烧中（含声音强度条）/ 燃烧设置 / 打卡页 / 历史与回放。
- 截图文案必须是 App 里真实存在的界面，不要拼未实现的功能。

## 3. 归档与上传（等你功能加完再执行）

```bash
cd /Users/ola/drax-toolbox/enlightenme
xcodebuild archive \
  -project EnlightenMe.xcodeproj -scheme EnlightenMe -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath build/EnlightenMe.xcarchive
```

上传二选一：

1. Xcode → Window → Organizer → Distribute App → App Store Connect（最省事）。
2. 复用探记那套已验证的凭据（`~/.config/tanji/asc.env` + `AuthKey_4C52J4ML4Q.p8`）：
   ```bash
   xcrun altool --upload-app -f <IPA> --api-key "$ASC_API_KEY" --api-issuer "$ASC_API_ISSUER" --p8-file-path "$ASC_PRIVATE_KEY_PATH"
   ```

版本号：Marketing Version `1.0.0`，Build Number 每次上传必须递增。

## 4. 提交前自检

- [x] 主屏图标名与 App Store 名称一致（已在工程加 `INFOPLIST_KEY_CFBundleDisplayName: 声波蜡烛`，并重新生成工程）
- [ ] 提交前重新核对描述里的功能数字（配色数量、时长范围等可能随开发变化）
- [ ] 权限描述与实际行为一致：`NSPhotoLibraryAddUsageDescription`（"保存打卡照片或视频到相册"）在代码里没有任何对应调用，删掉或接上存相册功能
- [ ] 隐私政策里的联系邮箱已换成真实邮箱（当前是 `TODO@example.com` 占位）
- [ ] 隐私政策与 App 隐私问卷口径一致（未收集数据 / 无网络）
- [ ] 截图不含未实现的功能
- [ ] 无后台模式：切后台录音会断流，若审核问起，按「翻面或切后台会暂停」如实说明

## 5. Apple 侧待办

- [ ] 注册 Bundle ID `ord.enlightenme`（账号内查重已确认未占用）
- [ ] 建 App 记录（名称 声波蜡烛 / SKU / zh-Hans / Bundle ID）
- [ ] 定价设为免费
- [ ] 填元数据、隐私政策 URL、支持 URL、年龄分级、App 隐私
- [ ] 上传构建 → 先 TestFlight 自测 → 提交审核
