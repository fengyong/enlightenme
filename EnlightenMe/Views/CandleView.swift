import SwiftUI

/// 虚拟蜡烛渲染器。
///
/// 场景自后向前：墙面暗色渐变 → 环境光 → 桌面与暖光斑 → 烛台 → 蜡烛本体（圆柱 + 火山口蜡池 + 滴蜡 + 烛芯）
/// → 火焰 → 光晕 → 烛台前缘。
/// 火焰按真实烛焰的三层结构绘制：焰心（缺氧、偏蓝、几乎不发光）、内焰（含碳粒、最亮、金黄）、
/// 外焰（充分燃烧、几乎不可见）。轮廓由「底部锚定的锥形收窄 + 值噪声湍流」驱动，
/// 颜色走黑体色温阶梯（暗红 → 橙 → 黄 → 近白），不使用 HSL 色相旋转。
/// 火焰形状、光晕、场景环境光共用同一个 flicker 值，避免「火在抖但光不动」。
struct CandleView: View {
    let level: CGFloat
    let isLit: Bool
    let burnProgress: CGFloat
    var isPaused: Bool = false
    /// 蜡体配色。只影响蜡质本身，火焰与环境光仍按真实烛焰渲染。
    var palette: CandlePalette = .default
    /// 底部为控件预留的高度：画布可以铺满全屏，蜡烛落在这条线之上。
    var bottomReserve: CGFloat = 0
    /// 顶部为导航栏预留的高度。
    var topReserve: CGFloat = 0
    /// 点到蜡烛本体（蜡身与烛台）时触发；为 nil 时不响应点击。
    var onTapBody: (() -> Void)?
    /// 点到火苗时触发；为 nil 时不响应点击。
    var onTapFlame: (() -> Void)?
    /// 火苗正在渐弱熄灭。
    var isDying: Bool = false

    /// 火苗渐弱熄灭的时长（秒），调用方按它安排熄灭。
    static let flameFadeDuration: TimeInterval = 1.2
    private static let recoveryDuration: TimeInterval = 1.6

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var extinguishTime: TimeInterval?
    @State private var dieStart: TimeInterval?
    @State private var fallStart: TimeInterval?
    @State private var fallTarget: Double = 0
    @State private var recoverStart: TimeInterval?
    @State private var recoverFrom: Double = 0
    @State private var lastFallTime: TimeInterval = 0
    @State private var recoverTask: Task<Void, Never>?
    /// 暂停按下那一刻的真实时间；暂停期间场景时钟停在它上面。
    @State private var pauseBeganAt: TimeInterval?
    /// 累计暂停时长，场景时钟用它把暂停的那段从时间轴里扣掉。
    @State private var pausedTotal: TimeInterval = 0
    /// 熄灭后的余烟还在飘，需要继续逐帧重绘。
    @State private var isSmoking = false
    @State private var smokeTask: Task<Void, Never>?

