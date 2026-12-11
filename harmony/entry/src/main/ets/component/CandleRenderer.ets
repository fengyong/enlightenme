import { CandlePalette } from '../model/CandlePalette';
import {
  BLACK,
  GradientStop,
  css,
  heatColor,
  hash,
  mixRgb,
  rgbCss,
  springStep,
  valueNoise
} from './CandleMath';

/** 火苗渐弱熄灭的时长（秒），调用方按它安排熄灭。 */
const FLAME_FADE_DURATION: number = 1.2;

/** 滴蜡参数：offset 相对蜡烛半径、length 相对蜡烛高度、width 相对蜡烛直径。 */
interface Drip {
  offset: number;
  length: number;
  width: number;
}

const DRIPS: Drip[] = [
  { offset: -0.36, length: 0.42, width: 0.085 },
  { offset: 0.32, length: 0.30, width: 0.075 },
  { offset: -0.12, length: 0.18, width: 0.070 },
  { offset: 0.46, length: 0.46, width: 0.065 },
  { offset: 0.08, length: 0.10, width: 0.060 }
];

/** 渲染一帧所需的全部参数。 */
export interface RenderParams {
  /** 0..1 音量。 */
  level: number;
  /** 是否点燃。 */
  isLit: boolean;
  /** 0..1 燃烧进度。 */
  burnProgress: number;
  isPaused: boolean;
  /** 蜡体配色。 */
  palette: CandlePalette;
  /** 底部为控件预留的高度。 */
  bottomReserve: number;
  /** 顶部为导航栏预留的高度。 */
  topReserve: number;
  /** 火苗正在渐弱熄灭。 */
  isDying: boolean;
  /** 画布宽度（vp）。 */
  width: number;
  /** 画布高度（vp）。 */
  height: number;
}

/** 场景几何：一次算好，所有绘制函数共用。 */
interface SceneLayout {
  candleWidth: number;
  rx: number;
  capRy: number;
  cx: number;
  baseY: number;
  candleHeight: number;
  topY: number;
}

/** 烛台几何。 */
interface DishGeometry {
  cx: number;
  centerY: number;
  rx: number;
  ry: number;
  wall: number;
  innerRx: number;
  innerRy: number;
  innerCx: number;
  innerCy: number;
}

/** 路径上的一个点。 */
interface PathPoint {
  x: number;
  y: number;
}

/** 可点区域（左上角 + 尺寸）。 */
export interface HitRect {
  x: number;
  y: number;
  width: number;
  height: number;
}

/** 外焰的叠加层：缩放与透明度。 */
interface FlameLayer {
  scale: number;
  alpha: number;
}

/**
 * 虚拟蜡烛渲染器。
 *
 * 场景自后向前：墙面暗色渐变 → 环境光 → 桌面与暖光斑 → 烛台 → 蜡烛本体
 * （圆柱 + 火山口蜡池 + 滴蜡 + 烛芯）→ 火焰 → 光晕 → 烛台前缘。
 *
 * 火焰按真实烛焰的三层结构绘制：焰心（缺氧、偏蓝、几乎不发光）、
 * 内焰（含碳粒、最亮、金黄）、外焰（充分燃烧、几乎不可见）。
 * 轮廓由「底部锚定的锥形收窄 + 值噪声湍流」驱动，颜色走黑体色温阶梯
 * （暗红 → 橙 → 黄 → 近白），不使用 HSL 色相旋转。
 *
 * 火焰形状、光晕、场景环境光共用同一个 flicker 值，避免「火在抖但光不动」。
 *
 * 本类是纯绘制逻辑，不依赖任何 ArkUI 状态，便于单独跑起来做视觉校对。
 * 与 iOS `CandleView.swift` 的差异（均为实现差异，视觉一致）：
 * - SwiftUI 的 GraphicsContext 换成 CanvasRenderingContext2D（默认单位 vp）；
 * - SwiftUI 的 reduceMotion 静态帧没有对应 ArkUI 开关，这里始终播放动画；
 * - iOS 的 `Color.mix(with:by:)` 扩展在本仓库缺失，这里按分量线性插值实现
 *   （mixRgb），语义与常见实现一致。
 */
export class CandleRenderer {
  private ctx: CanvasRenderingContext2D;

  /** 熄灭时刻（秒），-1 表示还没熄过。 */
  private extinguishTime: number = -1;
  /** 渐弱开始时刻（秒），-1 表示没在渐弱。 */
  private dieStart: number = -1;
  /** 倒下开始时刻（秒），-1 表示没倒。 */
  private fallStart: number = -1;
  private fallTarget: number = 0;
  /** 扶正开始时刻（秒），-1 表示没在扶正。 */
  private recoverStart: number = -1;
  private recoverFrom: number = 0;
  private lastFallTime: number = 0;
  private recoverTimer: number = -1;

  /** 上一次帧看到的属性值，用于检测变化（对应 iOS 的 onChange）。 */
  private lastIsLit: boolean = false;
  private lastIsDying: boolean = false;
  private lastLevel: number = 0;

  constructor(ctx: CanvasRenderingContext2D) {
    this.ctx = ctx;
  }

  /** 停止所有内部计时（页面消失时调用）。 */
  dispose(): void {
    this.clearRecoverTimer();
  }

  /** 画一帧。now 为当前时间（秒）。 */
  draw(params: RenderParams, now: number): void {
    this.detectChanges(params, now);
    this.drawScene(params, now);
  }

  /** 蜡烛本体（蜡身与烛台）的可点区域。 */
  bodyHitRect(params: RenderParams): HitRect {
    const layout: SceneLayout = this.sceneLayout(params, Math.min(Math.max(params.burnProgress, 0), 1));
    const top: number = layout.topY - layout.capRy;
    const bottom: number = layout.baseY + layout.candleWidth * 0.7;
    const width: number = layout.candleWidth * 2.3;
    return { x: layout.cx - width / 2, y: top, width: width, height: bottom - top };
  }

  /** 火苗的可点区域：从烛芯根部往上，覆盖最旺时的焰尖。 */
  flameHitRect(params: RenderParams): HitRect {
    const layout: SceneLayout = this.sceneLayout(params, Math.min(Math.max(params.burnProgress, 0), 1));
    const top: number = layout.topY - layout.candleWidth * 1.9;
    const bottom: number = layout.topY - layout.capRy;
    const width: number = layout.candleWidth * 1.8;
    return { x: layout.cx - width / 2, y: top, width: width, height: bottom - top };
  }

