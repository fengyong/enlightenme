import { audio } from '@kit.AudioKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { LevelMapper } from './LevelMapper';
import { PermissionUtil } from './PermissionUtil';

/**
 * 麦克风采集与实时电平。
 *
 * 与 iOS 版 AudioEngine.swift 行为一致：
 * - 同一路 PCM 同时驱动「音量电平」和「过程录音」，不重复开麦（系统只允许一个录音线程）。
 * - 电平做平滑（LevelMapper），避免火苗抖动得很难看。
 *
 * 注意：readData 回调运行在音频线程上，这里只做算术和转发，绝不做文件 IO。
 */
export class AudioEngine {
  /** 映射后的音量 0..1，用于驱动烛火与强度条。 */
  onLevel?: (level: number) => void;
  /** 包络采样点，带真实采集时刻（毫秒），用于 25Hz 时间轴重采样。 */
  onEnvelope?: (level: number, timeMs: number) => void;
  /** 原始 PCM 缓冲，交给录音写入器落盘。 */
  onBuffer?: (pcm: ArrayBuffer) => void;

  private capturer: audio.AudioCapturer | undefined = undefined;
  /** 正在进行的采集器释放动作；start() 会先等它结束，避免新旧采集器同时占用麦克风。 */
  private releasing: Promise<void> | undefined = undefined;
  private mapper: LevelMapper = new LevelMapper();

  /** 采样率：16kHz 单声道，兼顾电平灵敏度与文件体积（32KB/s）。 */
  static readonly SAMPLE_RATE: number = 16000;

  /** 申请麦克风权限。用户拒绝时返回 false，不抛异常。 */
  async requestPermission(context: common.UIAbilityContext): Promise<boolean> {
    return PermissionUtil.request(context, ['ohos.permission.MICROPHONE']);
  }

  /** 开始采集。重复调用是安全的。 */
  async start(): Promise<void> {
    if (this.capturer !== undefined) {
      return;
    }
    // 等上一个采集器彻底释放，再开新的：
    // 「刚暂停就继续」时旧采集器还在收尾，两个采集器会同时抢麦克风（mic busy）。
    const pending: Promise<void> = this.releasing ?? Promise.resolve();
    await pending;
    if (this.capturer !== undefined) {
      return;
    }
    const streamInfo: audio.AudioStreamInfo = {
      channels: audio.AudioChannel.CHANNEL_1,
      samplingRate: AudioEngine.SAMPLE_RATE,
      sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
      encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
    };
    const capturerInfo: audio.AudioCapturerInfo = {
      source: audio.SourceType.SOURCE_TYPE_VOICE_COMMUNICATION,
      capturerFlags: 0
    };
    const options: audio.AudioCapturerOptions = {
      streamInfo: streamInfo,
      capturerInfo: capturerInfo
    };

    try {
      const capturer: audio.AudioCapturer = await audio.createAudioCapturer(options);
      // ⚠️ 必须先赋值再 start：start 失败时 catch 里的 release() 才拿得到这个采集器，
      // 否则它永远不会被释放，麦克风一直被占着（下次点燃直接 mic busy）。
      this.capturer = capturer;
      capturer.on('readData', (buffer: ArrayBuffer) => {
        this.handleBuffer(buffer);
      });
      await capturer.start();
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      console.error(`启动麦克风采集失败：${err.code} ${err.message}`);
      await this.release();
      throw new Error(`启动麦克风采集失败：${err.code} ${err.message}`);
    }
  }

  /** 停止采集并释放底层资源。 */
  async stop(): Promise<void> {
    const capturer: audio.AudioCapturer | undefined = this.capturer;
    this.capturer = undefined;
    // 释放动作串行化：后一次 stop 会排在前面那次之后，
    // start() 通过 this.releasing 等到这里，保证同一时刻只有一个采集器。
    const previous: Promise<void> = this.releasing ?? Promise.resolve();
    const job: Promise<void> = previous.then(async (): Promise<void> => {
      if (capturer === undefined) {
        return;
      }
      try {
        await capturer.stop();
      } catch (error) {
        const err: BusinessError = error as BusinessError;
        console.error(`停止麦克风采集失败：${err.code} ${err.message}`);
      }
      try {
        capturer.off('readData');
      } catch (error) {
        console.error(`解绑 readData 失败：${(error as Error).message}`);
      }
      try {
        await capturer.release();
      } catch (error) {
        const err: BusinessError = error as BusinessError;
        console.error(`释放麦克风采集失败：${err.code} ${err.message}`);
      }
    });
    this.releasing = job;
    try {
      await job;
    } finally {
      if (this.releasing === job) {
        this.releasing = undefined;
      }
    }
  }

  /** 释放资源（未 start 过也安全）。 */
  async release(): Promise<void> {
    await this.stop();
    this.mapper.reset();
  }

  /** 重置电平滑动状态（每次点燃前调用）。 */
  resetLevelMapping(): void {
    this.mapper.reset();
  }

  /**
   * 处理一帧 PCM：算 RMS → 映射 → 转发。
   * 运行在音频线程，只做算术，不做 IO。
   */
  private handleBuffer(buffer: ArrayBuffer): void {
    const byteLength: number = buffer.byteLength;
    // S16LE 每帧 2 字节。万一拿到奇数长度的帧，截掉多余的 1 字节：
    // 否则 new Int16Array 会抛 RangeError，而且是在音频线程回调里抛，没人接得住。
    const usable: number = byteLength - (byteLength % 2);
    if (usable < 2) {
      return;
    }
    // 第三个参数是「元素个数」，不是字节数。
    const samples: Int16Array = new Int16Array(buffer, 0, usable / 2);
    let sum: number = 0;
    for (let i: number = 0; i < samples.length; i++) {
      const value: number = samples[i] / 32768;
      sum += value * value;
    }
    const rms: number = Math.sqrt(sum / samples.length);
    const mapped: number = this.mapper.map(rms);

    if (this.onBuffer !== undefined) {
      // 落盘字节数必须是偶数，否则后面的采样会整体错位半个字节。
      this.onBuffer(usable === byteLength ? buffer : buffer.slice(0, usable));
    }
    if (this.onEnvelope !== undefined) {
      this.onEnvelope(mapped, Date.now());
    }
    if (this.onLevel !== undefined) {
      this.onLevel(mapped);
    }
  }
}
