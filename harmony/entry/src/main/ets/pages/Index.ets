import { common } from '@kit.AbilityKit';
import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { CandleCanvas } from '../component/CandleCanvas';
import { CandlePalette } from '../model/CandlePalette';
import { PrivacyGate } from '../component/PrivacyGate';
import { PermissionUtil } from '../service/PermissionUtil';
import { PrivacyStore } from '../service/PrivacyStore';
import { CandleViewModel } from '../viewmodel/CandleViewModel';

/** 火苗渐弱熄灭的时长（毫秒），与渲染器里的 FLAME_FADE_DURATION 对齐。 */
const FLAME_FADE_MS: number = 1200;

/**
 * 首页。
 *
 * 结构对齐 iOS `HomeView.swift`：底层是铺满的烛火画面，浮层是底部控件区
 * （声音强度条 → 倒计时与状态文案 → 按钮区）。
 *
 * ⚠️ 上架红线：aboutToAppear 里只「读状态」，绝不申请权限。
 * 用户同意隐私政策之前不得弹出任何权限申请框，否则应用市场审核会直接驳回。
 */
@Entry
@Component
struct Index {
  @State private vm: CandleViewModel = new CandleViewModel();
  @State private showPrivacyGate: boolean = false;
  /**
   * 用户是否已同意隐私政策。
   *
   * ⚠️ 上架红线：未同意之前**不出现**「点燃蜡烛」入口。
   * 这样从 UI 结构上就不可能触发权限申请，而不是只靠运行时判断。
   */
  @State private privacyAccepted: boolean = false;
  /** 火苗正在渐弱熄灭。 */
  @State private isFlameDying: boolean = false;
  /** 底部控件区实测高度，蜡烛据此落在控件之上。 */
  @State private controlHeight: number = 190;
  /** 火苗渐弱熄灭的定时器句柄，页面销毁时要清掉。 */
  private flameFadeTimer: number = -1;

  aboutToAppear(): void {
    // 把 ViewModel 放进 AppStorage，设置页与首页共用同一个实例。
    // ⚠️ setOrCreate 不会覆盖已存在的键：首页被销毁重建时，AppStorage 里
    // 还是旧实例，设置页/历史页就会操作旧对象（改配色对首页不生效）。
    // 所以先 setOrCreate 保证键存在，再用 set 强制覆盖。
    AppStorage.setOrCreate('candleVm', this.vm);
    AppStorage.set('candleVm', this.vm);
    this.vm.reloadSettings();
    // 熄灭后跳转到打卡页
    this.vm.onCheckIn = (): void => {
      router.pushUrl({ url: 'pages/CheckIn' }).catch((err: BusinessError) => {
        console.error(`打开打卡页失败：${err.code} ${err.message}`);
      });
    };
    this.refreshPrivacyState();
  }

  onPageShow(): void {
    // 从后台回到前台、或从别的页面返回：按当前状态重新设置屏幕常亮。
    this.vm.applyIdleTimer();
  }

  aboutToDisappear(): void {
    this.clearFlameFadeTimer();
    this.vm.dispose();
  }

  // MARK: - 隐私与权限

  private hostContext(): common.UIAbilityContext | undefined {
    const hostContext = this.getUIContext().getHostContext();
    if (!hostContext) {
      return undefined;
    }
    return hostContext as common.UIAbilityContext;
  }

  /** 读取隐私同意状态，决定是否展示隐私窗。 */
  private async refreshPrivacyState(): Promise<void> {
    try {
      const context: common.UIAbilityContext | undefined = this.hostContext();
      if (!context) {
        return;
      }
      const accepted: boolean = await PrivacyStore.isAccepted(context);
      const asked: boolean = await PrivacyStore.hasAsked(context);
      this.privacyAccepted = accepted;
      // 只在「从未弹过」且「尚未同意」时弹一次，避免循环弹窗
      this.showPrivacyGate = !accepted && !asked;
    } catch (error) {
      console.error(`读取隐私状态失败：${(error as Error).message}`);
      this.showPrivacyGate = false;
    }
  }