  // MARK: - 倒下与扶正

  private detectChanges(params: RenderParams, now: number): void {
    if (params.isLit !== this.lastIsLit) {
      this.lastIsLit = params.isLit;
      if (params.isLit) {
        this.extinguishTime = -1;
      } else {
        this.extinguishTime = now;
        this.standUp();
      }
    }
    if (params.isDying !== this.lastIsDying) {
      this.lastIsDying = params.isDying;
      this.dieStart = params.isDying ? now : -1;
    }
    if (params.level !== this.lastLevel) {
      this.lastLevel = params.level;
      this.maybeFall(params);
    }
  }

  private maybeFall(params: RenderParams): void {
    if (!params.isLit || params.isPaused || this.fallStart >= 0 || !(params.level > 0.72)) {
      return;
    }
    const now: number = Date.now() / 1000;
    if (this.recoverStart >= 0 && now - this.recoverStart < 1.6) {
      return;
    }
    if (!(now - this.lastFallTime > 15)) {
      return;
    }
    if (!(Math.random() < 0.004)) {
      return;
    }
    this.isFallen(now);
  }

  private isFallen(now: number): void {
    this.lastFallTime = now;
    this.recoverStart = -1;
    this.fallTarget = Math.random() < 0.5 ? 76 : -76;
    this.fallStart = now;
    this.clearRecoverTimer();
    // 5 秒后自动扶正。
    this.recoverTimer = setTimeout(() => {
      this.standUp();
    }, 5000);
  }

  private standUp(): void {
    if (this.fallStart < 0) {
      return;
    }
    const now: number = Date.now() / 1000;
    this.recoverFrom = this.fallTarget * springStep(now - this.fallStart);
    this.recoverStart = now;
    this.fallStart = -1;
    this.clearRecoverTimer();
  }

  private clearRecoverTimer(): void {
    if (this.recoverTimer >= 0) {
      clearTimeout(this.recoverTimer);
      this.recoverTimer = -1;
    }
  }

  /** 倒下角度由时间解析算出（欠阻尼弹簧阶跃响应）。 */
  private fallAngle(t: number): number {
    if (this.fallStart >= 0) {
      const elapsed: number = t - this.fallStart;
      if (elapsed >= 0) {
        return this.fallTarget * springStep(elapsed);
      }
    }
    if (this.recoverStart >= 0) {
      const elapsed: number = t - this.recoverStart;
      if (elapsed >= 0) {
        return this.recoverFrom * (1 - springStep(elapsed));
      }
    }
    return 0;
  }

  // MARK: - 场景

  private sceneLayout(params: RenderParams, progress: number): SceneLayout {
    const available: number = Math.max(params.height - params.topReserve - params.bottomReserve, 1);
    const candleWidth: number = Math.min(params.width * 0.21, available / 7.1);
    const rx: number = candleWidth / 2;
    // 烛台前缘和投影会伸到 baseY 之下，底座整体上移留出这段深度
    const baseY: number = params.height - params.bottomReserve - candleWidth * 0.62;
    const candleHeight: number = candleWidth * (4.7 - 2.5 * progress);
    return {
      candleWidth: candleWidth,
      rx: rx,
      capRy: rx * 0.24,
      cx: params.width / 2,
      baseY: baseY,
      candleHeight: candleHeight,
      topY: baseY - candleHeight
    };
  }

  private drawScene(params: RenderParams, rawT: number): void {
    const w: number = params.width;
    const h: number = params.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    const ctx: CanvasRenderingContext2D = this.ctx;
    ctx.clearRect(0, 0, w, h);

    const t: number = params.isPaused ? 0 : rawT;
    const progress: number = Math.min(Math.max(params.burnProgress, 0), 1);
    const intensity: number = Math.min(Math.max(params.level, 0), 1);
    // 渐弱熄灭：火苗与环境光一起按 fade 收干净
    let fade: number = 1;
    if (this.dieStart >= 0) {
      fade = Math.max(0, 1 - (rawT - this.dieStart) / FLAME_FADE_DURATION);
    }
    const brightness: number = (params.isPaused ? intensity * 0.55 : intensity) * fade;

    const layout: SceneLayout = this.sceneLayout(params, progress);
    const candleWidth: number = layout.candleWidth;
    const rx: number = layout.rx;
    const capRy: number = layout.capRy;
    const cx: number = layout.cx;
    const baseY: number = layout.baseY;
    const candleHeight: number = layout.candleHeight;
    const topY: number = layout.topY;

    // 声音越大 → 抖动越剧烈；flicker 同时驱动火焰、光晕与环境光
    const flicker: number = 1 + (Math.sin(t * 8.7) * 0.42 + Math.sin(t * 15.3 + 1.2) * 0.26
      + Math.sin(t * 23.9 + 0.7) * 0.15)
      * (0.14 + intensity * 0.30);

    // 只让火焰跟着声音抖，蜡烛和烛台保持不动
    let flameX: number = cx;
    let flameStretch: number = 0;
    if (params.isLit && !params.isPaused && this.fallStart < 0) {
      const jump: number = Math.max(0, (intensity - 0.45) / 0.55);
      if (jump > 0) {
        flameX += Math.sin(t * 27.0) * jump * 1.8 + Math.sin(t * 41.0 + 1.1) * jump * 0.9;
        flameStretch = Math.abs(Math.sin(t * 19.0 + 0.3)) * jump * 2.6;
      }
    }

    const wickHeight: number = candleWidth * 0.20;
    const flameHeight: number =
      (candleWidth * (0.95 + 0.55 * brightness) * (0.95 + 0.08 * flicker) + flameStretch) * fade;
    const flameWidth: number = candleWidth * (0.40 + 0.26 * brightness);
    const flameBaseY: number = topY - wickHeight * 0.45;

    this.drawBackdrop(w, h);
    if (params.isLit && fade > 0.01) {
      this.drawAmbientLight(flameX, flameBaseY, flameHeight, w, h, brightness, flicker);
    }
    this.drawTable(w, h, cx, baseY, candleWidth, brightness, flicker);

    const dish: DishGeometry = {
      cx: cx,
      centerY: baseY + candleWidth * 0.07,
      rx: candleWidth * 1.05,
      ry: candleWidth * 1.05 * 0.30,
      wall: candleWidth * 0.12,
      innerRx: candleWidth * 1.05 * 0.86,
      innerRy: candleWidth * 1.05 * 0.30 * 0.86,
      innerCx: cx,
      innerCy: baseY + candleWidth * 0.07 + candleWidth * 1.05 * 0.30 * 0.04
    };
    this.drawDishShadow(dish);
    this.drawDishBack(dish, brightness);

    // 蜡烛与火焰作为一个整体绕底部倒下，烛台和桌面不动
    const angle: number = this.fallAngle(rawT);
    ctx.save();
    if (angle !== 0) {
      ctx.translate(cx, baseY);
      ctx.rotate(angle * Math.PI / 180);
      ctx.translate(-cx, -baseY);
    }
    this.drawCandleBody(params, cx, rx, capRy, topY, baseY, brightness);
    this.drawCandleTop(params, cx, rx, capRy, topY, progress, brightness, flicker, t);
    this.drawDrips(params, cx, rx, capRy, topY, candleHeight, progress);
    this.drawWick(params, cx, topY + capRy * 0.15, wickHeight, brightness, flicker);
    ctx.restore();

    if (params.isLit && fade > 0.01) {
      this.drawGlow(flameX, flameBaseY, flameHeight, flameWidth, candleWidth, brightness, flicker);
      ctx.save();
      if (angle !== 0) {
        ctx.translate(cx, baseY);
        ctx.rotate(angle * Math.PI / 180);
        ctx.translate(-cx, -baseY);
      }
      this.drawFlame(flameX, flameBaseY, flameHeight, flameWidth, t, brightness);
      if (!params.isPaused) {
        this.drawSparks(flameX, flameBaseY - flameHeight, t, brightness);
      }
      ctx.restore();
    } else if (this.extinguishTime >= 0) {
      const age: number = rawT - this.extinguishTime;
      if (age >= 0 && age < 3.2) {
        this.drawSmoke(cx, topY - wickHeight, age);
      }
    }

    this.drawDishFront(dish, brightness);
  }

