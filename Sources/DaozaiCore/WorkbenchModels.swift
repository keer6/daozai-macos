import Foundation

// MARK: - App Language & Lightweight Bilingual L10n

public enum AppLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case system
    case zhHans
    case en

    public var id: String { rawValue }

    public var resolvedIsEnglish: Bool {
        switch self {
        case .en:
            return true
        case .zhHans:
            return false
        case .system:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "zh"
            return !preferred.hasPrefix("zh")
        }
    }

    public func displayName(english: Bool) -> String {
        switch self {
        case .system: return english ? "Follow System" : "跟随系统"
        case .zhHans: return "简体中文"
        case .en: return "English"
        }
    }
}

public enum DaozaiL10n {
    /// Returns localized string given Chinese and English variants.
    public static func t(_ zh: String, _ en: String, language: AppLanguage) -> String {
        language.resolvedIsEnglish ? en : zh
    }

    public static func t(_ zh: String, _ en: String, english: Bool) -> String {
        english ? en : zh
    }
}

// MARK: - Resident Performance Metric

public enum ResidentPerfMetric: String, Codable, CaseIterable, Identifiable, Sendable {
    case cpu
    case memory
    case network
    case power

    public var id: String { rawValue }

    public func displayName(english: Bool = false) -> String {
        switch self {
        case .cpu: return english ? "CPU %" : "CPU 占用"
        case .memory: return english ? "Memory %" : "内存占用"
        case .network: return english ? "Net Speed" : "实时网速"
        case .power: return english ? "Power (W)" : "整机功耗"
        }
    }

    public func formatCollapsed(snapshot: PerformanceSnapshot, compact: Bool) -> String {
        switch self {
        case .cpu:
            let val = Int(round(snapshot.cpuUsage))
            return compact ? "\(val)%" : "CPU \(val)%"
        case .memory:
            let val = Int(round(snapshot.memoryPercent))
            return compact ? "M\(val)%" : "MEM \(val)%"
        case .network:
            let kb = snapshot.netDownKBs
            if kb >= 1024 {
                return String(format: "↓%.1fM", kb / 1024.0)
            }
            return String(format: "↓%.0fK", kb)
        case .power:
            if let watts = snapshot.systemPowerWatts {
                return String(format: "%.0fW", watts)
            }
            return "\(Int(round(snapshot.cpuUsage)))%"
        }
    }
}

// MARK: - Workbench: Quick Notes, Natural Command Parser & Daily Report

public struct QuickNoteItem: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var content: String
    public var updatedAt: Date
    public var pinned: Bool

    public init(id: UUID = UUID(), content: String, updatedAt: Date = Date(), pinned: Bool = false) {
        self.id = id
        self.content = content
        self.updatedAt = updatedAt
        self.pinned = pinned
    }
}

public enum QuickCommandAction: Equatable, Sendable {
    case addTodo(title: String, repeatRule: TodoRepeat)
    case addCalendarEvent(title: String, startDate: Date)
    case startTimer(minutes: Int, label: String)
    case switchSkin(IslandSkin)
    case toggleKeepAwake
    case toggleClickThrough
    case generateDailyReport
    case openSettings
}

public enum NaturalCommandParser {
    /// Parses a single Chinese or English quick-command line into an executable island action.
    public static func parse(_ raw: String, now: Date = Date(), calendar: Calendar = .current) -> QuickCommandAction? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lower = trimmed.lowercased()

        // 1. Direct built-in system commands
        if ["日报", "生成日报", "今日日报", "report", "daily report"].contains(lower) {
            return .generateDailyReport
        }
        if ["设置", "打开设置", "settings", "preferences"].contains(lower) {
            return .openSettings
        }
        if ["防休眠", "保持亮屏", "咖啡因", "caffeinate", "keep awake", "awake"].contains(lower) {
            return .toggleKeepAwake
        }
        if ["鼠标穿透", "穿透", "click through", "passthrough"].contains(lower) {
            return .toggleClickThrough
        }

