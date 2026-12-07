import Foundation
import AVFoundation
import Combine

final class AudioEngine: ObservableObject {
    @Published private(set) var isRunning = false
    @Published var authorizationMessage: String?

    /// 映射后的音量（0...1），供界面显示。
    var onLevel: ((Float) -> Void)?
    /// 音量包络采样点，在音频采集线程上调用，附带真实采集时刻。
    var onEnvelope: ((Float, TimeInterval) -> Void)?
    /// 原始 PCM 缓冲回调，用于把燃烧过程录成文件（与音量分析共用同一路麦克风输入）。
    var onBuffer: ((AVAudioPCMBuffer) -> Void)?
    /// 当前麦克风输入格式，录音文件按它来建。
    private(set) var inputFormat: AVAudioFormat?

    private let engine = AVAudioEngine()
    private let bus: AVAudioNodeBus = 0
    /// 电平平滑必须在音频线程上做，否则主线程繁忙时包络会丢采样。
    private let mapper = LevelMapper()

    func resetLevelMapping() {
        mapper.reset()
    }

    func requestPermission(completion: @escaping @Sendable (Bool) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            completion(true)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                DispatchQueue.main.async { completion(granted) }
            }
        default:
            completion(false)
        }
    }

    /// 启动采集与录音；失败时返回 false，调用方必须停在待点燃状态。
    @discardableResult
    func start() -> Bool {
        guard !isRunning else { return true }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try session.setActive(true)

            let inputNode = engine.inputNode
            let format = inputNode.outputFormat(forBus: bus)
            inputFormat = format
            inputNode.installTap(onBus: bus, bufferSize: 1024, format: format) { [weak self] buffer, _ in
                guard let self = self else { return }
                self.onBuffer?(buffer)
                let mapped = self.mapper.map(Self.rms(of: buffer))
                let stamp = Date().timeIntervalSinceReferenceDate
                self.onEnvelope?(mapped, stamp)
                self.onLevel?(mapped)
            }

            engine.prepare()
            try engine.start()
            isRunning = true
            return true
        } catch {
            authorizationMessage = error.localizedDescription
            stop()
            return false
        }
    }

    func stop() {
        engine.inputNode.removeTap(onBus: bus)
        if engine.isRunning { engine.stop() }
        try? AVAudioSession.sharedInstance().setActive(false)
        inputFormat = nil
        isRunning = false
    }

    private static func rms(of buffer: AVAudioPCMBuffer) -> Float {
        guard let channelData = buffer.floatChannelData else { return 0 }
        let data = channelData[0]
        let count = Int(buffer.frameLength)
        guard count > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<count { sum += data[i] * data[i] }
        return sqrt(sum / Float(count))
    }
}
