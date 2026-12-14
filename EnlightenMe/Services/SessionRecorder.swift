import AVFoundation

/// 记录一次燃烧：音量包络（均匀 25Hz 时间轴，用于驱动火焰回放）+ 过程录音（m4a）。
///
/// 包络打点在音频采集线程上完成并带真实时间戳，落盘前再按 25Hz 均匀时间轴重采样：
/// 主线程繁忙时不会丢采样，回放时长也与实际燃烧时长一致。
/// 暂停期间的空白不计入时间轴（录音文件里同样没有这段），用 markPause/markResume 记账。
final class SessionRecorder {
    let sampleRate: Double = 25

    private let lock = NSLock()
    /// 采样点的「活动时间」坐标（秒）。
    private var samples: [(time: TimeInterval, value: UInt8)] = []
    private var origin: TimeInterval?
    private var accumulatedPause: TimeInterval = 0
    private var pausedAt: TimeInterval?
    private var isActive = false

    private var sessionID = UUID()
    private var audioFileName: String?
    private var paletteID: String?
    /// 点燃时刻；历史记录的 createdAt 用它，而不是结束时刻。
    private var startedAt = Date()
    private let writer = AudioFileWriter()

    func start(format: AVAudioFormat?, paletteID: String? = nil, startedAt: Date = Date()) {
        lock.lock()
        samples.removeAll(keepingCapacity: true)
        origin = nil
        accumulatedPause = 0
        pausedAt = nil
        isActive = true
        lock.unlock()

        sessionID = UUID()
        audioFileName = nil
        self.paletteID = paletteID
        self.startedAt = startedAt
        guard let format else { return }
        let filename = "\(sessionID.uuidString).m4a"
        writer.start(url: AudioStore.directory.appendingPathComponent(filename), format: format)
        audioFileName = filename
    }

    /// 写入原始音频缓冲（来自麦克风采集线程）。
    func write(_ buffer: AVAudioPCMBuffer) {
        writer.write(buffer)
    }

    /// 记录一个包络采样点（音频采集线程调用），time 为该点对应的真实采集时刻。
    func sample(_ level: Float, at time: TimeInterval) {
        lock.lock()
        defer { lock.unlock() }
        guard isActive else { return }
        let value = UInt8(min(255, max(0, level * 255)))
        if origin == nil { origin = time }
        let active = time - (origin ?? time) - accumulatedPause
        samples.append((active, value))
    }

    /// 燃烧暂停：暂停的这段时间不计入时间轴。
    func markPause(at time: TimeInterval) {
        lock.lock()
        defer { lock.unlock() }
        guard pausedAt == nil else { return }
        pausedAt = time
    }

    /// 燃烧恢复：把暂停时长从时间轴里扣掉。
    func markResume(at time: TimeInterval) {
        lock.lock()
        defer { lock.unlock() }
        guard let paused = pausedAt else { return }
        accumulatedPause += (time - paused)
        pausedAt = nil
    }

    func finish() -> CandleSession {
        lock.lock()
        isActive = false
        let raw = samples
        lock.unlock()

        let levels = resample(raw)
        let envelopeDuration = Double(levels.count) / sampleRate
        let audioDuration = writer.finish()

        if audioDuration <= 0, let name = audioFileName {
            AudioStore.delete(name)
            audioFileName = nil
        }
        return CandleSession(id: sessionID,
                             createdAt: startedAt,
                             duration: max(envelopeDuration, audioDuration),
                             sampleRate: sampleRate,
                             levels: levels,
                             audioFileName: audioDuration > 0 ? audioFileName : nil,
                             paletteID: paletteID)
    }

    /// 把不等间隔的采样重采样到 25Hz 均匀时间轴：桶内取峰值（保留爆音），空桶沿用前值。
    private func resample(_ raw: [(time: TimeInterval, value: UInt8)]) -> [UInt8] {
        guard raw.count >= 2, let start = raw.first?.time else { return raw.map(\.value) }
        let duration = max(0, (raw[raw.count - 1].time - start))
        let count = Int((duration * sampleRate).rounded())
        guard count > 0 else { return [] }

        var result = [UInt8](repeating: 0, count: count)
        var filled = [Bool](repeating: false, count: count)
        for sample in raw {
            let slot = Int(((sample.time - start) * sampleRate).rounded())
            if slot < 0 { continue }
            if slot >= count { break }
            if !filled[slot] || sample.value > result[slot] {
                result[slot] = sample.value
                filled[slot] = true
            }
        }
        var last: UInt8 = 0
        for index in 0..<count {
            if filled[index] {
                last = result[index]
            } else {
                result[index] = last
            }
        }
        return result
    }
}
