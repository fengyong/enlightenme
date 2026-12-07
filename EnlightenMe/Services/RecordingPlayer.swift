import AVFoundation

/// 回放燃烧过程录音。
///
/// 变速由 `AVAudioUnitTimePitch` 承担：它的倍率范围是 1/32–32，而 `AVAudioPlayerNode.rate`
/// 只支持 0.5–2，超出后会被引擎钳制到 2，导致原声比画面进度慢。
final class RecordingPlayer {
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let timePitch = AVAudioUnitTimePitch()
    private var file: AVAudioFile?
    private var sampleRate: Double = 44100

    var isReady: Bool { file != nil }

    var isMuted: Bool = false {
        didSet { node.volume = isMuted ? 0 : 1 }
    }

    var rate: Float {
        get { timePitch.rate }
        set { timePitch.rate = newValue }
    }

    func load(url: URL) {
        unload()
        do {
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try? session.setActive(true)

            let audioFile = try AVAudioFile(forReading: url)
            file = audioFile
            sampleRate = audioFile.processingFormat.sampleRate
            if !engine.attachedNodes.contains(node) { engine.attach(node) }
            if !engine.attachedNodes.contains(timePitch) { engine.attach(timePitch) }
            engine.disconnectNodeOutput(node)
            engine.connect(node, to: timePitch, format: audioFile.processingFormat)
            engine.connect(timePitch, to: engine.mainMixerNode, format: audioFile.processingFormat)
            engine.prepare()
            try engine.start()
        } catch {
            file = nil
        }
    }

    func unload() {
        node.stop()
        file = nil
    }

    /// 从指定时间（秒）开始播放。
    func play(from time: TimeInterval) {
        guard let file else { return }
        if !engine.isRunning {
            engine.prepare()
            try? engine.start()
        }
        node.stop()
        let startFrame = AVAudioFramePosition(max(0, time) * sampleRate)
        let remaining = file.length - startFrame
        if remaining > 0 {
            node.scheduleSegment(file, startingFrame: startFrame,
                                 frameCount: AVAudioFrameCount(remaining), at: nil,
                                 completionHandler: nil)
        }
        node.play()
    }

    func pause() {
        node.pause()
    }

    func stop() {
        node.stop()
    }
}