        // 2. Skin switching ("切皮肤 落雪" / "skin snowfall" / "皮肤 奶油")
        if lower.hasPrefix("切皮肤") || lower.hasPrefix("皮肤") || lower.hasPrefix("skin ") {
            let arg = trimmed
                .replacingOccurrences(of: "切皮肤", with: "")
                .replacingOccurrences(of: "皮肤", with: "")
                .replacingOccurrences(of: "skin", with: "", options: .caseInsensitive)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let skin = matchSkin(arg) {
                return .switchSkin(skin)
            }
        }

        // 3. Countdown timer ("倒计时 5 分钟 泡茶", "计时 3m", "timer 10m pasta")
        if let timer = parseTimerCommand(trimmed) {
            return timer
        }

        // 4. Calendar event with explicit time ("明天 15:00 评审会", "今天14:30 站会", "16:00 1on1", "tomorrow 10:30 sync")
        if let event = parseCalendarCommand(trimmed, now: now, calendar: calendar) {
            return event
        }

        // 5. Repeating / plain Todo ("每天 背单词", "工作日 写周报", "每周 整理", "待办: ...")
        if lower.hasPrefix("每天 ") || lower.hasPrefix("daily ") {
            let title = stripFirstToken(trimmed)
            if !title.isEmpty { return .addTodo(title: title, repeatRule: .daily) }
        }
        if lower.hasPrefix("工作日 ") || lower.hasPrefix("weekdays ") {
            let title = stripFirstToken(trimmed)
            if !title.isEmpty { return .addTodo(title: title, repeatRule: .weekdays) }
        }
        if lower.hasPrefix("每周 ") || lower.hasPrefix("weekly ") {
            let title = stripFirstToken(trimmed)
            if !title.isEmpty { return .addTodo(title: title, repeatRule: .weekly) }
        }
        for prefix in ["待办 ", "待办:", "待办：", "todo ", "todo:"] {
            if lower.hasPrefix(prefix) {
                let title = String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
                if !title.isEmpty { return .addTodo(title: title, repeatRule: .none) }
            }
        }

        return .addTodo(title: trimmed, repeatRule: .none)
    }

    private static func matchSkin(_ raw: String) -> IslandSkin? {
        let low = raw.lowercased()
        if low.isEmpty { return nil }
        if low.contains("黑") || low.contains("classic") || low.contains("black") { return .classicBlack }
        if low.contains("奶") || low.contains("cream") { return .cream }
        if low.contains("浅") || low.contains("light") { return .frostedLight }
        if low.contains("深") || low.contains("dark") || low.contains("毛玻璃") { return .frostedDark }
        if low.contains("液") || low.contains("glass") { return .liquidGlass }
        if low.contains("云") || low.contains("cloud") { return .floatingCloud }
        if low.contains("雪") || low.contains("snow") { return .snowfall }
        if low.contains("雨") || low.contains("rain") { return .gentleRain }
        return nil
    }

    private static func parseTimerCommand(_ text: String) -> QuickCommandAction? {
        let pattern = #"^(?:倒计时|计时|timer)\s*(\d{1,3})\s*(?:分钟|分|min|mins|m)?(?:\s+(.*))?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)),
              let minRange = Range(match.range(at: 1), in: text),
              let mins = Int(text[minRange]),
              (1...240).contains(mins)
        else { return nil }

        var label = "\(mins) 分钟倒计时"
        if match.range(at: 2).location != NSNotFound,
           let labelRange = Range(match.range(at: 2), in: text) {
            let candidate = String(text[labelRange]).trimmingCharacters(in: .whitespaces)
            if !candidate.isEmpty { label = candidate }
        }
        return .startTimer(minutes: mins, label: label)
    }

    private static func parseCalendarCommand(_ text: String, now: Date, calendar: Calendar) -> QuickCommandAction? {
        let pattern = #"^(?:(今天|明天|后天|today|tomorrow)\s*)?(\d{1,2})[:：](\d{2})\s+(.+)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)),
              let hourRange = Range(match.range(at: 2), in: text),
              let minRange = Range(match.range(at: 3), in: text),
              let titleRange = Range(match.range(at: 4), in: text),
              let hour = Int(text[hourRange]),
              let minute = Int(text[minRange]),
              (0...23).contains(hour),
              (0...59).contains(minute)
        else { return nil }

        let title = String(text[titleRange]).trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return nil }

        var dayOffset = 0
        if match.range(at: 1).location != NSNotFound,
           let dayRange = Range(match.range(at: 1), in: text) {
            switch text[dayRange].lowercased() {
            case "明天", "tomorrow": dayOffset = 1
            case "后天": dayOffset = 2
            default: dayOffset = 0
            }
        }

        let targetDay = calendar.date(byAdding: .day, value: dayOffset, to: now) ?? now
        var comps = calendar.dateComponents([.year, .month, .day], from: targetDay)
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        guard let startDate = calendar.date(from: comps) else { return nil }
        return .addCalendarEvent(title: title, startDate: startDate)
    }

    private static func stripFirstToken(_ text: String) -> String {
        guard let spaceIdx = text.firstIndex(of: " ") else { return "" }
        return String(text[text.index(after: spaceIdx)...]).trimmingCharacters(in: .whitespaces)
    }
}

