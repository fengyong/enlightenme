import Foundation

final class LevelMapper {
    private var smoothed: Float = 0

    var attack: Float = 0.55
    var release: Float = 0.09
    var gain: Float = 5.0
    var floor: Float = 0.02

    func map(_ rawRMS: Float) -> Float {
        let boosted = min(1, max(0, (rawRMS - floor) * gain))
        let coefficient = boosted > smoothed ? attack : release
        smoothed += (boosted - smoothed) * coefficient
        return smoothed
    }

    func reset() {
        smoothed = 0
    }
}
