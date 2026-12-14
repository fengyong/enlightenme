import SwiftUI

/// 回看页顶部的打卡日历。
///
/// 按天汇总打卡记录：某天有打卡，就在该天的日期下方显示一个小点；
/// 两个打卡显示两个点，以此类推，最多显示 3 个（再多也不挤成一团）。
/// 点的颜色取那次燃烧的蜡烛配色，所以同一个日子可能同时出现不同颜色的小点。
struct CheckInCalendarView: View {
    /// 全部燃烧会话，内部只挑出带打卡（照片/视频）的那些。
    let sessions: [CandleSession]

    /// 当前展示的月份。
    @State private var displayedMonth: Date = Calendar.current.dateInterval(of: .month, for: Date())?.start ?? Date()

    /// 固定周日为一周起点，跟系统日历的阅读习惯一致。
    private var calendar: Calendar {
        var calendar = Calendar.current
        calendar.locale = Locale(identifier: "zh_CN")
        calendar.firstWeekday = 1
        return calendar
    }

    /// 打卡记录按天分组，key 为当天零点。
    private var checkinsByDay: [Date: [CandleSession]] {
        var grouped: [Date: [CandleSession]] = [:]
        for session in sessions where session.checkin != nil {
            grouped[calendar.startOfDay(for: session.createdAt), default: []].append(session)
        }
        return grouped
    }

    /// 月份标题，例如「2026年12月」。
    private var monthTitle: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月"
        return formatter.string(from: displayedMonth)
    }

    /// 当月日期拼成的周网格，前面补空格对齐星期。
    private var weeks: [[Date?]] {
        guard let interval = calendar.dateInterval(of: .month, for: displayedMonth),
              let range = calendar.range(of: .day, in: .month, for: displayedMonth) else { return [] }
        // interval.start 永远是当月 1 号，不能用它自身的「几号」算留白；
        // 要用 1 号是星期几来对齐表头。
        let firstWeekday = calendar.component(.weekday, from: interval.start)
        let leading = (firstWeekday - calendar.firstWeekday + 7) % 7
        var cells: [Date?] = Array(repeating: nil, count: leading)
        for day in range {
            cells.append(calendar.date(byAdding: .day, value: day - 1, to: interval.start))
        }
        while cells.count % 7 != 0 { cells.append(nil) }
        return stride(from: 0, to: cells.count, by: 7).map {
            Array(cells[$0..<min($0 + 7, cells.count)])
        }
    }

    /// 是否已经在看当前月（再往后没有意义）。
    private var isCurrentMonth: Bool {
        calendar.isDate(displayedMonth, equalTo: Date(), toGranularity: .month)
    }

    /// 当前月月初（用于限制翻页不越界到未来）。
    private var currentMonthStart: Date {
        calendar.dateInterval(of: .month, for: Date())?.start ?? Date()
    }

    var body: some View {
        VStack(spacing: 10) {
            header

            HStack(spacing: 0) {
                ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.6))
                        .frame(maxWidth: .infinity)
                }
            }

            ForEach(Array(weeks.enumerated()), id: \.offset) { _, week in
                HStack(spacing: 0) {
                    ForEach(Array(week.enumerated()), id: \.offset) { _, day in
                        dayCell(day)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - 组件

    private var header: some View {
        HStack {
            Text(monthTitle)
                .font(.headline)
                .foregroundStyle(.white)
            Spacer()
            Button {
                shiftMonth(-1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("上个月")

            Button {
                shiftMonth(1)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(isCurrentMonth ? .white.opacity(0.2) : .white.opacity(0.6))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .disabled(isCurrentMonth)
            .accessibilityLabel("下个月")
        }
    }

    /// 单个日期格：上为日期数字，下为打卡小点。
    private func dayCell(_ date: Date?) -> some View {
        Group {
            if let date {
                let day = calendar.startOfDay(for: date)
                let entries = checkinsByDay[day] ?? []
                VStack(spacing: 3) {
                    Text("\(calendar.component(.day, from: date))")
                        .font(.system(size: 13, weight: isToday(day) ? .bold : .regular))
                        .foregroundStyle(dayTextColor(day: day, hasCheckin: !entries.isEmpty))
                        .frame(width: 24, height: 20)
                        .background(
                            Circle()
                                .fill(isToday(day) ? Color.white.opacity(0.16) : Color.clear)
                        )
                    dots(for: entries)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(dayAccessibilityLabel(date: date, checkinCount: entries.count))
            } else {
                Color.clear.frame(height: 34)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// 打卡小点：一个打卡一个点，最多 3 个；颜色是那次燃烧的蜡烛配色。
    private func dots(for entries: [CandleSession]) -> some View {
        HStack(spacing: 2.5) {
            ForEach(entries.prefix(3), id: \.id) { session in
                Circle()
                    .fill(session.palette.swatch)
                    .frame(width: 5, height: 5)
            }
        }
        .frame(height: 6)
    }

    // MARK: - 状态

    private func isToday(_ day: Date) -> Bool {
        calendar.isDateInToday(day)
    }

    /// 有打卡的日子亮一些，今天更亮，没有记录的日子压暗。
    private func dayTextColor(day: Date, hasCheckin: Bool) -> Color {
        if isToday(day) { return .white }
        return hasCheckin ? .white.opacity(0.85) : .white.opacity(0.6)
    }

    private func dayAccessibilityLabel(date: Date, checkinCount: Int) -> String {
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        var label = "\(month)月\(day)日"
        if isToday(date) { label += "，今天" }
        if checkinCount > 0 { label += "，\(checkinCount) 次打卡" }
        return label
    }

    private func shiftMonth(_ offset: Int) {
        guard let next = calendar.date(byAdding: .month, value: offset, to: displayedMonth) else { return }
        // 不允许翻到未来
        displayedMonth = next > currentMonthStart ? currentMonthStart : next
    }

    /// 星期表头，固定中文（跟 App 的中文界面一致，不跟随系统语言）。
    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let offset = calendar.firstWeekday - 1
        guard symbols.count >= offset + 7 else { return symbols }
        return Array(symbols[offset..<(offset + 7)])
    }
}