public enum DailyReportGenerator {
    public static func generateMarkdown(
        date: Date = Date(),
        todos: [TodoItem],
        todayEvents: [CalendarEventItem],
        pomodoroCount: Int,
        waterML: Int,
        waterGoalML: Int,
        english: Bool = false,
        calendar: Calendar = .current
    ) -> String {
        let df = DateFormatter()
        df.dateFormat = english ? "yyyy-MM-dd" : "yyyy年M月d日"
        let timeFmt = DateFormatter()
        timeFmt.dateFormat = "HH:mm"

        let doneTodos = todos.filter(\.completed)
        let pendingTodos = todos.filter { !$0.completed }
        let dayEvents = todayEvents
            .filter { calendar.isDate($0.startDate, inSameDayAs: date) }
            .sorted { $0.startDate < $1.startDate }

        var lines: [String] = []
        lines.append(english ? "## Daily Summary (\(df.string(from: date)))" : "## 今日工作日报（\(df.string(from: date))）")
        lines.append("")

        lines.append(english ? "### Completed Tasks (\(doneTodos.count))" : "### 已完成事项（\(doneTodos.count)）")
        if doneTodos.isEmpty {
            lines.append(english ? "- (None recorded yet)" : "- （暂无已勾选待办）")
        } else {
            for item in doneTodos {
                lines.append("- [x] \(item.title)")
            }
        }
        lines.append("")

        if !dayEvents.isEmpty {
            lines.append(english ? "### Meetings & Schedule (\(dayEvents.count))" : "### 今日日程与会议（\(dayEvents.count)）")
            for ev in dayEvents {
                let prefix = ev.isAllDay ? (english ? "All-day" : "全天") : timeFmt.string(from: ev.startDate)
                lines.append("- `\(prefix)` \(ev.title)")
            }
            lines.append("")
        }

        if !pendingTodos.isEmpty {
            lines.append(english ? "### Next Up (\(pendingTodos.count))" : "### 待跟进事项（\(pendingTodos.count)）")
            for item in pendingTodos.prefix(6) {
                lines.append("- [ ] \(item.title)")
            }
            lines.append("")
        }

        let waterPct = Int(round(Double(waterML) / Double(max(1, waterGoalML)) * 100.0))
        if english {
            lines.append("### Focus & Health")
            lines.append("- Pomodoro sessions: \(pomodoroCount)")
            lines.append("- Hydration: \(waterML) / \(waterGoalML) ml (\(waterPct)%)")
        } else {
            lines.append("### 专注与状态")
            lines.append("- 番茄专注：已完成 \(pomodoroCount) 轮")
            lines.append("- 今日饮水：\(waterML) / \(waterGoalML) ml（\(waterPct)%）")
        }

        return lines.joined(separator: "\n")
    }
}
