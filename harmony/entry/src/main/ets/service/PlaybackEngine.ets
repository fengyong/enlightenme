import { fileIo as fs } from '@kit.CoreFileKit';
import { audio } from '@kit.AudioKit';
import { media } from '@kit.MediaKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { CandleSession } from '../model/CandleSession';
import { AudioStore } from './AudioStore';

/** 回放倍率候选值，与 iOS 版一致：1 / 2 / 4 / 10。 */
export const PLAYBACK_SPEEDS: number[] = [1, 2, 4, 10];

/** 引擎（AVPlayer）能接受的最大倍率；PlaybackSpeed 枚举最大只到 3×。 */
const MAX_ENGINE_SPEED: number = 3;

/** 等待 AVPlayer 状态切换的超时（毫秒）。 */
const AVPLAYER_STATE_TIMEOUT_MS: number = 5000;

/**
 * 回放引擎。
 *
 * 与 iOS `PlaybackEngine.swift` 行为一一对应：
 * - 时间轴由 `setInterval(50)` 推进，`elapsed += delta * speed`；
 *   画面（火焰亮度）永远按用户选择的倍率走，**即使音频被引擎钳制**，
 *   这与 iOS 版一致（原声比画面慢属预期，不修）。
 * - 火焰亮度由 `session.levels` 按 `time * sampleRate` 线性插值得到。
 * - 音频用 AVPlayer 播放（支持变速），万一设备打不开就退回 PCM 直放。
 *
 * 与 iOS 的差异（已知且刻意）：
 * - AVPlayer 的倍率是离散枚举且上限 3×，iOS 的 AVAudioPlayerNode 上限 4×，
 *   因此 4× / 10× 时鸿蒙侧原声会比画面更慢。
 */
@Observed
export class PlaybackEngine {
  /** 回放到当前时刻的音量强度 0..1，驱动火焰。 */
  level: number = 0;
  /** 回放进度 0..1。 */
  progress: number = 0;
  isPlaying: boolean = false;
  /** 本次记录是否带原声录音。 */
  hasAudio: boolean = false;
  /** 是否静音。 */
  isMuted: boolean = false;
  /** 回放倍率：1 / 2 / 4 / 10。 */
  speed: number = 1;
  /** 用户正在拖动进度条：此时时间轴暂停推进，避免进度条与画面抢位置。 */
  isScrubbing: boolean = false;

  private session: CandleSession | undefined = undefined;
  private player: media.AVPlayer | undefined = undefined;
  /** AVPlayer 使用的录音文件句柄，释放播放器时一并关闭。 */
  private playerFd: number = -1;
  private pcm: PcmAudioPlayer | undefined = undefined;
  private timerId: number = -1;
  /** 已回放的秒数。 */
  private elapsed: number = 0;
  /** 上一帧的时刻（毫秒）。 */
  private lastTickMs: number = 0;
  /** 载入令牌：异步准备音频时用来发现「这一次的载入已经作废」。 */
  private loadToken: number = 0;
  /** 等待 AVPlayer 到达指定状态的回调（与状态日志共用同一个监听器）。 */
  private stateWaiter: ((state: media.AVPlayerState) => void) | undefined = undefined;

  /** 载入一条会话并准备回放。 */
  load(session: CandleSession): void {
    this.stopTimer();
    this.releaseAudio();
    this.loadToken = this.loadToken + 1;
    this.session = session;
    this.elapsed = 0;
    this.progress = 0;
    this.level = 0;
    this.isPlaying = false;
    this.hasAudio = false;
    const name: string | undefined = session.audioFileName;
    if (name === undefined || name.length === 0) {
      return;
    }
    if (!AudioStore.exists(name)) {
      console.warn(`录音文件已不存在：${name}`);
      return;
    }
    this.prepareAudio(name, this.loadToken);
  }

