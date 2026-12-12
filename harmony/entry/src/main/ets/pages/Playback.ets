import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { CandleCanvas } from '../component/CandleCanvas';
import { CandlePalette } from '../model/CandlePalette';
import { CandleSession } from '../model/CandleSession';
import { CheckInMedia } from '../model/CheckInMedia';
import { PlaybackEngine, PLAYBACK_SPEEDS } from '../service/PlaybackEngine';
import { SessionStore } from '../service/SessionStore';

/** 回放页路由参数：只传会话 id。 */
interface PlaybackParams {
  id: string;
}

/** 打卡详情页路由参数。 */
interface DetailParams {
  uri: string;
  kind: 'photo' | 'video';
}

/**
 * 回放页。
 *
 * 对应 iOS `PlaybackView.swift`：全屏烛火 + 底部控件区
 * （进度条 → 原声/静音 → 播放停止 → 倍率 → 查看打卡留念）。
 *
 * 火焰亮度由回放引擎按包络插值给出，蜡烛配色沿用那次燃烧时的配色。
 */
@Entry
@Component
struct Playback {
  @State private engine: PlaybackEngine = new PlaybackEngine();
  @State private session: CandleSession | undefined = undefined;
  @State private palette: CandlePalette = CandlePalette.palette();
  /** 记录缺失（路由参数不对或记录已被删除）。 */
  @State private missing: boolean = false;
  /** 底部控件区实测高度，蜡烛据此落在控件之上。 */
  @State private controlHeight: number = 300;

  aboutToAppear(): void {
    this.loadSession();
  }

  aboutToDisappear(): void {
    this.engine.dispose();
  }

  /**
   * 页面被盖住（跳去打卡详情）或 App 切到后台：暂停回放。
   *
   * router.pushUrl 只会隐藏源页面、不会销毁它，所以这里必须靠 onPageHide 收尾，
   * 否则用户在看打卡照片时，背景里的录音还在放。
   */
  onPageHide(): void {
    this.engine.pause();
  }

  /** 按路由参数找到会话并载入回放引擎。 */
  private loadSession(): void {
    let id: string = '';
    try {
      const params: PlaybackParams = router.getParams() as PlaybackParams;
      if (params !== undefined && params !== null && params.id) {
        id = params.id;
      }
    } catch (error) {
      console.error(`读取回放参数失败：${(error as Error).message}`);
    }
    if (id.length === 0) {
      this.missing = true;
      return;
    }
    const store: SessionStore = new SessionStore();
    try {
      store.load();
    } catch (error) {
      console.error(`读取历史记录失败：${(error as Error).message}`);
      this.missing = true;
      return;
    }
    const found: CandleSession | undefined = Playback.findSession(store.sessions, id);
    if (found === undefined) {
      console.error('回放页找不到对应的燃烧记录');
      this.missing = true;
      return;
    }
    this.session = found;
    this.palette = CandlePalette.palette(found.paletteID);
    this.engine.load(found);
  }

  private static findSession(sessions: CandleSession[], id: string): CandleSession | undefined {
    for (let i: number = 0; i < sessions.length; i++) {
      if (sessions[i].id === id) {
        return sessions[i];
      }
    }
    return undefined;
  }

  /** 打开打卡留念详情。 */
  private openCheckin(): void {
    const session: CandleSession | undefined = this.session;
    if (session === undefined || session.checkin === undefined) {
      return;
    }
    const media: CheckInMedia = session.checkin;
    const params: DetailParams = { uri: media.uri, kind: media.kind };
    router.pushUrl({ url: 'pages/CheckInDetail', params: params }).catch((err: BusinessError) => {
      console.error(`打开打卡详情失败：${err.code} ${err.message}`);
    });
  }

  /** 秒 → 「MM:SS」。 */
  private timeText(seconds: number): string {
    const total: number = Math.max(0, Math.floor(seconds));
    const minutes: number = Math.floor(total / 60);
    const rest: number = total % 60;
    const minuteText: string = minutes < 10 ? `0${minutes}` : `${minutes}`;
    const secondText: string = rest < 10 ? `0${rest}` : `${rest}`;
    return `${minuteText}:${secondText}`;
  }

  /** 本次记录的总时长（秒）。 */
  private duration(): number {
    const session: CandleSession | undefined = this.session;
    if (session === undefined) {
      return 0;
    }
    return session.duration;
  }

  /** 打卡媒体是否存在。 */
  private hasCheckin(): boolean {
    const session: CandleSession | undefined = this.session;
    return session !== undefined && session.checkin !== undefined;
  }

  // MARK: - 视图