  private async handleAgree(): Promise<void> {
    try {
      const context: common.UIAbilityContext | undefined = this.hostContext();
      if (context) {
        await PrivacyStore.accept(context);
      }
    } catch (error) {
      console.error(`记录隐私同意失败：${(error as Error).message}`);
    }
    this.privacyAccepted = true;
    this.showPrivacyGate = false;
  }

  private async handleDisagree(): Promise<void> {
    try {
      const context: common.UIAbilityContext | undefined = this.hostContext();
      if (context) {
        await PrivacyStore.decline(context);
      }
    } catch (error) {
      console.error(`记录隐私弹窗标记失败：${(error as Error).message}`);
    }
    // 不同意也允许继续使用，只是后续不能申请麦克风
    this.privacyAccepted = false;
    this.showPrivacyGate = false;
  }

  private openAppSettings(): void {
    try {
      const context: common.UIAbilityContext | undefined = this.hostContext();
      if (context) {
        PermissionUtil.openAppSettings(context);
      }
    } catch (error) {
      console.error(`打开系统设置失败：${(error as Error).message}`);
    }
  }

  // MARK: - 交互

  /** 点燃。 */
  private handleIgnite(): void {
    this.vm.ignite().catch((error: Error) => {
      console.error(`点燃失败：${error.message}`);
    });
  }

  /** 点火苗：火苗先渐弱 1.2 秒，再真正熄灭。 */
  private handleTapFlame(): void {
    if (this.vm.phase !== 'burning' || this.isFlameDying) {
      return;
    }
    this.isFlameDying = true;
    this.clearFlameFadeTimer();
    this.flameFadeTimer = setTimeout(() => {
      this.flameFadeTimer = -1;
      this.isFlameDying = false;
      this.vm.extinguish();
    }, FLAME_FADE_MS);
  }

  /** 清掉火苗渐弱定时器（页面销毁时必须调用，否则会打到已释放的 ViewModel）。 */
  private clearFlameFadeTimer(): void {
    if (this.flameFadeTimer >= 0) {
      clearTimeout(this.flameFadeTimer);
      this.flameFadeTimer = -1;
    }
  }

  /** 点蜡身：暂停 / 继续。翻面朝下时暂停交给姿态接管，点击不覆盖它。 */
  private handleTapBody(): void {
    if (this.vm.phase !== 'burning' || this.vm.isFaceDown) {
      return;
    }
    this.vm.togglePause();
  }

  /** 主界面左右滑动换色：左滑下一支、右滑上一支，首尾循环。 */
  private switchPalette(forward: boolean): void {
    const all: CandlePalette[] = CandlePalette.all();
    let index: number = -1;
    for (let i: number = 0; i < all.length; i++) {
      if (all[i].id === this.vm.palette.id) {
        index = i;
        break;
      }
    }
    if (index < 0) {
      return;
    }
    const next: number = (index + (forward ? 1 : -1) + all.length) % all.length;
    this.vm.updatePalette(all[next]);
  }

  private openSettings(): void {
    router.pushUrl({ url: 'pages/BurnSettings' }).catch((err: BusinessError) => {
      console.error(`打开设置页失败：${err.code} ${err.message}`);
    });
  }

  private openHistory(): void {
    router.pushUrl({ url: 'pages/History' }).catch((err: BusinessError) => {
      console.error(`打开历史页失败：${err.code} ${err.message}`);
    });
  }

  // MARK: - 视图

