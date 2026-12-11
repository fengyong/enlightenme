/**
 * 烛火渲染用的数学与颜色工具。
 *
 * 与 iOS `CandleView.swift` 里的私有函数一一对应，参数与常数不可改：
 * 改动会让火焰湍流、色温阶梯与倒下回弹的手感发生变化。
 */

/** 混色用的纯黑。 */
export const BLACK: number[] = [0, 0, 0];

/** 一个渐变色档：偏移量（0..1）+ CSS 颜色。 */
export interface GradientStop {
  offset: number;
  color: string;
}

/** 线性插值。 */
export function lerp(a: number, b: number, t: number): number {
  return a + (b - a) * t;
}

/**
 * smoothstep：把 x 从 [edge0, edge1] 映射为 0..1 的平滑曲线。
 * edge0 == edge1 时返回 0，避免除零。
 */
export function smoothstep(edge0: number, edge1: number, x: number): number {
  if (edge1 === edge0) {
    return 0;
  }
  const u: number = Math.min(Math.max((x - edge0) / (edge1 - edge0), 0), 1);
  return u * u * (3 - 2 * u);
}

/**
 * 二维整数哈希（避免 sin 精度问题），返回 0..1。
 *
 * iOS 版用 64 位整数运算，这里用 32 位 imul：
 * 得到的噪声场与 iOS 不同但分布相同——噪声只驱动火焰湍流与蜡池轮廓，
 * 不参与任何几何计算，视觉上无差别。
 */
export function hash2(x: number, y: number): number {
  let h: number = (Math.imul(x, 374761393) + Math.imul(y, 668265263)) | 0;
  h = Math.imul(h ^ (h >>> 13), 1274126177);
  const u: number = (h ^ (h >>> 16)) >>> 0;
  return (u & 0x00ffffff) / 0x00ffffff;
}

/** 值噪声（Hermite 平滑的双线性插值），用于火焰湍流与蜡池轮廓。 */
export function valueNoise(x: number, y: number): number {
  const xi: number = Math.floor(x);
  const yi: number = Math.floor(y);
  const fx: number = x - xi;
  const fy: number = y - yi;
  const ux: number = fx * fx * (3 - 2 * fx);
  const uy: number = fy * fy * (3 - 2 * fy);
  const a: number = hash2(xi, yi);
  const b: number = hash2(xi + 1, yi);
  const c: number = hash2(xi, yi + 1);
  const d: number = hash2(xi + 1, yi + 1);
  return a + (b - a) * ux + (c - a) * uy + (a - b - c + d) * ux * uy;
}

/** 稳定伪随机（用于火星与烟的相位），返回 0..1。 */
export function hash(n: number): number {
  const x: number = Math.sin(n * 12.9898 + 78.233) * 43758.5453;
  return x - Math.floor(x);
}

/**
 * 黑体色温近似：暗红 → 橙 → 黄 → 近白。
 * 用四段 smoothstep 叠加，不做 HSL 色相旋转。
 */
export function heatColor(value: number, alpha: number = 1): string {
  const t: number = Math.min(Math.max(value, 0), 1);
  let r: number = 0;
  let g: number = 0;
  let b: number = 0;
  r += 1.00 * smoothstep(0.10, 0.42, t);
  g += 0.18 * smoothstep(0.10, 0.42, t);
  b += 0.03 * smoothstep(0.10, 0.42, t);
  r += 1.00 * smoothstep(0.34, 0.68, t);
  g += 0.55 * smoothstep(0.34, 0.68, t);
  b += 0.06 * smoothstep(0.34, 0.68, t);
  r += 1.00 * smoothstep(0.62, 0.90, t);
  g += 0.92 * smoothstep(0.62, 0.90, t);
  b += 0.45 * smoothstep(0.62, 0.90, t);
  r += 0.85 * smoothstep(0.88, 1.00, t);
  g += 0.95 * smoothstep(0.88, 1.00, t);
  b += 1.00 * smoothstep(0.88, 1.00, t);
  return css(Math.min(r, 1), Math.min(g, 1), Math.min(b, 1), alpha);
}

/**
 * 阻尼弹簧阶跃（欠阻尼），用于蜡烛倒下与扶正。
 * damping 0.42、omega 9.0：到位时略有回弹，像真实的火苗被压倒再弹回来。
 */
export function springStep(t: number): number {
  const damping: number = 0.42;
  const omega: number = 9.0;
  const damped: number = omega * Math.sqrt(1 - damping * damping);
  const envelope: number = Math.exp(-damping * omega * t);
  return 1 - envelope * (Math.cos(damped * t) + (damping * omega / damped) * Math.sin(damped * t));
}

/**
 * 两个颜色按比例混合：by = 0 返回自身，by = 1 返回目标色。
 *
 * 对应 iOS 的 `Color.mix(with:by:)`：按 sRGB 分量线性插值。
 */
export function mixRgb(base: number[], target: number[], by: number): number[] {
  const result: number[] = [];
  for (let i: number = 0; i < 3; i++) {
    result.push(lerp(base[i], target[i], by));
  }
  return result;
}

/** 0..1 的 RGB 分量 → CSS 颜色串。 */
export function css(r: number, g: number, b: number, alpha: number = 1): string {
  const rr: number = Math.round(Math.min(Math.max(r, 0), 1) * 255);
  const gg: number = Math.round(Math.min(Math.max(g, 0), 1) * 255);
  const bb: number = Math.round(Math.min(Math.max(b, 0), 1) * 255);
  return `rgba(${rr},${gg},${bb},${alpha})`;
}

/** 0..1 的 RGB 数组 → CSS 颜色串。 */
export function rgbCss(rgb: number[], alpha: number = 1): string {
  return css(rgb[0], rgb[1], rgb[2], alpha);
}
