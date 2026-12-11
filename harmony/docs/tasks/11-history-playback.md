# 任务 11 · 历史 / 日历 / 回放

**依赖**：任务 05、10 ｜ **产出**：`pages/History.ets`、`pages/Playback.ets`、`service/PlaybackEngine.ets`

## 必须完成

### 1. `service/PlaybackEngine.ets`

对应 iOS `EnlightenMe/Services/PlaybackEngine.swift` + `RecordingPlayer.swift`：

- 字段：`level`、`progress`、`isPlaying`、`hasAudio`、`isMuted`、`speed`
- `load(session)`：读 `session.audioFileName` → `AudioStore.pathFor` → 用 `media.AVPlayer` 载入（`url = 'fd://' + fd`，`prepare()` 成功即 `hasAudio = true`）；
  AVPlayer 打不开时退回 `audio.AudioRenderer` 直放裸 PCM（保底有声音，但不支持变速）
- `play()` / `pause()` / `stop()` / `seek(fraction)`
- `speed` 可选 1 / 2 / 4 / 10：
  - `player.setSpeed(media.PlaybackSpeed.…)`（引擎只认离散倍率，**最大 3×**，超出被钳制，不要报错，与 iOS 版行为一致）
  - ⚠️ 本 SDK 的 `@kit.AudioKit` **没有** `audio.createAudioPlayer`，文件播放必须用 `@kit.MediaKit` 的 `media.AVPlayer`
- 时间轴推进：用 `setInterval(50)` 推进 `elapsed += delta * speed`（即使音频被钳制，画面也按 10× 走，与 iOS 一致）
  - `elapsed` 到达 `session.duration` → 自动暂停、progress = 1
- `level`：按 `session.levels` 线性插值（位置 = `time * sampleRate`，取相邻两点插值），驱动回放时的火焰
- `isMuted` → `player.setVolume(0)` / `setVolume(1)`
- 清理：`dispose()` 里 `clearInterval` + `player.release()` + `closeSync(fd)`

### 2. `pages/History.ets`

> 创建页面后，**必须**把 `pages/History` 与 `pages/Playback` 加进 `entry/src/main/resources/base/profile/main_pages.json` 的 `src` 数组。

对应 iOS `EnlightenMe/Views/HistoryView.swift` + `CheckInCalendarView.swift`：

- 顶部：**打卡日历**（每月网格）
  - 星期表头固定中文、从周一开始？——**注意**：iOS 版是「周日开头」（`firstWeekday = 1`），鸿蒙版保持一致，**周日、周一、周二…**
  - 有打卡的日期下方显示小圆点，最多 3 个，颜色 = 那次燃烧的配色 `swatch()`
  - 今天高亮；有记录的日子文字更亮、无记录的压暗（但仍要满足对比度 ≥ 4.5:1，正文不低于 0.6）
  - 月份标题格式「2026年12月」；左右箭头翻月，**不能翻到未来**
- 下面是会话列表（`List` + `ForEach`）：
  - 左侧图标：有打卡用相机图标（蓝色），否则火焰图标（橙色）
  - 主文本：日期时间（格式 `2026年12月11日 21:08`）；副文本：`时长 MM:SS`
  - 右侧有录音时显示波形图标
  - 点击进入回放页
  - 长按或左滑删除 → 同时删除音频文件与打卡媒体
- 空列表时显示友好空态：「暂无记录」+「点燃一次蜡烛后即可在此回放。」

### 3. `pages/Playback.ets`

对应 iOS `EnlightenMe/Views/PlaybackView.swift`：

- 全屏 `CandleCanvas`（`isLit = isPlaying || progress > 0`，`palette = session.palette`）
- 底部控件：
  - 进度条（`Slider`，0..1）→ `engine.seek()`
  - 左右时间：`当前 MM:SS` / `总时长 MM:SS`
  - 有录音时显示「含原声录音」+ 静音/取消静音按钮
  - 两个按钮：播放/暂停、停止
  - 倍率选择：1× / 2× / 4× / 10×
  - 有打卡时显示「查看打卡留念」→ 跳 `pages/CheckInDetail`（或用弹窗展示）
- 页面 `aboutToAppear` → `engine.load(session)`；`aboutToDisappear` → `engine.dispose()`

## 禁止

- 不要引入三方播放器。
- 不要把录音文件解码成 base64 放进内存。
- 不要在 `ForEach` 里用 `index` 作为 key（用 `session.id`）。

## 自检

```bash
cd harmony
grep -n "setSpeed\|setInterval\|clearInterval\|release()" entry/src/main/ets/service/PlaybackEngine.ets
grep -n "周日\|周一\|周三" entry/src/main/ets/pages/History.ets
grep -rnE "\bany\b|as any" entry/src/main/ets || true
```

## L1 编译

同前。

## L2 真机

1. 历史页显示日历，有打卡的日子有彩色圆点
2. 翻月正常，不能翻到未来
3. 点开一条 → 回放页：火焰随包络变化 + 原声播放
4. 拖进度条 → 画面与声音同步跳转
5. 倍率 4× / 10× 生效（10× 时音频可能略慢，属预期）
6. 静音 / 取消静音生效
7. 删除一条记录 → 列表与文件都被清掉

---

## 可粘贴给执行模型的提示词

```
你是一个只会用 ArkTS/ArkUI 写 HarmonyOS 应用的开发助手。请实现「任务 11 · 历史 / 日历 / 回放」。

必读：
- harmony/docs/CONTRACT.md 第 3、5 节（PlaybackEngine 签名与页面职责）
- harmony/docs/API-NOTES.md 第 6 节（音频播放）
- harmony/docs/tasks/11-history-playback.md
- 参照实现：EnlightenMe/Views/HistoryView.swift、CheckInCalendarView.swift、PlaybackView.swift、Services/PlaybackEngine.swift

硬约束：
1. 星期表头固定中文且周日开头；圆点颜色取当次配色，最多 3 个；不能翻到未来月份。
2. 音频用 `@kit.MediaKit` 的 `media.AVPlayer`（本 SDK 的 audio 模块没有 AudioPlayer）；
   setSpeed 超上限会被钳制，不要报错。
3. 画面时间轴按 speed 推进（10× 时画面快于声音，与 iOS 版一致，属预期行为）。
4. 回放时火焰亮度必须由 levels 插值驱动。
5. 删除记录要同时删音频文件与打卡媒体。
6. 禁止 any / as any；对象字面量先声明类型；ForEach 用 session.id 作 key。

完成后输出：文件清单、关键代码、构建输出、自检输出、不确定点列表。
```