  // MARK: - 墙面与桌面

  /** 墙面暗色渐变。 */
  private drawBackdrop(w: number, h: number): void {
    const g: CanvasGradient = this.ctx.createLinearGradient(0, 0, 0, h);
    g.addColorStop(0, css(0.060, 0.043, 0.034));
    g.addColorStop(1, css(0.040, 0.029, 0.024));
    this.ctx.fillStyle = g;
    this.ctx.fillRect(0, 0, w, h);
  }

  /** 环境光：场景里唯一的暖光源，中心在火焰几何中心略偏下（最亮点在内焰）。 */
  private drawAmbientLight(cx: number, baseY: number, flameHeight: number, w: number, h: number,
    brightness: number, flicker: number): void {
    const centerX: number = cx;
    const centerY: number = baseY - flameHeight * 0.35;
    const radius: number = Math.max(w, h) * (0.55 + brightness * 0.30);
    const strength: number = (0.06 + brightness * 0.11) * (0.90 + 0.20 * flicker);
    const g: CanvasGradient = this.ctx.createRadialGradient(
      centerX, centerY, radius * 0.05, centerX, centerY, radius);
    g.addColorStop(0, css(1.00, 0.66, 0.32, strength));
    g.addColorStop(0.5, css(1.00, 0.42, 0.14, strength * 0.30));
    g.addColorStop(1, 'rgba(0,0,0,0)');
    this.ctx.fillStyle = g;
    this.ctx.fillRect(0, 0, w, h);
  }

  private drawTable(w: number, h: number, cx: number, baseY: number, candleWidth: number,
    brightness: number, flicker: number): void {
    const horizon: number = baseY - candleWidth * 0.42;
    const g: CanvasGradient = this.ctx.createLinearGradient(0, horizon, 0, h);
    g.addColorStop(0, css(0.105, 0.074, 0.054));
    g.addColorStop(0.5, css(0.058, 0.041, 0.032));
    g.addColorStop(1, css(0.032, 0.023, 0.019));
    this.ctx.fillStyle = g;
    this.ctx.fillRect(0, horizon, w, h - horizon);

    if (brightness <= 0.01) {
      return;
    }
    const poolRx: number = candleWidth * 3.6;
    const poolRy: number = poolRx * 0.24;
    this.ctx.globalCompositeOperation = 'lighter';
    this.fillEllipse(cx, baseY + poolRy * 0.30, poolRx, poolRy, [
      { offset: 0, color: css(1.00, 0.62, 0.28, 0.22 * brightness * (0.90 + 0.20 * flicker)) },
      { offset: 0.5, color: css(1.00, 0.45, 0.16, 0.08 * brightness) },
      { offset: 1, color: css(1.00, 0.35, 0.10, 0) }
    ]);
    this.ctx.globalCompositeOperation = 'source-over';
  }

  // MARK: - 烛台

  private drawDishShadow(dish: DishGeometry): void {
    this.fillEllipse(dish.cx, dish.centerY + dish.wall, dish.rx * 1.35, dish.ry * 1.45, [
      { offset: 0, color: 'rgba(0,0,0,0.55)' },
      { offset: 0.5, color: 'rgba(0,0,0,0.22)' },
      { offset: 1, color: 'rgba(0,0,0,0)' }
    ]);
  }

  private drawDishBack(dish: DishGeometry, brightness: number): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    // 侧壁：顶面下弧与底面下弧之间的环带
    const top: PathPoint[] = this.ellipsePoints(dish.cx, dish.centerY, dish.rx, dish.ry, true);
    const bottom: PathPoint[] = this.ellipsePoints(
      dish.cx, dish.centerY + dish.wall, dish.rx * 0.93, dish.ry * 0.93, true);
    ctx.beginPath();
    ctx.moveTo(top[top.length - 1].x, top[top.length - 1].y);
    for (let i: number = bottom.length - 2; i >= 0; i--) {
      ctx.lineTo(bottom[i].x, bottom[i].y);
    }
    ctx.lineTo(top[0].x, top[0].y);
    for (let i: number = 1; i < top.length; i++) {
      ctx.lineTo(top[i].x, top[i].y);
    }
    ctx.closePath();

