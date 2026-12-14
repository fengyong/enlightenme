import SwiftUI

struct HomeView: View {
    @StateObject private var viewModel = CandleViewModel()
    @State private var showSettings = false
    /// 底部控件实测高度与安全区，蜡烛据此落在控件之上。
    @State private var controlHeight: CGFloat = 190
    @State private var safeAreaTop: CGFloat = 59
    @State private var safeAreaBottom: CGFloat = 34
    /// 火苗正在渐弱熄灭。
    @State private var isFlameDying = false

    var body: some View {
        GeometryReader { geo in
            NavigationStack {
                ZStack {
                    CandleView(level: CGFloat(viewModel.level),
                               isLit: viewModel.phase == .burning,
                               burnProgress: CGFloat(viewModel.progress),
                               isPaused: viewModel.isPaused,
                               palette: viewModel.palette,
                               bottomReserve: controlHeight + safeAreaBottom,
                               topReserve: safeAreaTop + 40,
                               onTapBody: {
                                   if viewModel.phase == .burning {
                                       // 翻面朝下时暂停由姿态接管，点击不覆盖它
                                       guard !viewModel.isFaceDown else { return }
                                       viewModel.togglePause()
                                   } else {
                                       // 与「轻触点燃」文案一致：空闲时点蜡烛本体也能点燃
                                       viewModel.ignite()
                                   }
                               },
                               onTapFlame: {
                                   startExtinguish()
                               },
                               isDying: isFlameDying)
                        .ignoresSafeArea()

                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        controls
                            .padding(.horizontal, 20)
                            .padding(.bottom, 8)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                                controlHeight = $0
                            }
                    }
                }
                .navigationTitle("")
                .navigationBarTitleDisplayMode(.inline)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 24)
                        .onEnded { value in
                            let dx = value.translation.width
                            guard abs(dx) >= 40, abs(dx) > abs(value.translation.height) else { return }
                            switchPalette(forward: dx < 0)
                        }
                )
                .toolbarBackground(.hidden, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                        }
                        .accessibilityLabel("设置")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink {
                            HistoryView(viewModel: viewModel)
                        } label: {
                            Image(systemName: "clock.arrow.circlepath")
                        }
                        .accessibilityLabel("回放记录")
                    }
                }
                .sheet(isPresented: $viewModel.showCheckIn) {
                    CheckInView { media in
                        viewModel.attachCheckin(media)
                    } onSkip: {
                        viewModel.skipCheckin()
                    }
                }
                .sheet(isPresented: $showSettings) {
                    BurnSettingsView(minutes: Binding(
                        get: { viewModel.burnMinutes },
                        set: { viewModel.updateBurnMinutes($0) }
                    ), palette: Binding(
                        get: { viewModel.palette },
                        set: { viewModel.updatePalette($0) }
                    ), isBurning: viewModel.phase == .burning)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                }
                .alert(item: $viewModel.activeAlert) { alert in
                    switch alert {
                    case .microphonePermission:
                        Alert(
                            title: Text("需要麦克风权限"),
                            message: Text("请在系统设置中允许使用麦克风，以感知环境音量。"),
                            primaryButton: .default(Text("去设置")) {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    UIApplication.shared.open(url)
                                }
                            },
                            secondaryButton: .cancel(Text("取消"))
                        )
                    case .audioFailure(let message):
                        Alert(title: Text("音频启动失败"), message: Text(message),
                              dismissButton: .default(Text("好")))
                    case .saveFailure(let message):
                        Alert(title: Text("保存失败"), message: Text(message),
                              dismissButton: .default(Text("好")))
                    }
                }
                .sensoryFeedback(.impact(weight: .light), trigger: viewModel.phase)
                .sensoryFeedback(.selection, trigger: viewModel.isPaused)
            }
            .onChange(of: geo.safeAreaInsets.top, initial: true) { _, newValue in
                safeAreaTop = newValue
            }
            .onChange(of: geo.safeAreaInsets.bottom, initial: true) { _, newValue in
                safeAreaBottom = newValue
            }
        }
        .tint(.orange)
    }

    /// 主界面左右滑动换色：左滑下一支、右滑上一支，首尾循环。选择会写入默认值。
    private func switchPalette(forward: Bool) {
        let all = CandlePalette.all
        guard let index = all.firstIndex(where: { $0.id == viewModel.palette.id }) else { return }
        let next = all[(index + (forward ? 1 : -1) + all.count) % all.count]
        viewModel.updatePalette(next)
    }

    /// 火苗先渐弱熄灭再收尾；点火苗和点「熄灭」按钮走同一条路径。
    private func startExtinguish() {
        guard viewModel.phase == .burning, !isFlameDying else { return }
        isFlameDying = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(CandleView.flameFadeDuration))
            isFlameDying = false
            guard viewModel.phase == .burning else { return }
            viewModel.extinguish()
        }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            // 未点燃时也占位，保证点燃瞬间控件高度不变、蜡烛不跳位
            intensityBar
                .opacity(viewModel.phase == .burning ? 1 : 0)
            statusArea
            controlBar
        }
    }

    private var intensityBar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12))
                Capsule()
                    .fill(LinearGradient(colors: [.yellow, .orange],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: geo.size.width * CGFloat(viewModel.level))
                    .animation(.easeOut(duration: 0.08), value: viewModel.level)
            }
        }
        .frame(height: 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("声音强度")
        .accessibilityValue("\(Int(viewModel.level * 100))%")
    }

    private var statusArea: some View {
        VStack(spacing: 4) {
            Text(statusTimer)
                .font(.system(.largeTitle, design: .rounded).weight(.light))
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
                .foregroundStyle(.orange)
            HStack(spacing: 6) {
                if viewModel.isRecording {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 6, height: 6)
                        .shadow(color: Color.red.opacity(0.7), radius: 3)
                        .accessibilityHidden(true)
                }
                Text(statusCaption)
            }
            .font(.caption)
            .foregroundStyle(.orange)
        }
    }

    private var statusTimer: String {
        switch viewModel.phase {
        case .idle: return String(format: "%02d:00", viewModel.burnMinutes)
        case .burning: return viewModel.remainingText
        }
    }

    private var statusCaption: String {
        switch viewModel.phase {
        case .idle: return "轻触点燃，烛光将随声音摇曳"
        case .burning:
            // 只有「姿态暂停且仍朝下」才提示翻回；手动暂停后翻面仍显示已暂停
            if viewModel.isPausedByMotion && viewModel.isFaceDown { return "已翻面 · 翻回手机继续" }
            if viewModel.isPaused { return "已暂停" }
            // 录音指示灯：红点 + 文案，和暂停/翻面文案共用同一行，不改变控件高度。
            return "录音中"
        }
    }

    @ViewBuilder
    private var controlBar: some View {
        GlassEffectContainer(spacing: 12) {
            switch viewModel.phase {
            case .idle:
                Button {
                    viewModel.ignite()
                } label: {
                    Label(viewModel.isStarting ? "正在点燃…" : "点燃蜡烛",
                          systemImage: "flame.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .buttonStyle(.glass)
                .tint(.orange)
            case .burning:
                HStack(spacing: 12) {
                    Button {
                        viewModel.togglePause()
                    } label: {
                        Label(viewModel.isPaused ? "继续" : "ord暂停",
                              systemImage: viewModel.isPaused ? "play.fill" : "pause.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .controlSize(.large)
                    .buttonStyle(.glass)
                    .tint(.orange)
                    .disabled(viewModel.isFaceDown)

                    Button {
                        startExtinguish()
                    } label: {
                        Label("吾乃贤者", systemImage: "wind")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .controlSize(.large)
                    .buttonStyle(.glass)
                }
            }
        }
    }
}
