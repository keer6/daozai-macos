import Foundation

public enum LunarCalendar {
    private static let chineseCalendar = Calendar(identifier: .chinese)

    private static let monthNames = [
        "正月", "二月", "三月", "四月", "五月", "六月",
        "七月", "八月", "九月", "十月", "冬月", "腊月"
    ]

    private static let dayNames = [
        "初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
        "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
        "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十"
    ]

    public struct Info: Equatable, Sendable {
        public let month: Int
        public let day: Int
        public let isLeapMonth: Bool
        public let monthName: String
        public let dayName: String
        public let festival: String?

        /// Short badge suitable for a calendar cell: festival > month name on 1st > day name.
        public var shortLabel: String {
            if let festival { return festival }
            if day == 1 { return (isLeapMonth ? "闰" : "") + monthName }
            return dayName
        }

        /// Full lunar date string e.g. "九月廿二".
        public var fullLabel: String {
            (isLeapMonth ? "闰" : "") + monthName + dayName
        }
    }

    public static func info(for date: Date) -> Info {
        let comps = chineseCalendar.dateComponents([.month, .day, .isLeapMonth], from: date)
        let month = max(1, min(12, comps.month ?? 1))
        let day = max(1, min(30, comps.day ?? 1))
        let isLeap = comps.isLeapMonth ?? false
        let monthName = monthNames[month - 1]
        let dayName = dayNames[day - 1]

        let festival: String?
        if !isLeap {
            switch (month, day) {
            case (1, 1): festival = "春节"
            case (1, 15): festival = "元宵"
            case (5, 5): festival = "端午"
            case (7, 7): festival = "七夕"
            case (8, 15): festival = "中秋"
            case (9, 9): festival = "重阳"
            case (12, 8): festival = "腊八"
            default:
                // Check Chinese New Year's Eve (tomorrow is 1/1)
                if let tomorrow = chineseCalendar.date(byAdding: .day, value: 1, to: date) {
                    let nextComps = chineseCalendar.dateComponents([.month, .day, .isLeapMonth], from: tomorrow)
                    if nextComps.month == 1, nextComps.day == 1, !(nextComps.isLeapMonth ?? false) {
                        festival = "除夕"
                    } else {
                        festival = nil
                    }
                } else {
                    festival = nil
                }
            }
        } else {
            festival = nil
        }

        return Info(
            month: month,
            day: day,
            isLeapMonth: isLeap,
            monthName: monthName,
            dayName: dayName,
            festival: festival
        )
    }
}