  /** 开始播放（或从暂停处继续）。 */
  play(): void {
    const session: CandleSession | undefined = this.session;
    if (session === undefined || this.isPlaying) {
      return;
    }
    if (session.duration <= 0) {
      return;
    }
    if (this.elapsed >= session.duration) {
      // 已经播到结尾：回到开头重新播，音频也要一起倒回去。
      this.elapsed = 0;
      this.seekTo(0);
    }
    this.isPlaying = true;
    const player: media.AVPlayer | undefined = this.player;
    if (player !== undefined) {
      player.play().catch((err: BusinessError) => {
        console.error(`播放录音失败：${err.code} ${err.message}`);
      });
    } else if (this.pcm !== undefined) {
      this.pcm.play(this.elapsed);
    }
    this.startTimer();
  }

  /** 暂停。 */
  pause(): void {
    this.isPlaying = false;
    this.stopTimer();
    const player: media.AVPlayer | undefined = this.player;
    if (player !== undefined) {
      player.pause().catch((err: BusinessError) => {
        console.error(`暂停录音失败：${err.code} ${err.message}`);
      });
    } else if (this.pcm !== undefined) {
      this.pcm.pause();
    }
  }

  /** 停止：回到开头并暂停，画面回到未点燃状态。 */
  stop(): void {
    this.pause();
    this.elapsed = 0;
    this.progress = 0;
    this.level = 0;
    this.seekTo(0);
  }

  /** 跳到进度条对应的位置（0..1）。 */
  seek(fraction: number): void {
    const session: CandleSession | undefined = this.session;
    if (session === undefined || session.duration <= 0) {
      return;
    }
    const clamped: number = Math.max(0, Math.min(1, fraction));
    this.elapsed = clamped * session.duration;
    this.progress = clamped;
    this.level = this.sampleAt(this.elapsed);
    this.seekTo(this.elapsed);
  }

  /** 设置静音。 */
  setMuted(muted: boolean): void {
    this.isMuted = muted;
    this.applyVolume();
  }

  /** 设置回放倍率。 */
  setSpeed(speed: number): void {
    this.speed = speed;
    this.applySpeed();
  }

  /** 释放全部资源（页面 aboutToDisappear 时调用）。 */
  dispose(): void {
    this.stopTimer();
    this.loadToken = this.loadToken + 1;
    this.releaseAudio();
    this.session = undefined;
    this.isPlaying = false;
    this.progress = 0;
    this.level = 0;
  }

  // MARK: - 音频准备与释放

  /**
   * 准备音频：优先用 AVPlayer（能变速），打不开就退回 PCM 直放。
   * 两条路都失败时保持 hasAudio = false，画面照常回放。
   */
  private async prepareAudio(fileName: string, token: number): Promise<void> {
    const path: string = AudioStore.pathFor(fileName);
    try {
      await this.openWithAVPlayer(path);
      if (token !== this.loadToken) {
        // 期间已经换了别的会话（或页面已销毁）：刚开的播放器作废。
        this.releasePlayer();
        return;
      }
      this.hasAudio = true;
      this.applyVolume();
      this.applySpeed();
      this.syncLateAudio();
      return;
    } catch (error) {
      console.error(`AVPlayer 打不开录音，改用 PCM 直放：${(error as Error).message}`);
      this.releasePlayer();
    }
    if (token !== this.loadToken) {
      return;
    }
    try {
      const pcm: PcmAudioPlayer = new PcmAudioPlayer();
      const ready: boolean = await pcm.open(path);
      if (!ready || token !== this.loadToken) {
        pcm.release();
        return;
      }
      this.pcm = pcm;
      this.hasAudio = true;
      this.applyVolume();
      this.syncLateAudio();
    } catch (error) {
      console.error(`PCM 播放录音失败：${(error as Error).message}`);
    }
  }

