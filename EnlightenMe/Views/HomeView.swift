import SwiftUI

struct HomeView: View {
    @StateObject private var viewModel = CandleViewModel()
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                VStack(spacing: 24) {
                    HStack {
                        Text("Enlighten Me")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.85))
                        Spacer()
                        Button {
                            showSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                                .font(.title2)
                                .foregroundStyle(.white.opacity(0.7))
                        }
                        NavigationLink {
                            HistoryView(viewModel: viewModel)
                        } label: {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.title2)
                                .foregroundStyle(.white.opacity(0.7))
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.top, 12)

                    Spacer()

                    CandleView(level: CGFloat(viewModel.level),
                               isLit: viewModel.phase == .burning,
                               burnProgress: CGFloat(viewModel.progress),
                               isPaused: viewModel.isPaused,
                               palette: viewModel.palette)
                        .frame(height: 380)
                        .padding(.horizontal, 40)

                    intensityBar
                        .padding(.horizontal, 60)

                    statusArea

                    Spacer()

                    controlButton
                        .padding(.bottom, 48)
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
        }
    }

    private var intensityBar: some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    Capsule()
                        .fill(LinearGradient(colors: [.yellow, .orange], startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * CGFloat(viewModel.level))
                        .animation(.easeOut(duration: 0.08), value: viewModel.level)
                }
            }
            .frame(height: 6)
            Text("声音强度")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.4))
        }
    }

    @ViewBuilder
    private var statusArea: some View {
        switch viewModel.phase {
        case .idle:
            Text("轻触点燃，烛光将随声音摇曳 \(viewModel.burnMinutes) 分钟")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.5))
        case .burning:
            VStack(spacing: 6) {
                Text(viewModel.remainingText)
                    .font(.system(size: 34, weight: .light, design: .monospaced))
                    .foregroundStyle(.white)
                Text(viewModel.isPaused ? "已暂停" : "燃烧中")
                    .font(.caption)
                    .foregroundStyle(viewModel.isPaused ? .white.opacity(0.5) : .orange.opacity(0.8))
            }
        case .finished:
            Text("本次已燃尽")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.5))
        }
    }

    @ViewBuilder
    private var controlButton: some View {
        switch viewModel.phase {
        case .idle, .finished:
            Button {
                if viewModel.phase == .finished { viewModel.reset() }
                viewModel.ignite()
            } label: {
                Label(viewModel.phase == .finished ? "换一支" : "点燃蜡烛",
                      systemImage: "flame.fill")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 200, height: 52)
                    .background(Color.orange.gradient)
                    .clipShape(Capsule())
            }
        case .burning:
            HStack(spacing: 14) {
                Button {
                    viewModel.togglePause()
                } label: {
                    Label(viewModel.isPaused ? "继续" : "暂停",
                          systemImage: viewModel.isPaused ? "play.fill" : "pause.fill")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(width: 130, height: 52)
                        .background(Color.orange.gradient)
                        .clipShape(Capsule())
                }
                Button {
                    viewModel.extinguish()
                } label: {
                    Label("熄灭", systemImage: "wind")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(width: 130, height: 52)
                        .background(Color.white.opacity(0.12))
                        .clipShape(Capsule())
                }
            }
        }
    }
}
