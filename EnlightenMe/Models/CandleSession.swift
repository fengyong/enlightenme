import Foundation

struct CandleSession: Codable, Identifiable, Equatable {
    let id: UUID
    let createdAt: Date
    let duration: TimeInterval
    let sampleRate: Double
    let levels: [UInt8]
    var checkin: CheckInMedia?
    /// 燃烧过程录音的本地文件名（Documents/Recordings/<name>），旧记录为 nil。
    let audioFileName: String?

    init(id: UUID = UUID(), createdAt: Date = Date(), duration: TimeInterval, sampleRate: Double,
         levels: [UInt8], checkin: CheckInMedia? = nil, audioFileName: String? = nil) {
        self.id = id
        self.createdAt = createdAt
        self.duration = duration
        self.sampleRate = sampleRate
        self.levels = levels
        self.checkin = checkin
        self.audioFileName = audioFileName
    }

    var hasAudio: Bool { audioFileName != nil }

    var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: createdAt)
    }

    var formattedDuration: String {
        let minutes = Int(duration) / 60
        let seconds = Int(duration) % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}
