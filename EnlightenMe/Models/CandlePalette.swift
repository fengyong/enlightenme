import SwiftUI

/// 蜡烛蜡体配色。
///
/// 只影响蜡体本身（蜡身、熔蜡池、蜡泪），火焰与环境光仍走真实烛焰的黑体色温，
/// 不做 HSL 色相旋转——换色之后画面依然像一支真蜡烛，而不是彩色火苗。
///
/// 每个配色给出圆柱受光下的三档明暗（暗面 / 中间调 / 高光）以及熔蜡池、蜡泪的色阶，
/// 暗面统一偏暖褐，避免纯色看起来像塑料。
struct CandlePalette: Identifiable, Hashable {
    let id: String
    let name: String

    /// 蜡身圆柱：左侧暗面 → 中间调 → 高光 → 右侧暗面。
    let bodyShade: Color
    let bodyMid: Color
    let bodyLight: Color
    /// 右侧暗面单独给一档，右侧受光比左侧弱一点，圆柱才不像平涂色块。
    let bodyShadeRight: Color

    /// 熔蜡池：上亮 → 中 → 下暗。
    let poolTop: Color
    let poolMid: Color
    let poolBottom: Color

    /// 蜡泪柱体：上亮 → 下暗。
    let dripLight: Color
    let dripShade: Color
    /// 蜡泪末端的水滴。
    let dripDrop: Color

    init(id: String, name: String,
         bodyShade: Color, bodyMid: Color, bodyLight: Color, bodyShadeRight: Color,
         poolTop: Color, poolMid: Color, poolBottom: Color,
         dripLight: Color, dripShade: Color, dripDrop: Color) {
        self.id = id
        self.name = name
        self.bodyShade = bodyShade
        self.bodyMid = bodyMid
        self.bodyLight = bodyLight
        self.bodyShadeRight = bodyShadeRight
        self.poolTop = poolTop
        self.poolMid = poolMid
        self.poolBottom = poolBottom
        self.dripLight = dripLight
        self.dripShade = dripShade
        self.dripDrop = dripDrop
    }

    // MARK: - 配色

    /// 胭脂红。蓝通道留到 0.25 做成偏冷的车厘子红，才和火焰橙分开。
    static let crimson = CandlePalette(
        id: "crimson",
        name: "胭脂红",
        bodyShade: rgb(0.60, 0.17, 0.16),
        bodyMid: rgb(0.84, 0.29, 0.25),
        bodyLight: rgb(0.96, 0.52, 0.44),
        bodyShadeRight: rgb(0.66, 0.21, 0.19),
        poolTop: rgb(0.99, 0.60, 0.50),
        poolMid: rgb(0.93, 0.42, 0.34),
        poolBottom: rgb(0.78, 0.27, 0.23),
        dripLight: rgb(0.97, 0.55, 0.46),
        dripShade: rgb(0.75, 0.25, 0.22),
        dripDrop: rgb(1.00, 0.68, 0.58)
    )

    /// 琥珀蜜。比火焰金更黄更亮，读成蜂蜡。
    static let honey = CandlePalette(
        id: "honey",
        name: "琥珀蜜",
        bodyShade: rgb(0.72, 0.50, 0.22),
        bodyMid: rgb(0.96, 0.76, 0.40),
        bodyLight: rgb(1.00, 0.89, 0.62),
        bodyShadeRight: rgb(0.77, 0.55, 0.26),
        poolTop: rgb(1.00, 0.86, 0.55),
        poolMid: rgb(0.96, 0.72, 0.36),
        poolBottom: rgb(0.82, 0.56, 0.26),
        dripLight: rgb(1.00, 0.88, 0.60),
        dripShade: rgb(0.83, 0.60, 0.28),
        dripDrop: rgb(1.00, 0.93, 0.72)
    )

    /// 桑葚紫。偏洋红而非蓝紫，暖光下变醇而不是变脏。
    static let plum = CandlePalette(
        id: "plum",
        name: "桑葚紫",
        bodyShade: rgb(0.42, 0.24, 0.45),
        bodyMid: rgb(0.68, 0.44, 0.70),
        bodyLight: rgb(0.88, 0.68, 0.88),
        bodyShadeRight: rgb(0.47, 0.28, 0.50),
        poolTop: rgb(0.92, 0.74, 0.92),
        poolMid: rgb(0.76, 0.52, 0.78),
        poolBottom: rgb(0.56, 0.34, 0.58),
        dripLight: rgb(0.90, 0.70, 0.90),
        dripShade: rgb(0.58, 0.36, 0.60),
        dripDrop: rgb(0.96, 0.80, 0.96)
    )

    /// 香槟米白。天然蜡的锚点色。
    static let champagne = CandlePalette(
        id: "champagne",
        name: "香槟米白",
        bodyShade: rgb(0.78, 0.72, 0.60),
        bodyMid: rgb(0.99, 0.96, 0.88),
        bodyLight: rgb(1.00, 0.98, 0.93),
        bodyShadeRight: rgb(0.82, 0.75, 0.62),
        poolTop: rgb(1.00, 0.94, 0.83),
        poolMid: rgb(0.93, 0.84, 0.68),
        poolBottom: rgb(0.80, 0.70, 0.55),
        dripLight: rgb(1.00, 0.97, 0.89),
        dripShade: rgb(0.88, 0.81, 0.67),
        dripDrop: rgb(0.97, 0.93, 0.83)
    )

    /// 色点横排顺序：红、紫居中，默认的红色左右都有邻居。
    static let all: [CandlePalette] = [honey, crimson, plum, champagne]

    /// 默认配色。
    static var `default`: CandlePalette { crimson }

    /// 按 id 取配色；未知 id（历史数据、脏值）回落到默认。
    static func palette(id: String?) -> CandlePalette {
        guard let id, let match = all.first(where: { $0.id == id }) else { return .default }
        return match
    }

    /// 色点与设置页色卡使用的主色。
    var swatch: Color { bodyMid }

    private static func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color {
        Color(red: r, green: g, blue: b)
    }
}