    const wallGradient: CanvasGradient = ctx.createLinearGradient(dish.cx - dish.rx, 0, dish.cx + dish.rx, 0);
    wallGradient.addColorStop(0.00, css(0.20, 0.13, 0.07));
    wallGradient.addColorStop(0.22, css(0.52, 0.36, 0.17));
    wallGradient.addColorStop(0.40, css(0.74, 0.55, 0.27));
    wallGradient.addColorStop(0.70, css(0.46, 0.31, 0.15));
    wallGradient.addColorStop(1.00, css(0.18, 0.12, 0.06));
    ctx.fillStyle = wallGradient;
    ctx.fill();

    // 盘面：外沿亮、越往里越暗
    this.fillEllipse(dish.cx, dish.centerY, dish.rx, dish.ry, [
      { offset: 0, color: css(0.30, 0.20, 0.10) },
      { offset: 0.5, color: css(0.54, 0.38, 0.18) },
      { offset: 1, color: css(0.80, 0.62, 0.32) }
    ]);

    // 盘心凹槽
    this.fillEllipse(dish.innerCx, dish.innerCy, dish.innerRx, dish.innerRy, [
      { offset: 0, color: css(0.15, 0.10, 0.06) },
      { offset: 0.5, color: css(0.22, 0.15, 0.08) },
      { offset: 1, color: css(0.30, 0.21, 0.11) }
    ]);

