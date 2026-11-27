@preconcurrency import AVFoundation

/// 把麦克风 PCM 缓冲写成 AAC(m4a) 文件。
///
/// 写入动作放在独立串行队列上，实时音频回调里只做一次缓冲拷贝，避免阻塞采集线程；
/// 文件句柄只在队列内访问，避免与音频线程的数据竞争。
final class AudioFileWriter: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.enlightenme.audio.writer")
    private var file: AVAudioFile?
    private var frameCount: Int = 0

    func start(url: URL, format: AVAudioFormat) {
        stop()
        queue.sync {
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: format.sampleRate,
                AVNumberOfChannelsKey: max(1, Int(format.channelCount)),
                AVEncoderBitRateKey: 64000
            ]
            do {
                self.file = try AVAudioFile(forWriting: url, settings: settings,
                                           commonFormat: .pcmFormatFloat32, interleaved: false)
                self.frameCount = 0
            } catch {
                self.file = nil
                self.frameCount = 0
            }
        }
    }

    func write(_ buffer: AVAudioPCMBuffer) {
        guard let copy = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: buffer.frameLength),
              let source = buffer.floatChannelData,
              let destination = copy.floatChannelData else { return }
        copy.frameLength = buffer.frameLength
        let bytes = Int(buffer.frameLength) * MemoryLayout<Float>.size
        for channel in 0..<Int(buffer.format.channelCount) {
            memcpy(destination[channel], source[channel], bytes)
        }
        queue.async { [weak self] in
            guard let self, let file = self.file else { return }
            do {
                try file.write(from: copy)
                self.frameCount += Int(copy.frameLength)
            } catch {
                self.file = nil
            }
        }
    }

    /// 结束写入，返回录到的时长（秒）；没有内容返回 0。
    @discardableResult
    func finish() -> TimeInterval {
        var duration: TimeInterval = 0
        queue.sync {
            if let file = self.file, self.frameCount > 0 {
                duration = Double(self.frameCount) / file.processingFormat.sampleRate
            }
            self.file = nil
        }
        return duration
    }

    func stop() {
        queue.sync { self.file = nil }
    }
}
