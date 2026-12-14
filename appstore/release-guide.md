# 声波蜡烛 · 上架指南

给下一个接手的人（或 AI）用：不用重读聊天记录就能继续推进。最后更新 2026-12-14。

## 1. 当前进度

- 1.0.0 已提交审核，被拒一次（**Guideline 2.1 – Information Needed**），已按要求回复 7 项说明并附真机录屏。
- **正在等 Apple 复核回复**。API 侧 `reviewSubmissions.state = UNRESOLVED_ISSUES`、版本 `appStoreState = REJECTED`；审核页消息线程 3 条：Apple 12-08 00:53 拒审、我方 12-08 21:25 完整答复、我方 12-08 21:42 带录屏附件。
- 发布方式是**手动**（`releaseType: AFTER_APPROVAL`）：审核通过后不会自动上线，必须由用户去 ASC 点「发布此版本」。不要替用户点。
- **2026-12-14：本地 `main` 又合入一批 iOS 修复**（录音指示灯、切后台/锁屏/进入历史自动暂停、日历翻月修复、删除确认、打卡取消/重拍时清理媒体、隐私清单等）；**这些改动还没有重新归档上传**，§2 里的 build 1 仍对应 `cd4d5e6`。要发新版时先重新 archive / 上传，构建号需 +1。

### 下一步怎么做

1. 先查状态（见 §4）。
2. Apple 回了新问题 → 按反馈改代码 → 重新归档 → 构建号 +1（当前是 1）→ 重新提交审核。
3. 通过 → 提醒用户手动发布，然后收尾。

## 2. 关键 ID

| 项 | 值 |
|---|---|
| App | 声波蜡烛 / app id `6844104067` / Bundle ID `ord.enlightenme` / SKU `sound-candle-001` / zh-Hans |
| appStoreVersion | `6d122232-1814-43ac-8188-9ad6986b26d0`（1.0.0） |
| reviewSubmission | `b05cdb55-56d4-474d-beef-dc402f9e7570` |
| 审核备注 appStoreReviewDetail | `ab8f8323-5758-4bc6-9a7c-f7432f6bfe6e` |
| 录屏附件 | `de1fc8fa-4d9a-4603-88b8-cdc86414142a`（`IMG_6041_compressed.mp4`，COMPLETE） |
| 构建 | `8443061b-fa67-48d8-8eb9-9fd226d8eb69`（1.0.0 / build 1，VALID，对应提交 `cd4d5e6`） |
| 内部测试组 | `fc95f326-545a-4a3e-b49a-da6f5a3c87f6` |
| Bundle ID 资源 | `C7TP8FSLB5`（App ID 名 `Sound Candle`） |
| 分发证书 | `Apple Distribution: yong feng (YC9UFHH73D)`，API 证书 ID `2X66A9ZM6C` |
| 描述文件 | `Sound Candle App Store`，资源 ID `GJ35AR4N27` |

## 3. 凭据与脚本（都在仓库外，不要写进仓库）

- ASC API：`~/.config/tanji/asc.env`（`ASC_API_KEY` / `ASC_API_ISSUER` / `ASC_PRIVATE_KEY_PATH`）+ 私钥 `~/.config/tanji/AuthKey_4C52J4ML4Q.p8`
- API 封装：`/Users/ola/drax-toolbox/tanji-native-ios/scripts/asc-api.mjs`
  ```bash
  node /Users/ola/drax-toolbox/tanji-native-ios/scripts/asc-api.mjs <METHOD> <PATH> [JSON]
  ```
- GitHub：`gh auth switch -u fengyong`；SSH 别名 `github-fengyong`；仓库 `github.com/fengyong/enlightenme`（public，Pages 已开 `main` / `/ (root)`）

## 4. 常用操作

查审核状态：

```bash
node /Users/ola/drax-toolbox/tanji-native-ios/scripts/asc-api.mjs GET /v1/reviewSubmissions/b05cdb55-56d4-474d-beef-dc402f9e7570
node /Users/ola/drax-toolbox/tanji-native-ios/scripts/asc-api.mjs GET /v1/appStoreVersions/6d122232-1814-43ac-8188-9ad6986b26d0
```

归档 / 导出 / 上传（改代码后要重走）：