  /**
   * 音频是「后到」的（用户已经点了播放，录音才准备好）：
   * 补上声音，从当前进度继续播。
   */
  private syncLateAudio(): void {
    if (!this.isPlaying) {
      return;
    }
    const player: media.AVPlayer | undefined = this.player;
    if (player !== undefined) {
      this.seekTo(this.elapsed);
      player.play().catch((err: BusinessError) => {
        console.error(`播放录音失败：${err.code} ${err.message}`);
      });
      return;
    }
    const pcm: PcmAudioPlayer | undefined = this.pcm;
    if (pcm !== undefined) {
      pcm.play(this.elapsed);
    }
  }

  /**
   * 用 AVPlayer 打开本地录音。
   *
   * AVPlayer 的 `url` 只能在 idle 状态设置，本地文件走 `fd://` 协议，
   * 不需要网络权限。
   */
  private async openWithAVPlayer(path: string): Promise<void> {
    const player: media.AVPlayer = await media.createAVPlayer();
    this.player = player;
    // ⚠️ AVPlayer 同一个事件类型只保留一个监听器，后注册的会覆盖先注册的。
    // 所以状态日志与「等待状态」必须共用这一个回调。
    player.on('stateChange', (state: media.AVPlayerState, reason: media.StateChangeReason) => {
      console.info(`录音播放状态：${state}（原因 ${reason}）`);
      const waiter: ((s: media.AVPlayerState) => void) | undefined = this.stateWaiter;
      if (waiter !== undefined) {
        waiter(state);
      }
    });
    player.on('error', (err: BusinessError) => {
      console.error(`录音播放出错：${err.code} ${err.message}`);
    });
    const file: fs.File = fs.openSync(path, fs.OpenMode.READ_ONLY);
    this.playerFd = file.fd;
    player.url = 'fd://' + file.fd;
    // ⚠️ 设置 url 只是「发起」切换，idle → initialized 是异步的；
    // 立刻 prepare() 会被拒（"only supports stopped/initialized"），必须等状态到位。
    await this.waitForState(player, 'initialized');
    await player.prepare();
  }

  /**
   * 等待 AVPlayer 进入指定状态。
   *
   * `player.url = ...` 之后状态是异步切换的，`prepare()` / `play()` 这类
   * 有状态前置条件的接口必须等状态到位再调用，否则会被引擎拒绝。
   */
  private waitForState(player: media.AVPlayer, target: media.AVPlayerState): Promise<void> {
    return new Promise((resolve: () => void, reject: (reason: Error) => void): void => {
      const timer: number = setTimeout(() => {
        this.stateWaiter = undefined;
        reject(new Error(`等待播放器状态 ${target} 超时，当前 ${player.state}`));
      }, AVPLAYER_STATE_TIMEOUT_MS);
      this.stateWaiter = (state: media.AVPlayerState): void => {
        if (state === 'error') {
          clearTimeout(timer);
          this.stateWaiter = undefined;
          reject(new Error('播放器进入 error 状态'));
          return;
        }
        if (state === target) {
          clearTimeout(timer);
          this.stateWaiter = undefined;
          resolve();
        }
      };
    });
  }

  /** 释放音频资源（播放器 + PCM + 文件句柄）。 */
  private releaseAudio(): void {
    this.releasePlayer();
    const pcm: PcmAudioPlayer | undefined = this.pcm;
    if (pcm !== undefined) {
      pcm.release();
      this.pcm = undefined;
    }
  }

  /** 释放 AVPlayer 并关闭录音文件句柄。 */
  private releasePlayer(): void {
    const player: media.AVPlayer | undefined = this.player;
    if (player !== undefined) {
      this.player = undefined;
      player.release().catch((err: BusinessError) => {
        console.error(`释放播放器失败：${err.code} ${err.message}`);
      });
    }
    if (this.playerFd >= 0) {
      try {
        fs.closeSync(this.playerFd);
      } catch (error) {
        console.error(`关闭录音文件失败：${(error as Error).message}`);
      }
      this.playerFd = -1;
    }
  }

  // MARK: - 音量与倍率