    var body: some View {
        Group {
            if reduceMotion {
                Canvas { context, size in
                    drawScene(in: &context, size: size, t: 0)
                }
            } else if needsTimeline {
                // 火焰不需要 120Hz：30fps 已经足够顺滑，同时把持续燃烧的功耗压下来。
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                    Canvas { context, size in
                        drawScene(in: &context, size: size, t: timeline.date.timeIntervalSinceReferenceDate)
                    }
                    .onChange(of: timeline.date) { _, date in
                        if let start = recoverStart,
                           sceneTime(date.timeIntervalSinceReferenceDate) - start >= Self.recoveryDuration {
                            recoverStart = nil
                        }
                    }
                }
            } else {
                Canvas { context, size in
                    drawScene(in: &context, size: size, t: Date().timeIntervalSinceReferenceDate)
                }
            }
        }
        .overlay {
            GeometryReader { geo in
                let flame = flameHitRect(in: geo.size)
                let body = bodyHitRect(in: geo.size)
                ZStack {
                    if isLit, let onTapFlame {
                        Color.clear
                            .contentShape(Rectangle())
                            .frame(width: flame.width, height: flame.height)
                            .position(x: flame.midX, y: flame.midY)
                            .onTapGesture { onTapFlame() }
                            .accessibilityElement()
                            .accessibilityLabel("熄灭蜡烛")
                            .accessibilityAddTraits(.isButton)
                    }
                    if let onTapBody {
                        Color.clear
                            .contentShape(Rectangle())
                            .frame(width: body.width, height: body.height)
                            .position(x: body.midX, y: body.midY)
                            .onTapGesture { onTapBody() }
                            .accessibilityElement()
                            .accessibilityLabel(isLit
                                                ? (isPaused ? "继续燃烧" : "暂停燃烧")
                                                : "点燃蜡烛")
                            .accessibilityAddTraits(.isButton)
                    }
                }
            }
        }
        .onChange(of: isLit) { _, newValue in
            extinguishTime = newValue ? nil : sceneNow()
            if !newValue {
                standUp()
                isSmoking = true
                smokeTask?.cancel()
                smokeTask = Task { @MainActor in
                    try? await Task.sleep(for: .seconds(3.4))
                    isSmoking = false
                }
            } else {
                isSmoking = false
                smokeTask?.cancel()
                smokeTask = nil
            }
        }
        .onChange(of: isDying) { _, newValue in
            dieStart = newValue ? sceneNow() : nil
        }
        .onChange(of: level) { _, newLevel in
            maybeFall(newLevel)
        }
        .onChange(of: isPaused) { _, paused in
            if paused {
                pauseBeganAt = Date().timeIntervalSinceReferenceDate
            } else if let began = pauseBeganAt {
                pausedTotal += Date().timeIntervalSinceReferenceDate - began
                pauseBeganAt = nil
            }
        }
        .onDisappear {
            recoverTask?.cancel()
            smokeTask?.cancel()
        }
        .accessibilityLabel("蜡烛")
    }

    // MARK: - 时钟

    /// 场景时钟：暂停期间冻结在按下那一刻，恢复后从同一帧继续，不回跳到 0。
    private func sceneTime(_ raw: TimeInterval) -> TimeInterval {
        if isPaused, let began = pauseBeganAt { return began - pausedTotal }
        return raw - pausedTotal
    }

    private func sceneNow() -> TimeInterval {
        sceneTime(Date().timeIntervalSinceReferenceDate)
    }

    /// 只有火焰、渐弱熄灭、余烟或倒下动画在进行时才逐帧重绘；待点燃和暂停都是静态画面。
    private var needsTimeline: Bool {
        guard !reduceMotion, !isPaused else { return false }
        return isLit || isDying || isSmoking || fallStart != nil || recoverStart != nil
    }

    // MARK: - 倒下与扶正

    private func maybeFall(_ newLevel: CGFloat) {
        guard isLit, !isPaused, !reduceMotion, fallStart == nil, newLevel > 0.72 else { return }
        let now = sceneNow()
        if let recoverStart, now - recoverStart < Self.recoveryDuration { return }
        guard now - lastFallTime > 15, Double.random(in: 0..<1) < 0.004 else { return }
        isFallen(now: now)
    }

    private func isFallen(now: TimeInterval) {
        lastFallTime = now
        recoverStart = nil
        fallTarget = Bool.random() ? 76 : -76
        fallStart = now
        recoverTask?.cancel()
        recoverTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            standUp()
        }
    }

    private func standUp() {
        guard let start = fallStart else { return }
        let now = sceneNow()
        recoverFrom = fallTarget * springStep(now - start)
        recoverStart = now
        fallStart = nil
        recoverTask?.cancel()
        recoverTask = nil
    }

    /// 倒下角度由时间解析算出（欠阻尼弹簧阶跃响应），不依赖 SwiftUI 动画。
    private func fallAngle(at t: TimeInterval) -> Double {
        if let fallStart {
            let elapsed = t - fallStart
            if elapsed >= 0 { return fallTarget * springStep(elapsed) }
        }
        if let recoverStart {
            let elapsed = t - recoverStart
            if elapsed >= 0 { return recoverFrom * (1 - springStep(elapsed)) }
        }
        return 0
    }

    private func springStep(_ t: TimeInterval) -> Double {
        let damping = 0.42, omega = 9.0
        let damped = omega * (1 - damping * damping).squareRoot()
        let envelope = exp(-damping * omega * t)
        return 1 - envelope * (cos(damped * t) + (damping * omega / damped) * sin(damped * t))
    }

    // MARK: - 场景

    private struct SceneLayout {
        let candleWidth: CGFloat
        let rx: CGFloat
        let capRy: CGFloat
        let cx: CGFloat
        let baseY: CGFloat
        let candleHeight: CGFloat
        let topY: CGFloat
    }

    private func sceneLayout(in size: CGSize, progress: CGFloat) -> SceneLayout {
        let available = max(size.height - topReserve - bottomReserve, 1)
        let candleWidth = min(size.width * 0.21, available / 7.1)
        let rx = candleWidth / 2
        // 烛台前缘和投影会伸到 baseY 之下，底座整体上移留出这段深度
        let baseY = size.height - bottomReserve - candleWidth * 0.62
        let candleHeight = candleWidth * (4.7 - 2.5 * progress)
        return SceneLayout(candleWidth: candleWidth, rx: rx, capRy: rx * 0.24, cx: size.width / 2,
                           baseY: baseY, candleHeight: candleHeight, topY: baseY - candleHeight)
    }

    /// 蜡烛本体（蜡身与烛台）的可点区域。
    private func bodyHitRect(in size: CGSize) -> CGRect {
        let layout = sceneLayout(in: size, progress: min(max(burnProgress, 0), 1))
        let top = layout.topY - layout.capRy
        let bottom = layout.baseY + layout.candleWidth * 0.7
        let width = layout.candleWidth * 2.3
        return CGRect(x: layout.cx - width / 2, y: top, width: width, height: bottom - top)
    }

    /// 火苗的可点区域：从烛芯根部往上，覆盖最旺时的焰尖。
    private func flameHitRect(in size: CGSize) -> CGRect {
        let layout = sceneLayout(in: size, progress: min(max(burnProgress, 0), 1))
        let top = layout.topY - layout.candleWidth * 1.9
        let bottom = layout.topY - layout.capRy
        let width = layout.candleWidth * 1.8
        return CGRect(x: layout.cx - width / 2, y: top, width: width, height: bottom - top)
    }

    private func drawScene(in context: inout GraphicsContext, size: CGSize, t rawT: TimeInterval) {
        guard size.width > 0, size.height > 0 else { return }
        let t = reduceMotion ? 0 : sceneTime(rawT)

        let progress = min(max(burnProgress, 0), 1)
        let intensity = min(max(level, 0), 1)
        // 渐弱熄灭：火苗与环境光一起按 fade 收干净，到 0 时交给调用方熄灭
        let fade: CGFloat
        if let dieStart {
            fade = min(1, max(0, 1 - CGFloat((t - dieStart) / Self.flameFadeDuration)))
        } else {
            fade = 1
        }
        let brightness = (isPaused ? intensity * 0.55 : intensity) * fade

        let layout = sceneLayout(in: size, progress: progress)
        let candleWidth = layout.candleWidth
        let rx = layout.rx
        let capRy = layout.capRy
        let cx = layout.cx
        let baseY = layout.baseY
        let candleHeight = layout.candleHeight
        let topY = layout.topY

        // 声音越大 → 抖动越剧烈；flicker 同时驱动火焰、光晕与环境光
        let flicker = CGFloat(1 + (sin(t * 8.7) * 0.42 + sin(t * 15.3 + 1.2) * 0.26
                                    + sin(t * 23.9 + 0.7) * 0.15)
                               * (0.14 + Double(intensity) * 0.30))

        // 只让火焰跟着声音抖，蜡烛和烛台保持不动
        var flameX = cx
        var flameStretch: CGFloat = 0
        if isLit, !isPaused, fallStart == nil {
            let jump = Double(max(0, (intensity - 0.45) / 0.55))
            if jump > 0 {
                flameX += CGFloat(sin(t * 27.0) * jump * 1.8 + sin(t * 41.0 + 1.1) * jump * 0.9)
                flameStretch = CGFloat(abs(sin(t * 19.0 + 0.3)) * jump * 2.6)
            }
        }

        let wickHeight = candleWidth * 0.20
        let flameHeight = (candleWidth * (0.95 + 0.55 * brightness) * (0.95 + 0.08 * flicker) + flameStretch) * fade
        let flameWidth = candleWidth * (0.40 + 0.26 * brightness)
        let flameBaseY = topY - wickHeight * 0.45

        drawBackdrop(in: &context, size: size)
        if isLit, fade > 0.01 {
            drawAmbientLight(in: &context, cx: flameX, baseY: flameBaseY, flameHeight: flameHeight,
                             size: size, brightness: brightness, flicker: flicker)
        }
        drawTable(in: &context, size: size, cx: cx, baseY: baseY, candleWidth: candleWidth,
                  brightness: brightness, flicker: flicker)

        let dish = DishGeometry(cx: cx, centerY: baseY + candleWidth * 0.07,
                                rx: candleWidth * 1.05, ry: candleWidth * 1.05 * 0.30,
                                wall: candleWidth * 0.12)
        drawDishShadow(in: &context, dish: dish)
        drawDishBack(in: &context, dish: dish, brightness: brightness)

        // 蜡烛与火焰作为一个整体绕底部倒下，烛台和桌面不动
        var candleContext = context
        let angle = fallAngle(at: t)
        if angle != 0 {
            candleContext.translateBy(x: cx, y: baseY)
            candleContext.rotate(by: .degrees(angle))
            candleContext.translateBy(x: -cx, y: -baseY)
        }

        drawCandleBody(in: &candleContext, cx: cx, rx: rx, capRy: capRy, topY: topY, baseY: baseY,
                       brightness: brightness)
        drawCandleTop(in: &candleContext, cx: cx, rx: rx, capRy: capRy, topY: topY,
                      progress: progress, brightness: brightness, flicker: flicker, t: t)
        drawDrips(in: &candleContext, cx: cx, rx: rx, capRy: capRy, topY: topY,
                  height: candleHeight, progress: progress)
        drawWick(in: &candleContext, cx: cx, baseY: topY + capRy * 0.15, height: wickHeight,
                 lit: isLit, brightness: brightness, flicker: flicker)

        if isLit, fade > 0.01 {
            drawGlow(in: &context, cx: flameX, baseY: flameBaseY, flameHeight: flameHeight,
                     flameWidth: flameWidth, candleWidth: candleWidth,
                     brightness: brightness, flicker: flicker)
            drawFlame(in: &candleContext, cx: flameX, baseY: flameBaseY, height: flameHeight,
                      width: flameWidth,
                      sway: flameWidth * (0.10 + brightness * 0.22),
                      turbulence: flameHeight * (0.030 + brightness * 0.050),
                      t: t, brightness: brightness)
            if !isPaused {
                drawSparks(in: &candleContext, cx: flameX, baseY: flameBaseY - flameHeight, t: t,
                           brightness: brightness)
            }
        } else if let extinguishedAt = extinguishTime {
            let age = t - extinguishedAt
            if age >= 0, age < 3.2 {
                drawSmoke(in: &context, cx: cx, top: topY - wickHeight, age: age)
            }
        }

        drawDishFront(in: &context, dish: dish, brightness: brightness)
    }

    // MARK: - 墙面与桌面

    private func drawBackdrop(in context: inout GraphicsContext, size: CGSize) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
            Gradient(colors: [
                Color(red: 0.060, green: 0.043, blue: 0.034),
                Color(red: 0.040, green: 0.029, blue: 0.024)
            ]),
            startPoint: CGPoint(x: 0, y: 0),
            endPoint: CGPoint(x: 0, y: size.height)))
    }

    /// 环境光：场景里唯一的暖光源，中心在火焰几何中心略偏下（最亮点在内焰）。
    private func drawAmbientLight(in context: inout GraphicsContext, cx: CGFloat, baseY: CGFloat,
                                  flameHeight: CGFloat, size: CGSize,
                                  brightness: CGFloat, flicker: CGFloat) {
        let center = CGPoint(x: cx, y: baseY - flameHeight * 0.35)
        let radius = max(size.width, size.height) * (0.55 + brightness * 0.30)
        let strength = Double((0.06 + brightness * 0.11) * (0.90 + 0.20 * flicker))
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
            Gradient(colors: [
                Color(red: 1.00, green: 0.66, blue: 0.32).opacity(strength),
                Color(red: 1.00, green: 0.42, blue: 0.14).opacity(strength * 0.30),
                Color.black.opacity(0)
            ]),
            center: center, startRadius: radius * 0.05, endRadius: radius))
    }

    private func drawTable(in context: inout GraphicsContext, size: CGSize, cx: CGFloat, baseY: CGFloat,
                           candleWidth: CGFloat, brightness: CGFloat, flicker: CGFloat) {
        let horizon = baseY - candleWidth * 0.42
        let rect = CGRect(x: 0, y: horizon, width: size.width, height: size.height - horizon)
        context.fill(Path(rect), with: .linearGradient(Gradient(colors: [
            Color(red: 0.105, green: 0.074, blue: 0.054),
            Color(red: 0.058, green: 0.041, blue: 0.032),
            Color(red: 0.032, green: 0.023, blue: 0.019)
        ]), startPoint: CGPoint(x: 0, y: horizon), endPoint: CGPoint(x: 0, y: size.height)))

        guard brightness > 0.01 else { return }
        let poolRx = candleWidth * 3.6
        let poolRy = poolRx * 0.24
        context.blendMode = .plusLighter
        fillEllipse(in: &context, center: CGPoint(x: cx, y: baseY + poolRy * 0.30),
                    rx: poolRx, ry: poolRy, colors: [
            Color(red: 1.00, green: 0.62, blue: 0.28)
                .opacity(Double(0.22 * brightness * (0.90 + 0.20 * flicker))),
            Color(red: 1.00, green: 0.45, blue: 0.16).opacity(Double(0.08 * brightness)),
            Color(red: 1.00, green: 0.35, blue: 0.10).opacity(0)
        ])
        context.blendMode = .normal
    }

    // MARK: - 烛台

    private struct DishGeometry {
        let cx: CGFloat
        let centerY: CGFloat
        let rx: CGFloat
        let ry: CGFloat
        let wall: CGFloat

        var innerRx: CGFloat { rx * 0.86 }
        var innerRy: CGFloat { ry * 0.86 }
        var innerCenter: CGPoint { CGPoint(x: cx, y: centerY + ry * 0.04) }
    }

    private func drawDishShadow(in context: inout GraphicsContext, dish: DishGeometry) {
        fillEllipse(in: &context,
                    center: CGPoint(x: dish.cx, y: dish.centerY + dish.wall),
                    rx: dish.rx * 1.35, ry: dish.ry * 1.45, colors: [
            Color.black.opacity(0.55),
            Color.black.opacity(0.22),
            Color.black.opacity(0)
        ])
    }

    private func drawDishBack(in context: inout GraphicsContext, dish: DishGeometry, brightness: CGFloat) {
        // 侧壁：顶面下弧与底面下弧之间的环带
        let top = ellipsePoints(center: CGPoint(x: dish.cx, y: dish.centerY), rx: dish.rx, ry: dish.ry, lower: true)
        let bottom = ellipsePoints(center: CGPoint(x: dish.cx, y: dish.centerY + dish.wall),
                                   rx: dish.rx * 0.93, ry: dish.ry * 0.93, lower: true)
        var wall = Path()
        wall.move(to: top[top.count - 1])
        for point in bottom.reversed().dropFirst() { wall.addLine(to: point) }
        wall.addLine(to: top[0])
        for point in top.dropFirst() { wall.addLine(to: point) }
        wall.closeSubpath()

        context.fill(wall, with: .linearGradient(Gradient(stops: [
            .init(color: Color(red: 0.20, green: 0.13, blue: 0.07), location: 0.00),
            .init(color: Color(red: 0.52, green: 0.36, blue: 0.17), location: 0.22),
            .init(color: Color(red: 0.74, green: 0.55, blue: 0.27), location: 0.40),
            .init(color: Color(red: 0.46, green: 0.31, blue: 0.15), location: 0.70),
            .init(color: Color(red: 0.18, green: 0.12, blue: 0.06), location: 1.00)
        ]), startPoint: CGPoint(x: dish.cx - dish.rx, y: 0), endPoint: CGPoint(x: dish.cx + dish.rx, y: 0)))

        // 盘面：外沿亮、越往里越暗
        fillEllipse(in: &context, center: CGPoint(x: dish.cx, y: dish.centerY),
                    rx: dish.rx, ry: dish.ry, colors: [
            Color(red: 0.30, green: 0.20, blue: 0.10),
            Color(red: 0.54, green: 0.38, blue: 0.18),
            Color(red: 0.80, green: 0.62, blue: 0.32)
        ])

        // 盘心凹槽
        fillEllipse(in: &context, center: dish.innerCenter, rx: dish.innerRx, ry: dish.innerRy, colors: [
            Color(red: 0.15, green: 0.10, blue: 0.06),
            Color(red: 0.22, green: 0.15, blue: 0.08),
            Color(red: 0.30, green: 0.21, blue: 0.11)
        ])

        guard brightness > 0.01 else { return }
        context.blendMode = .plusLighter
        fillEllipse(in: &context, center: dish.innerCenter, rx: dish.innerRx, ry: dish.innerRy, colors: [
            Color(red: 1.00, green: 0.60, blue: 0.26).opacity(Double(0.30 * brightness)),
            Color(red: 1.00, green: 0.45, blue: 0.16).opacity(Double(0.10 * brightness)),
            Color(red: 1.00, green: 0.35, blue: 0.10).opacity(0)
        ])
        context.blendMode = .normal
    }

    /// 烛台前缘：外沿与内沿之间的下半环带，加一道受光高光。
    private func drawDishFront(in context: inout GraphicsContext, dish: DishGeometry, brightness: CGFloat) {
        let outer = ellipsePoints(center: CGPoint(x: dish.cx, y: dish.centerY), rx: dish.rx, ry: dish.ry, lower: true)
        let inner = ellipsePoints(center: dish.innerCenter, rx: dish.innerRx, ry: dish.innerRy, lower: true)
        var rim = Path()
        rim.move(to: outer[0])
        for point in outer.dropFirst() { rim.addLine(to: point) }
        for point in inner.reversed() { rim.addLine(to: point) }
        rim.closeSubpath()

        context.fill(rim, with: .linearGradient(Gradient(colors: [
            Color(red: 0.30, green: 0.20, blue: 0.10),
            Color(red: 0.64, green: 0.46, blue: 0.22),
            Color(red: 0.34, green: 0.23, blue: 0.11)
        ]), startPoint: CGPoint(x: dish.cx - dish.rx, y: 0), endPoint: CGPoint(x: dish.cx + dish.rx, y: 0)))

        var highlight = Path()
        highlight.move(to: outer[0])
        for point in outer.dropFirst() { highlight.addLine(to: point) }
        context.stroke(highlight, with: .color(Color(red: 1.00, green: 0.86, blue: 0.60)
            .opacity(Double(0.20 + 0.35 * brightness))), lineWidth: 1.2)
    }

    // MARK: - 蜡烛本体

    private func drawCandleBody(in context: inout GraphicsContext, cx: CGFloat, rx: CGFloat, capRy: CGFloat,
                                topY: CGFloat, baseY: CGFloat, brightness: CGFloat) {
        let body = cylinderPath(cx: cx, topY: topY, baseY: baseY, rx: rx, ry: capRy)
        let height = baseY - topY

        // 横向明暗：左暗 → 偏左高光 → 右侧受光 → 右缘最暗，读成一根圆柱
        // 六档明暗由调色板的四档按固定比例混出，换色后圆柱体积感不变
        context.fill(body, with: .linearGradient(Gradient(stops: [
            .init(color: palette.bodyShade.mix(with: .black, by: 0.28), location: 0.00),
            .init(color: palette.bodyShade.mix(with: palette.bodyMid, by: 0.50), location: 0.12),
            .init(color: palette.bodyLight, location: 0.34),
            .init(color: palette.bodyLight.mix(with: palette.bodyShade, by: 0.20), location: 0.56),
            .init(color: palette.bodyShadeRight, location: 0.84),
            .init(color: palette.bodyShadeRight.mix(with: .black, by: 0.38), location: 1.00)
        ]), startPoint: CGPoint(x: cx - rx, y: 0), endPoint: CGPoint(x: cx + rx, y: 0)))

        // 石蜡半透：靠近火焰的顶部透出暖光
        if brightness > 0.02 {
            let glowHeight = min(height * 0.6, rx * 2.6)
            context.fill(body, with: .linearGradient(Gradient(colors: [
                Color(red: 1.00, green: 0.72, blue: 0.42).opacity(Double(0.34 * brightness)),
                Color(red: 1.00, green: 0.60, blue: 0.26).opacity(Double(0.10 * brightness)),
                Color(red: 1.00, green: 0.60, blue: 0.26).opacity(0)
            ]), startPoint: CGPoint(x: 0, y: topY), endPoint: CGPoint(x: 0, y: topY + glowHeight)))
        }

        // 底部压暗：靠近烛台的一段被盘沿遮住一部分光
        context.fill(body, with: .linearGradient(Gradient(colors: [
            Color.black.opacity(0),
            Color.black.opacity(0.30)
        ]), startPoint: CGPoint(x: 0, y: baseY - height * 0.28),
           endPoint: CGPoint(x: 0, y: baseY + capRy)))

        // 竖向柔光带
        context.blendMode = .plusLighter
        fillEllipse(in: &context, center: CGPoint(x: cx - rx * 0.36, y: (topY + baseY) / 2),
                    rx: rx * 0.20, ry: height * 0.42, colors: [
            Color.white.opacity(0.16),
            Color.white.opacity(0.05),
            Color.white.opacity(0)
        ])
        context.blendMode = .normal
    }

    /// 顶面：外沿蜡壁 + 凹陷的熔蜡池。池心比顶面略低，所以远侧内壁露得更多。
    private func drawCandleTop(in context: inout GraphicsContext, cx: CGFloat, rx: CGFloat, capRy: CGFloat,
                               topY: CGFloat, progress: CGFloat, brightness: CGFloat,
                               flicker: CGFloat, t: TimeInterval) {
        let center = CGPoint(x: cx, y: topY)
        fillEllipse(in: &context, center: center, rx: rx, ry: capRy, colors: [
            palette.bodyLight,
            palette.bodyLight.mix(with: palette.bodyMid, by: 0.55),
            palette.bodyShadeRight
        ])

        let wellScale = 0.66 + 0.12 * progress
        let wellCenter = CGPoint(x: cx, y: topY + capRy * 0.12)
        let wellRx = rx * wellScale
        let wellRy = capRy * wellScale

        // 熔蜡池：轮廓用噪声扰动（圆周采样，保证接缝连续）
        let steps = 28
        let ct = CGFloat(t)
        var pool = Path()
        for i in 0...steps {
            let a = CGFloat(i) / CGFloat(steps) * 2 * .pi
            let n = valueNoise(cos(a) * 2.2, sin(a) * 2.2 + ct * 0.05) - 0.5
            let p = CGPoint(x: wellCenter.x + cos(a) * wellRx * (1 + n * 0.10),
                            y: wellCenter.y + sin(a) * wellRy * (1 + n * 0.10))
            if i == 0 { pool.move(to: p) } else { pool.addLine(to: p) }
        }
        pool.closeSubpath()
        context.fill(pool, with: .linearGradient(Gradient(colors: [
            palette.poolBottom.mix(with: .black, by: 0.12),
            palette.poolMid.mix(with: .black, by: 0.05),
            palette.poolBottom.mix(with: .black, by: 0.20)
        ]), startPoint: CGPoint(x: cx, y: wellCenter.y - wellRy),
           endPoint: CGPoint(x: cx, y: wellCenter.y + wellRy)))

        // 远侧内壁被火焰照亮
        let upper = ellipsePoints(center: wellCenter, rx: wellRx, ry: wellRy, lower: false)
        var wall = Path()
        wall.move(to: upper[0])
        for point in upper.dropFirst() { wall.addLine(to: point) }
        context.stroke(wall, with: .color(Color(red: 1.00, green: 0.86, blue: 0.62)
            .opacity(Double(0.28 + 0.45 * brightness))), lineWidth: max(1, rx * 0.05))

        // 液面高光（偏一侧，不是正圆硬币感）
        let specRect = CGRect(x: cx - wellRx * 0.55, y: wellCenter.y - wellRy * 0.55,
                              width: wellRx * 1.1, height: wellRy * 0.5)
        context.fill(Path(ellipseIn: specRect), with: .linearGradient(Gradient(colors: [
            Color(red: 1.00, green: 0.95, blue: 0.82).opacity(Double(0.25 + 0.35 * brightness)),
            Color(red: 1.00, green: 0.95, blue: 0.82).opacity(0)
        ]), startPoint: CGPoint(x: specRect.minX, y: 0), endPoint: CGPoint(x: specRect.maxX, y: 0)))

        // 火焰在液面上的倒影
        if brightness > 0.02 {
            context.blendMode = .plusLighter
            fillEllipse(in: &context, center: CGPoint(x: cx, y: wellCenter.y + wellRy * 0.15),
                        rx: wellRx * 0.22, ry: wellRy * 0.55, colors: [
                Color(red: 1.00, green: 0.85, blue: 0.55)
                    .opacity(Double(0.55 * brightness * (0.85 + 0.15 * flicker))),
                Color(red: 1.00, green: 0.60, blue: 0.25).opacity(Double(0.20 * brightness)),
                Color(red: 1.00, green: 0.45, blue: 0.15).opacity(0)
            ])
            context.blendMode = .normal
        }

        // 外沿：远侧吃到火焰的轮廓光，近侧一道暗边把唇口交代清楚
        let outerUpper = ellipsePoints(center: center, rx: rx, ry: capRy, lower: false)
        var rimLight = Path()
        rimLight.move(to: outerUpper[0])
        for point in outerUpper.dropFirst() { rimLight.addLine(to: point) }
        context.stroke(rimLight, with: .color(Color(red: 1.00, green: 0.80, blue: 0.52)
            .opacity(Double(0.20 + 0.40 * brightness))), lineWidth: 1.2)

        let outerLower = ellipsePoints(center: center, rx: rx, ry: capRy, lower: true)
        var lip = Path()
        lip.move(to: outerLower[0])
        for point in outerLower.dropFirst() { lip.addLine(to: point) }
        context.stroke(lip, with: .color(palette.bodyShade.mix(with: .black, by: 0.45).opacity(0.35)),
                       lineWidth: 1)
    }

    private struct Drip {
        /// 相对蜡烛半径的横向位置。
        let offset: CGFloat
        /// 相对蜡烛高度的最大长度。
        let length: CGFloat
        /// 相对蜡烛直径的宽度。
        let width: CGFloat
    }

    private static let drips: [Drip] = [
        Drip(offset: -0.36, length: 0.42, width: 0.085),
        Drip(offset: 0.32, length: 0.30, width: 0.075),
        Drip(offset: -0.12, length: 0.18, width: 0.070),
        Drip(offset: 0.46, length: 0.46, width: 0.065),
        Drip(offset: 0.08, length: 0.10, width: 0.060)
    ]

    /// 滴蜡：每条都从唇口挂下来，随燃烧进度变长，末端鼓成一颗水滴。
    private func drawDrips(in context: inout GraphicsContext, cx: CGFloat, rx: CGFloat, capRy: CGFloat,
                           topY: CGFloat, height: CGFloat, progress: CGFloat) {
        for drip in Self.drips {
            let x = cx + rx * drip.offset
            let lipY = topY + capRy * (1 - drip.offset * drip.offset).squareRoot()
            let w = rx * 2 * drip.width
            let len = height * drip.length * (0.28 + 0.72 * progress)
            guard len > w else { continue }
            let shape = dripPath(x: x, topY: lipY - 1, width: w, length: len)

            var shadow = context
            shadow.translateBy(x: w * 0.24, y: w * 0.10)
            shadow.fill(shape, with: .color(Color.black.opacity(0.20)))

            context.fill(shape, with: .linearGradient(Gradient(colors: [
                palette.dripLight,
                palette.dripLight.mix(with: palette.dripShade, by: 0.35),
                palette.dripShade
            ]), startPoint: CGPoint(x: x - w / 2, y: 0), endPoint: CGPoint(x: x + w / 2, y: 0)))

            let bulb = CGRect(x: x - w * 0.26, y: lipY + len - w * 0.95, width: w * 0.36, height: w * 0.5)
            context.fill(Path(ellipseIn: bulb), with: .color(palette.dripDrop.opacity(0.55)))
        }
    }

    private func dripPath(x: CGFloat, topY: CGFloat, width w: CGFloat, length len: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: x - w / 2, y: topY))
        path.addLine(to: CGPoint(x: x - w * 0.40, y: topY + len - w * 0.62))
        path.addCurve(to: CGPoint(x: x + w * 0.40, y: topY + len - w * 0.62),
                      control1: CGPoint(x: x - w * 0.66, y: topY + len + w * 0.28),
                      control2: CGPoint(x: x + w * 0.66, y: topY + len + w * 0.28))
        path.addLine(to: CGPoint(x: x + w / 2, y: topY))
        path.closeSubpath()
        return path
    }

    private func drawWick(in context: inout GraphicsContext, cx: CGFloat, baseY: CGFloat, height: CGFloat,
                          lit: Bool, brightness: CGFloat, flicker: CGFloat) {
        let steps = 14
        var left: [CGPoint] = []
        var right: [CGPoint] = []
        for i in 0...steps {
            let v = CGFloat(i) / CGFloat(steps)
            let x = cx + sin(v * 1.9) * height * 0.15
            let y = baseY - height * v
            let w = height * (0.20 - 0.10 * v)
            left.append(CGPoint(x: x - w / 2, y: y))
            right.append(CGPoint(x: x + w / 2, y: y))
        }
        var path = Path()
        path.move(to: left[0])
        for point in left.dropFirst() { path.addLine(to: point) }
        for point in right.reversed() { path.addLine(to: point) }
        path.closeSubpath()
        context.fill(path, with: .linearGradient(Gradient(colors: [
            Color(red: 0.24, green: 0.18, blue: 0.14),
            Color(red: 0.08, green: 0.06, blue: 0.05)
        ]), startPoint: CGPoint(x: 0, y: baseY), endPoint: CGPoint(x: 0, y: baseY - height)))

        guard lit else { return }
        let tip = CGPoint(x: cx + sin(1.9) * height * 0.15, y: baseY - height)
        let emberRadius = height * 0.30
        context.blendMode = .plusLighter
        context.opacity = Double(min(1, 0.45 + 0.55 * brightness * flicker))
        fillEllipse(in: &context, center: tip, rx: emberRadius, ry: emberRadius, colors: [
            Color(red: 1.00, green: 0.74, blue: 0.32),
            Color(red: 1.00, green: 0.34, blue: 0.08).opacity(0.35),
            Color(red: 1.00, green: 0.30, blue: 0.08).opacity(0)
        ])
        context.opacity = 1
        context.blendMode = .normal
    }

    // MARK: - 光晕

    /// 火焰光晕（bloom）：加色叠加，半径与强度跟随同一个 flicker。
    private func drawGlow(in context: inout GraphicsContext, cx: CGFloat, baseY: CGFloat,
                          flameHeight: CGFloat, flameWidth: CGFloat, candleWidth: CGFloat,
                          brightness: CGFloat, flicker: CGFloat) {
        let center = CGPoint(x: cx, y: baseY - flameHeight * 0.45)
        context.blendMode = .plusLighter

        // 大范围柔光：让墙面和桌面真的像被照亮
        let haloRadius = candleWidth * (1.9 + 1.5 * brightness) * (0.94 + 0.12 * flicker)
        fillEllipse(in: &context, center: center, rx: haloRadius, ry: haloRadius, colors: [
            Color(red: 1.00, green: 0.62, blue: 0.28).opacity(Double(0.10 + 0.14 * brightness)),
            Color(red: 1.00, green: 0.45, blue: 0.16).opacity(Double(0.04 + 0.05 * brightness)),
            Color(red: 1.00, green: 0.32, blue: 0.08).opacity(0)
        ])

        let radius = flameWidth * (2.0 + brightness * 2.6) * (0.92 + 0.16 * flicker)
        context.opacity = Double(0.30 + 0.35 * brightness)
        fillEllipse(in: &context, center: center, rx: radius, ry: radius, colors: [
            Color(red: 1.00, green: 0.70, blue: 0.34).opacity(0.55),
            Color(red: 1.00, green: 0.48, blue: 0.16).opacity(0.20),
            Color(red: 1.00, green: 0.32, blue: 0.08).opacity(0)
        ])
        context.opacity = 1
        context.blendMode = .normal
    }

    // MARK: - 火焰

    /// 三层火焰：外焰（淡、几乎不可见）、内焰（最亮、金黄）、焰心（窄、近白），外加贴着烛芯的蓝色底座
    /// 和焰心里的缺氧暗区。三层共用同一形状函数，但缩放、错相位、错振幅，避免整团火同步呼吸。
    private func drawFlame(in context: inout GraphicsContext, cx: CGFloat, baseY: CGFloat,
                           height: CGFloat, width: CGFloat, sway: CGFloat, turbulence: CGFloat,
                           t: TimeInterval, brightness: CGFloat) {
        // 外焰：两层不同缩放的包络叠出柔边
        for layer in [(scale: CGFloat(1.14), alpha: 0.45), (scale: CGFloat(1.0), alpha: 1.0)] {
            let outer = flamePath(cx: cx, baseY: baseY, height: height * layer.scale, width: width * layer.scale,
                                  t: t, phase: 0, sway: sway, turbulence: turbulence,
                                  taper: 0.80, seed: 0)
            context.fill(outer, with: .linearGradient(
                Gradient(stops: [
                    .init(color: heatColor(0.42, alpha: 0.24 * layer.alpha), location: 0.00),
                    .init(color: heatColor(0.36, alpha: 0.13 * layer.alpha), location: 0.30),
                    .init(color: heatColor(0.28, alpha: 0.05 * layer.alpha), location: 0.62),
                    .init(color: heatColor(0.22, alpha: 0.00), location: 1.00)
                ]),
                startPoint: CGPoint(x: cx, y: baseY),
                endPoint: CGPoint(x: cx, y: baseY - height * layer.scale)))
        }

        // 蓝色底座：贴着烛芯的一圈缺氧区，位置在内焰起点之下
        let blueWidth = width * 0.62
        let blueHeight = height * 0.22
        context.fill(Path(ellipseIn: CGRect(x: cx - blueWidth / 2, y: baseY - blueHeight * 0.9,
                                            width: blueWidth, height: blueHeight * 1.2)),
                     with: .radialGradient(
                        Gradient(colors: [
                            Color(red: 0.36, green: 0.62, blue: 1.00).opacity(Double(0.50 + 0.25 * brightness)),
                            Color(red: 0.20, green: 0.40, blue: 0.95).opacity(0.22),
                            Color(red: 0.16, green: 0.30, blue: 0.90).opacity(0)
                        ]),
                        center: CGPoint(x: cx, y: baseY - blueHeight * 0.35),
                        startRadius: 0, endRadius: blueWidth * 0.62))

        // 内焰：含碳粒，最亮的一层，起点比蓝色底座略高
        let innerBaseY = baseY - height * 0.05
        let innerHeight = height * 0.82
        context.blendMode = .plusLighter
        context.opacity = Double(0.50 + 0.28 * brightness)
        let inner = flamePath(cx: cx, baseY: innerBaseY, height: innerHeight, width: width * 0.64,
                              t: t, phase: 0.35, sway: sway * 0.80, turbulence: turbulence * 0.90,
                              taper: 0.75, seed: 1.7)
        context.fill(inner, with: .linearGradient(
            Gradient(stops: [
                .init(color: heatColor(0.64, alpha: 0.95), location: 0.00),
                .init(color: heatColor(0.58, alpha: 0.85), location: 0.44),
                .init(color: heatColor(0.46, alpha: 0.48), location: 0.72),
                .init(color: heatColor(0.34, alpha: 0.00), location: 1.00)
            ]),
            startPoint: CGPoint(x: cx, y: innerBaseY),
            endPoint: CGPoint(x: cx, y: innerBaseY - innerHeight)))

        // 焰心：窄而近白，最高不超过火焰高度的 40%
        context.opacity = Double(0.58 + 0.28 * brightness)
        let core = flamePath(cx: cx, baseY: innerBaseY - height * 0.03, height: height * 0.38,
                             width: width * 0.30,
                             t: t, phase: 0.72, sway: sway * 0.55, turbulence: turbulence * 0.70,
                             taper: 0.80, seed: 3.4)
        context.fill(core, with: .linearGradient(
            Gradient(stops: [
                .init(color: heatColor(1.00, alpha: 0.95), location: 0.00),
                .init(color: heatColor(0.92, alpha: 0.80), location: 0.30),
                .init(color: heatColor(0.80, alpha: 0.40), location: 0.60),
                .init(color: heatColor(0.66, alpha: 0.00), location: 0.92)
            ]),
            startPoint: CGPoint(x: cx, y: innerBaseY - height * 0.03),
            endPoint: CGPoint(x: cx, y: innerBaseY - height * 0.41)))

        context.opacity = 1
        context.blendMode = .normal

        // 缺氧暗区：烛芯上方一小片还没烧起来的燃料蒸汽，压在内焰底部
        let darkWidth = width * 0.34
        let darkHeight = height * 0.16
        let darkRect = CGRect(x: cx - darkWidth / 2, y: innerBaseY - darkHeight,
                              width: darkWidth, height: darkHeight)
        context.fill(Path(ellipseIn: darkRect), with: .radialGradient(
            Gradient(colors: [
                Color(red: 0.10, green: 0.07, blue: 0.06).opacity(0.34),
                Color(red: 0.14, green: 0.09, blue: 0.07).opacity(0.14),
                Color(red: 0.14, green: 0.09, blue: 0.07).opacity(0)
            ]),
            center: CGPoint(x: cx, y: innerBaseY - darkHeight * 0.4),
            startRadius: 0, endRadius: darkWidth * 0.6))
    }

    /// 火焰轮廓：底部锚定在烛芯，向上收窄并被噪声扰动。
    private func flamePath(cx: CGFloat, baseY: CGFloat, height: CGFloat, width: CGFloat,
                           t: TimeInterval, phase: CGFloat, sway: CGFloat, turbulence: CGFloat,
                           taper: CGFloat, seed: CGFloat) -> Path {
        var path = Path()
        let segments = 28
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

    /// 火星：真实蜡烛很少迸火星，所以只在部分时间窗里偶发一簇，而不是常驻一圈。
    private func drawSparks(in context: inout GraphicsContext, cx: CGFloat, baseY: CGFloat,
                            t: TimeInterval, brightness: CGFloat) {
        guard brightness > 0.3 else { return }
        let window = 2.4
        let slot = floor(t / window)
        guard hash(Int(slot) + 17) < 0.35 else { return }
        let local = t - slot * window
        guard local < 1.0 else { return }

        context.blendMode = .plusLighter
        for i in 0..<3 {
            let seed = hash(Int(slot) * 7 + i + 3)
            let life = 0.55 + seed * 0.4
            let phase = min(1, local / life)
            let rise = 26 + seed * 44
            let y = baseY - phase * rise
            let x = cx + (hash(Int(slot) * 13 + i) - 0.5) * 22 * phase + sin(phase * 7 + seed * 12) * 3
            let radius = (0.6 + seed * 0.9) * (1 - phase * 0.4)
            let alpha = pow(Double(max(0, 1 - phase)), 3.0) * Double(brightness) * 0.85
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
            fillEllipse(in: &context, center: CGPoint(x: x, y: y), rx: radius, ry: radius, colors: [
                Color(red: 0.20, green: 0.19, blue: 0.17).opacity(alpha),
                Color(red: 0.20, green: 0.19, blue: 0.17).opacity(0)
            ])
        }
    }

    // MARK: - 几何与数学工具

    /// 椭圆半周采样点，顺序固定为「右端 → 左端」。
    private func ellipsePoints(center: CGPoint, rx: CGFloat, ry: CGFloat, lower: Bool,
                               steps: Int = 48) -> [CGPoint] {
        (0...steps).map { i in
            let a = CGFloat(i) / CGFloat(steps) * .pi
            return CGPoint(x: center.x + cos(a) * rx,
                           y: center.y + (lower ? 1 : -1) * sin(a) * ry)
        }
    }

    private func cylinderPath(cx: CGFloat, topY: CGFloat, baseY: CGFloat, rx: CGFloat, ry: CGFloat) -> Path {
        let top = ellipsePoints(center: CGPoint(x: cx, y: topY), rx: rx, ry: ry, lower: false)
        let bottom = ellipsePoints(center: CGPoint(x: cx, y: baseY), rx: rx, ry: ry, lower: true)
        var path = Path()
        path.move(to: top[top.count - 1])
        path.addLine(to: bottom[bottom.count - 1])
        for point in bottom.reversed().dropFirst() { path.addLine(to: point) }
        path.addLine(to: top[0])
        for point in top.dropFirst() { path.addLine(to: point) }
        path.closeSubpath()
        return path
    }

    /// 画一个带径向渐变的椭圆：先把坐标系纵向压扁，再画正圆，渐变才能贴着椭圆边缘收干净。
    private func fillEllipse(in context: inout GraphicsContext, center: CGPoint, rx: CGFloat, ry: CGFloat,
                             colors: [Color], startRadius: CGFloat = 0) {
        var c = context
        c.translateBy(x: center.x, y: center.y)
        c.scaleBy(x: 1, y: ry / rx)
        c.fill(Path(ellipseIn: CGRect(x: -rx, y: -rx, width: rx * 2, height: rx * 2)),
               with: .radialGradient(Gradient(colors: colors), center: .zero,
                                     startRadius: startRadius, endRadius: rx))
    }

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
