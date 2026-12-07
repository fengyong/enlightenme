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

    // MARK: - 推荐配色

    /// 默认款：香槟米白，接近未染色的天然大豆蜡。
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

    /// 薄荷绿。
    static let mint = CandlePalette(
        id: "mint",
        name: "薄荷绿",
        bodyShade: rgb(0.56, 0.72, 0.66),
        bodyMid: rgb(0.80, 0.94, 0.87),
        bodyLight: rgb(0.92, 0.99, 0.95),
        bodyShadeRight: rgb(0.60, 0.76, 0.70),
        poolTop: rgb(0.86, 0.97, 0.92),
        poolMid: rgb(0.73, 0.88, 0.81),
        poolBottom: rgb(0.60, 0.78, 0.71),
        dripLight: rgb(0.90, 0.99, 0.94),
        dripShade: rgb(0.66, 0.83, 0.76),
        dripDrop: rgb(0.85, 0.96, 0.91)
    )

    /// 晨雾蓝。
    static let mist = CandlePalette(
        id: "mist",
        name: "晨雾蓝",
        bodyShade: rgb(0.55, 0.64, 0.76),
        bodyMid: rgb(0.79, 0.87, 0.96),
        bodyLight: rgb(0.90, 0.95, 1.00),
        bodyShadeRight: rgb(0.59, 0.68, 0.80),
        poolTop: rgb(0.85, 0.92, 0.99),
        poolMid: rgb(0.72, 0.81, 0.92),
        poolBottom: rgb(0.60, 0.70, 0.84),
        dripLight: rgb(0.90, 0.95, 1.00),
        dripShade: rgb(0.64, 0.74, 0.88),
        dripDrop: rgb(0.84, 0.91, 0.98)
    )

    /// 樱花粉。
    static let sakura = CandlePalette(
        id: "sakura",
        name: "樱花粉",
        bodyShade: rgb(0.78, 0.62, 0.66),
        bodyMid: rgb(0.97, 0.83, 0.86),
        bodyLight: rgb(1.00, 0.92, 0.93),
        bodyShadeRight: rgb(0.82, 0.67, 0.70),
        poolTop: rgb(1.00, 0.89, 0.90),
        poolMid: rgb(0.90, 0.74, 0.77),
        poolBottom: rgb(0.80, 0.66, 0.69),
        dripLight: rgb(1.00, 0.92, 0.93),
        dripShade: rgb(0.84, 0.69, 0.72),
        dripDrop: rgb(0.99, 0.88, 0.89)
    )

    /// 香芋紫。
    static let taro = CandlePalette(
        id: "taro",
        name: "香芋紫",
        bodyShade: rgb(0.66, 0.60, 0.78),
        bodyMid: rgb(0.87, 0.82, 0.95),
        bodyLight: rgb(0.95, 0.92, 1.00),
        bodyShadeRight: rgb(0.70, 0.65, 0.82),
        poolTop: rgb(0.93, 0.90, 1.00),
        poolMid: rgb(0.82, 0.77, 0.93),
        poolBottom: rgb(0.72, 0.67, 0.85),
        dripLight: rgb(0.95, 0.92, 1.00),
        dripShade: rgb(0.75, 0.70, 0.87),
        dripDrop: rgb(0.92, 0.89, 0.99)
    )

    /// 奶油黄。
    static let cream = CandlePalette(
        id: "cream",
        name: "奶油黄",
        bodyShade: rgb(0.80, 0.74, 0.53),
        bodyMid: rgb(0.99, 0.94, 0.74),
        bodyLight: rgb(1.00, 0.98, 0.86),
        bodyShadeRight: rgb(0.84, 0.79, 0.58),
        poolTop: rgb(1.00, 0.96, 0.81),
        poolMid: rgb(0.91, 0.85, 0.66),
        poolBottom: rgb(0.82, 0.76, 0.58),
        dripLight: rgb(1.00, 0.98, 0.86),
        dripShade: rgb(0.86, 0.80, 0.62),
        dripDrop: rgb(0.99, 0.95, 0.79)
    )

    /// 蜜桃橘。
    static let peach = CandlePalette(
        id: "peach",
        name: "蜜桃橘",
        bodyShade: rgb(0.80, 0.64, 0.52),
        bodyMid: rgb(0.98, 0.85, 0.73),
        bodyLight: rgb(1.00, 0.93, 0.85),
        bodyShadeRight: rgb(0.84, 0.69, 0.57),
        poolTop: rgb(1.00, 0.90, 0.80),
        poolMid: rgb(0.90, 0.77, 0.64),
        poolBottom: rgb(0.82, 0.68, 0.56),
        dripLight: rgb(1.00, 0.93, 0.85),
        dripShade: rgb(0.86, 0.72, 0.61),
        dripDrop: rgb(0.99, 0.89, 0.78)
    )

    /// 海盐鼠尾草。
    static let sage = CandlePalette(
        id: "sage",
        name: "海盐鼠尾草",
        bodyShade: rgb(0.60, 0.68, 0.60),
        bodyMid: rgb(0.83, 0.90, 0.82),
        bodyLight: rgb(0.93, 0.97, 0.92),
        bodyShadeRight: rgb(0.64, 0.72, 0.64),
        poolTop: rgb(0.90, 0.96, 0.89),
        poolMid: rgb(0.73, 0.83, 0.75),
        poolBottom: rgb(0.66, 0.75, 0.68),
        dripLight: rgb(0.93, 0.97, 0.92),
        dripShade: rgb(0.71, 0.80, 0.73),
        dripDrop: rgb(0.89, 0.95, 0.88)
    )

    /// 全部可选配色，按清新程度排列，第一项为默认。
    static let all: [CandlePalette] = [champagne, mint, mist, sakura, taro, cream, peach, sage]

    /// 默认配色。
    static var `default`: CandlePalette { champagne }

    /// 按 id 取配色；未知 id（历史数据、脏值）回落到默认。
    static func palette(id: String?) -> CandlePalette {
        guard let id, let match = all.first(where: { $0.id == id }) else { return .default }
        return match
    }

    /// 设置页色卡使用的主色。
    var swatch: Color { bodyMid }

    private static func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color {
        Color(red: r, green: g, blue: b)
    }
}