  private applyVolume(): void {
    const volume: number = this.isMuted ? 0 : 1;
    const player: media.AVPlayer | undefined = this.player;
    if (player !== undefined) {
      try {
        player.setVolume(volume);
      } catch (error) {
        console.error(`设置音量失败：${(error as Error).message}`);
      }
    }
    const pcm: PcmAudioPlayer | undefined = this.pcm;
    if (pcm !== undefined) {
      pcm.setVolume(volume);
    }
  }

  /**
   * 把用户选的倍率映射到引擎支持的离散倍率。
   *
   * AVPlayer 只认 PlaybackSpeed 枚举（0.25× / 0.5× / 0.75× / 1× / 1.25× /
   * 1.5× / 1.75× / 2× / 3×），4× 与 10× 都被钳到 3×，**不报错**——
   * 画面仍按用户选的倍率推进，这正是 iOS 版的行为。
   */
  private applySpeed(): void {
    const player: media.AVPlayer | undefined = this.player;
    if (player === undefined) {
      return;
    }
    const clamped: number = Math.min(MAX_ENGINE_SPEED, Math.max(1, this.speed));
    let target: media.PlaybackSpeed = media.PlaybackSpeed.SPEED_FORWARD_1_00_X;
    if (clamped >= 3) {
      target = media.PlaybackSpeed.SPEED_FORWARD_3_00_X;
    } else if (clamped >= 2) {
      target = media.PlaybackSpeed.SPEED_FORWARD_2_00_X;
    }
    try {
      player.setSpeed(target);
    } catch (error) {
      console.error(`设置倍速失败：${(error as Error).message}`);
    }
  }

  // MARK: - 时间轴

  /** 启动时间轴（50ms 一拍）。 */
  private startTimer(): void {
    this.stopTimer();
    this.lastTickMs = Date.now();
    this.timerId = setInterval(() => {
      this.tick();
    }, 50);
  }

  /** 停止时间轴。 */
  private stopTimer(): void {
    if (this.timerId >= 0) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
  }

  /** 时间轴走一拍。 */
  private tick(): void {
    const session: CandleSession | undefined = this.session;
    if (session === undefined || this.isScrubbing) {
      return;
    }
    const now: number = Date.now();
    const delta: number = (now - this.lastTickMs) / 1000;
    this.lastTickMs = now;
    this.elapsed = this.elapsed + delta * this.speed;
    const duration: number = session.duration;
    if (this.elapsed >= duration) {
      this.elapsed = duration;
      this.progress = 1;
      this.level = 0;
      this.pause();
      return;
    }
    this.progress = this.elapsed / duration;
    this.level = this.sampleAt(this.elapsed);
  }

  /** 让音频跳到指定时刻（秒）。 */
  private seekTo(seconds: number): void {
    const player: media.AVPlayer | undefined = this.player;
    if (player !== undefined) {
      try {
        player.seek(Math.round(seconds * 1000));
      } catch (error) {
        console.error(`跳转录音失败：${(error as Error).message}`);
      }
      return;
    }
    const pcm: PcmAudioPlayer | undefined = this.pcm;
    if (pcm !== undefined) {
      pcm.seek(seconds);
    }
  }

  /**
   * 按 `levels` 线性插值取某个时刻的音量强度（0..1）。
   *
   * `levels` 是 25Hz 的包络（取值 0..255），位置 = 时间 × 采样率。
   */
  private sampleAt(seconds: number): number {
    const session: CandleSession | undefined = this.session;
    if (session === undefined) {
      return 0;
    }
    const levels: number[] = session.levels;
    if (levels.length === 0) {
      return 0;
    }
    const position: number = seconds * session.sampleRate;
    const index: number = Math.floor(position);
    const fraction: number = position - index;
    const lastIndex: number = levels.length - 1;
    const currentIndex: number = Math.min(Math.max(index, 0), lastIndex);
    const current: number = levels[currentIndex] / 255;
    if (currentIndex + 1 > lastIndex) {
      return current;
    }
    const next: number = levels[currentIndex + 1] / 255;
    return current + (next - current) * fraction;
  }
}

