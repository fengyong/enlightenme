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
    const streamInfo: audio.AudioStreamInfo = {
      channels: audio.AudioChannel.CHANNEL_1,
      samplingRate: AudioEngine.SAMPLE_RATE,
      sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
      encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
    };
    const capturerInfo: audio.AudioCapturerInfo = {
      usage: audio.StreamUsage.STREAM_USAGE_VOICE_COMMUNICATION,
      sourceType: audio.SourceType.SOURCE_TYPE_VOICE_COMMUNICATION,
      rendererFlags: 0
    };
    const options: audio.AudioCapturerOptions = {
      streamInfo: streamInfo,
      capturerInfo: capturerInfo
    };

    try {
      const capturer: audio.AudioCapturer = await audio.createAudioCapturer(options);
      capturer.on('readData', (buffer: ArrayBuffer) => {
        this.handleBuffer(buffer);
      });
      await capturer.start();
      this.capturer = capturer;
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      console.error(`启动麦克风采集失败：${err.code} ${err.message}`);
      await this.release();
      throw error;
    }
  }

  /** 停止采集并释放底层资源。 */
  async stop(): Promise<void> {
    const capturer: audio.AudioCapturer | undefined = this.capturer;
    this.capturer = undefined;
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
    if (buffer.byteLength < 2) {
      return;
    }
    const samples: Int16Array = new Int16Array(buffer);
    let sum: number = 0;
    for (let i: number = 0; i < samples.length; i++) {
      const value: number = samples[i] / 32768;
      sum += value * value;
    }
    const rms: number = Math.sqrt(sum / samples.length);
    const mapped: number = this.mapper.map(rms);

    if (this.onBuffer !== undefined) {
      this.onBuffer(buffer);
    }
    if (this.onEnvelope !== undefined) {
      this.onEnvelope(mapped, Date.now());
    }
    if (this.onLevel !== undefined) {
      this.onLevel(mapped);
    }
  }
}
