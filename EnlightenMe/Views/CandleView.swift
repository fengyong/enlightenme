import SwiftUI

/// 虚拟蜡烛渲染器。
///
/// 火焰按真实烛焰的三层结构绘制：焰心（缺氧、偏蓝、几乎不发光）、内焰（含碳粒、最亮、金黄）、
/// 外焰（充分燃烧、几乎不可见）。轮廓由「底部锚定的锥形收窄 + 值噪声湍流」驱动，
/// 颜色走黑体色温阶梯（暗红 → 橙 → 黄 → 近白），不使用 HSL 色相旋转。
/// 火焰形状、光晕、场景环境光共用同一个 flicker 值，避免「火在抖但光不动」。
struct CandleView: View {
    let level: CGFloat
    let isLit: Bool
    let burnProgress: CGFloat
    var isPaused: Bool = false

    @State private var extinguishTime: TimeInterval?
    @State private var fallAngle: Double = 0
    @State private var isFallen = false
    @State private var lastFallTime: TimeInterval = 0
    @State private var recoverTask: Task<Void, Never>?

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                drawScene(in: &context, size: size, t: t)
            }
        }
        .rotationEffect(.degrees(fallAngle), anchor: UnitPoint(x: 0.5, y: 0.95))
        .animation(.interpolatingSpring(stiffness: 120, damping: 12), value: fallAngle)
        .onChange(of: isLit) { _, newValue in
            extinguishTime = newValue ? nil : Date().timeIntervalSinceReferenceDate
            if !newValue { standUp() }
        }
        .onChange(of: level) { _, newLevel in
            maybeFall(newLevel)
        }
        .onDisappear {
            recoverTask?.cancel()
        }
        .accessibilityLabel("蜡烛")
    }

    private func maybeFall(_ newLevel: CGFloat) {
        guard isLit, !isPaused, !isFallen, newLevel > 0.72 else { return }
        let now = Date().timeIntervalSinceReferenceDate
        guard now - lastFallTime > 15, Double.random(in: 0..<1) < 0.004 else { return }
        isFallen = true
        lastFallTime = now
        fallAngle = Bool.random() ? 78 : -78
        recoverTask?.cancel()
        recoverTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            standUp()
        }
    }

    private func standUp() {
        isFallen = false
        fallAngle = 0
        recoverTask?.cancel()
        recoverTask = nil
    }

    // MARK: - 场景

    private func drawScene(in context: inout GraphicsContext, size: CGSize, t: TimeInterval) {
        guard size.width > 0, size.height > 0 else { return }

        let progress = min(max(burnProgress, 0), 1)
        let intensity = min(max(level, 0), 1)

        let candleWidth = size.width * 0.24
        let fullHeight = size.height * 0.42
        let bottom = size.height * 1.02
        var top = bottom - fullHeight * (1 - 0.55 * progress)
        var cx = size.width / 2

        // 声音越大 → 抖动越剧烈；flicker 同时驱动火焰、光晕与环境光
        let flicker = CGFloat(1 + (sin(t * 8.7) * 0.42 + sin(t * 15.3 + 1.2) * 0.26
                                    + sin(t * 23.9 + 0.7) * 0.15)
                               * (0.14 + Double(intensity) * 0.30))
        let brightness = isPaused ? intensity * 0.55 : intensity

        if isLit && !isPaused && !isFallen {
            let jump = Double(max(0, (intensity - 0.45) / 0.55))
            if jump > 0 {
                cx += CGFloat(sin(t * 27.0) * jump * 1.8 + sin(t * 41.0 + 1.1) * jump * 0.9)
                top -= CGFloat(abs(sin(t * 19.0 + 0.3)) * jump * 2.6)
            }
        }
        let candleHeight = bottom - top

        let flameHeight = size.height * (0.11 + brightness * 0.19) * (0.95 + 0.08 * flicker)
        let flameWidth = candleWidth * (0.22 + brightness * 0.26)
        let baseY = top - size.height * 0.018

        if isLit {
            drawAmbientLight(in: &context, cx: cx, baseY: baseY, flameHeight: flameHeight,
                             size: size, brightness: brightness, flicker: flicker)
        }

        drawCandleBody(in: &context, cx: cx, width: candleWidth, top: top, bottom: bottom,
                       brightness: brightness)
        drawMeltedPool(in: &context, cx: cx, width: candleWidth, top: top, progress: progress,
                       brightness: brightness, t: t)
        drawDrips(in: &context, cx: cx, width: candleWidth, top: top, height: candleHeight, t: t)
        drawWick(in: &context, cx: cx, top: top, height: size.height * 0.028, lit: isLit,
                 brightness: brightness, flicker: flicker)

        if isLit {
            drawGlow(in: &context, cx: cx, baseY: baseY, flameHeight: flameHeight,
                     flameWidth: flameWidth, brightness: brightness, flicker: flicker)
            drawFlame(in: &context, cx: cx, baseY: baseY, height: flameHeight, width: flameWidth,
                      sway: flameWidth * (0.10 + brightness * 0.22),
                      turbulence: flameHeight * (0.030 + brightness * 0.050),
                      t: isPaused ? 0 : t, brightness: brightness)
            if !isPaused {
                drawSparks(in: &context, cx: cx, baseY: baseY - flameHeight, t: t,
                           brightness: brightness)
            }
        } else if let extinguishedAt = extinguishTime {
            let age = t - extinguishedAt
            if age >= 0, age < 3.2 {
                drawSmoke(in: &context, cx: cx, top: top - size.height * 0.04, age: age)
            }
        }
    }

    // MARK: - 光照

    /// 环境光：场景里唯一的暖光源，中心在火焰几何中心略偏下（最亮点在内焰）。
    private func drawAmbientLight(in context: inout GraphicsContext, cx: CGFloat, baseY: CGFloat,
                                  flameHeight: CGFloat, size: CGSize,
                                  brightness: CGFloat, flicker: CGFloat) {
        let center = CGPoint(x: cx, y: baseY - flameHeight * 0.35)
        let radius = size.width * (0.70 + brightness * 0.40)
        let strength = Double((0.05 + brightness * 0.09) * (0.90 + 0.20 * flicker))
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
            Gradient(colors: [
                Color(red: 1.00, green: 0.66, blue: 0.32).opacity(strength),
                Color(red: 1.00, green: 0.42, blue: 0.14).opacity(strength * 0.30),
                Color.black.opacity(0)
            ]),
            center: center, startRadius: radius * 0.05, endRadius: radius))
    }

    /// 火焰光晕（bloom）：加色叠加，半径与强度跟随同一个 flicker。
    private func drawGlow(in context: inout GraphicsContext, cx: CGFloat, baseY: CGFloat,
                          flameHeight: CGFloat, flameWidth: CGFloat,
                          brightness: CGFloat, flicker: CGFloat) {
        let center = CGPoint(x: cx, y: baseY - flameHeight * 0.45)
        let radius = flameWidth * (2.0 + brightness * 2.6) * (0.92 + 0.16 * flicker)
        context.blendMode = .plusLighter
        context.opacity = Double(0.30 + 0.35 * brightness)
        let rect = CGRect(x: center.x - radius, y: center.y - radius,
                          width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: rect), with: .radialGradient(
            Gradient(colors: [
                Color(red: 1.00, green: 0.70, blue: 0.34).opacity(0.55),
                Color(red: 1.00, green: 0.48, blue: 0.16).opacity(0.20),
                Color(red: 1.00, green: 0.32, blue: 0.08).opacity(0)
            ]),
            center: center, startRadius: 0, endRadius: radius))
        context.opacity = 1
        context.blendMode = .normal
    }

    // MARK: - 蜡体

    private func drawCandleBody(in context: inout GraphicsContext, cx: CGFloat, width: CGFloat,
                                top: CGFloat, bottom: CGFloat, brightness: CGFloat) {
        let rect = CGRect(x: cx - width / 2, y: top, width: width, height: bottom - top)
        let wax = Gradient(colors: [
            Color(red: 0.78, green: 0.72, blue: 0.60),
            Color(red: 0.99, green: 0.96, blue: 0.88),
            Color(red: 1.00, green: 0.98, blue: 0.93),
            Color(red: 0.82, green: 0.75, blue: 0.62)
        ])
        context.fill(Path(roundedRect: rect, cornerRadius: width * 0.10), with: .linearGradient(
            wax, startPoint: CGPoint(x: rect.minX, y: 0), endPoint: CGPoint(x: rect.maxX, y: 0)))

        // 石蜡半透：靠近火焰的顶部透出暖光
        if brightness > 0.02 {
            let glowHeight = min(rect.height * 0.45, width * 1.2)
            let glowRect = CGRect(x: rect.minX, y: top, width: rect.width, height: glowHeight)
            context.fill(Path(roundedRect: glowRect, cornerRadius: width * 0.10), with: .linearGradient(
                Gradient(colors: [
                    Color(red: 1.00, green: 0.74, blue: 0.44).opacity(Double(0.26 * brightness)),
                    Color(red: 1.00, green: 0.62, blue: 0.28).opacity(Double(0.08 * brightness)),
                    Color(red: 1.00, green: 0.62, blue: 0.28).opacity(0)
                ]),
                startPoint: CGPoint(x: 0, y: glowRect.minY),
                endPoint: CGPoint(x: 0, y: glowRect.maxY)))
        }

        // 顶部轮廓光
        let rim = Path { p in
            p.move(to: CGPoint(x: rect.minX + width * 0.10, y: top + 1))
            p.addLine(to: CGPoint(x: rect.maxX - width * 0.10, y: top + 1))
        }
        context.stroke(rim, with: .color(Color(red: 1.00, green: 0.78, blue: 0.50)
            .opacity(Double(0.18 + 0.30 * brightness))), lineWidth: 1.5)

        let shadow = Gradient(colors: [Color.black.opacity(0.22), Color.black.opacity(0)])
        let shadowRect = CGRect(x: cx - width * 0.9, y: bottom - 2, width: width * 1.8, height: 10)
        context.fill(Path(ellipseIn: shadowRect), with: .radialGradient(
            shadow, center: CGPoint(x: cx, y: bottom), startRadius: 0, endRadius: width * 0.9))
    }

    /// 熔蜡池：随燃烧进度变大，轮廓用噪声扰动（圆周采样，保证接缝连续）。
    private func drawMeltedPool(in context: inout GraphicsContext, cx: CGFloat, width: CGFloat,
                                top: CGFloat, progress: CGFloat, brightness: CGFloat,
                                t: TimeInterval) {
        let radius = width * (0.30 + 0.10 * progress)
        let steps = 20
        let ct = CGFloat(t)
        var path = Path()
        for i in 0...steps {
            let a = CGFloat(i) / CGFloat(steps) * 2 * .pi
            let n = valueNoise(cos(a) * 2.2, sin(a) * 2.2 + ct * 0.05) - 0.5
            let r = radius * (1 + n * 0.22)
            let p = CGPoint(x: cx + cos(a) * r, y: top + sin(a) * r * 0.30)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()

        context.fill(path, with: .linearGradient(
            Gradient(colors: [
                Color(red: 1.00, green: 0.94, blue: 0.83),
                Color(red: 0.93, green: 0.84, blue: 0.68),
                Color(red: 0.80, green: 0.70, blue: 0.55)
            ]),
            startPoint: CGPoint(x: cx, y: top - radius * 0.30),
            endPoint: CGPoint(x: cx, y: top + radius * 0.30)))

        // 液面高光（偏一侧，不是正圆硬币感）
        let highlight = CGRect(x: cx - radius * 0.58, y: top - radius * 0.22,
                               width: radius * 1.16, height: radius * 0.18)
        context.fill(Path(ellipseIn: highlight), with: .linearGradient(
            Gradient(colors: [
                Color(red: 1.00, green: 0.93, blue: 0.76).opacity(Double(0.28 + 0.34 * brightness)),
                Color(red: 1.00, green: 0.93, blue: 0.76).opacity(0)
            ]),
            startPoint: CGPoint(x: highlight.minX, y: 0),
            endPoint: CGPoint(x: highlight.maxX, y: 0)))
    }

    private func drawDrips(in context: inout GraphicsContext, cx: CGFloat, width: CGFloat,
                           top: CGFloat, height: CGFloat, t: TimeInterval) {
        let drips: [(offset: CGFloat, length: CGFloat, speed: CGFloat, phase: CGFloat)] = [
            (-0.30, 0.28, 0.30, 0.0),
            ( 0.33, 0.18, 0.22, 1.7),
            ( 0.10, 0.11, 0.18, 3.2)
        ]
        for drip in drips {
            let x = cx + width * drip.offset
            let len = height * drip.length * (0.85 + 0.15 * sin(t * drip.speed + drip.phase))
            let w = width * (0.055 + abs(drip.offset) * 0.05)
            let rect = CGRect(x: x - w / 2, y: top + width * 0.06, width: w, height: len)
            let wax = Gradient(colors: [
                Color(red: 1.00, green: 0.97, blue: 0.89),
                Color(red: 0.88, green: 0.81, blue: 0.67)
            ])
            context.fill(Path(roundedRect: rect, cornerRadius: w / 2), with: .linearGradient(
                wax, startPoint: CGPoint(x: rect.minX, y: 0), endPoint: CGPoint(x: rect.maxX, y: 0)))
            let dropRect = CGRect(x: x - w * 0.62, y: rect.maxY - w * 0.5, width: w * 1.24, height: w * 1.24)
            context.fill(Path(ellipseIn: dropRect), with: .color(Color(red: 0.97, green: 0.93, blue: 0.83)))
        }
    }

    private func drawWick(in context: inout GraphicsContext, cx: CGFloat, top: CGFloat,
                          height: CGFloat, lit: Bool, brightness: CGFloat, flicker: CGFloat) {
        var wick = Path()
        wick.move(to: CGPoint(x: cx, y: top + 2))
        wick.addCurve(to: CGPoint(x: cx + 1.5, y: top - height),
                      control1: CGPoint(x: cx - 1, y: top - height * 0.4),
                      control2: CGPoint(x: cx + 2.5, y: top - height * 0.7))
        context.stroke(wick, with: .color(Color(red: 0.12, green: 0.10, blue: 0.09)),
                       lineWidth: 2.0)
        guard lit else { return }
        let ember = CGRect(x: cx - 2.2, y: top - height - 1.6, width: 4.8, height: 4.8)
        context.blendMode = .plusLighter
        context.opacity = Double(min(1, 0.45 + 0.55 * brightness * flicker))
        context.fill(Path(ellipseIn: ember), with: .radialGradient(
            Gradient(colors: [Color(red: 1.00, green: 0.72, blue: 0.30),
                              Color(red: 1.00, green: 0.30, blue: 0.08).opacity(0),
                              Color(red: 1.00, green: 0.30, blue: 0.08).opacity(0)]),
            center: CGPoint(x: cx, y: top - height), startRadius: 0, endRadius: 4.5))
        context.opacity = 1
        context.blendMode = .normal
    }

    // MARK: - 火焰

    /// 三层火焰：外焰（淡、几乎不可见）、内焰（最亮、金黄）、焰心（窄、近白）。
    /// 三层共用同一形状函数，但缩放、错相位、错振幅，避免整团火同步呼吸。
    private func drawFlame(in context: inout GraphicsContext, cx: CGFloat, baseY: CGFloat,
                           height: CGFloat, width: CGFloat, sway: CGFloat, turbulence: CGFloat,
                           t: TimeInterval, brightness: CGFloat) {
        // 外焰：淡橙红包络，只负责让边界柔和
        let outer = flamePath(cx: cx, baseY: baseY, height: height, width: width,
                              t: t, phase: 0, sway: sway, turbulence: turbulence,
                              taper: 0.80, seed: 0)
        context.fill(outer, with: .linearGradient(
            Gradient(stops: [
                .init(color: heatColor(0.42, alpha: 0.24), location: 0.00),
                .init(color: heatColor(0.36, alpha: 0.13), location: 0.30),
                .init(color: heatColor(0.28, alpha: 0.05), location: 0.62),
                .init(color: heatColor(0.22, alpha: 0.00), location: 1.00)
            ]),
            startPoint: CGPoint(x: cx, y: baseY),
            endPoint: CGPoint(x: cx, y: baseY - height)))

        // 内焰：含碳粒，最亮的一层
        context.blendMode = .plusLighter
        context.opacity = Double(0.50 + 0.28 * brightness)
        let inner = flamePath(cx: cx, baseY: baseY, height: height * 0.85, width: width * 0.64,
                              t: t, phase: 0.35, sway: sway * 0.80, turbulence: turbulence * 0.90,
                              taper: 0.75, seed: 1.7)
        context.fill(inner, with: .linearGradient(
            Gradient(stops: [
                .init(color: heatColor(0.64, alpha: 0.95), location: 0.00),
                .init(color: heatColor(0.58, alpha: 0.85), location: 0.44),
                .init(color: heatColor(0.46, alpha: 0.48), location: 0.72),
                .init(color: heatColor(0.34, alpha: 0.00), location: 1.00)
            ]),
            startPoint: CGPoint(x: cx, y: baseY),
            endPoint: CGPoint(x: cx, y: baseY - height * 0.85)))

        // 焰心：窄而近白，最高不超过火焰高度的 40%
        context.opacity = Double(0.58 + 0.28 * brightness)
        let core = flamePath(cx: cx, baseY: baseY, height: height * 0.38, width: width * 0.30,
                             t: t, phase: 0.72, sway: sway * 0.55, turbulence: turbulence * 0.70,
                             taper: 0.80, seed: 3.4)
        context.fill(core, with: .linearGradient(
            Gradient(stops: [
                .init(color: heatColor(1.00, alpha: 0.95), location: 0.00),
                .init(color: heatColor(0.92, alpha: 0.80), location: 0.30),
                .init(color: heatColor(0.80, alpha: 0.40), location: 0.60),
                .init(color: heatColor(0.66, alpha: 0.00), location: 0.92)
            ]),
            startPoint: CGPoint(x: cx, y: baseY),
            endPoint: CGPoint(x: cx, y: baseY - height * 0.38)))

        context.opacity = 1
        context.blendMode = .normal

        // 焰心（缺氧区）：贴着烛芯的一小片暗蓝，用正常混合压在内焰底部
        let blueWidth = width * 0.50
        let blueHeight = height * 0.18
        let blueRect = CGRect(x: cx - blueWidth / 2, y: baseY - blueHeight,
                              width: blueWidth, height: blueHeight)
        context.opacity = Double(0.22 + 0.16 * brightness)
        context.fill(Path(ellipseIn: blueRect), with: .radialGradient(
            Gradient(colors: [
                Color(red: 0.34, green: 0.62, blue: 1.00).opacity(0.85),
                Color(red: 0.22, green: 0.42, blue: 0.95).opacity(0.35),
                Color(red: 0.18, green: 0.36, blue: 0.90).opacity(0)
            ]),
            center: CGPoint(x: cx, y: baseY - blueHeight * 0.25),
            startRadius: 0, endRadius: blueWidth * 0.60))
        context.opacity = 1
    }

    /// 火焰轮廓：底部锚定在烛芯，向上收窄并被噪声扰动。
    private func flamePath(cx: CGFloat, baseY: CGFloat, height: CGFloat, width: CGFloat,
                           t: TimeInterval, phase: CGFloat, sway: CGFloat, turbulence: CGFloat,
                           taper: CGFloat, seed: CGFloat) -> Path {
        var path = Path()
        let segments = 24
        let ct = CGFloat(t)
        var leftPoints: [CGPoint] = []
        var rightPoints: [CGPoint] = []

        for i in 0...segments {
            let v = CGFloat(i) / CGFloat(segments)
            // 泪滴轮廓：底部收窄 → 35% 高度处最宽 → 顶部收尖
            let peak: CGFloat = 0.35
            let profile: CGFloat
            if v < peak {
                profile = 0.32 + 0.68 * (v / peak)
            } else {
                profile = pow(max(0.0001, 1 - (v - peak) / (1 - peak)), taper)
            }
            let halfWidth = width * 0.5 * profile

            // 低频摆动：底部不动，越往上摆幅越大
            let swayAmp = sway * pow(v, 1.25)
            let drift = swayAmp * (sin(ct * 2.05 + phase + v * 1.7) * 0.70
                                  + sin(ct * 0.83 + phase * 1.6 + v * 2.4) * 0.50)

            // 中频湍流：噪声驱动轮廓抖动
            let n1 = valueNoise(v * 2.1 + seed, ct * 0.85 + phase) - 0.5
            let n2 = valueNoise(v * 5.3 + seed * 2.3, ct * 2.05 + phase * 1.4) - 0.5
            let turb = (n1 * 0.80 + n2 * 0.40) * turbulence * (0.20 + v)

            let x = cx + drift + turb
            let y = baseY - height * v
            leftPoints.append(CGPoint(x: x - halfWidth, y: y))
            rightPoints.append(CGPoint(x: x + halfWidth, y: y))
        }

        path.move(to: leftPoints[0])
        for i in 1..<leftPoints.count {
            let previous = leftPoints[i - 1]
            let current = leftPoints[i]
            path.addQuadCurve(to: CGPoint(x: (previous.x + current.x) / 2,
                                          y: (previous.y + current.y) / 2),
                              control: previous)
        }
        path.addLine(to: leftPoints[leftPoints.count - 1])
        for i in stride(from: rightPoints.count - 2, through: 0, by: -1) {
            let current = rightPoints[i]
            let next = rightPoints[i + 1]
            path.addQuadCurve(to: CGPoint(x: (current.x + next.x) / 2,
                                          y: (current.y + next.y) / 2),
                              control: current)
        }
        path.closeSubpath()
        return path
    }

    // MARK: - 粒子与烟

    private func drawSparks(in context: inout GraphicsContext, cx: CGFloat, baseY: CGFloat,
                            t: TimeInterval, brightness: CGFloat) {
        guard brightness > 0.12 else { return }
        context.blendMode = .plusLighter
        for i in 0..<14 {
            let seed = hash(i + 1)
            let life = 0.9 + hash(i + 31) * 1.6
            let phase = (CGFloat(t) / life + seed).truncatingRemainder(dividingBy: 1)
            let rise = 40 + hash(i + 47) * 70
            let y = baseY - phase * rise
            let drift = (hash(i + 71) - 0.5) * 26
            let x = cx + drift * phase + sin(phase * 7 + seed * 12) * 4
            let radius = (0.6 + hash(i + 61) * 1.2) * (1 - phase * 0.4)
            let alpha = pow(Double(max(0, 1 - phase)), 3.0) * Double(brightness) * 0.9
            context.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius,
                                                width: radius * 2, height: radius * 2)),
                         with: .color(Color(red: 1.00, green: 0.84, blue: 0.42).opacity(alpha)))
        }
        context.blendMode = .normal
    }

    /// 熄火后的余烟，仅在熄灭瞬间短暂出现（蜡烛燃烧充分，平时无烟）。
    private func drawSmoke(in context: inout GraphicsContext, cx: CGFloat,
                           top: CGFloat, age: TimeInterval) {
        let progress = CGFloat(age) / 3.2
        for i in 0..<7 {
            let seed = hash(i + 91)
            let p = progress * (0.7 + seed * 0.5)
            let y = top - p * (50 + seed * 45)
            let x = cx + (seed - 0.5) * 8 + sin(p * 5 + seed * 8) * 10 * p
            let radius = (2.5 + seed * 4) * (1 + p * 2.2)
            let alpha = Double(max(0, 1 - p) * 0.16)
            context.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius,
                                                width: radius * 2, height: radius * 2)),
                         with: .radialGradient(
                            Gradient(colors: [Color(red: 0.20, green: 0.19, blue: 0.17).opacity(alpha),
                                              Color(red: 0.20, green: 0.19, blue: 0.17).opacity(0)]),
                            center: CGPoint(x: x, y: y), startRadius: 0, endRadius: radius))
        }
    }

    // MARK: - 数学工具

    /// 黑体色温近似：暗红 → 橙 → 黄 → 近白。用四段 smoothstep 叠加，不用 HSL 色相旋转。
    private func heatColor(_ value: CGFloat, alpha: Double = 1) -> Color {
        func smoothstep(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
            let u = min(max((x - edge0) / (edge1 - edge0), 0), 1)
            return u * u * (3 - 2 * u)
        }
        let t = Double(min(max(value, 0), 1))
        var r = 0.0, g = 0.0, b = 0.0
        r += 1.00 * smoothstep(0.10, 0.42, t)
        g += 0.18 * smoothstep(0.10, 0.42, t)
        b += 0.03 * smoothstep(0.10, 0.42, t)
        r += 1.00 * smoothstep(0.34, 0.68, t)
        g += 0.55 * smoothstep(0.34, 0.68, t)
        b += 0.06 * smoothstep(0.34, 0.68, t)
        r += 1.00 * smoothstep(0.62, 0.90, t)
        g += 0.92 * smoothstep(0.62, 0.90, t)
        b += 0.45 * smoothstep(0.62, 0.90, t)
        r += 0.85 * smoothstep(0.88, 1.00, t)
        g += 0.95 * smoothstep(0.88, 1.00, t)
        b += 1.00 * smoothstep(0.88, 1.00, t)
        return Color(red: min(r, 1), green: min(g, 1), blue: min(b, 1)).opacity(alpha)
    }

    /// 二维整数哈希（避免 sin 精度问题）。
    private func hash2(_ x: Int, _ y: Int) -> CGFloat {
        var h = x &* 374761393 &+ y &* 668265263
        h = (h ^ (h >> 13)) &* 1274126177
        h = h ^ (h >> 16)
        return CGFloat(h & 0x00FF_FFFF) / CGFloat(0x00FF_FFFF)
    }

    /// 值噪声（Hermite 平滑的双线性插值），用于火焰湍流与蜡池轮廓。
    private func valueNoise(_ x: CGFloat, _ y: CGFloat) -> CGFloat {
        let xi = Int(floor(x)), yi = Int(floor(y))
        let fx = x - CGFloat(xi), fy = y - CGFloat(yi)
        let ux = fx * fx * (3 - 2 * fx)
        let uy = fy * fy * (3 - 2 * fy)
        let a = hash2(xi, yi)
        let b = hash2(xi + 1, yi)
        let c = hash2(xi, yi + 1)
        let d = hash2(xi + 1, yi + 1)
        return a + (b - a) * ux + (c - a) * uy + (a - b - c + d) * ux * uy
    }

    /// 稳定伪随机（用于火星相位），返回 0...1。
    private func hash(_ n: Int) -> CGFloat {
        let x = sin(CGFloat(n) * 12.9898 + 78.233) * 43758.5453
        return x - floor(x)
    }
}