/**
 * 录音兜底播放器：把 WAV 里的裸 PCM 直接喂给 AudioRenderer。
 *
 * 什么时候用：AVPlayer 打不开我们的 WAV（设备差异、编解码不支持）时，
 * 至少还能听到原声。自己写的 WAV 是标准 16bit PCM，读出来直接推给渲染器即可。
 *
 * 代价：不支持变速，声音按 1× 播放；进度条跳转用文件定位实现。
 */
class PcmAudioPlayer {
  private renderer: audio.AudioRenderer | undefined = undefined;
  private fd: number = -1;
  /** PCM 数据在文件里的起始偏移。 */
  private dataOffset: number = 0;
  private dataBytes: number = 0;
  private sampleRate: number = 16000;
  private channels: number = 1;
  /** 每帧字节数（声道数 × 每声道字节数）。 */
  private frameBytes: number = 2;
  /** 已播放的帧数。 */
  private position: number = 0;
  private volume: number = 1;
  private playing: boolean = false;

  /** 打开录音文件并准备渲染器。 */
  async open(path: string): Promise<boolean> {
    const file: fs.File = fs.openSync(path, fs.OpenMode.READ_ONLY);
    this.fd = file.fd;
    if (!this.parseHeader()) {
      return false;
    }
    const rendererInfo: audio.AudioRendererInfo = {
      usage: audio.StreamUsage.STREAM_USAGE_MUSIC,
      rendererFlags: 0
    };
    const channel: audio.AudioChannel = this.channels >= 2 ?
      audio.AudioChannel.CHANNEL_2 : audio.AudioChannel.CHANNEL_1;
    const options: audio.AudioRendererOptions = {
      streamInfo: {
        samplingRate: this.sampleRate,
        channels: channel,
        sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
        encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
      },
      rendererInfo: rendererInfo
    };
    const renderer: audio.AudioRenderer = await audio.createAudioRenderer(options);
    this.renderer = renderer;
    renderer.on('writeData', (data: ArrayBuffer) => {
      this.fill(data);
    });
    // 定位到 PCM 数据起点，后续按顺序读。
    this.seekFile(this.dataOffset);
    return true;
  }

  /** 从指定时刻（秒）开始播放。 */
  play(fromSeconds: number): void {
    const renderer: audio.AudioRenderer | undefined = this.renderer;
    if (renderer === undefined) {
      return;
    }
    this.position = Math.max(0, Math.floor(fromSeconds * this.sampleRate));
    this.playing = true;
    // ⚠️ 必须把文件指针挪到对应位置：fill() 是从当前文件位置顺序读的，
    // 不定位的话声音永远从头开始播，和画面全程对不上。
    this.seekFile(this.dataOffset + this.position * this.frameBytes);
    renderer.start().catch((err: BusinessError) => {
      console.error(`启动 PCM 播放失败：${err.code} ${err.message}`);
    });
  }

  /** 暂停。 */
  pause(): void {
    const renderer: audio.AudioRenderer | undefined = this.renderer;
    if (renderer === undefined) {
      return;
    }
    this.playing = false;
    renderer.pause().catch((err: BusinessError) => {
      console.error(`暂停 PCM 播放失败：${err.code} ${err.message}`);
    });
  }

  /** 跳到指定时刻（秒）。 */
  seek(seconds: number): void {
    this.position = Math.max(0, Math.floor(seconds * this.sampleRate));
    this.seekFile(this.dataOffset + this.position * this.frameBytes);
  }

  /** 移动文件读取指针。 */
  private seekFile(offset: number): void {
    if (this.fd < 0) {
      return;
    }
    try {
      fs.lseek(this.fd, offset, fs.WhenceType.SEEK_SET);
    } catch (error) {
      console.error(`定位录音失败：${(error as Error).message}`);
    }
  }

