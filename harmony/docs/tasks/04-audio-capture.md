# 任务 04 · 麦克风采集与实时电平

**依赖**：任务 03 ｜ **产出**：`service/LevelMapper.ets`、`service/AudioEngine.ets`、`service/AudioWriter.ets`

## 必须完成

### 1. `service/LevelMapper.ets`

与 iOS `EnlightenMe/Services/LevelMapper.swift` 数值完全一致：

```ts
export class LevelMapper {
  attack: number = 0.55;
  release: number = 0.09;
  gain: number = 5.0;
  floor: number = 0.02;
  private smoothed: number = 0;
  map(rawRMS: number): number {
    const boosted = Math.min(1, Math.max(0, (rawRMS - this.floor) * this.gain));
    const coefficient = boosted > this.smoothed ? this.attack : this.release;
    this.smoothed += (boosted - this.smoothed) * coefficient;
    return this.smoothed;
  }
  reset(): void { this.smoothed = 0; }
}
```

### 2. `service/AudioEngine.ets`

- 三个回调：`onLevel`、`onEnvelope`、`onBuffer`（签名见 `CONTRACT.md`）。
- `requestPermission()`：用 `PermissionUtil.request` 申请 `ohos.permission.MICROPHONE`，返回是否成功。
- `start()`：
  - 用 `API-NOTES.md` 第 2 节的参数创建 `AudioCapturer`（16000Hz / CHANNEL_1 / S16LE / RAW）
  - `on('readData', cb)`：把 PCM 转成 RMS → `mapper.map(rms)` →
    - `onLevel(mapped)`
    - `onEnvelope(mapped, Date.now())`
    - `onBuffer(buffer)`（原始 ArrayBuffer，交给任务 05 写文件）
  - `await capturer.start()`
- `stop()`：`await capturer.stop()`，然后 `capturer.off('readData')`，`await capturer.release()`，置空引用。
- `release()`：若仍在运行先 `stop()`。
- **性能要求**：`readData` 回调里只做 RMS 计算和转发，**不做文件写入**（文件写放在任务 05 的缓冲机制里）。
- RMS 计算：把 ArrayBuffer 视作 `Int16Array`，归一化除以 `32768`，算均方根。

### 3. `service/AudioWriter.ets`

- `start(path)`：`fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE)`，写 44 字节占位 WAV 头（`API-NOTES.md` 第 3 节的 `buildWavHeader(0, 16000)`）。
- `write(pcm)`：把 PCM 追加写入文件，累计字节数。
- `finish()`：用 `fs.writeSync(fd, header, { offset: 0, length: 44 })` **回写**真实长度的 WAV 头，关闭 fd，返回累计 PCM 字节数。
- `stop()`：关闭 fd（不写头）。
- 写文件用**异步 + 队列**：在 `write()` 里把数据放进数组，由一个 `setInterval(100)` 或 `Promise` 链负责批量落盘，避免在音频线程同步写。
  - 更简单的做法：每 20 次回调批量写一次。**不要**每回调都同步写文件。

### 4. 与任务 07 的接口对接预留

- `AudioEngine` 不直接管文件；由 `SessionRecorder` 订阅 `onBuffer` / `onEnvelope`（任务 05）。

## 禁止

- 不要同时开 `AudioCapturer` 和 `AVRecorder`。
- 不要在 `readData` 回调里做同步文件 IO。
- 不要引入三方 SDK。

## 自检

```bash
cd harmony
grep -n "SAMPLE_RATE\|CHANNEL_1\|SAMPLE_FORMAT_S16LE\|ENCODING_TYPE_RAW" entry/src/main/ets/service/AudioEngine.ets
grep -n "0.55\|0.09\|5.0\|0.02" entry/src/main/ets/service/LevelMapper.ets
grep -n "readData\|off('readData')\|release()" entry/src/main/ets/service/AudioEngine.ets
grep -rnE "\bany\b|as any" entry/src/main/ets || true
```

## L1 编译

同前。

## L2a 模拟器（麦克风可用）

模拟器会把**你电脑的麦克风**透传给应用，AudioCapturer 可正常工作（前提：Mac 已接麦克风，且「系统设置 > 隐私与安全性 > 麦克风」允许 DevEco Studio 访问）。

临时在 `Index.ets` 加一个「测试采集」按钮：开始 → 打印每 200ms 的电平值 → 停止。

```bash
hdc shell hilog | grep -i candle
```

验收：
- 安静环境电平接近 0；对着麦克风说话/拍手时明显上升
- 若模拟器报「采样参数不支持」，把 `AudioCapturer` 参数临时改成 `SAMPLE_RATE_48000` + `CHANNEL_2` 再试（只影响参数，其余逻辑不变，并在交付说明里写明）
- 停止后无残留日志、无崩溃
- `hdc file recv` 拉出写出的 wav 文件

**验证完把测试按钮删掉。**

## L2b 云调试真机（录音真实性终验）

用 AGC 云调试申请真机：真实麦克风录一段，确认 `afinfo` 时长正常、回放能听到内容、波形包络与真实环境声一致。

---

## 可粘贴给执行模型的提示词

```
你是一个只会用 ArkTS/ArkUI 写 HarmonyOS 应用的开发助手。请实现「任务 04 · 麦克风采集与实时电平」。

必读：
- harmony/docs/CONTRACT.md 第 3 节（LevelMapper / AudioEngine / AudioWriter 签名）
- harmony/docs/API-NOTES.md 第 2、3 节（AudioCapturer 与 WAV 写入）
- harmony/docs/tasks/04-audio-capture.md
- 参照实现：EnlightenMe/Services/AudioEngine.swift、LevelMapper.swift、AudioFileWriter.swift

硬约束：
1. LevelMapper 的 4 个常量与算法必须与 iOS 完全一致。
2. readData 回调里禁止同步文件 IO；文件写入必须批量/异步。
3. stop() 必须同时 off('readData') 并 release()。
4. WAV 必须是 44 字节标准头，结束时回写长度；回写失败要有兜底方案并在说明里写明。
5. 禁止 any / as any；对象字面量先声明类型；禁止 Function 类型。

完成后输出：文件清单、关键代码、构建输出、自检输出、不确定点列表。
```
