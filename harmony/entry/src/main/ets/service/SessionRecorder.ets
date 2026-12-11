import { CandleSession, createSessionId } from '../model/CandleSession';
import { AudioEngine } from './AudioEngine';
import { AudioStore } from './AudioStore';
import { AudioWriter } from './AudioWriter';

/**
 * 一个包络采样点。
 * - time：采样点在「活动时间轴」上的位置（秒，暂停时段已扣除）
 * - value：电平（0..255）
 */
interface EnvelopeSample {
  time: number;
  value: number;
}

/**
 * 记录一次燃烧：音量包络（均匀 25Hz 时间轴，用于驱动火焰回放）+ 过程录音（WAV）。
 *
 * 与 iOS 版 SessionRecorder.swift 的对应关系：
 * - 包络打点带真实采集时刻，落盘前按 25Hz 均匀时间轴重采样：
 *   主线程繁忙时不会丢采样，回放时长也与实际燃烧时长一致。
 * - 暂停期间的空白不计入时间轴（录音文件里同样没有这段），用 markPause/markResume 记账。
 * - 时间基准：iOS 用「秒」，鸿蒙侧统一用「毫秒」（Date.now()），
 *   在 sample/markPause/markResume 内部再折算成秒，保证与 25Hz 时间轴对齐。
 *
 * 录音格式的差别见 AudioWriter 注释：iOS 存 AAC(m4a)，鸿蒙侧 AudioCapturer 只产 PCM，
 * 因此存 WAV（16kHz / 单声道 / 16bit）。
 */
export class SessionRecorder {
  /** 包络时间轴频率：25Hz。 */
  readonly sampleRate: number = 25;

  private samples: EnvelopeSample[] = [];
  /** 首个采样点的时刻（毫秒），-1 表示还没开始采样。 */
  private originMs: number = -1;
  /** 累计暂停时长（毫秒），从时间轴里扣除。 */
  private accumulatedPauseMs: number = 0;
  /** 本次暂停开始的时刻（毫秒），-1 表示当前没在暂停。 */
  private pausedAtMs: number = -1;
  private isActive: boolean = false;

  private sessionId: string = '';
  private audioFileName: string | undefined = undefined;
  private paletteID: string | undefined = undefined;

  private writer: AudioWriter = new AudioWriter();

  /**
   * 开始一次录制。
   * @param paletteID 本次燃烧使用的蜡体配色 id（回放时用同一套颜色还原）
   */
  start(paletteID: string): void {
    this.samples = [];
    this.originMs = -1;
    this.accumulatedPauseMs = 0;
    this.pausedAtMs = -1;
    this.isActive = true;

    this.sessionId = createSessionId();
    this.audioFileName = undefined;
    this.paletteID = paletteID;

    const fileName: string = `${this.sessionId}.wav`;
    this.writer.start(AudioStore.pathFor(fileName), AudioEngine.SAMPLE_RATE);
    this.audioFileName = fileName;
  }

  /**
   * 写入原始 PCM（来自麦克风采集回调）。
   * AudioWriter 内部只入队，真正的落盘由定时器批量完成，不会阻塞采集线程。
   */
  write(pcm: ArrayBuffer): void {
    this.writer.write(pcm);
  }

  /**
   * 记录一个包络采样点，timeMs 为该点对应的真实采集时刻（毫秒）。
   * 运行在音频线程上，只做算术，不做文件 IO。
   */
  sample(level: number, timeMs: number): void {
    if (!this.isActive) {
      return;
    }
    // 与 iOS 一致：UInt8(min(255, max(0, level * 255)))，即截断取整。
    const value: number = Math.min(255, Math.max(0, Math.floor(level * 255)));
    if (this.originMs < 0) {
      this.originMs = timeMs;
    }
    const activeMs: number = timeMs - this.originMs - this.accumulatedPauseMs;
    const point: EnvelopeSample = { time: activeMs / 1000, value: value };
    this.samples.push(point);
  }

  /**
   * 燃烧暂停：暂停的这段时间不计入时间轴。
   * 重复调用只记第一次（与 iOS 的 guard pausedAt == nil 一致）。
   */
  markPause(timeMs: number): void {
    if (this.pausedAtMs >= 0) {
      return;
    }
    this.pausedAtMs = timeMs;
  }

  /**
   * 燃烧恢复：把暂停时长从时间轴里扣掉。
   * 当前没有处于暂停状态时直接忽略（与 iOS 一致）。
   */
  markResume(timeMs: number): void {
    if (this.pausedAtMs < 0) {
      return;
    }
    this.accumulatedPauseMs = this.accumulatedPauseMs + (timeMs - this.pausedAtMs);
    this.pausedAtMs = -1;
  }

  /**
   * 结束录制并返回会话记录。
   *
   * 同步返回（契约要求）：录音时长由 AudioWriter.finish() 给出的字节数折算，
   * 不需要 await。
   */
  finish(): CandleSession {
    this.isActive = false;

    const raw: EnvelopeSample[] = this.samples;
    const levels: number[] = this.resample(raw);
    const envelopeDuration: number = levels.length / this.sampleRate;

    // AudioWriter.finish() 返回已写入的 PCM 字节数；16bit 单声道 → 字节数 / (采样率 × 2) = 秒。
    const bytes: number = this.writer.finish();
    const audioDuration: number = bytes / (AudioEngine.SAMPLE_RATE * 2);

    let audioFileName: string | undefined = this.audioFileName;
    if (audioDuration <= 0 && audioFileName !== undefined) {
      // 没录到内容就不留空文件。
      AudioStore.delete(audioFileName);
      audioFileName = undefined;
    }

    const session: CandleSession = {
      id: this.sessionId,
      createdAt: Date.now(),
      duration: Math.max(envelopeDuration, audioDuration),
      sampleRate: this.sampleRate,
      levels: levels,
      audioFileName: audioFileName,
      paletteID: this.paletteID
    };
    return session;
  }

  /**
   * 把不等间隔的采样重采样到 25Hz 均匀时间轴：
   * 桶内取峰值（保留爆音），空桶沿用前值，首个空桶用 0。
   *
   * 与 iOS 版 SessionRecorder.resample 等价：
   * - 少于 2 个原始点时直接返回原始值序列
   * - count = round(时长秒数 × 25)
   * - slot = round((t - start) × 25)，slot 越界则跳过或终止
   */
  private resample(raw: EnvelopeSample[]): number[] {
    if (raw.length < 2) {
      const flat: number[] = [];
      for (let i: number = 0; i < raw.length; i++) {
        flat.push(raw[i].value);
      }
      return flat;
    }

    const start: number = raw[0].time;
    const duration: number = Math.max(0, raw[raw.length - 1].time - start);
    const count: number = Math.round(duration * this.sampleRate);
    if (count <= 0) {
      return [];
    }

    const result: number[] = [];
    const filled: boolean[] = [];
    for (let i: number = 0; i < count; i++) {
      result.push(0);
      filled.push(false);
    }

    for (let i: number = 0; i < raw.length; i++) {
      const point: EnvelopeSample = raw[i];
      const slot: number = Math.round((point.time - start) * this.sampleRate);
      if (slot < 0) {
        continue;
      }
      if (slot >= count) {
        break;
      }
      if (!filled[slot] || point.value > result[slot]) {
        result[slot] = point.value;
        filled[slot] = true;
      }
    }

    let last: number = 0;
    for (let i: number = 0; i < count; i++) {
      if (filled[i]) {
        last = result[i];
      } else {
        result[i] = last;
      }
    }
    return result;
  }
}