  /** 设置音量（0..1）。 */
  setVolume(volume: number): void {
    this.volume = volume;
    const renderer: audio.AudioRenderer | undefined = this.renderer;
    if (renderer === undefined) {
      return;
    }
    renderer.setVolume(volume).catch((err: BusinessError) => {
      console.error(`设置 PCM 音量失败：${err.code} ${err.message}`);
    });
  }

  /** 释放渲染器与文件句柄。 */
  release(): void {
    const renderer: audio.AudioRenderer | undefined = this.renderer;
    if (renderer !== undefined) {
      this.renderer = undefined;
      renderer.release().catch((err: BusinessError) => {
        console.error(`释放 PCM 渲染器失败：${err.code} ${err.message}`);
      });
    }
    if (this.fd >= 0) {
      try {
        fs.closeSync(this.fd);
      } catch (error) {
        console.error(`关闭录音文件失败：${(error as Error).message}`);
      }
      this.fd = -1;
    }
  }

  /** 渲染器要数据：把 PCM 填进缓冲区。 */
  private fill(data: ArrayBuffer): void {
    const target: Uint8Array = new Uint8Array(data);
    if (!this.playing || this.fd < 0) {
      // 没在播就填静音，避免缓冲区欠载出杂音。
      target.fill(0);
      return;
    }
    const frames: number = Math.floor(target.length / this.frameBytes);
    const want: number = frames * this.frameBytes;
    if (want <= 0) {
      target.fill(0);
      return;
    }
    const buffer: ArrayBuffer = new ArrayBuffer(want);
    let read: number = 0;
    try {
      read = fs.readSync(this.fd, buffer, { length: want });
    } catch (error) {
      console.error(`读取 PCM 失败：${(error as Error).message}`);
      target.fill(0);
      return;
    }
    if (read <= 0) {
      // 录音读完了：停止并填静音。
      this.playing = false;
      target.fill(0);
      return;
    }
    target.set(new Uint8Array(buffer, 0, read));
    this.position = this.position + Math.floor(read / this.frameBytes);
  }

  /**
   * 解析 WAV 头：找 fmt 块（采样率/声道/位深）与 data 块（数据起点与长度）。
   */
  private parseHeader(): boolean {
    const head: ArrayBuffer = new ArrayBuffer(4096);
    let read: number = 0;
    try {
      read = fs.readSync(this.fd, head, { length: 4096 });
    } catch (error) {
      console.error(`读取录音头失败：${(error as Error).message}`);
      return false;
    }
    if (read < 12) {
      return false;
    }
    const view: DataView = new DataView(head);
    if (this.chunkId(view, 0) !== 'RIFF' || this.chunkId(view, 8) !== 'WAVE') {
      console.error('录音文件不是标准 WAV，无法直放');
      return false;
    }
    let offset: number = 12;
    while (offset + 8 <= read) {
      const id: string = this.chunkId(view, offset);
      const size: number = view.getUint32(offset + 4, true);
      const body: number = offset + 8;
      if (id === 'fmt ') {
        if (body + 16 > read) {
          return false;
        }
        this.channels = view.getUint16(body + 2, true);
        this.sampleRate = view.getUint32(body + 4, true);
        const bits: number = view.getUint16(body + 14, true);
        this.frameBytes = Math.max(1, this.channels * Math.floor(bits / 8));
      } else if (id === 'data') {
        this.dataOffset = body;
        this.dataBytes = size;
        break;
      }
      offset = body + size + (size % 2);
    }
    if (this.dataOffset <= 0 || this.dataBytes <= 0 || this.frameBytes <= 0) {
      return false;
    }
    return true;
  }

  /** 取 4 字节的块标识。 */
  private chunkId(view: DataView, offset: number): string {
    let text: string = '';
    for (let i: number = 0; i < 4; i++) {
      text = text + String.fromCharCode(view.getUint8(offset + i));
    }
    return text;
  }
}
