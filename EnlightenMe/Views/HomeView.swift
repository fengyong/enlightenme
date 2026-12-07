import SwiftUI

struct HomeView: View {
    @StateObject private var viewModel = CandleViewModel()
    @State private var showSettings = false
    /// 底部控件实测高度与安全区，蜡烛据此落在控件之上。
    @State private var controlHeight: CGFloat = 190
    @State private var safeAreaTop: CGFloat = 59
    @State private var safeAreaBottom: CGFloat = 34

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
                               topReserve: safeAreaTop + 40)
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
                .navigationTitle("Enlighten Me")
                .navigationBarTitleDisplayMode(.inline)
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
                .alert("需要麦克风权限", isPresented: $viewModel.showPermissionAlert) {
                    Button("去设置") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                    Button("取消", role: .cancel) {}
                } message: {
                    Text("请在系统设置中允许使用麦克风，以感知环境音量。")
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
        VStack(spacing: 4) {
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
            Text("声音强度")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.4))
        }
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
                .foregroundStyle(viewModel.phase == .burning ? .white : .white.opacity(0.35))
            Text(statusCaption)
                .font(.caption)
                .foregroundStyle(statusCaptionColor)
        }
    }

    private var statusTimer: String {
        switch viewModel.phase {
        case .idle: return String(format: "%02d:00", viewModel.burnMinutes)
        case .burning: return viewModel.remainingText
        case .finished: return "00:00"
        }
    }

    private var statusCaption: String {
        switch viewModel.phase {
        case .idle: return "轻触点燃，烛光将随声音摇曳"
        case .burning:
            if viewModel.isFaceDown { return "已翻面 · 翻回手机继续" }
            return viewModel.isPaused ? "已暂停" : "燃烧中"
        case .finished: return "本次已燃尽"
        }
    }

    private var statusCaptionColor: Color {
        switch viewModel.phase {
        case .idle, .finished: return .white.opacity(0.55)
        case .burning: return viewModel.isPaused ? .white.opacity(0.5) : .orange.opacity(0.85)
        }
    }

    @ViewBuilder
    private var controlBar: some View {
        GlassEffectContainer(spacing: 12) {
            switch viewModel.phase {
            case .idle, .finished:
                Button {
                    if viewModel.phase == .finished { viewModel.reset() }
                    viewModel.ignite()
                } label: {
                    Label(viewModel.phase == .finished ? "换一支" : "点燃蜡烛", systemImage: "flame.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .buttonStyle(.glassProminent)
                .tint(.orange)
            case .burning:
                HStack(spacing: 12) {
                    Button {
                        viewModel.togglePause()
                    } label: {
                        Label(viewModel.isPaused ? "继续" : "暂停",
                              systemImage: viewModel.isPaused ? "play.fill" : "pause.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .controlSize(.large)
                    .buttonStyle(.glassProminent)
                    .tint(.orange)

                    Button {
                        viewModel.extinguish()
                    } label: {
                        Label("熄灭", systemImage: "wind")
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
