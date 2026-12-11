# 任务 10 · 相机打卡

**依赖**：任务 03 ｜ **产出**：`pages/CheckIn.ets`、`pages/CheckInDetail.ets`

## 必须完成

### `pages/CheckIn.ets`

> 创建页面后，**必须**把 `pages/CheckIn` 加进 `entry/src/main/resources/base/profile/main_pages.json` 的 `src` 数组。

对应 iOS `EnlightenMe/Views/CheckInView.swift`：

- 黑底
- 未拍摄状态：
  - 中间一个相机图标 + 标题「为这一刻留念」+ 副标题「拍张照片或录段视频，记录本次烛光」
  - 三个按钮：**拍照** / **录视频** / **跳过**
- 拍摄后状态：
  - 预览区（照片用 `Image(uri)`，视频用 `Video({ src: uri })` 组件，高度约 380）
  - 「重拍」按钮（清空预览，回到未拍摄状态）
  - 底部「保存打卡」按钮 → `vm.attachCheckin(media)`
- 拍照/录像用系统相机：

```ts
const picker = new cameraPicker.Picker();
// profile: { cameraPosition: camera.CameraPosition.CAMERA_BACK, mediaType: cameraPicker.CameraMediaType.PHOTO }
picker.pick(context, profile, (err, result) => { ... });
```

- **不申请 CAMERA 权限**（系统相机代拍，不需要）
- 先用 `picker.isSupported()` 判断，不支持时提示「当前设备不支持相机」而不是崩溃
- 用户取消 / 系统相机异常 → 静默回到未拍摄状态（可 `promptAction.showToast` 提示一句）
- 照片与视频都存 `result.resultUri` 到 `CheckInMedia`

### `pages/CheckInDetail.ets`

- 全屏查看打卡媒体：照片 `Image(uri)`，视频 `Video({ src: uri })`
- 媒体不可用时显示「打卡媒体已不可用」
- 右上角「完成」返回

## 坑（务必按此实现）

1. `Video` 组件的 `src` 用 `uri`（系统相册 URI 可直接播放）。
2. 媒体 URI 指向系统相册文件，**长期有效**，但用户手动删除相册照片后会失效 → 因此在 `CheckInDetail` 要有失效兜底文案。
3. 模拟器上 `CameraPicker` 会直接失败 → 必须真机验证。
4. 视频录制能力依设备而异，`isSupported()` 为 true 不代表 VIDEO 一定可用；VIDEO 调用失败要兜底提示。

## 禁止

- 不要申请 `ohos.permission.CAMERA`。
- 不要自己实现相机预览（用系统相机）。
- 不要把媒体文件复制到沙箱（直接存 uri，避免大文件 IO）。

## 自检

```bash
cd harmony
grep -n "cameraPicker\|CameraMediaType\|resultUri\|isSupported" entry/src/main/ets/pages/CheckIn.ets
grep -n "CAMERA" entry/src/main/module.json5 || echo "OK: 未申请相机权限"
grep -rnE "\bany\b|as any" entry/src/main/ets || true
```

## L1 编译

同前。

## L2a 模拟器（相机不可用，只验降级路径）

模拟器只有 Mock Camera HAL：`getCameraList()` 返回空、`CameraPicker` 大概率失败。

验收：
- 调用失败时**不崩溃**，出现「当前设备不支持相机」提示
- 「跳过」按钮始终可用，能正常返回首页
- `isSupported()` 返回 false 时不进入拍摄流程

## L2b 云调试真机（相机功能终验）

AGC 云调试申请真机（每日 24 小时免费），在真实设备上：

1. 燃烧结束 → 自动弹出打卡页
2. 拍照 → 预览 → 保存打卡 → 历史里该条显示有打卡标记
3. 录视频 → 预览能播放 → 保存
4. 重拍 → 回到未拍摄状态
5. 在系统相机里按返回取消 → 不崩溃，回到打卡页
6. 历史 → 查看打卡留念 → 能看照片与视频

---

## 可粘贴给执行模型的提示词

```
你是一个只会用 ArkTS/ArkUI 写 HarmonyOS 应用的开发助手。请实现「任务 10 · 相机打卡」。

必读：
- harmony/docs/API-NOTES.md 第 5 节（CameraPicker 用法与坑）
- harmony/docs/tasks/10-checkin.md
- 参照实现：EnlightenMe/Views/CheckInView.swift、CheckInDetailView.swift

硬约束：
1. 必须用系统 cameraPicker，不得申请 ohos.permission.CAMERA。
2. 必须 isSupported() 兜底 + 用户取消兜底，任何异常都不能崩溃。
3. 照片与视频统一存 resultUri，存进 CheckInMedia（kind + uri）。
4. 页面要覆盖「拍照 / 录视频 / 跳过 / 重拍 / 保存打卡」全部状态。
5. 禁止 any / as any；对象字面量先声明类型。

完成后输出：文件清单、关键代码、构建输出、自检输出、不确定点列表。
```