```bash
cd /Users/ola/drax-toolbox/enlightenme
xcodebuild archive -project EnlightenMe.xcodeproj -scheme EnlightenMe -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/EnlightenMe.xcarchive
xcodebuild -exportArchive -archivePath build/EnlightenMe.xcarchive \
  -exportOptionsPlist appstore/export-options.plist -exportPath build/export
set -a; source ~/.config/tanji/asc.env; set +a
xcrun altool --upload-app -f build/export/EnlightenMe.ipa --type ios \
  --api-key "$ASC_API_KEY" --api-issuer "$ASC_API_ISSUER" --p8-file-path "$ASC_PRIVATE_KEY_PATH"
```

上传后：等构建出现并变 `VALID`（几分钟内查不到是正常的）→ `PATCH /v1/builds/{id}` 设 `usesNonExemptEncryption: false` → 挂到版本（`PATCH /v1/appStoreVersions/{id}` 带 `build` 关系）→ 提交审核（`POST /v1/reviewSubmissions` → `POST /v1/reviewSubmissionItems` → `PATCH submitted:true`）。

## 5. 踩过的坑

- **API Key 不能创建 App 记录**（403），只能用户在网页端建。
- **构建挂进测试组没有任何可用 API 路径**，必须用户在网页端操作；`hasAccessToAllBuilds` 只能在建组时给。测试者没收到邀请邮件，通常是构建没挂进组（`POST /betaTesterInvitations` 报 409 `NO_INSTALLABLE_BUILDS`）。
- **审核消息 / 审核员回复没有公开 API**（`/reviewSubmissions/{id}/messages`、`/appStoreVersions/{id}/messages`、`/apps/{id}/reviewMessages` 全 404）。只能用 Qoder 内置浏览器读已登录的 ASC 页面；折叠消息内容是懒渲染的，需要用户打开浏览器面板才能点开，否则请用户直接贴内容。
- **审核附件上传**：`appStoreReviewAttachments` 的 `uploadOperations[].requestHeaders` 是 `[{name,value}]` 列表，不是对象；先压缩再传（110 MB → 7.4 MB，`ffmpeg -crf 27 -r 30 -movflags +faststart`）。
- **Xcode 没登录 Apple 账号**，自动签名导出会报 `No Accounts`，固定用 `appstore/export-options.plist` 手动签名。
- App ID（bundleIds 的 name）必须是 ASCII，中文名 409。
- **远端常有并行提交**：push 前先 `git fetch` 核实是否 fast-forward，绝不 force push。
- 工作区里可能有别人未跟踪的目录（如 `review_code/`），不要顺手 `git add`。

## 6. 文案约束（硬性）

- **不写「冥想」二字及近义擦边词**；也不写对 App 用途的推断。对外文本（名称 / 副标题 / 描述 / 关键词 / 截图文案 / 隐私政策 / 审核答复）只写代码里真实存在的功能。
- **按钮文案「ord暂停」「吾乃贤者」是用户指定的设计意图，不是错字**：`ord` 是 emoji 形式的文字，显得可爱；「吾乃贤者」表示「不再听音乐了，要去学习工作」。截图和审核答复都照原文引用，不要「修正」。
- **审核联系电话只填在 ASC，绝不进仓库、提交或回复。**
- 隐私政策口径：不联网、不收集、无第三方 SDK、无统计上报；不读取也不写入系统相册（以后若加存相册功能必须同步改）。
- 新增功能描述前先读代码核实数字（配色数量、时长档位等写错过）。

## 7. 素材位置

- `appstore/metadata.md`：ASC 字段全文（描述 / 关键词 / 审核备注 / 截图说明 / 提交前自检）
- `appstore/screenshots/`：6 张 1320×2868（`01-home-idle` / `02-history` / `03-playback` / `04-burning` / `05-settings` / `06-checkin`），截图集类型 `APP_IPHONE_67`
- `appstore/privacy-policy.html`、`appstore/support.html`：GitHub Pages 线上地址已填在 ASC
- 截图采集管线在 `/tmp/em-shots`（xcodegen 临时工程 + XCUITest + `seed.py` 造演示记录），**不在仓库，丢了要重建**
- 真机录屏：原件 `~/Downloads/IMG_6041.MP4`（110 MB），压缩版 `~/Downloads/IMG_6041_compressed.mp4`（7.4 MB）
