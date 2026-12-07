import AVFoundation

/// 回放燃烧过程录音。
///
/// 用 AVAudioEngine + AVAudioPlayerNode 而不是 AVAudioPlayer，是为了支持更宽的变速范围
/// （AVAudioPlayer 只支持 0.5x–2x）。超过节点上限的倍率会被引擎钳制，原声会比画面进度慢。
final class RecordingPlayer {
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private var file: AVAudioFile?
    private var sampleRate: Double = 44100

    var isReady: Bool { file != nil }

    var isMuted: Bool = false {
        didSet { node.volume = isMuted ? 0 : 1 }
    }

    var rate: Float {
        get { node.rate }
        set { node.rate = newValue }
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
            if !engine.attachedNodes.contains(node) {
                engine.attach(node)
            }
            engine.disconnectNodeOutput(node)
            engine.connect(node, to: engine.mainMixerNode, format: audioFile.processingFormat)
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
