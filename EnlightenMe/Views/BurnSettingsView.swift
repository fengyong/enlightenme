import SwiftUI

/// 燃烧设置。修改后写入本地默认值；时长立即生效，颜色随时可换。
struct BurnSettingsView: View {
    @Binding var minutes: Int
    @Binding var palette: CandlePalette
    @ObservedObject var burnStatus: BurnStatusMonitor

    @Environment(\.dismiss) private var dismiss

    private let options = [5, 10, 15, 20, 30, 45, 60, 90]

    private static let privacyPolicyURL =
        URL(string: "https://fengyong.github.io/enlightenme/appstore/privacy-policy.html")!
    private static let supportURL =
        URL(string: "https://fengyong.github.io/enlightenme/appstore/support.html")!

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                Form {
                    Section {
                        Picker("时长", selection: $minutes) {
                            ForEach(options, id: \.self) { value in
                                Text("\(value) 分钟").tag(value)
                            }
                        }
                        .pickerStyle(.wheel)
                        .labelsHidden()
                        .frame(height: 132)
                        .listRowBackground(Color.white.opacity(0.06))
                    } header: {
                        Text("燃烧时长")
                            .foregroundStyle(.white.opacity(0.6))
                    }

                    Section {
                        candleCarousel
                            .listRowInsets(EdgeInsets(top: 10, leading: 0, bottom: 10, trailing: 0))
                            .listRowBackground(Color.white.opacity(0.06))
                    } header: {
                        Text("蜡烛颜色")
                            .foregroundStyle(.white.opacity(0.6))
                    } footer: {
                        Text("左右滑动切换蜡烛；只改变蜡体颜色，火焰与光晕保持真实的烛火暖色。")
                            .foregroundStyle(.white.opacity(0.6))
                    }

                    Section {
                        if burnStatus.isRecording {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(Color.red)
                                    .frame(width: 6, height: 6)
                                    .shadow(color: Color.red.opacity(0.7), radius: 3)
                                    .accessibilityHidden(true)
                                Text("录音中")
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(.white.opacity(0.85))
                            }
                            .listRowBackground(Color.white.opacity(0.06))
                        }
                        Text(burnStatus.isBurning
                             ? "正在燃烧中，时长修改会立即影响本次燃烧；颜色随时可换。"
                             : "修改后会自动记住，下次打开 App 依然有效。")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.6))
                            .listRowBackground(Color.white.opacity(0.06))
                    }

                    Section {
                        Link(destination: Self.privacyPolicyURL) {
                            aboutRow(title: "隐私政策", systemImage: "hand.raised")
                        }
                        Link(destination: Self.supportURL) {
                            aboutRow(title: "支持与反馈", systemImage: "envelope")
                        }
                    } header: {
                        Text("关于")
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .listRowBackground(Color.white.opacity(0.06))
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func aboutRow(title: String, systemImage: String) -> some View {
        HStack {
            Image(systemName: systemImage)
                .foregroundStyle(.orange)
                .frame(width: 22)
            Text(title)
                .foregroundStyle(.white.opacity(0.85))
            Spacer()
            Image(systemName: "arrow.up.right")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.4))
        }
    }

    /// 四支迷你蜡烛横排：左右滑动把选中的那支滚到中间，也可以直接点。
    private var candleCarousel: some View {
        GeometryReader { geo in
            let itemWidth = max((geo.size.width - 24) / 3, 1)
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 12) {
                        ForEach(CandlePalette.all) { option in
                            miniCandle(option)
                                .frame(width: itemWidth)
                                .id(option.id)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: selection)
                .scrollIndicators(.hidden)
                .contentMargins(.horizontal, max((geo.size.width - itemWidth) / 2, 0), for: .scrollContent)
                .onAppear {
                    // scrollPosition 只跟随后续滚动，首次出现时要把已选的那支摆到中间
                    proxy.scrollTo(palette.id, anchor: .center)
                }
            }
        }
        .frame(height: 118)
    }

    private var selection: Binding<String?> {
        Binding(get: { palette.id },
                set: { id in
                    guard let id else { return }
                    palette = CandlePalette.palette(id: id)
                })
    }

    private func miniCandle(_ option: CandlePalette) -> some View {
        let selected = option.id == palette.id
        return Button {
            palette = option
        } label: {
            VStack(spacing: 6) {
                MiniCandle(palette: option)
                    .frame(height: 84)
                    .opacity(selected ? 1 : 0.5)
                Text(option.name)
                    .font(.caption2)
                    .foregroundStyle(selected ? Color.white : Color.white.opacity(0.55))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.name)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

/// 设置页里的迷你蜡烛：只画圆柱、顶面蜡池和烛芯，明暗分档与主界面渲染器一致。
private struct MiniCandle: View {
    let palette: CandlePalette

    var body: some View {
        Canvas { context, size in
            guard size.width > 0, size.height > 0 else { return }
            let rx = min(size.width * 0.30, size.height * 0.20)
            let cx = size.width / 2
            let capRy = rx * 0.30
            let wickHeight = rx * 0.45
            let topY = wickHeight + capRy
            let baseY = size.height - capRy

            var body = Path()
            body.move(to: CGPoint(x: cx - rx, y: topY))
            body.addLine(to: CGPoint(x: cx - rx, y: baseY))
            body.addQuadCurve(to: CGPoint(x: cx + rx, y: baseY),
                              control: CGPoint(x: cx, y: baseY + capRy * 2))
            body.addLine(to: CGPoint(x: cx + rx, y: topY))
            body.closeSubpath()

            context.fill(body, with: .linearGradient(Gradient(stops: [
                .init(color: palette.bodyShade.mix(with: .black, by: 0.28), location: 0.00),
                .init(color: palette.bodyShade.mix(with: palette.bodyMid, by: 0.50), location: 0.12),
                .init(color: palette.bodyLight, location: 0.34),
                .init(color: palette.bodyLight.mix(with: palette.bodyShade, by: 0.20), location: 0.56),
                .init(color: palette.bodyShadeRight, location: 0.84),
                .init(color: palette.bodyShadeRight.mix(with: .black, by: 0.38), location: 1.00)
            ]), startPoint: CGPoint(x: cx - rx, y: 0), endPoint: CGPoint(x: cx + rx, y: 0)))

            context.fill(body, with: .linearGradient(Gradient(colors: [
                Color.black.opacity(0),
                Color.black.opacity(0.30)
            ]), startPoint: CGPoint(x: 0, y: baseY - (baseY - topY) * 0.30),
               endPoint: CGPoint(x: 0, y: baseY + capRy)))

            context.fill(Path(ellipseIn: CGRect(x: cx - rx, y: topY - capRy,
                                                width: rx * 2, height: capRy * 2)),
                         with: .color(palette.bodyLight))
            context.fill(Path(ellipseIn: CGRect(x: cx - rx * 0.66, y: topY - capRy * 0.54,
                                                width: rx * 1.32, height: capRy * 1.32)),
                         with: .color(palette.poolMid))

            var wick = Path()
            wick.move(to: CGPoint(x: cx, y: topY + capRy * 0.2))
            wick.addLine(to: CGPoint(x: cx + rx * 0.06, y: topY - wickHeight))
            context.stroke(wick, with: .color(Color(red: 0.10, green: 0.08, blue: 0.06)),
                           style: StrokeStyle(lineWidth: max(1.2, rx * 0.10), lineCap: .round))
        }
        .accessibilityHidden(true)
    }
}
