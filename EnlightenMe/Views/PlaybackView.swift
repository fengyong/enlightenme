import SwiftUI

struct PlaybackView: View {
    let session: CandleSession
    @StateObject private var engine = PlaybackEngine()
    @State private var showCheckin = false
    private let speeds: [Double] = [0.5, 1, 2, 4]

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 20) {
                CandleView(level: CGFloat(engine.level),
                           isLit: engine.isPlaying || engine.progress > 0,
                           burnProgress: CGFloat(engine.progress),
                           palette: session.palette)
                    .frame(height: 320)
                    .padding(.horizontal, 50)

                Slider(value: Binding(
                    get: { engine.progress },
                    set: { engine.seek(to: $0) }
                ), in: 0...1)
                .tint(.orange)
                .padding(.horizontal, 40)

                HStack {
                    Text(timeText(engine.progress * session.duration))
                    Spacer()
                    Text(timeText(session.duration))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.white.opacity(0.5))
                .padding(.horizontal, 40)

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
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }
                    .padding(.horizontal, 40)
                }

                HStack(spacing: 12) {
                    Button {
                        engine.isPlaying ? engine.pause() : engine.play()
                    } label: {
                        Image(systemName: engine.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 48))
                            .foregroundStyle(.orange)
                    }

                    Button { engine.stop() } label: {
                        Image(systemName: "stop.circle.fill")
                            .font(.system(size: 34))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }

                HStack(spacing: 10) {
                    Text("倍率")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.5))
                    ForEach(speeds, id: \.self) { speed in
                        Button {
                            engine.speed = speed
                        } label: {
                            Text("\(speed.formatted())×")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(engine.speed == speed ? Color.orange : Color.white.opacity(0.12))
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                        }
                    }
                }
                .padding(.top, 8)

                if let checkin = session.checkin {
                    Button {
                        showCheckin = true
                    } label: {
                        Label("查看打卡留念", systemImage: checkin.kind == .photo ? "photo.fill" : "video.fill")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.75))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.10))
                            .clipShape(Capsule())
                    }
                    .padding(.top, 4)
                }
            }
        }
        .sheet(isPresented: $showCheckin) {
            CheckInDetailView(media: session.checkin)
        }
        .navigationTitle("回放")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .onAppear { engine.load(session) }
        .onDisappear { engine.stop() }
    }

    private func timeText(_ time: TimeInterval) -> String {
        let total = Int(time)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
