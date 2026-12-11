# 任务 08 · 烛火 Canvas 渲染（最难，建议单独派）

**依赖**：任务 01（纯渲染，不依赖其它）｜ **产出**：`component/CandleCanvas.ets`、`component/MiniCandle.ets`

> 这是整个鸿蒙版工作量最大的一块（对应 iOS 的 963 行 `CandleView.swift`）。
> **建议拆成两轮**：先 08A（静态场景：背景/桌面/烛台/蜡身/蜡池/滴蜡/烛芯），验收通过后再 08B（火焰/辉光/火星/余烟/倒下动画）。
> 下面描述的是完整目标。

## 必须完成

### `component/CandleCanvas.ets`

外部接口（由父组件传入）：

```ts
@Component
export struct CandleCanvas {
  @Prop level: number = 0;          // 0..1 音量
  @Prop isLit: boolean = false;
  @Prop burnProgress: number = 0;   // 0..1 燃烧进度
  @Prop isPaused: boolean = false;
  @Prop palette: CandlePalette = ...;
  @Prop bottomReserve: number = 0;  // 底部控件预留高度
  @Prop topReserve: number = 0;     // 顶部导航预留高度
  @Prop isDying: boolean = false;   // 火苗渐弱
  onTapBody?: () => void;
  onTapFlame?: () => void;
}
```

### 渲染管线

1. `RenderingContextSettings(true)` + `CanvasRenderingContext2D`
2. `Canvas(this.ctx).width('100%').height('100%')`，用 `onAreaChange` 拿到画布尺寸
3. 动画循环：`setInterval(33)`（约 30fps），每帧 `clearRect` 后整幅重绘；`aboutToDisappear` 里 `clearInterval`
4. 点击热区：用 `.onClick` 覆盖在 Canvas 上的透明区域，或用 `Stack` + `position` 放两个透明可点击块（对应 iOS 的 `flameHitRect` / `bodyHitRect`）

### 场景层次（顺序与 iOS 完全一致）

1. 墙面暗色渐变（`#0F0B09` → `#0A0806` 竖向）
2. 环境光（径向渐变，中心在火焰几何中心略偏下）
3. 桌面（线性渐变 + 暖光斑椭圆，加色混合）
4. 烛台：投影 → 侧壁（线性渐变 5 档）→ 盘面椭圆 → 盘心凹槽 → 受光加色
5. 蜡烛本体（圆柱路径 + 6 档横向明暗线性渐变 + 顶部透光 + 底部压暗 + 竖向柔光带）
6. 顶面（外沿椭圆 + 噪声扰动的熔蜡池 + 远侧内壁高光 + 液面高光 + 火焰倒影 + 内外唇口）
7. 滴蜡（5 条，长度随燃烧进度变化，末端水滴）
8. 烛芯（锥形路径 + 点燃时的余烬辉光）
9. 辉光（两圈加色径向渐变）
10. 火焰三层：外焰（两层不同缩放做柔边）→ 蓝色底座 → 内焰（加色）→ 焰心 → 缺氧暗区
11. 火星（仅部分时间窗偶发一簇）
12. 余烟（熄灭后 3.2 秒内）
13. 烛台前缘（下半环带 + 受光高光描边）

### 关键数学函数（必须与 iOS 逐行等价）

放在 `component/CandleMath.ets`（新建文件）：

- `valueNoise(x, y): number` —— Hermite 平滑双线性插值
- `hash2(x, y): number` —— 32 位整数哈希
- `hash(n): number` —— `sin(n * 12.9898 + 78.233) * 43758.5453` 取小数
- `heatColor(value, alpha): string` —— 黑体色温近似，4 段 smoothstep（0.10/0.42、0.34/0.68、0.62/0.90、0.88/1.00）
- `springStep(t): number` —— 阻尼 0.42、ω 9.0 的欠阻尼弹簧阶跃
- `smoothstep(edge0, edge1, x): number`

### 其它必须一致的常量

