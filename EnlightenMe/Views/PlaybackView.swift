import SwiftUI

struct PlaybackView: View {
    let session: CandleSession
    @StateObject private var engine = PlaybackEngine()
    @State private var showCheckin = false
    @State private var controlHeight: CGFloat = 300
    @State private var safeAreaTop: CGFloat = 59
    @State private var safeAreaBottom: CGFloat = 34
    private let speeds: [Double] = [0.5, 1, 2, 4]

    var body: some View {
        GeometryReader { geo in
            ZStack {
                CandleView(level: CGFloat(engine.level),
                           isLit: engine.isPlaying || engine.progress > 0,
                           burnProgress: CGFloat(engine.progress),
                           palette: session.palette,
                           bottomReserve: controlHeight + safeAreaBottom,
                           topReserve: safeAreaTop + 40)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    controls
                        .padding(.horizontal, 24)
                        .padding(.bottom, 12)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                            controlHeight = $0
                        }
                }
            }
            .onChange(of: geo.safeAreaInsets.top, initial: true) { _, newValue in
                safeAreaTop = newValue
            }
            .onChange(of: geo.safeAreaInsets.bottom, initial: true) { _, newValue in
                safeAreaBottom = newValue
            }
        }
        .sheet(isPresented: $showCheckin) {
            CheckInDetailView(media: session.checkin)
        }
        .navigationTitle("回放")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .onAppear { engine.load(session) }
        .onDisappear { engine.stop() }
    }

    private var controls: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Slider(value: Binding(
                    get: { engine.progress },
                    set: { engine.seek(to: $0) }
                ), in: 0...1)

                HStack {
                    Text(timeText(engine.progress * session.duration))
                    Spacer()
                    Text(timeText(session.duration))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.white.opacity(0.5))
            }

            if engine.hasAudio {
                HStack(spacing: 10) {
                    Image(systemName: "waveform")
                        .foregroundStyle(.orange)
                    Text("含原声录音")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                    Spacer()
                    Button {
                        engine.isMuted.toggle()
                    } label: {
                        Label(engine.isMuted ? "取消静音" : "静音",
                              systemImage: engine.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .font(.caption)
                    }
                    .buttonStyle(.glass)
                }
            }

            GlassEffectContainer(spacing: 12) {
                HStack(spacing: 12) {
                    Button {
                        engine.isPlaying ? engine.pause() : engine.play()
                    } label: {
                        Label(engine.isPlaying ? "暂停" : "播放",
                              systemImage: engine.isPlaying ? "pause.fill" : "play.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .controlSize(.large)
                    .buttonStyle(.glassProminent)
                    .tint(.orange)

                    Button {
                        engine.stop()
                    } label: {
                        Label("停止", systemImage: "stop.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .controlSize(.large)
                    .buttonStyle(.glass)
                }
            }

            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    Text("倍率")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.5))
                    ForEach(speeds, id: \.self) { speed in
                        let chip = Text("\(speed.formatted())×")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                        if engine.speed == speed {
                            Button {
                                engine.speed = speed
                            } label: { chip }
                            .buttonStyle(.glassProminent)
                            .tint(.orange)
                        } else {
                            Button {
                                engine.speed = speed
                            } label: { chip }
                            .buttonStyle(.glass)
                        }
                    }
                }
            }

            if let checkin = session.checkin {
                Button {
                    showCheckin = true
                } label: {
                    Label("查看打卡留念",
                          systemImage: checkin.kind == .photo ? "photo.fill" : "video.fill")
                        .font(.subheadline)
                }
                .buttonStyle(.glass)
            }
        }
    }

    private func timeText(_ time: TimeInterval) -> String {
        let total = Int(time)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
