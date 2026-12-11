# 任务 05 · 会话录制与包络重采样

**依赖**：任务 04 ｜ **产出**：`service/SessionRecorder.ets`

## 必须完成

### `service/SessionRecorder.ets`

与 iOS `EnlightenMe/Services/SessionRecorder.swift` 行为一致：

- `sampleRate = 25`（包络时间轴频率）
- 内部维护：`samples: Array<{time: number, value: number}>`、`origin`、`accumulatedPause`、`pausedAt`、`isActive`
- `start(paletteID)`：
  - 清空状态；生成 session id（16 位 hex）
  - 计算录音路径：`AudioStore.directory() + '/' + id + '.wav'`
  - `await audioWriter.start(path)`（`AudioWriter` 在任务 04 已实现）
  - 记录 `paletteID`
- `write(pcm)`：把 PCM 交给 `AudioWriter.write(pcm)`（异步批量落盘）
- `sample(level, timeMs)`：
  - `value = clamp(round(level * 255), 0, 255)`
  - 第一个采样点记录 `origin = timeMs`
  - `active = timeMs - origin - accumulatedPause`（毫秒）
  - 追加 `{time: active, value}`
- `markPause(timeMs)` / `markResume(timeMs)`：
  - 暂停：`pausedAt = timeMs`（只记第一次）
  - 恢复：`accumulatedPause += timeMs - pausedAt`
- `finish(): CandleSession`：
  - `levels = resample(samples)`（见下）
  - `envelopeDuration = levels.length / 25`
  - `audioDuration = await audioWriter.finish()` 换算成秒 → **注意 finish 是异步**：
    - 若 `finish()` 必须同步返回，就把 `audioWriter.finish()` 改为同步版本，或把 `SessionRecorder.finish()` 设计成 `async finish(): Promise<CandleSession>`（**契约里是同步**，若必须改成 async 请在交付说明里提出并同步修改 CONTRACT.md）
  - 录音时长为 0 → 删除文件，`audioFileName` 置 undefined
  - 返回 `CandleSession { id, createdAt: Date.now(), duration: max(envelopeDuration, audioDuration), sampleRate: 25, levels, audioFileName, paletteID }`

### 重采样规则（与 iOS 一致）

- 目标：`count = round(duration_seconds * 25)`
- 每个原始采样点落到 `slot = round((t - start) * 25)`；**桶内取最大值**
- 空桶沿用前一个值（首桶用 0）
- 若原始点少于 2 个，直接返回原始值数组

## 禁止

- 不要把 `levels` 存成 base64 字符串（体积会爆）；必须是 `number[]`。
- 不要在 `sample()` 里做文件 IO。

## 自检

```bash
cd harmony
grep -n "25" entry/src/main/ets/service/SessionRecorder.ets | head
grep -n "accumulatedPause\|markPause\|markResume" entry/src/main/ets/service/SessionRecorder.ets
grep -rnE "\bany\b|as any" entry/src/main/ets || true
```

## L1 编译

同前。

## L2 真机

- 点燃 30 秒 → 熄灭 → 历史里出现一条记录
- `levels.length` ≈ 燃烧秒数 × 25（30 秒 ≈ 750）
- 拉出 `candle_sessions.json` 检查 `levels` 是数字数组、`duration` 合理
- wav 文件能被 macOS 的 `afinfo` 识别：`afinfo xxx.wav` 显示时长与采样率 16000/单声道/16bit
- 暂停 10 秒再继续 → 有效时长应减少约 10 秒（暂停不计入）

---

## 可粘贴给执行模型的提示词

```
你是一个只会用 ArkTS/ArkUI 写 HarmonyOS 应用的开发助手。请实现「任务 05 · 会话录制与包络重采样」。

必读：
- harmony/docs/CONTRACT.md 第 3 节（SessionRecorder 签名）
- harmony/docs/tasks/05-session-recorder.md
- 参照实现：EnlightenMe/Services/SessionRecorder.swift（重采样与暂停记账逻辑必须等价）

硬约束：
1. levels 必须是 number[]（0..255），25Hz 均匀时间轴，桶内取峰值、空桶沿用前值。
2. 暂停时段不计入时间轴（markPause/markResume）。
3. 禁止 any / as any；对象字面量先声明类型；禁止 Function 类型；数组泛型要显式。
4. 如果 CONTRACT.md 里 SessionRecorder.finish() 的同步/异步签名与实现冲突，优先保证「finish 内部能拿到录音时长」，并在交付说明里明确提出契约修改点。

完成后输出：文件清单、关键代码、构建输出、自检输出、不确定点列表。
```