    if (brightness <= 0.01) {
      return;
    }
    ctx.globalCompositeOperation = 'lighter';
    this.fillEllipse(dish.innerCx, dish.innerCy, dish.innerRx, dish.innerRy, [
      { offset: 0, color: css(1.00, 0.60, 0.26, 0.30 * brightness) },
      { offset: 0.5, color: css(1.00, 0.45, 0.16, 0.10 * brightness) },
      { offset: 1, color: css(1.00, 0.35, 0.10, 0) }
    ]);
    ctx.globalCompositeOperation = 'source-over';
  }

  /** 烛台前缘：外沿与内沿之间的下半环带，加一道受光高光。 */
  private drawDishFront(dish: DishGeometry, brightness: number): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const outer: PathPoint[] = this.ellipsePoints(dish.cx, dish.centerY, dish.rx, dish.ry, true);
    const inner: PathPoint[] = this.ellipsePoints(dish.innerCx, dish.innerCy, dish.innerRx, dish.innerRy, true);
    ctx.beginPath();
    ctx.moveTo(outer[0].x, outer[0].y);
    for (let i: number = 1; i < outer.length; i++) {
      ctx.lineTo(outer[i].x, outer[i].y);
    }
    for (let i: number = inner.length - 1; i >= 0; i--) {
      ctx.lineTo(inner[i].x, inner[i].y);
    }
    ctx.closePath();

    const rimGradient: CanvasGradient = ctx.createLinearGradient(dish.cx - dish.rx, 0, dish.cx + dish.rx, 0);
    rimGradient.addColorStop(0, css(0.30, 0.20, 0.10));
    rimGradient.addColorStop(0.5, css(0.64, 0.46, 0.22));
    rimGradient.addColorStop(1, css(0.34, 0.23, 0.11));
    ctx.fillStyle = rimGradient;
    ctx.fill();

    ctx.beginPath();
    ctx.moveTo(outer[0].x, outer[0].y);
    for (let i: number = 1; i < outer.length; i++) {
      ctx.lineTo(outer[i].x, outer[i].y);
    }
    ctx.strokeStyle = css(1.00, 0.86, 0.60, 0.20 + 0.35 * brightness);
    ctx.lineWidth = 1.2;
    ctx.stroke();
  }

  // MARK: - 蜡烛本体

  private drawCandleBody(params: RenderParams, cx: number, rx: number, capRy: number, topY: number,
    baseY: number, brightness: number): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const palette: CandlePalette = params.palette;
    const height: number = baseY - topY;

    this.buildCylinderPath(cx, topY, baseY, rx, capRy);

    // 横向明暗：左暗 → 偏左高光 → 右侧受光 → 右缘最暗，读成一根圆柱
    const bodyGradient: CanvasGradient = ctx.createLinearGradient(cx - rx, 0, cx + rx, 0);
    bodyGradient.addColorStop(0.00, rgbCss(mixRgb(palette.bodyShade, BLACK, 0.28)));
    bodyGradient.addColorStop(0.12, rgbCss(mixRgb(palette.bodyShade, palette.bodyMid, 0.50)));
    bodyGradient.addColorStop(0.34, rgbCss(palette.bodyLight));
    bodyGradient.addColorStop(0.56, rgbCss(mixRgb(palette.bodyLight, palette.bodyShade, 0.20)));
    bodyGradient.addColorStop(0.84, rgbCss(palette.bodyShadeRight));
    bodyGradient.addColorStop(1.00, rgbCss(mixRgb(palette.bodyShadeRight, BLACK, 0.38)));
    ctx.fillStyle = bodyGradient;
    ctx.fill();

    // 石蜡半透：靠近火焰的顶部透出暖光
    if (brightness > 0.02) {
      const glowHeight: number = Math.min(height * 0.6, rx * 2.6);
      this.buildCylinderPath(cx, topY, baseY, rx, capRy);
      const glowGradient: CanvasGradient = ctx.createLinearGradient(0, topY, 0, topY + glowHeight);
      glowGradient.addColorStop(0, css(1.00, 0.72, 0.42, 0.34 * brightness));
      glowGradient.addColorStop(0.5, css(1.00, 0.60, 0.26, 0.10 * brightness));
      glowGradient.addColorStop(1, css(1.00, 0.60, 0.26, 0));
      ctx.fillStyle = glowGradient;
      ctx.fill();
    }

    // 底部压暗：靠近烛台的一段被盘沿遮住一部分光
    this.buildCylinderPath(cx, topY, baseY, rx, capRy);
    const darkGradient: CanvasGradient = ctx.createLinearGradient(
      0, baseY - height * 0.28, 0, baseY + capRy);
    darkGradient.addColorStop(0, 'rgba(0,0,0,0)');
    darkGradient.addColorStop(1, 'rgba(0,0,0,0.30)');
    ctx.fillStyle = darkGradient;
    ctx.fill();

    // 竖向柔光带
    ctx.globalCompositeOperation = 'lighter';
    this.fillEllipse(cx - rx * 0.36, (topY + baseY) / 2, rx * 0.20, height * 0.42, [
      { offset: 0, color: 'rgba(255,255,255,0.16)' },
      { offset: 0.5, color: 'rgba(255,255,255,0.05)' },
      { offset: 1, color: 'rgba(255,255,255,0)' }
    ]);
    ctx.globalCompositeOperation = 'source-over';
  }

  /** 顶面：外沿蜡壁 + 凹陷的熔蜡池。池心比顶面略低，所以远侧内壁露得更多。 */
  private drawCandleTop(params: RenderParams, cx: number, rx: number, capRy: number, topY: number,
    progress: number, brightness: number, flicker: number, t: number): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const palette: CandlePalette = params.palette;

    this.fillEllipse(cx, topY, rx, capRy, [
      { offset: 0, color: rgbCss(palette.bodyLight) },
      { offset: 0.5, color: rgbCss(mixRgb(palette.bodyLight, palette.bodyMid, 0.55)) },
      { offset: 1, color: rgbCss(palette.bodyShadeRight) }
    ]);

    const wellScale: number = 0.66 + 0.12 * progress;
    const wellCx: number = cx;
    const wellCy: number = topY + capRy * 0.12;
    const wellRx: number = rx * wellScale;
    const wellRy: number = capRy * wellScale;

    // 熔蜡池：轮廓用噪声扰动（圆周采样，保证接缝连续）
    const steps: number = 28;
    ctx.beginPath();
    for (let i: number = 0; i <= steps; i++) {
      const a: number = i / steps * 2 * Math.PI;
      const n: number = valueNoise(Math.cos(a) * 2.2, Math.sin(a) * 2.2 + t * 0.05) - 0.5;
      const px: number = wellCx + Math.cos(a) * wellRx * (1 + n * 0.10);
      const py: number = wellCy + Math.sin(a) * wellRy * (1 + n * 0.10);
      if (i === 0) {
        ctx.moveTo(px, py);
      } else {
        ctx.lineTo(px, py);
      }
    }
    ctx.closePath();
    const poolGradient: CanvasGradient = ctx.createLinearGradient(cx, wellCy - wellRy, cx, wellCy + wellRy);
    poolGradient.addColorStop(0, rgbCss(mixRgb(palette.poolBottom, BLACK, 0.12)));
    poolGradient.addColorStop(0.5, rgbCss(mixRgb(palette.poolMid, BLACK, 0.05)));
    poolGradient.addColorStop(1, rgbCss(mixRgb(palette.poolBottom, BLACK, 0.20)));
    ctx.fillStyle = poolGradient;
    ctx.fill();

    // 远侧内壁被火焰照亮
    const upper: PathPoint[] = this.ellipsePoints(wellCx, wellCy, wellRx, wellRy, false);
    ctx.beginPath();
    ctx.moveTo(upper[0].x, upper[0].y);
    for (let i: number = 1; i < upper.length; i++) {
      ctx.lineTo(upper[i].x, upper[i].y);
    }
    ctx.strokeStyle = css(1.00, 0.86, 0.62, 0.28 + 0.45 * brightness);
    ctx.lineWidth = Math.max(1, rx * 0.05);
    ctx.stroke();

    // 液面高光（偏一侧，不是正圆硬币感）
    const specX: number = cx - wellRx * 0.55;
    const specY: number = wellCy - wellRy * 0.55;
    const specW: number = wellRx * 1.1;
    const specH: number = wellRy * 0.5;
    ctx.beginPath();
    ctx.ellipse(specX + specW / 2, specY + specH / 2, specW / 2, specH / 2, 0, 0, Math.PI * 2);
    const specGradient: CanvasGradient = ctx.createLinearGradient(specX, 0, specX + specW, 0);
    specGradient.addColorStop(0, css(1.00, 0.95, 0.82, 0.25 + 0.35 * brightness));
    specGradient.addColorStop(1, css(1.00, 0.95, 0.82, 0));
    ctx.fillStyle = specGradient;
    ctx.fill();

    // 火焰在液面上的倒影
    if (brightness > 0.02) {
      ctx.globalCompositeOperation = 'lighter';
      this.fillEllipse(cx, wellCy + wellRy * 0.15, wellRx * 0.22, wellRy * 0.55, [
        { offset: 0, color: css(1.00, 0.85, 0.55, 0.55 * brightness * (0.85 + 0.15 * flicker)) },
        { offset: 0.5, color: css(1.00, 0.60, 0.25, 0.20 * brightness) },
        { offset: 1, color: css(1.00, 0.45, 0.15, 0) }
      ]);
      ctx.globalCompositeOperation = 'source-over';
    }

    // 外沿：远侧吃到火焰的轮廓光，近侧一道暗边把唇口交代清楚
    const outerUpper: PathPoint[] = this.ellipsePoints(cx, topY, rx, capRy, false);
    ctx.beginPath();
    ctx.moveTo(outerUpper[0].x, outerUpper[0].y);
    for (let i: number = 1; i < outerUpper.length; i++) {
      ctx.lineTo(outerUpper[i].x, outerUpper[i].y);
    }
    ctx.strokeStyle = css(1.00, 0.80, 0.52, 0.20 + 0.40 * brightness);
    ctx.lineWidth = 1.2;
    ctx.stroke();

    const outerLower: PathPoint[] = this.ellipsePoints(cx, topY, rx, capRy, true);
    ctx.beginPath();
    ctx.moveTo(outerLower[0].x, outerLower[0].y);
    for (let i: number = 1; i < outerLower.length; i++) {
      ctx.lineTo(outerLower[i].x, outerLower[i].y);
    }
    ctx.strokeStyle = rgbCss(mixRgb(palette.bodyShade, BLACK, 0.45), 0.35);
    ctx.lineWidth = 1;
    ctx.stroke();
  }

  /** 滴蜡：每条都从唇口挂下来，随燃烧进度变长，末端鼓成一颗水滴。 */
  private drawDrips(params: RenderParams, cx: number, rx: number, capRy: number, topY: number,
    height: number, progress: number): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const palette: CandlePalette = params.palette;
    for (let i: number = 0; i < DRIPS.length; i++) {
      const drip: Drip = DRIPS[i];
      const x: number = cx + rx * drip.offset;
      const lipY: number = topY + capRy * Math.sqrt(Math.max(0, 1 - drip.offset * drip.offset));
      const w: number = rx * 2 * drip.width;
      const len: number = height * drip.length * (0.28 + 0.72 * progress);
      if (len <= w) {
        continue;
      }

      // 阴影
      ctx.save();
      ctx.translate(w * 0.24, w * 0.10);
      this.buildDripPath(x, lipY - 1, w, len);
      ctx.fillStyle = 'rgba(0,0,0,0.20)';
      ctx.fill();
      ctx.restore();

      this.buildDripPath(x, lipY - 1, w, len);
      const dripGradient: CanvasGradient = ctx.createLinearGradient(x - w / 2, 0, x + w / 2, 0);
      dripGradient.addColorStop(0, rgbCss(palette.dripLight));
      dripGradient.addColorStop(0.5, rgbCss(mixRgb(palette.dripLight, palette.dripShade, 0.35)));
      dripGradient.addColorStop(1, rgbCss(palette.dripShade));
      ctx.fillStyle = dripGradient;
      ctx.fill();

      const bulbX: number = x - w * 0.26;
      const bulbY: number = lipY + len - w * 0.95;
      ctx.beginPath();
      ctx.ellipse(bulbX + w * 0.18, bulbY + w * 0.25, w * 0.18, w * 0.25, 0, 0, Math.PI * 2);
      ctx.fillStyle = rgbCss(palette.dripDrop, 0.55);
      ctx.fill();
    }
  }

  private buildDripPath(x: number, topY: number, w: number, len: number): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    ctx.beginPath();
    ctx.moveTo(x - w / 2, topY);
    ctx.lineTo(x - w * 0.40, topY + len - w * 0.62);
    ctx.bezierCurveTo(x - w * 0.66, topY + len + w * 0.28,
      x + w * 0.66, topY + len + w * 0.28,
      x + w * 0.40, topY + len - w * 0.62);
    ctx.lineTo(x + w / 2, topY);
    ctx.closePath();
  }

  private drawWick(params: RenderParams, cx: number, baseY: number, height: number, brightness: number,
    flicker: number): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const steps: number = 14;
    const left: PathPoint[] = [];
    const right: PathPoint[] = [];
    for (let i: number = 0; i <= steps; i++) {
      const v: number = i / steps;
      const x: number = cx + Math.sin(v * 1.9) * height * 0.15;
      const y: number = baseY - height * v;
      const w: number = height * (0.20 - 0.10 * v);
      left.push({ x: x - w / 2, y: y });
      right.push({ x: x + w / 2, y: y });
    }
    ctx.beginPath();
    ctx.moveTo(left[0].x, left[0].y);
    for (let i: number = 1; i < left.length; i++) {
      ctx.lineTo(left[i].x, left[i].y);
    }
    for (let i: number = right.length - 1; i >= 0; i--) {
      ctx.lineTo(right[i].x, right[i].y);
    }
    ctx.closePath();
    const wickGradient: CanvasGradient = ctx.createLinearGradient(0, baseY, 0, baseY - height);
    wickGradient.addColorStop(0, css(0.24, 0.18, 0.14));
    wickGradient.addColorStop(1, css(0.08, 0.06, 0.05));
    ctx.fillStyle = wickGradient;
    ctx.fill();

    if (!params.isLit) {
      return;
    }
    const tipX: number = cx + Math.sin(1.9) * height * 0.15;
    const tipY: number = baseY - height;
    const emberRadius: number = height * 0.30;
    ctx.globalCompositeOperation = 'lighter';
    ctx.globalAlpha = Math.min(1, 0.45 + 0.55 * brightness * flicker);
    this.fillEllipse(tipX, tipY, emberRadius, emberRadius, [
      { offset: 0, color: css(1.00, 0.74, 0.32) },
      { offset: 0.5, color: css(1.00, 0.34, 0.08, 0.35) },
      { offset: 1, color: css(1.00, 0.30, 0.08, 0) }
    ]);
    ctx.globalAlpha = 1;
    ctx.globalCompositeOperation = 'source-over';
  }

  // MARK: - 光晕

  /** 火焰光晕（bloom）：加色叠加，半径与强度跟随同一个 flicker。 */
  private drawGlow(cx: number, baseY: number, flameHeight: number, flameWidth: number,
    candleWidth: number, brightness: number, flicker: number): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const centerX: number = cx;
    const centerY: number = baseY - flameHeight * 0.45;
    ctx.globalCompositeOperation = 'lighter';

    // 大范围柔光：让墙面和桌面真的像被照亮
    const haloRadius: number = candleWidth * (1.9 + 1.5 * brightness) * (0.94 + 0.12 * flicker);
    this.fillEllipse(centerX, centerY, haloRadius, haloRadius, [
      { offset: 0, color: css(1.00, 0.62, 0.28, 0.10 + 0.14 * brightness) },
      { offset: 0.5, color: css(1.00, 0.45, 0.16, 0.04 + 0.05 * brightness) },
      { offset: 1, color: css(1.00, 0.32, 0.08, 0) }
    ]);

    const radius: number = flameWidth * (2.0 + brightness * 2.6) * (0.92 + 0.16 * flicker);
    ctx.globalAlpha = 0.30 + 0.35 * brightness;
    this.fillEllipse(centerX, centerY, radius, radius, [
      { offset: 0, color: css(1.00, 0.70, 0.34, 0.55) },
      { offset: 0.5, color: css(1.00, 0.48, 0.16, 0.20) },
      { offset: 1, color: css(1.00, 0.32, 0.08, 0) }
    ]);
    ctx.globalAlpha = 1;
    ctx.globalCompositeOperation = 'source-over';
  }

  // MARK: - 火焰

  /**
   * 三层火焰：外焰（淡、几乎不可见）、内焰（最亮、金黄）、焰心（窄、近白），
   * 外加贴着烛芯的蓝色底座和焰心里的缺氧暗区。
   * 三层共用同一形状函数，但缩放、错相位、错振幅，避免整团火同步呼吸。
   */
  private drawFlame(cx: number, baseY: number, height: number, width: number, t: number,
    brightness: number): void {
    const ctx: CanvasRenderingContext2D = this.ctx;

    // 外焰：两层不同缩放的包络叠出柔边
    const layers: FlameLayer[] = [
      { scale: 1.14, alpha: 0.45 },
      { scale: 1.0, alpha: 1.0 }
    ];
    for (let i: number = 0; i < layers.length; i++) {
      const layer: FlameLayer = layers[i];
      const layerHeight: number = height * layer.scale;
      const layerWidth: number = width * layer.scale;
      this.buildFlamePath(cx, baseY, layerHeight, layerWidth, t, 0,
        width * (0.10 + brightness * 0.22), height * (0.030 + brightness * 0.050), 0.80, 0);
      const outerGradient: CanvasGradient = ctx.createLinearGradient(cx, baseY, cx, baseY - layerHeight);
      outerGradient.addColorStop(0.00, heatColor(0.42, 0.24 * layer.alpha));
      outerGradient.addColorStop(0.30, heatColor(0.36, 0.13 * layer.alpha));
      outerGradient.addColorStop(0.62, heatColor(0.28, 0.05 * layer.alpha));
      outerGradient.addColorStop(1.00, heatColor(0.22, 0.00));
      ctx.fillStyle = outerGradient;
      ctx.fill();
    }

    // 蓝色底座：贴着烛芯的一圈缺氧区，位置在内焰起点之下
    const blueWidth: number = width * 0.62;
    const blueHeight: number = height * 0.22;
    ctx.beginPath();
    ctx.ellipse(cx, baseY - blueHeight * 0.3, blueWidth / 2, blueHeight * 0.6, 0, 0, Math.PI * 2);
    const blueGradient: CanvasGradient = ctx.createRadialGradient(
      cx, baseY - blueHeight * 0.35, 0, cx, baseY - blueHeight * 0.35, blueWidth * 0.62);
    blueGradient.addColorStop(0, css(0.36, 0.62, 1.00, 0.50 + 0.25 * brightness));
    blueGradient.addColorStop(0.5, css(0.20, 0.40, 0.95, 0.22));
    blueGradient.addColorStop(1, css(0.16, 0.30, 0.90, 0));
    ctx.fillStyle = blueGradient;
    ctx.fill();

    // 内焰：含碳粒，最亮的一层，起点比蓝色底座略高
    const innerBaseY: number = baseY - height * 0.05;
    const innerHeight: number = height * 0.82;
    ctx.globalCompositeOperation = 'lighter';
    ctx.globalAlpha = 0.50 + 0.28 * brightness;
    this.buildFlamePath(cx, innerBaseY, innerHeight, width * 0.64, t, 0.35,
      width * (0.10 + brightness * 0.22) * 0.80, height * (0.030 + brightness * 0.050) * 0.90, 0.75, 1.7);
    const innerGradient: CanvasGradient = ctx.createLinearGradient(
      cx, innerBaseY, cx, innerBaseY - innerHeight);
    innerGradient.addColorStop(0.00, heatColor(0.64, 0.95));
    innerGradient.addColorStop(0.44, heatColor(0.58, 0.85));
    innerGradient.addColorStop(0.72, heatColor(0.46, 0.48));
    innerGradient.addColorStop(1.00, heatColor(0.34, 0.00));
    ctx.fillStyle = innerGradient;
    ctx.fill();

    // 焰心：窄而近白，最高不超过火焰高度的 40%
    ctx.globalAlpha = 0.58 + 0.28 * brightness;
    this.buildFlamePath(cx, innerBaseY - height * 0.03, height * 0.38, width * 0.30, t, 0.72,
      width * (0.10 + brightness * 0.22) * 0.55, height * (0.030 + brightness * 0.050) * 0.70, 0.80, 3.4);
    const coreGradient: CanvasGradient = ctx.createLinearGradient(
      cx, innerBaseY - height * 0.03, cx, innerBaseY - height * 0.41);
    coreGradient.addColorStop(0.00, heatColor(1.00, 0.95));
    coreGradient.addColorStop(0.30, heatColor(0.92, 0.80));
    coreGradient.addColorStop(0.60, heatColor(0.80, 0.40));
    coreGradient.addColorStop(0.92, heatColor(0.66, 0.00));
    ctx.fillStyle = coreGradient;
    ctx.fill();

    ctx.globalAlpha = 1;
    ctx.globalCompositeOperation = 'source-over';

    // 缺氧暗区：烛芯上方一小片还没烧起来的燃料蒸汽，压在内焰底部
    const darkWidth: number = width * 0.34;
    const darkHeight: number = height * 0.16;
    ctx.beginPath();
    ctx.ellipse(cx, innerBaseY - darkHeight * 0.5, darkWidth / 2, darkHeight / 2, 0, 0, Math.PI * 2);
    const darkGradient: CanvasGradient = ctx.createRadialGradient(
      cx, innerBaseY - darkHeight * 0.4, 0, cx, innerBaseY - darkHeight * 0.4, darkWidth * 0.6);
    darkGradient.addColorStop(0, css(0.10, 0.07, 0.06, 0.34));
    darkGradient.addColorStop(0.5, css(0.14, 0.09, 0.07, 0.14));
    darkGradient.addColorStop(1, css(0.14, 0.09, 0.07, 0));
    ctx.fillStyle = darkGradient;
    ctx.fill();
  }

  /** 火焰轮廓：底部锚定在烛芯，向上收窄并被噪声扰动。 */
  private buildFlamePath(cx: number, baseY: number, height: number, width: number, t: number,
    phase: number, sway: number, turbulence: number, taper: number, seed: number): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const segments: number = 28;
    const left: PathPoint[] = [];
    const right: PathPoint[] = [];

    for (let i: number = 0; i <= segments; i++) {
      const v: number = i / segments;
      // 泪滴轮廓：底部收窄 → 35% 高度处最宽 → 顶部收尖
      const peak: number = 0.35;
      let profile: number;
      if (v < peak) {
        profile = 0.32 + 0.68 * (v / peak);
      } else {
        profile = Math.pow(Math.max(0.0001, 1 - (v - peak) / (1 - peak)), taper);
      }
      const halfWidth: number = width * 0.5 * profile;

      // 低频摆动：底部不动，越往上摆幅越大
      const swayAmp: number = sway * Math.pow(v, 1.25);
      const drift: number = swayAmp * (Math.sin(t * 2.05 + phase + v * 1.7) * 0.70
        + Math.sin(t * 0.83 + phase * 1.6 + v * 2.4) * 0.50);

      // 中频湍流：噪声驱动轮廓抖动
      const n1: number = valueNoise(v * 2.1 + seed, t * 0.85 + phase) - 0.5;
      const n2: number = valueNoise(v * 5.3 + seed * 2.3, t * 2.05 + phase * 1.4) - 0.5;
      const turb: number = (n1 * 0.80 + n2 * 0.40) * turbulence * (0.20 + v);

      const x: number = cx + drift + turb;
      const y: number = baseY - height * v;
      left.push({ x: x - halfWidth, y: y });
      right.push({ x: x + halfWidth, y: y });
    }

    ctx.beginPath();
    ctx.moveTo(left[0].x, left[0].y);
    for (let i: number = 1; i < left.length; i++) {
      const previous: PathPoint = left[i - 1];
      const current: PathPoint = left[i];
      ctx.quadraticCurveTo(previous.x, previous.y, (previous.x + current.x) / 2, (previous.y + current.y) / 2);
    }
    ctx.lineTo(left[left.length - 1].x, left[left.length - 1].y);
    for (let i: number = right.length - 2; i >= 0; i--) {
      const current: PathPoint = right[i];
      const next: PathPoint = right[i + 1];
      ctx.quadraticCurveTo(current.x, current.y, (current.x + next.x) / 2, (current.y + next.y) / 2);
    }
    ctx.closePath();
  }

  // MARK: - 粒子与烟

  /** 火星：真实蜡烛很少迸火星，所以只在部分时间窗里偶发一簇，而不是常驻一圈。 */
  private drawSparks(cx: number, baseY: number, t: number, brightness: number): void {
    if (brightness <= 0.3) {
      return;
    }
    const ctx: CanvasRenderingContext2D = this.ctx;
    const window: number = 2.4;
    const slot: number = Math.floor(t / window);
    if (!(hash(slot + 17) < 0.35)) {
      return;
    }
    const local: number = t - slot * window;
    if (!(local < 1.0)) {
      return;
    }

    ctx.globalCompositeOperation = 'lighter';
    for (let i: number = 0; i < 3; i++) {
      const seed: number = hash(slot * 7 + i + 3);
      const life: number = 0.55 + seed * 0.4;
      const phase: number = Math.min(1, local / life);
      const rise: number = 26 + seed * 44;
      const y: number = baseY - phase * rise;
      const x: number = cx + (hash(slot * 13 + i) - 0.5) * 22 * phase
        + Math.sin(phase * 7 + seed * 12) * 3;
      const radius: number = (0.6 + seed * 0.9) * (1 - phase * 0.4);
      const alpha: number = Math.pow(Math.max(0, 1 - phase), 3.0) * brightness * 0.85;
      ctx.beginPath();
      ctx.arc(x, y, radius, 0, Math.PI * 2);
      ctx.fillStyle = css(1.00, 0.84, 0.42, alpha);
      ctx.fill();
    }
    ctx.globalCompositeOperation = 'source-over';
  }

  /** 熄火后的余烟，仅在熄灭瞬间短暂出现（蜡烛燃烧充分，平时无烟）。 */
  private drawSmoke(cx: number, top: number, age: number): void {
    const progress: number = age / 3.2;
    for (let i: number = 0; i < 7; i++) {
      const seed: number = hash(i + 91);
      const p: number = progress * (0.7 + seed * 0.5);
      const y: number = top - p * (50 + seed * 45);
      const x: number = cx + (seed - 0.5) * 8 + Math.sin(p * 5 + seed * 8) * 10 * p;
      const radius: number = (2.5 + seed * 4) * (1 + p * 2.2);
      const alpha: number = Math.max(0, 1 - p) * 0.16;
      this.fillEllipse(x, y, radius, radius, [
        { offset: 0, color: css(0.20, 0.19, 0.17, alpha) },
        { offset: 1, color: css(0.20, 0.19, 0.17, 0) }
      ]);
    }
  }

  // MARK: - 几何工具

  /** 椭圆半周采样点，顺序固定为「右端 → 左端」。 */
  private ellipsePoints(cx: number, cy: number, rx: number, ry: number, lower: boolean,
    steps: number = 48): PathPoint[] {
    const points: PathPoint[] = [];
    for (let i: number = 0; i <= steps; i++) {
      const a: number = i / steps * Math.PI;
      points.push({
        x: cx + Math.cos(a) * rx,
        y: cy + (lower ? 1 : -1) * Math.sin(a) * ry
      });
    }
    return points;
  }

  /** 圆柱轮廓：上顶面（上半弧）+ 侧壁 + 下底面（下半弧）。 */
  private buildCylinderPath(cx: number, topY: number, baseY: number, rx: number, ry: number): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const top: PathPoint[] = this.ellipsePoints(cx, topY, rx, ry, false);
    const bottom: PathPoint[] = this.ellipsePoints(cx, baseY, rx, ry, true);
    ctx.beginPath();
    ctx.moveTo(top[top.length - 1].x, top[top.length - 1].y);
    ctx.lineTo(bottom[bottom.length - 1].x, bottom[bottom.length - 1].y);
    for (let i: number = bottom.length - 2; i >= 0; i--) {
      ctx.lineTo(bottom[i].x, bottom[i].y);
    }
    ctx.lineTo(top[0].x, top[0].y);
    for (let i: number = 1; i < top.length; i++) {
      ctx.lineTo(top[i].x, top[i].y);
    }
    ctx.closePath();
  }

  /** 画一个带径向渐变的椭圆：先把坐标系纵向压扁，再画正圆，渐变才能贴着椭圆边缘收干净。 */
  private fillEllipse(cx: number, cy: number, rx: number, ry: number, stops: GradientStop[],
    startRadius: number = 0): void {
    if (rx <= 0) {
      return;
    }
    const ctx: CanvasRenderingContext2D = this.ctx;
    ctx.save();
    ctx.translate(cx, cy);
    ctx.scale(1, ry / rx);
    const g: CanvasGradient = ctx.createRadialGradient(0, 0, startRadius, 0, 0, rx);
    for (let i: number = 0; i < stops.length; i++) {
      g.addColorStop(stops[i].offset, stops[i].color);
    }
    ctx.fillStyle = g;
    ctx.beginPath();
    ctx.arc(0, 0, rx, 0, Math.PI * 2);
    ctx.fill();
    ctx.restore();
  }
}