  build() {
    // alignContent: Bottom —— 底部控件区贴到屏幕底边。
    // 注意：ArkUI 里给子节点加 .align() 只会对齐它自己的子组件，
    // 想在 Stack 里定位必须靠 Stack 的 alignContent 或 position。
    Stack({ alignContent: Alignment.Bottom }) {
      // 底层：铺满的烛火画面
      CandleCanvas({
        level: this.engine.level,
        isLit: this.engine.isPlaying || this.engine.progress > 0,
        burnProgress: this.engine.progress,
        palette: this.palette,
        bottomReserve: this.controlHeight + 12,
        topReserve: 40
      })
        .width('100%')
        .height('100%')

      // 左上角返回
      Text('‹ 返回')
        .fontSize(13)
        .fontColor('#FFFFFF')
        .padding({ left: 12, right: 12, top: 6, bottom: 6 })
        .backgroundColor('rgba(255,255,255,0.16)')
        .borderRadius(16)
        .position({ x: 16, y: 28 })
        .zIndex(2)
        .onClick(() => {
          router.back();
        })

      if (this.missing) {
        Column({ space: 12 }) {
          Text('这条记录已不存在')
            .fontSize(16)
            .fontColor('#FFFFFF')
          Button('返回')
            .fontSize(15)
            .fontColor('#000000')
            .backgroundColor('#FF9500')
            .borderRadius(20)
            .padding({ left: 24, right: 24, top: 8, bottom: 8 })
            .onClick(() => {
              router.back();
            })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        // 底部控件区
        Column({ space: 16 }) {
          // 进度条 + 时间
          Column({ space: 6 }) {
            Slider({
              value: this.engine.progress,
              min: 0,
              max: 1,
              step: 0.001
            })
              .selectedColor('#FF9500')
              .blockColor('rgba(255,255,255,0.16)')
              .width('100%')
              .onChange((value: number, mode: SliderChangeMode) => {
                if (mode === SliderChangeMode.Begin || mode === SliderChangeMode.Moving) {
                  // 拖动过程中冻结时间轴，避免进度条与画面抢位置。
                  this.engine.isScrubbing = true;
                } else {
                  this.engine.isScrubbing = false;
                }
                this.engine.seek(value);
              })
            Row() {
              Text(this.timeText(this.engine.progress * this.duration()))
                .fontSize(12)
                .fontFamily('HarmonyOS Sans Mono')
                .fontColor('rgba(255,255,255,0.7)')
              Blank()
              Text(this.timeText(this.duration()))
                .fontSize(12)
                .fontFamily('HarmonyOS Sans Mono')
                .fontColor('rgba(255,255,255,0.7)')
            }
            .width('100%')
          }
          .width('100%')

          // 原声 + 静音
          if (this.engine.hasAudio) {
            Row({ space: 10 }) {
              Text('📶')
                .fontSize(14)
                .fontColor('#FF9500')
              Text('含原声录音')
                .fontSize(12)
                .fontColor('rgba(255,255,255,0.75)')
              Blank()
              Text(this.engine.isMuted ? '🔇 取消静音' : '🔊 静音')
                .fontSize(12)
                .fontColor('#FF9500')
                .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                .backgroundColor('rgba(255,149,0,0.16)')
                .borderRadius(14)
                .onClick(() => {
                  this.engine.setMuted(!this.engine.isMuted);
                })
            }
            .width('100%')
          }

          // 播放 / 停止
          Row({ space: 12 }) {
            Button(this.engine.isPlaying ? '暂停' : '播放')
              .layoutWeight(1)
              .height(46)
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor('#000000')
              .backgroundColor('#FF9500')
              .borderRadius(23)
              .onClick(() => {
                if (this.engine.isPlaying) {
                  this.engine.pause();
                } else {
                  this.engine.play();
                }
              })
            Button('停止')
              .layoutWeight(1)
              .height(46)
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FF9500')
              .backgroundColor('rgba(255,149,0,0.16)')
              .borderRadius(23)
              .onClick(() => {
                this.engine.stop();
              })
          }
          .width('100%')

          // 倍率
          Column({ space: 6 }) {
            Text('倍率')
              .fontSize(12)
              .fontColor('rgba(255,255,255,0.7)')
            Row({ space: 8 }) {
              ForEach(PLAYBACK_SPEEDS, (speed: number) => {
                Text(`${speed}×`)
                  .fontSize(14)
                  .fontWeight(this.engine.speed === speed ? FontWeight.Bold : FontWeight.Normal)
                  .fontColor(this.engine.speed === speed ? '#000000' : 'rgba(255,255,255,0.85)')
                  .width(54)
                  .height(30)
                  .textAlign(TextAlign.Center)
                  .borderRadius(15)
                  .backgroundColor(this.engine.speed === speed ? '#FF9500' : 'rgba(255,255,255,0.12)')
                  .onClick(() => {
                    this.engine.setSpeed(speed);
                  })
              }, (speed: number) => `${speed}`)
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
          }
          .width('100%')

          // 打卡留念
          if (this.hasCheckin()) {
            Button('查看打卡留念')
              .width('100%')
              .height(44)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FF9500')
              .backgroundColor('rgba(255,149,0,0.16)')
              .borderRadius(22)
              .onClick(() => {
                this.openCheckin();
              })
          }
        }
        .width('100%')
        .padding({ left: 24, right: 24, bottom: 20 })
        .onAreaChange((_old: Area, area: Area) => {
          this.controlHeight = Number(area.height);
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#000000')
  }
}
