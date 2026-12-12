import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { CandlePalette } from '../model/CandlePalette';
import { CandleSession } from '../model/CandleSession';
import { CheckInMedia } from '../model/CheckInMedia';
import { abilityContext } from '../service/AppContext';
import { AudioEngine } from '../service/AudioEngine';
import { AudioStore } from '../service/AudioStore';
import { MediaStore } from '../service/MediaStore';
import { MotionObserver } from '../service/MotionObserver';
import { PrivacyStore } from '../service/PrivacyStore';
import { SessionRecorder } from '../service/SessionRecorder';
import { SessionStore } from '../service/SessionStore';

const PREFS_NAME: string = 'candle_settings';
const KEY_BURN_MINUTES: string = 'burnDurationMinutes';
const KEY_PALETTE_ID: string = 'candlePaletteID';

/**
 * 燃烧状态机。
 *
 * 与 iOS `CandleViewModel.swift` 的行为一一对应：
 * - 点燃 → 倒计时 → 燃尽或熄灭 → 弹出打卡 → 回到待点燃界面。
 * - 暂停有两种来源：用户手动暂停、手机翻面朝下自动暂停。
 *   翻面暂停在翻回后自动继续；手动暂停优先级更高，翻回来也不会自动恢复。
 * - 暂停时长从剩余时间里扣掉，恢复后倒计时不会跳变。
 *
 * 状态由页面以 `@State` 持有本类实例（@Observed），
 * 属性变化会触发页面刷新；因此所有对状态字段的赋值都发生在 ArkTS 主线程上
 * （AudioCapturer 的 readData 回调与传感器回调都被派发到 ArkTS 主线程）。
 */
@Observed
export class CandleViewModel {
  /** idle = 待点燃；burning = 燃烧中。 */
  phase: 'idle' | 'burning' = 'idle';
  /** 当前音量强度 0..1，驱动烛火与强度条。 */
  level: number = 0;
  /** 剩余秒数。 */
  remaining: number = 0;
  isPaused: boolean = false;
  /** 手机当前是否翻面朝下。 */
  isFaceDown: boolean = false;
  /** 燃烧时长（分钟），1..240。 */
  burnMinutes: number = 30;
  /** 蜡体配色。 */
  palette: CandlePalette = CandlePalette.palette();
  /** 历史记录，按时间倒序。 */
  sessions: CandleSession[] = [];
  /** 麦克风不可用时置 true，页面弹提示。 */
  showPermissionAlert: boolean = false;
  /**
   * 麦克风提示的原因。
   * - permission：权限没拿到 → 引导用户去系统设置开权限；
   * - busy：权限是有的，但麦克风被别的应用占着 → 去设置也没用，得让用户稍后重试。
   */
  permissionAlertReason: 'permission' | 'busy' = 'permission';
  /**
   * 正在点燃（等权限 + 开麦）。
   *
   * 点燃是异步的：在这段时间里 phase 仍然是 idle，界面上「点燃蜡烛」按钮还能再点。
   * 不加这把锁，连点两次会开出两个采集器、并把第一次的录音掐断。
   */
  starting: boolean = false;
  /** 熄灭后是否弹打卡页。 */
  showCheckIn: boolean = false;
  /** 待打卡的会话。 */
  checkinSession: CandleSession | undefined = undefined;
  /** 熄灭后需要弹出打卡页时回调（由页面注册，用于跳转）。 */
  onCheckIn?: (session: CandleSession) => void;

  private audio: AudioEngine = new AudioEngine();
  private recorder: SessionRecorder = new SessionRecorder();
  private store: SessionStore = new SessionStore();
  private motion: MotionObserver = new MotionObserver();
  /** 本地设置句柄。 */
  private pref: preferences.Preferences | undefined = undefined;
  /** 燃烧开始的时刻（毫秒）。 */
  private burnStartMs: number = 0;
  /** 本次暂停开始的时刻（毫秒）。 */
  private pauseStartMs: number = 0;
  private countdown: number = -1;
  private recording: boolean = false;
  /** 当前暂停是否由「手机翻面」触发——只有这种暂停才会在翻回时自动继续。 */
  private pausedByMotion: boolean = false;

  constructor() {
    try {
      this.store.load();
      this.sessions = this.store.sessions;
    } catch (error) {
      // 极端情况下（宿主上下文还没就绪）读不到历史，不应让页面崩掉。
      console.error(`读取历史记录失败：${(error as Error).message}`);
      this.sessions = [];
    }
    this.loadSettings();
    this.remaining = this.totalDuration;

    // 麦克风采集回调 → 录音器（包络与录音共用同一路 PCM，不重复开麦）。
    this.audio.onBuffer = (pcm: ArrayBuffer): void => {
      this.recorder.write(pcm);
    };
    this.audio.onEnvelope = (level: number, timeMs: number): void => {
      this.recorder.sample(level, timeMs);
    };
    this.audio.onLevel = (level: number): void => {
      this.level = level;
    };
    // 翻面检测 → 自动暂停/继续。
    this.motion.onFaceDownChanged = (faceDown: boolean): void => {
      this.handleFaceDown(faceDown);
    };
  }

