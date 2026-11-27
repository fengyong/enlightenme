import UIKit
import Combine

final class PlaybackEngine: ObservableObject {
    @Published private(set) var level: Float = 0
    @Published private(set) var progress: Double = 0
    @Published private(set) var isPlaying = false
    /// 本次记录是否带原声录音。
    @Published private(set) var hasAudio = false
    @Published var isMuted = false {
        didSet { player.isMuted = isMuted }
    }

    var speed: Double = 1.0 {
        didSet {
            player.rate = Float(speed)
            if isPlaying { startTimer() }
        }
    }

    private let player = RecordingPlayer()
    private var session: CandleSession?
    private var displayLink: CADisplayLink?
    private var elapsed: TimeInterval = 0
    private var lastTimestamp: CFTimeInterval = 0

    func load(_ session: CandleSession) {
        stop()
        self.session = session
        elapsed = 0
        progress = 0
        level = 0
        if let name = session.audioFileName, let url = AudioStore.url(for: name) {
            player.load(url: url)
        } else {
            player.unload()
        }
        hasAudio = player.isReady
        player.rate = Float(speed)
    }

    func play() {
        guard session != nil, !isPlaying else { return }
        if elapsed >= session!.duration { elapsed = 0 }
        isPlaying = true
        if hasAudio { player.play(from: elapsed) }
        startTimer()
    }

    func pause() {
        isPlaying = false
        displayLink?.invalidate()
        displayLink = nil
        player.pause()
    }

    func stop() {
        pause()
        elapsed = 0
        progress = 0
        level = 0
        player.stop()
    }

    func seek(to fraction: Double) {
        guard let session = session else { return }
        elapsed = min(max(fraction, 0), 1) * session.duration
        progress = elapsed / session.duration
        level = sample(at: elapsed)
        guard hasAudio else { return }
        if isPlaying {
            player.play(from: elapsed)
        } else {
            player.pause()
        }
    }

    private func startTimer() {
        displayLink?.invalidate()
        displayLink = CADisplayLink(target: self, selector: #selector(tick(_:)))
        lastTimestamp = 0
        displayLink?.add(to: .main, forMode: .common)
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard let session = session else { return }
        if lastTimestamp == 0 { lastTimestamp = link.timestamp }
        let delta = link.timestamp - lastTimestamp
        lastTimestamp = link.timestamp
        elapsed += delta * speed

        if elapsed >= session.duration {
            elapsed = session.duration
            progress = 1
            level = 0
            pause()
            return
        }
        progress = elapsed / session.duration
        level = sample(at: elapsed)
    }

    private func sample(at time: TimeInterval) -> Float {
        guard let session = session, !session.levels.isEmpty else { return 0 }
        let position = time * session.sampleRate
        let index = Int(position)
        let fraction = Float(position - Double(index))
        let current = Float(session.levels[min(index, session.levels.count - 1)]) / 255
        guard index + 1 < session.levels.count else { return current }
        let next = Float(session.levels[index + 1]) / 255
        return current + (next - current) * fraction
    }

    deinit {
        displayLink?.invalidate()
    }
}
