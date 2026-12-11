# 任务 03 · 隐私弹窗与权限

**依赖**：任务 01、02 ｜ **产出**：`service/PermissionUtil.ets`、`component/PrivacyGate.ets`、权限声明

> 这是**上架红线任务**：鸿蒙审核会检查「用户同意隐私政策前不得申请任何权限」。做错必然驳回。

## 必须完成

### 1. `module.json5` 的 requestPermissions（有且仅有这两项）

```json5
"requestPermissions": [
  {
    "name": "ohos.permission.MICROPHONE",
    "reason": "$string:permission_microphone_reason",
    "usedScene": { "abilities": ["EntryAbility"], "when": "inuse" }
  },
  {
    "name": "ohos.permission.ACCELEROMETER",
    "reason": "$string:permission_accelerometer_reason",
    "usedScene": { "abilities": ["EntryAbility"], "when": "inuse" }
  }
]
```

`entry/src/main/resources/base/element/string.json` 里补上这两个 key：
- `permission_microphone_reason` = `用于感知环境音量以驱动烛火，并录制燃烧过程的声音。`
- `permission_accelerometer_reason` = `用于判断手机是否翻面朝下，翻面时自动暂停燃烧。`

**禁止**声明 `CAMERA`、`INTERNET`、`PHOTO` 等其它权限。

### 2. `service/PermissionUtil.ets`

按 `CONTRACT.md` 第 3 节实现三个静态方法：
- `check(context, permission): Promise<boolean>`
- `request(context, permissions): Promise<boolean>`（一次只弹一个权限；被拒返回 false，不抛异常）
- `openAppSettings(context): Promise<void>`

### 3. `component/PrivacyGate.ets`

- 一个可复用的自定义组件，包裹首页内容：`<PrivacyGate>{内容}</PrivacyGate>` 形式（用 `@BuilderParam` 传内容）。
- 首次启动（`Preferences` 里 `privacyAccepted` 不存在或为 false）时弹出自定义弹窗：
  - 标题「隐私政策」
  - 正文要点：本 App 不联网、不注册、不上传任何数据；麦克风用于感知环境音量与录音；加速度计用于判断翻面；照片/视频仅存在本机
  - 按钮：「同意并继续」「不同意」
- 点「同意」→ `privacyAccepted = true`（写入 Preferences 并 `flush()`）→ 关闭弹窗
- 点「不同意」→ **关闭弹窗但仍可使用首页**（不申请权限、不崩溃、不再自动弹出）；再次进入应用时如果还没同意，**不重复弹窗**（用一个独立的 `privacyAsked` 标记，避免循环弹窗）
- 隐私政策链接：文案里放一句「完整隐私政策：https://fengyong.github.io/enlightenme/privacy-policy.html」，并提供可点击跳转（用 `Link` 组件或 `want` 拉起浏览器）。拉起失败要静默兜底。

### 4. `Index.ets` 接入

- `aboutToAppear` 里**只做**：读 `privacyAccepted`、读设置默认值、初始化 ViewModel。**绝对不能**调用 `requestPermissionsFromUser`。
- 权限申请只发生在用户点「点燃」时（任务 07 实现），且必须在隐私已同意的前提下。

### 5. `EntryAbility.ets`

- `onCreate` 里 `AppStorage.setOrCreate('context', this.context)`（任务 02 已在用）。

## 禁止

- 在 `aboutToAppear` 或首屏渲染路径里申请权限。
- 引入任何三方 SDK。
- 使用 `AlertDialog.show` 的系统弹窗（用自定义弹窗组件，样式可控、不会被系统折叠）。

## 自检

```bash
cd harmony
# 权限声明必须只有两条
grep -n "ohos.permission" entry/src/main/module.json5
# 首次进入不得申请权限
grep -rn "requestPermissionsFromUser" entry/src/main/ets
# 隐私相关文案
grep -rn "privacyAccepted\|privacyAsked" entry/src/main/ets
# 禁止网络
grep -rnE "http://|https://[^ ]*huawei|fetch\(|request\(" entry/src/main/ets || true
```

## L1 编译

同前。

## L2 模拟器（必做）

1. 全新安装（先 `hdc uninstall com.ord.enlightenme`）→ 启动 → 出现隐私弹窗
2. 点「不同意」→ 进入首页，不崩溃；杀进程重开 → **不再弹**隐私窗
3. 清数据重装 → 点「同意」→ 首页正常
4. 之后点「点燃」（此时任务 07 未完成，可临时在按钮里调 `PermissionUtil.request` 验证）→ 系统麦克风授权弹窗出现

---

## 可粘贴给执行模型的提示词

```
你是一个只会用 ArkTS/ArkUI 写 HarmonyOS 应用的开发助手。请实现「任务 03 · 隐私弹窗与权限」。

必读：
- harmony/docs/CONTRACT.md 第 6 节（权限与隐私）
- harmony/docs/API-NOTES.md 第 1 节（权限申请）
- harmony/docs/tasks/03-privacy-permissions.md

硬约束：
1. 用户同意隐私政策之前，不得调用 requestPermissionsFromUser，不得读取设备标识，不得发起任何网络请求。
2. Index 的 aboutToAppear 里绝对不能出现权限申请。
3. requestPermissions 只能有 MICROPHONE 与 ACCELEROMETER 两项，且都要有 reason 与 usedScene。
4. 禁止 any / as any；对象字面量必须先声明类型。
5. 弹窗用自定义组件实现，不用系统 AlertDialog；「不同意」必须给出一条可用路径。

完成后输出：文件清单、关键代码、构建输出、自检输出、不确定点列表。
```