  /** 总燃烧时长（秒）。 */
  get totalDuration(): number {
    return this.burnMinutes * 60;
  }

  /** 已燃烧进度 0..1。 */
  get progress(): number {
    const total: number = this.totalDuration;
    if (total <= 0) {
      return 0;
    }
    return 1 - this.remaining / total;
  }

  /** 剩余时间文本 "MM:SS"。 */
  get remainingText(): string {
    const total: number = Math.ceil(Math.max(0, this.remaining));
    const minutes: number = Math.floor(total / 60);
    const seconds: number = total % 60;
    return `${CandleViewModel.pad2(minutes)}:${CandleViewModel.pad2(seconds)}`;
  }

  /** 点燃蜡烛。 */
  async ignite(): Promise<void> {
    // 防连点：第一次 ignite 还在等权限/开麦时 phase 仍是 idle，按钮还能再点。
    // 第二次调用会另开一个采集器（第一个泄漏）、并把正在写的录音 finish 掉，
    // 结果是整场燃烧没有声音，还弹一个假的「需要麦克风权限」。
    if (this.starting || this.phase === 'burning') {
      console.info('点燃进行中，忽略重复点击');
      return;
    }
    this.starting = true;
    try {
      await this.doIgnite();
    } finally {
      this.starting = false;
    }
  }

  /** 点燃的实际流程（由 ignite 加锁后调用）。 */
  private async doIgnite(): Promise<void> {
    // 上架红线：未同意隐私政策前不得申请任何权限，直接返回。
    let accepted: boolean = false;
    try {
      accepted = await PrivacyStore.isAccepted(abilityContext());
    } catch (error) {
      console.error(`读取隐私同意状态失败：${(error as Error).message}`);
      return;
    }
    if (!accepted) {
      console.info('尚未同意隐私政策，不启动燃烧');
      return;
    }

    const context: common.UIAbilityContext = abilityContext();
    const granted: boolean = await this.audio.requestPermission(context);
    if (!granted) {
      this.permissionAlertReason = 'permission';
      this.showPermissionAlert = true;
      return;
    }

    this.audio.resetLevelMapping();
    this.recorder.start(this.palette.id);
    try {
      await this.audio.start();
    } catch (error) {
      // 启动失败：丢弃刚建的录音文件（没录到内容会被自动删除），不进入燃烧态。
      this.discardRecording();
      console.error(`启动麦克风采集失败：${(error as Error).message}`);
      this.showPermissionAlert = true;
      return;
    }

    this.recording = true;
    this.burnStartMs = Date.now();
    this.pauseStartMs = 0;
    this.pausedByMotion = false;
    this.isPaused = false;
    this.remaining = this.totalDuration;
    this.phase = 'burning';

    // 传感器不可用（模拟器 / 用户拒绝权限）时降级，不影响燃烧。
    this.motion.start().catch((error: Error) => {
      console.error(`启动翻面检测失败：${error.message}`);
    });
    this.startCountdown();
    this.updateIdleTimer();
  }

  /**
   * 丢弃本次录音：不留孤儿文件。
   *
   * 点燃失败时录音器已经开了文件，如果已经写进去过内容，
   * 光 finish() 只会把文件留在沙箱里（没有对应会话记录），越攒越多。
   */
  private discardRecording(): void {
    const session: CandleSession = this.recorder.finish();
    if (session.audioFileName !== undefined && session.audioFileName.length > 0) {
      AudioStore.delete(session.audioFileName);
    }
    this.recording = false;
  }

  /** 熄灭（手动结束燃烧）。 */
  extinguish(): void {
    this.finishBurn().catch((error: Error) => {
      console.error(`结束燃烧失败：${error.message}`);
    });
  }

  /** 手动暂停/继续。手动暂停优先级最高，翻回来也不会自动恢复。 */
  togglePause(): void {
    this.pausedByMotion = false;
    if (this.isPaused) {
      this.resume().catch((error: Error) => {
        console.error(`恢复燃烧失败：${error.message}`);
      });
    } else {
      this.pause().catch((error: Error) => {
        console.error(`暂停燃烧失败：${error.message}`);
      });
    }
  }

  /** 修改燃烧时长（分钟），1..240。 */
  updateBurnMinutes(minutes: number): void {
    const clamped: number = Math.max(1, Math.min(240, Math.round(minutes)));
    if (clamped === this.burnMinutes) {
      return;
    }
    this.burnMinutes = clamped;
    this.saveSettings();
    if (this.phase === 'idle') {
      this.remaining = this.totalDuration;
    }
  }