- 蜡烛宽度：`min(width * 0.21, available / 7.1)`
- 底座 y：`height - bottomReserve - candleWidth * 0.62`
- 蜡烛高度：`candleWidth * (4.7 - 2.5 * progress)`
- 顶面椭圆 ry：`rx * 0.24`
- 滴蜡 5 条参数：offset/length/width = (-0.36,0.42,0.085)、(0.32,0.30,0.075)、(-0.12,0.18,0.070)、(0.46,0.46,0.065)、(0.08,0.10,0.060)
- 火焰轮廓：28 段、峰值在 35% 高度、taper 0.80/0.75/0.80、seed 0/1.7/3.4
- 倒下角度：随机目标 ±76°、5 秒后扶正、扶正用弹簧恢复

### `component/MiniCandle.ets`

设置页用的迷你蜡烛：只画圆柱、顶面蜡池、烛芯，明暗分档与主渲染器一致（`CONTRACT.md` 里 iOS 的 `MiniCandle` 对应实现）。

## ArkUI 绘制要点（见 `API-NOTES.md` 第 8 节）

- 椭圆用 `ctx.arc` + 坐标系压扁，或用 `Path2D` 手工构造（**不能用 SVG 字符串**）
- 线性渐变：`ctx.createLinearGradient` + `addColorStop`
- 径向渐变（椭圆）：`save → translate → scale(1, ry/rx) → 画圆 → restore`
- 加色混合：`ctx.globalCompositeOperation = 'lighter'`
- 颜色格式：`'#RRGGBB'` 或 `'rgba(r,g,b,a)'`，a 取 0..1

## 禁止

- 不要用 `Image`/SVG 资源代替 Canvas 绘制（这是本 App 的核心视觉）。
- 不要引入三方绘图库。
- 不要在动画循环里做对象大量分配（每帧复用 Path2D 或用 beginPath 路径）。

## 自检

```bash
cd harmony
grep -c "" entry/src/main/ets/component/CandleCanvas.ets
grep -n "createLinearGradient\|createRadialGradient\|globalCompositeOperation\|setInterval\|clearInterval" entry/src/main/ets/component/CandleCanvas.ets
grep -n "springStep\|valueNoise\|hash2\|heatColor" entry/src/main/ets/component/*.ets
grep -rnE "\bany\b|as any" entry/src/main/ets || true
```

## L1 编译

同前。

## L2 真机

- 首页静止时火苗持续轻微摇曳（不是静止贴图）
- 说话时火苗抖动明显、光晕变强、桌面光斑变亮
- 换配色 → 蜡体颜色变化，火焰仍是暖橙
- 快速点击蜡身 → 暂停/继续
- 点击火苗 → 触发 `onTapFlame`
- 烧到一半 → 蜡烛变矮、滴蜡变长

---

## 可粘贴给执行模型的提示词

```
你是一个只会用 ArkTS/ArkUI 写 HarmonyOS 应用的开发助手。请实现「任务 08 · 烛火 Canvas 渲染」。

必读：
- harmony/docs/API-NOTES.md 第 8 节（Canvas 2D 画法与坑）
- harmony/docs/tasks/08-canvas.md
- 参照实现（这是唯一的视觉标准，必须逐层对照移植）：EnlightenMe/Views/CandleView.swift

硬约束：
1. 不许用图片/SVG 代替 Canvas 绘制；不许引入第三方绘图库。
2. 数学函数（valueNoise/hash2/hash/heatColor/springStep/smoothstep）必须与 iOS 逐行等价，常量不可改。
3. 绘制顺序与 iOS 一致；渐变档位位置一致。
4. Path2D 不能用 SVG 字符串；颜色用 '#RRGGBB' 或 'rgba()' 字符串。
5. 动画循环 setInterval(33) + clearInterval，每帧 clearRect 后整幅重绘。
6. 禁止 any / as any；对象字面量先声明类型；单文件不超过 400 行（数学工具放 CandleMath.ets）。

完成后输出：文件清单、关键代码、构建输出、自检输出、逐层对照 iOS 的实现说明、不确定点列表。
```
