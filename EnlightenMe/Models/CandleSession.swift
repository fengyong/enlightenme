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
    /// 燃烧时使用的蜡体配色 id，旧记录为 nil（回放时回落到默认色）。
    var paletteID: String?

    init(id: UUID = UUID(), createdAt: Date = Date(), duration: TimeInterval, sampleRate: Double,
         levels: [UInt8], checkin: CheckInMedia? = nil, audioFileName: String? = nil,
         paletteID: String? = nil) {
        self.id = id
        self.createdAt = createdAt
        self.duration = duration
        self.sampleRate = sampleRate
        self.levels = levels
        self.checkin = checkin
        self.audioFileName = audioFileName
        self.paletteID = paletteID
    }

    var hasAudio: Bool { audioFileName != nil }

    /// 该次燃烧使用的配色；旧记录没有配色信息时用默认色。
    var palette: CandlePalette { CandlePalette.palette(id: paletteID) }

    var formattedDate: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        formatter.calendar = calendar
        formatter.dateFormat = "yyyy年M月d日 HH:mm"
        return formatter.string(from: createdAt)
    }

    var formattedDuration: String {
        let minutes = Int(duration) / 60
        let seconds = Int(duration) % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}