  build() {
    // alignContent: Bottom —— 底部控件区贴到屏幕底边。
    // 注意：ArkUI 里给子节点加 .align() 只会对齐它自己的子组件，
    // 想在 Stack 里定位必须靠 Stack 的 alignContent 或 position。
    Stack({ alignContent: Alignment.Bottom }) {
      // 底层：铺满的烛火画面
      CandleCanvas({
        level: this.vm.level,
        isLit: this.vm.phase === 'burning',
        burnProgress: this.vm.progress,
        isPaused: this.vm.isPaused,
        palette: this.vm.palette,
        bottomReserve: this.controlHeight + 12,
        topReserve: 40,
        isDying: this.isFlameDying,
        onTapBody: () => {
          this.handleTapBody();
        },
        onTapFlame: () => {
          this.handleTapFlame();
        }
      })
        .width('100%')
        .height('100%')

      // 右上角入口：整行铺满再右对齐，按钮才不会被挤出屏幕
      Row({ space: 8 }) {
        this.topButton('设置', () => {
          this.openSettings();
        })
        this.topButton('记录', () => {
          this.openHistory();
        })
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
      .padding({ right: 16 })
      .position({ x: 0, y: 28 })
      .zIndex(2)

      // 底部控件区
      Column() {
        this.intensityBar()
        this.statusArea()
        this.controlBar()
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
      .padding({ left: 20, right: 20, bottom: 12 })
      .onAreaChange((_old: Area, area: Area) => {
        this.controlHeight = Number(area.height);
      })

      if (this.vm.showPermissionAlert) {
        this.permissionDialog()
      }

      if (this.showPrivacyGate) {
        PrivacyGate({
          onAgree: () => {
            this.handleAgree();
          },
          onDisagree: () => {
            this.handleDisagree();
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#000000')
    .gesture(
      PanGesture({ fingers: 1, direction: PanDirection.All, distance: 10 })
        .onActionEnd((event: GestureEvent) => {
          const dx: number = event.offsetX;
          const dy: number = event.offsetY;
          // 横向位移够大、且明显大于纵向位移，才算换色手势
          if (Math.abs(dx) < 40 || Math.abs(dx) <= Math.abs(dy)) {
            return;
          }
          this.switchPalette(dx < 0);
        })
    )
  }

  /** 右上角的小圆角按钮。 */
  @Builder
  topButton(text: string, action: () => void) {
    Text(text)
      .fontSize(13)
      .fontColor('#FFFFFF')
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .backgroundColor('rgba(255,255,255,0.16)')
      .borderRadius(16)
      .onClick(() => {
        action();
      })
  }

  /** 声音强度条。 */
  @Builder
  intensityBar() {
    Row() {
      Row()
        .width(`${Math.round(this.vm.level * 100)}%`)
        .height(6)
        .borderRadius(3)
        .linearGradient({
          angle: 0,
          colors: [['#FFFF00', 0], ['#FF9500', 1]]
        })
    }
    .width('100%')
    .height(6)
    .borderRadius(3)
    .backgroundColor('rgba(255,255,255,0.12)')
    .opacity(this.vm.phase === 'burning' ? 1 : 0)
  }

  /** 倒计时与状态文案。 */
  @Builder
  statusArea() {
    Column({ space: 4 }) {
      Text(this.statusTimer())
        .fontSize(44)
        .fontWeight(FontWeight.Normal)
        .fontFamily('HarmonyOS Sans Mono')
        .fontColor('#FF9500')
      // 文案为空时保留高度，避免暂停/继续时蜡烛跳位。
      // 高度必须容得下 12号字的行高，否则文字会被下面的按钮压掉半截。
      Text(this.statusCaption())
        .fontSize(12)
        .fontColor('#FF9500')
        .height(20)
        .lineHeight(20)
    }
    .width('100%')
  }

  /** 按钮区。 */
  @Builder
  controlBar() {
    Column({ space: 12 }) {
      if (!this.privacyAccepted) {
        // 未同意隐私政策：只给「同意隐私政策」这一个入口，
        // 页面上根本不存在「点燃蜡烛」，从结构上杜绝「同意前申请权限」。
        Button('同意隐私政策')
          .width('100%')
          .height(50)
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor('#000000')
          .backgroundColor('#FF9500')
          .borderRadius(26)
          .onClick(() => {
            this.showPrivacyGate = true;
          })
      } else if (this.vm.phase === 'idle') {
        Button(this.vm.starting ? '正在点燃…' : '点燃蜡烛')
          .width('100%')
          .height(50)
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor('#000000')
          .backgroundColor('#FF9500')
          .borderRadius(26)
          // 点燃是异步的（等权限 + 开麦），这段时间按钮文案变成「正在点燃…」。
          // ⚠️ 刻意不用 .enabled(false)：ArkUI 的禁用态会把整个按钮（含文字）
          // 一起压暗，黑字橙底掉到 2:1 上下，违反正文对比度 ≥ 4.5:1 的要求。
          // 防连点由 ViewModel 的 starting 重入锁负责（已实测拦得住）。
          .onClick(() => {
            this.handleIgnite();
          })
      } else {
        Row({ space: 12 }) {
          Button(this.vm.isPaused ? '继续' : '暂停')
            .layoutWeight(1)
            .height(50)
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FF9500')
            .backgroundColor('rgba(255,149,0,0.16)')
            .borderRadius(26)
            .onClick(() => {
              this.vm.togglePause();
            })
          Button('熄灭')
            .layoutWeight(1)
            .height(50)
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FF9500')
            .backgroundColor('rgba(255,149,0,0.16)')
            .borderRadius(26)
            .onClick(() => {
              this.vm.extinguish();
            })
        }
        .width('100%')
      }
    }
    .width('100%')
  }

  /** 麦克风提示（自绘弹窗，不用系统 AlertDialog）。 */
  @Builder
  permissionDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#000000')
        .opacity(0.72)

      Column({ space: 16 }) {
        Text(this.vm.permissionAlertReason === 'busy' ? '麦克风暂时不可用' : '需要麦克风权限')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
        Text(this.vm.permissionAlertReason === 'busy' ?
          '可能正被其它应用占用，请稍后重新开始燃烧。' :
          '请在系统设置中允许使用麦克风，以感知环境音量。')
          .fontSize(14)
          .fontColor('rgba(255,255,255,0.85)')
          .textAlign(TextAlign.Center)
        Row({ space: 12 }) {
          Button('取消')
            .layoutWeight(1)
            .height(44)
            .fontSize(15)
            .fontColor('#FFFFFF')
            .backgroundColor('rgba(255,255,255,0.16)')
            .borderRadius(22)
            .onClick(() => {
              this.vm.showPermissionAlert = false;
            })
          // 麦克风被占用时去系统设置也没用，只留一个「取消」。
          if (this.vm.permissionAlertReason !== 'busy') {
            Button('去设置')
              .layoutWeight(1)
              .height(44)
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor('#000000')
              .backgroundColor('#FF9500')
              .borderRadius(22)
              .onClick(() => {
                this.vm.showPermissionAlert = false;
                this.openAppSettings();
              })
          }
        }
        .width('100%')
      }
      .width('84%')
      .padding(24)
      .backgroundColor('#141414')
      .borderRadius(16)
    }
    .width('100%')
    .height('100%')
  }

  /** 空闲时显示「MM:00」，燃烧中显示剩余时间。 */
  private statusTimer(): string {
    if (this.vm.phase === 'idle') {
      const minutes: number = this.vm.burnMinutes;
      return `${minutes < 10 ? '0' : ''}${minutes}:00`;
    }
    return this.vm.remainingText;
  }

  /** 状态文案。 */
  private statusCaption(): string {
    if (!this.privacyAccepted) {
      return '请先同意隐私政策';
    }
    if (this.vm.phase === 'idle') {
      return '轻触点燃，烛光将随声音摇曳';
    }
    if (this.vm.isFaceDown) {
      return '已翻面 · 翻回手机继续';
    }
    return this.vm.isPaused ? '已暂停' : '';
  }
}