  /** 修改蜡体配色（只影响外观，燃烧中也可切换）。 */
  updatePalette(palette: CandlePalette): void {
    if (palette.id === this.palette.id) {
      return;
    }
    this.palette = palette;
    this.saveSettings();
  }

  /** 删除一条历史记录（含录音文件）。 */
  deleteSession(id: string): void {
    const target: CandleSession | undefined = this.findSession(id);
    if (target !== undefined) {
      if (target.checkin !== undefined) {
        MediaStore.delete(target.checkin);
      }
      if (target.audioFileName !== undefined) {
        AudioStore.delete(target.audioFileName);
      }
    }
    this.store.delete(id);
    this.sessions = this.store.sessions;
  }

  /** 打卡完成，把媒体挂到会话上。 */
  attachCheckin(media: CheckInMedia): void {
    const session: CandleSession | undefined = this.checkinSession;
    if (session === undefined) {
      return;
    }
    session.checkin = media;
    this.store.update(session);
    this.sessions = this.store.sessions;
    this.checkinSession = undefined;
    this.showCheckIn = false;
    this.updateIdleTimer();
  }

  /** 跳过打卡。 */
  skipCheckin(): void {
    this.checkinSession = undefined;
    this.showCheckIn = false;
    this.updateIdleTimer();
  }

  /** 释放资源：页面 aboutToDisappear 时调用。 */
  dispose(): void {
    this.stopCountdown();
    this.audio.release().catch((error: Error) => {
      console.error(`释放麦克风采集失败：${error.message}`);
    });
    this.motion.stop();
    this.audio.onBuffer = undefined;
    this.audio.onEnvelope = undefined;
    this.audio.onLevel = undefined;
    this.motion.onFaceDownChanged = undefined;
    this.recording = false;
    this.starting = false;
    this.isFaceDown = false;
  }

  /** 按当前状态重新设置屏幕常亮（回到前台时由页面调用）。 */
  applyIdleTimer(): void {
    this.updateIdleTimer();
  }

  /** 暂停燃烧。 */
  private async pause(): Promise<void> {
    if (this.phase !== 'burning' || this.isPaused) {
      return;
    }
    this.isPaused = true;
    this.pauseStartMs = Date.now();
    // 先记账再停采集，保证暂停时段不计入时间轴。
    this.recorder.markPause(this.pauseStartMs);
    // ⚠️ 倒计时必须在这里同步停掉，不能放在 await 之后：
    // 「暂停→继续」快速连点时，pause 的 stopCountdown 可能晚于 resume 的
    // startCountdown 执行，定时器就被永久清掉——界面显示在烧，时间轴却停了，
    // 蜡烛再也烧不完，也不会自动弹打卡页。
    this.stopCountdown();
    this.level = 0;
    this.updateIdleTimer();
    await this.audio.stop();
  }

  /** 恢复燃烧：把暂停时长补回剩余时间。 */
  private async resume(): Promise<void> {
    if (this.phase !== 'burning' || !this.isPaused) {
      return;
    }
    const now: number = Date.now();
    if (this.burnStartMs > 0 && this.pauseStartMs > 0) {
      this.burnStartMs = this.burnStartMs + (now - this.pauseStartMs);
    }
    this.pauseStartMs = 0;
    this.isPaused = false;
    this.recorder.markResume(now);
    // 同上：先同步起表，再异步开麦，保证时间轴不会被并发操作打乱。
    this.startCountdown();
    this.updateIdleTimer();
    try {
      await this.audio.start();
    } catch (error) {
      // 麦克风起不来（多半是被别的应用占着）：提示用户，燃烧继续但没有声音输入。
      // ⚠️ 这里不能弹「需要麦克风权限」——权限是有的，去系统设置开权限也没用。
      console.error(`恢复麦克风采集失败：${(error as Error).message}`);
      this.permissionAlertReason = 'busy';
      this.showPermissionAlert = true;
    }
  }

  /** 燃尽或熄灭：收尾并弹出打卡页。 */
  private async finishBurn(): Promise<void> {
    this.stopCountdown();
    // 先停采集，避免最后几帧音频落在录音器关闭之后。
    await this.audio.stop();
    if (this.recording) {
      const session: CandleSession = this.recorder.finish();
      if (session.duration > 0.5) {
        this.store.save(session);
        this.sessions = this.store.sessions;
        this.checkinSession = session;
        this.showCheckIn = true;
        if (this.onCheckIn !== undefined) {
          this.onCheckIn(session);
        }
      }
    }
    this.reset();
    this.updateIdleTimer();
  }

