import { CandlePalette } from '../model/CandlePalette';
import { BLACK, mixRgb, rgbCss, css } from './CandleMath';

/**
 * 设置页里的迷你蜡烛：只画圆柱、顶面蜡池和烛芯，明暗分档与主界面渲染器一致。
 *
 * 与 iOS `BurnSettingsView.swift` 里的 `MiniCandle` 等价。
 */
@Component
export struct MiniCandle {
  /** 蜡体配色。 */
  @Prop @Watch('onPaletteChanged') palette: CandlePalette = CandlePalette.palette();

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  @State private canvasWidth: number = 0;
  @State private canvasHeight: number = 0;

  private onPaletteChanged(): void {
    this.draw();
  }

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height('100%')
      .onAreaChange((_old: Area, area: Area) => {
        this.canvasWidth = Number(area.width);
        this.canvasHeight = Number(area.height);
        this.draw();
      })
      .onReady(() => {
        this.draw();
      })
  }

  private draw(): void {
    const w: number = this.canvasWidth;
    const h: number = this.canvasHeight;
    if (w <= 0 || h <= 0) {
      return;
    }
    const ctx: CanvasRenderingContext2D = this.ctx;
    const palette: CandlePalette = this.palette;

    const rx: number = Math.min(w * 0.30, h * 0.20);
    const cx: number = w / 2;
    const capRy: number = rx * 0.30;
    const wickHeight: number = rx * 0.45;
    const topY: number = wickHeight + capRy;
    const baseY: number = h - capRy;

    ctx.clearRect(0, 0, w, h);

    // 蜡身：两侧直边 + 底部圆弧
    ctx.beginPath();
    ctx.moveTo(cx - rx, topY);
    ctx.lineTo(cx - rx, baseY);
    ctx.quadraticCurveTo(cx, baseY + capRy * 2, cx + rx, baseY);
    ctx.lineTo(cx + rx, topY);
    ctx.closePath();

    const bodyGradient: CanvasGradient = ctx.createLinearGradient(cx - rx, 0, cx + rx, 0);
    bodyGradient.addColorStop(0.00, rgbCss(mixRgb(palette.bodyShade, BLACK, 0.28)));
    bodyGradient.addColorStop(0.12, rgbCss(mixRgb(palette.bodyShade, palette.bodyMid, 0.50)));
    bodyGradient.addColorStop(0.34, rgbCss(palette.bodyLight));
    bodyGradient.addColorStop(0.56, rgbCss(mixRgb(palette.bodyLight, palette.bodyShade, 0.20)));
    bodyGradient.addColorStop(0.84, rgbCss(palette.bodyShadeRight));
    bodyGradient.addColorStop(1.00, rgbCss(mixRgb(palette.bodyShadeRight, BLACK, 0.38)));
    ctx.fillStyle = bodyGradient;
    ctx.fill();

    // 底部压暗
    ctx.beginPath();
    ctx.moveTo(cx - rx, topY);
    ctx.lineTo(cx - rx, baseY);
    ctx.quadraticCurveTo(cx, baseY + capRy * 2, cx + rx, baseY);
    ctx.lineTo(cx + rx, topY);
    ctx.closePath();
    const darkGradient: CanvasGradient = ctx.createLinearGradient(
      0, baseY - (baseY - topY) * 0.30, 0, baseY + capRy);
    darkGradient.addColorStop(0, 'rgba(0,0,0,0)');
    darkGradient.addColorStop(1, 'rgba(0,0,0,0.30)');
    ctx.fillStyle = darkGradient;
    ctx.fill();

    // 顶面外沿
    ctx.beginPath();
    ctx.ellipse(cx, topY, rx, capRy, 0, 0, Math.PI * 2);
    ctx.fillStyle = rgbCss(palette.bodyLight);
    ctx.fill();

    // 熔蜡池
    ctx.beginPath();
    ctx.ellipse(cx, topY + capRy * 0.12, rx * 0.66, capRy * 0.66, 0, 0, Math.PI * 2);
    ctx.fillStyle = rgbCss(palette.poolMid);
    ctx.fill();

    // 烛芯
    ctx.beginPath();
    ctx.moveTo(cx, topY + capRy * 0.2);
    ctx.lineTo(cx + rx * 0.06, topY - wickHeight);
    ctx.strokeStyle = css(0.10, 0.08, 0.06);
    ctx.lineWidth = Math.max(1.2, rx * 0.10);
    ctx.lineCap = 'round';
    ctx.stroke();
  }
}
