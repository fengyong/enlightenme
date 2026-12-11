# 任务 07 · 燃烧状态机

**依赖**：任务 04、05、06 ｜ **产出**：`viewmodel/CandleViewModel.ets`

## 必须完成

### `viewmodel/CandleViewModel.ets`

`@Observed export class CandleViewModel`，字段与方法见 `CONTRACT.md` 第 4 节。

行为必须与 iOS `EnlightenMe/ViewModels/CandleViewModel.swift` 一致：

#### ignite()

1. 先判断隐私是否已同意（未同意 → 直接返回，不申请权限）
2. `await audio.requestPermission()`；失败 → `showPermissionAlert = true` 并返回
3. `audio.resetLevelMapping()`
4. `await audio.start()`；同时 `recorder.start(paletteID)`，订阅 `audio.onBuffer/onEnvelope/onLevel` 转发给 recorder
5. `burnStartDate = Date.now()`；`remaining = totalDuration`；`phase = 'burning'`
6. `await motion.start()`（失败不阻塞，忽略返回值）
7. 启动倒计时 `setInterval(500)`（**必须在 `aboutToBeDeleted`/停止时 clearInterval**）
8. 屏幕常亮：`window.getLastWindow(ctx).setWindowKeepScreenOn(true)`

#### pause() / resume()

- 暂停：`isPaused = true`，`pauseStartDate = Date.now()`，`recorder.markPause(now)`，`audio.stop()`，停计时器，`level = 0`，关常亮
- 恢复：`burnStartDate += (now - pauseStartDate)`（把暂停时长补回去），`recorder.markResume(now)`，`await audio.start()`，重启计时器，开常亮

#### 翻面联动

- `motion.onFaceDownChanged` 回调里：
  - 翻下 → 若正在燃烧且未暂停 → 记 `pausedByMotion = true` 并 pause()
  - 翻回 → **仅当 `pausedByMotion` 为 true** 才 resume()；手动暂停后翻回不得自动恢复
- 翻下时 `isFaceDown = true` 并关闭常亮（允许自动锁屏）

#### finishBurn()（燃尽或熄灭）

1. 停计时器、`audio.stop()`、关常亮
2. `const session = recorder.finish()`；`if (session.duration > 0.5)` → `store.save(session)`、`sessions = store.sessions`、`checkinSession = session`、`showCheckIn = true`
3. 复位：`phase = 'idle'`、`remaining = totalDuration`、`level = 0`、`motion.stop()`

#### 其它

- `remainingText`：`MM:SS`（四舍五入到秒，`String.format` 风格用 `padStart`）
- `progress`：`1 - remaining / totalDuration`
- `updateBurnMinutes(minutes)`：钳制 1..240，写 `Preferences`（key `burnDurationMinutes`）
- `updatePalette(p)`：写 `Preferences`（key `candlePaletteID`）
- `deleteSession(id)`：同时删除音频文件与打卡媒体（`AudioStore.delete` / `MediaStore.delete`），再删记录
- `attachCheckin(media)` / `skipCheckin()`：更新会话并写盘

### 生命周期

- 提供 `dispose()`：清定时器、停 audio、停 motion、解绑回调。页面 `aboutToDisappear` 调用。

## 禁止

- 不要用 `setTimeout` 链做计时（用 `setInterval` + `clearInterval`）。
- 不要在 `aboutToAppear` 里申请权限。
- 不要在 ViewModel 里引用 UI 组件（只通过回调）。

## 自检

```bash
cd harmony
grep -n "setInterval\|clearInterval\|dispose" entry/src/main/ets/viewmodel/CandleViewModel.ets
grep -n "pausedByMotion\|markPause\|markResume\|setWindowKeepScreenOn" entry/src/main/ets/viewmodel/CandleViewModel.ets
grep -rnE "\bany\b|as any" entry/src/main/ets || true
```

## L1 编译

同前。

## L2 真机

1. 点燃 → 倒计时正常走
2. 暂停 → 继续 → 剩余时间正确（不跳变）
3. 翻面 → 暂停 → 翻回 → 继续
4. 熄灭 → 弹打卡页 → 跳过后回首页，历史里出现记录
5. 杀进程重开 → 时长与配色设置被记住

---

## 可粘贴给执行模型的提示词

```
你是一个只会用 ArkTS/ArkUI 写 HarmonyOS 应用的开发助手。请实现「任务 07 · 燃烧状态机」。

必读：
- harmony/docs/CONTRACT.md 第 4 节（CandleViewModel 字段与方法签名）
- harmony/docs/tasks/07-viewmodel.md
- 参照实现：EnlightenMe/ViewModels/CandleViewModel.swift（状态流转必须等价）

硬约束：
1. ignite() 里申请权限前必须检查隐私同意状态。
2. 计时用 setInterval + clearInterval，禁止 setTimeout 链；ViewModel 必须提供 dispose()。
3. 翻面自动恢复仅在 pausedByMotion 为 true 时生效，手动暂停优先。
4. 暂停时长必须从剩余时间里补回。
5. 禁止 any / as any；对象字面量先声明类型；@Observed 类里不要用 @State。

完成后输出：文件清单、关键代码、构建输出、自检输出、不确定点列表。
```