  /** 复位到待点燃状态。 */
  private reset(): void {
    this.phase = 'idle';
    this.remaining = this.totalDuration;
    this.level = 0;
    this.burnStartMs = 0;
    this.pauseStartMs = 0;
    this.pausedByMotion = false;
    this.isPaused = false;
    // ⚠️ 翻面状态必须一起复位：MotionObserver.stop() 只改它自己那份，不会回调，
    // 这里不复位的话 isFaceDown 会永远卡在 true——之后点蜡身暂停失灵，
    // 燃烧中屏幕也不再常亮。
    this.isFaceDown = false;
    this.recording = false;
    this.motion.stop();
  }

  /** 手机翻面朝下：自动暂停并交还系统自动锁屏；翻回后自动继续。 */
  private handleFaceDown(faceDown: boolean): void {
    this.isFaceDown = faceDown;
    this.updateIdleTimer();
    if (this.phase !== 'burning') {
      return;
    }
    if (faceDown) {
      if (this.isPaused) {
        return;
      }
      this.pausedByMotion = true;
      this.pause().catch((error: Error) => {
        console.error(`翻面自动暂停失败：${error.message}`);
      });
    } else if (this.pausedByMotion) {
      this.pausedByMotion = false;
      this.resume().catch((error: Error) => {
        console.error(`翻面自动恢复失败：${error.message}`);
      });
    }
  }

  /** 启动倒计时（500ms 一次）。 */
  private startCountdown(): void {
    this.stopCountdown();
    this.countdown = setInterval(() => {
      this.tick();
    }, 500);
  }

  /** 停止倒计时。 */
  private stopCountdown(): void {
    if (this.countdown >= 0) {
      clearInterval(this.countdown);
      this.countdown = -1;
    }
  }

  /** 倒计时一拍。 */
  private tick(): void {
    if (this.burnStartMs <= 0) {
      return;
    }
    const elapsed: number = (Date.now() - this.burnStartMs) / 1000;
    this.remaining = Math.max(0, this.totalDuration - elapsed);
    if (this.remaining <= 0) {
      this.finishBurn().catch((error: Error) => {
        console.error(`结束燃烧失败：${error.message}`);
      });
    }
  }

  /**
   * 燃烧期间保持屏幕常亮；暂停、手机翻面朝下时交还系统自动锁屏。
   * 打卡弹窗期间也保持常亮，避免用户在选照片时屏幕熄灭。
   */
  private updateIdleTimer(): void {
    const keepOn: boolean = (this.phase === 'burning' && !this.isPaused && !this.isFaceDown) || this.showCheckIn;
    try {
      window.getLastWindow(abilityContext()).then((win: window.Window) => {
        return win.setWindowKeepScreenOn(keepOn);
      }).catch((err: BusinessError) => {
        console.error(`设置屏幕常亮失败：${err.code} ${err.message}`);
      });
    } catch (error) {
      console.error(`获取窗口失败：${(error as Error).message}`);
    }
  }

  /** 重新读取本地设置（从设置页返回时调用）。 */
  reloadSettings(): void {
    this.loadSettings();
    if (this.phase === 'idle') {
      this.remaining = this.totalDuration;
    }
  }

  /** 读取本地设置（燃烧时长、配色）。 */
  private loadSettings(): void {
    try {
      const options: preferences.Options = { name: PREFS_NAME };
      const pref: preferences.Preferences = preferences.getPreferencesSync(abilityContext(), options);
      this.pref = pref;

      const minutesValue: preferences.ValueType = pref.getSync(KEY_BURN_MINUTES, 30);
      if (typeof minutesValue === 'number') {
        this.burnMinutes = Math.max(1, Math.min(240, Math.round(minutesValue)));
      }
      const paletteValue: preferences.ValueType = pref.getSync(KEY_PALETTE_ID, '');
      if (typeof paletteValue === 'string' && paletteValue.length > 0) {
        this.palette = CandlePalette.palette(paletteValue);
      }
    } catch (error) {
      console.error(`读取本地设置失败：${(error as Error).message}`);
    }
  }

  /** 写回本地设置。 */
  private saveSettings(): void {
    const pref: preferences.Preferences | undefined = this.pref;
    if (pref === undefined) {
      return;
    }
    try {
      pref.putSync(KEY_BURN_MINUTES, this.burnMinutes);
      pref.putSync(KEY_PALETTE_ID, this.palette.id);
      pref.flushSync();
    } catch (error) {
      console.error(`保存本地设置失败：${(error as Error).message}`);
    }
  }

  /** 按 id 查找历史记录。 */
  private findSession(id: string): CandleSession | undefined {
    for (let i: number = 0; i < this.sessions.length; i++) {
      if (this.sessions[i].id === id) {
        return this.sessions[i];
      }
    }
    return undefined;
  }

  /** 补零到两位。 */
  private static pad2(value: number): string {
    return value < 10 ? `0${value}` : `${value}`;
  }
}
