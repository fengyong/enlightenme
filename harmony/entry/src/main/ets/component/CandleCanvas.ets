import { CandlePalette } from '../model/CandlePalette';
import { CandleRenderer, HitRect, RenderParams } from './CandleRenderer';

/**
 * 虚拟蜡烛渲染器（ArkUI 外壳）。
 *
 * 只负责三件事：持有画布上下文、跑 30fps 动画循环、把点击坐标换算成
 * 「火苗」或「蜡身」两种热区。真正的绘制逻辑全在 `CandleRenderer` 里，
 * 那是纯 Canvas 2D 代码，可以脱离 ArkUI 单独跑起来做视觉校对。
 *
 * 场景层次与视觉标准见 `CandleRenderer` 的注释；数值全部对齐 iOS
 * `CandleView.swift`，不可随意改动。
 */
@Component
export struct CandleCanvas {
  /** 0..1 音量。 */
  @Prop level: number = 0;
  /** 是否点燃。 */
  @Prop isLit: boolean = false;
  /** 0..1 燃烧进度。 */
  @Prop burnProgress: number = 0;
  @Prop isPaused: boolean = false;
  /** 蜡体配色（只影响蜡质本身，火焰与环境光仍按真实烛焰渲染）。 */
  @Prop palette: CandlePalette = CandlePalette.palette();
  /** 底部为控件预留的高度。 */
  @Prop bottomReserve: number = 0;
  /** 顶部为导航栏预留的高度。 */
  @Prop topReserve: number = 0;
  /** 火苗正在渐弱熄灭。 */
  @Prop isDying: boolean = false;
  /** 点到蜡烛本体（蜡身与烛台）时触发。 */
  onTapBody: () => void = () => {};
  /** 点到火苗时触发。 */
  onTapFlame: () => void = () => {};

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private renderer: CandleRenderer = new CandleRenderer(this.ctx);
  @State private canvasWidth: number = 0;
  @State private canvasHeight: number = 0;
  private timerId: number = -1;

  aboutToDisappear(): void {
    this.stopLoop();
    this.renderer.dispose();
  }

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height('100%')
      .onAreaChange((_old: Area, area: Area) => {
        this.canvasWidth = Number(area.width);
        this.canvasHeight = Number(area.height);
      })
      .onReady(() => {
        this.startLoop();
      })
      .onClick((event: ClickEvent) => {
        this.handleTap(event.x, event.y);
      })
  }

  private startLoop(): void {
    if (this.timerId >= 0) {
      return;
    }
    // 约 30fps，每帧整幅重绘。
    this.timerId = setInterval(() => {
      this.tick();
    }, 33);
  }

  private stopLoop(): void {
    if (this.timerId >= 0) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
  }

  private tick(): void {
    this.renderer.draw(this.params(), Date.now() / 1000);
  }

  private params(): RenderParams {
    return {
      level: this.level,
      isLit: this.isLit,
      burnProgress: this.burnProgress,
      isPaused: this.isPaused,
      palette: this.palette,
      bottomReserve: this.bottomReserve,
      topReserve: this.topReserve,
      isDying: this.isDying,
      width: this.canvasWidth,
      height: this.canvasHeight
    };
  }

  /** 点击分流：火苗热区优先（两者在 iOS 版里也不重叠，但火苗在上层）。 */
  private handleTap(x: number, y: number): void {
    const params: RenderParams = this.params();
    const flame: HitRect = this.renderer.flameHitRect(params);
    if (x >= flame.x && x <= flame.x + flame.width && y >= flame.y && y <= flame.y + flame.height) {
      this.onTapFlame();
      return;
    }
    const body: HitRect = this.renderer.bodyHitRect(params);
    if (x >= body.x && x <= body.x + body.width && y >= body.y && y <= body.y + body.height) {
      this.onTapBody();
    }
  }
}
