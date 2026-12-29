import Foundation
import Testing
@testable import DaozaiCore

@Suite("v1.0.0 Flagship Workbench, Toolbox, ICS & Updater Tests")
struct V100FlagshipTests {

    @Test("NaturalCommandParser interprets Chinese & English commands accurately")
    func naturalCommandParser() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 10, minute: 0))!

        // Calendar events
        if case .addCalendarEvent(let title, let start) = NaturalCommandParser.parse("明天 15:30 产品评审会", now: now, calendar: cal) {
            #expect(title == "产品评审会")
            #expect(cal.component(.day, from: start) == 30)
            #expect(cal.component(.hour, from: start) == 15)
            #expect(cal.component(.minute, from: start) == 30)
        } else {
            Issue.record("Expected calendar event for Chinese tomorrow command")
        }

        if case .addCalendarEvent(let title, let start) = NaturalCommandParser.parse("tomorrow 09:00 Team Sync", now: now, calendar: cal) {
            #expect(title == "Team Sync")
            #expect(cal.component(.day, from: start) == 30)
            #expect(cal.component(.hour, from: start) == 9)
        } else {
            Issue.record("Expected calendar event for English tomorrow command")
        }

        // Countdown timers
        #expect(NaturalCommandParser.parse("倒计时 5 分钟 泡茶", now: now, calendar: cal) == .startTimer(minutes: 5, label: "泡茶"))
        #expect(NaturalCommandParser.parse("timer 3m coffee", now: now, calendar: cal) == .startTimer(minutes: 3, label: "coffee"))

        // Skin switching & system commands
        #expect(NaturalCommandParser.parse("切皮肤 落雪") == .switchSkin(.snowfall))
        #expect(NaturalCommandParser.parse("skin gentle rain") == .switchSkin(.gentleRain))
        #expect(NaturalCommandParser.parse("防休眠") == .toggleKeepAwake)
        #expect(NaturalCommandParser.parse("鼠标穿透") == .toggleClickThrough)
        #expect(NaturalCommandParser.parse("生成日报") == .generateDailyReport)
        #expect(NaturalCommandParser.parse("settings") == .openSettings)

        // Repeating & plain todos
        #expect(NaturalCommandParser.parse("每天 背单词") == .addTodo(title: "背单词", repeatRule: .daily))
        #expect(NaturalCommandParser.parse("工作日 写日报") == .addTodo(title: "写日报", repeatRule: .weekdays))
        #expect(NaturalCommandParser.parse("整理桌面文件") == .addTodo(title: "整理桌面文件", repeatRule: .none))
    }

    @Test("DailyReportGenerator renders structured Chinese and English Markdown reports")
    func dailyReportGenerator() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        let today = cal.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 14, minute: 0))!
        let todos = [
            TodoItem(title: "发布 v1.0.0 正式版", completed: true),
            TodoItem(title: "撰写发版公告", completed: false)
        ]
        let events = [
            CalendarEventItem(title: "架构评审", startDate: today, endDate: today.addingTimeInterval(3600))
        ]

        let zh = DailyReportGenerator.generateMarkdown(
            date: today, todos: todos, todayEvents: events,
            pomodoroCount: 4, waterML: 1500, waterGoalML: 2000, english: false, calendar: cal
        )
        #expect(zh.contains("今日工作日报"))
        #expect(zh.contains("- [x] 发布 v1.0.0 正式版"))
        #expect(zh.contains("架构评审"))
        #expect(zh.contains("已完成 4 轮"))
        #expect(zh.contains("75%"))

        let en = DailyReportGenerator.generateMarkdown(
            date: today, todos: todos, todayEvents: events,
            pomodoroCount: 4, waterML: 1500, waterGoalML: 2000, english: true, calendar: cal
        )
        #expect(en.contains("Daily Summary"))
        #expect(en.contains("Pomodoro sessions: 4"))
    }

    @Test("QuickTimerItem, WorldClockFormatter, and ColorFormatHelper format outputs accurately")
    func toolboxHelpers() {
        let shortTimer = QuickTimerItem(label: "泡茶", totalSeconds: 180, remainingSeconds: 90)
        #expect(shortTimer.formattedRemaining == "01:30")
        #expect(abs(shortTimer.progress - 0.5) < 0.001)

        let longTimer = QuickTimerItem(label: "炖汤", totalSeconds: 3665, remainingSeconds: 3665)
        #expect(longTimer.formattedRemaining == "1:01:05")

        let utcDate = Date(timeIntervalSince1970: 1_767_000_000) // fixed reference instant
        let shanghaiTZ = TimeZone(identifier: "Asia/Shanghai")!
        let tokyo = WorldClockCity(name: "东京", englishName: "Tokyo", timeZoneIdentifier: "Asia/Tokyo")
        let reading = WorldClockFormatter.reading(for: tokyo, at: utcDate, localTimeZone: shanghaiTZ, use24Hour: true, english: false)
        #expect(reading.hourOffsetLabel == "+1h")

        let red = ColorFormatHelper.format(red: 1.0, green: 0.0, blue: 0.0)
        #expect(red.hex == "#FF0000")
        #expect(red.rgb == "rgb(255, 0, 0)")
        #expect(red.hsl == "hsl(0, 100%, 50%)")

        let accent = ColorFormatHelper.format(red: 62.0/255.0, green: 172.0/255.0, blue: 248.0/255.0)
        #expect(accent.hex == "#3EACF8")
    }

    @Test("ICSParser unfolds RFC 5545 lines, parses UTC/all-day/TZID events, and extracts meeting links")
    func icsParserAndValidation() {
        let ics = """
        BEGIN:VCALENDAR\r
        VERSION:2.0\r
        BEGIN:VEVENT\r
        UID:evt-001\r
        SUMMARY:v1.0.0 正式发布\r
         评审会\\, 全体参加\r
        DTSTART;TZID=Asia/Shanghai:20261229T150000\r
        DTEND;TZID=Asia/Shanghai:20261229T160000\r
        DESCRIPTION:腾讯会议链接：https://meeting.tencent.com/dm/abc999\\n请提前 5 分钟入会\r
        END:VEVENT\r
        BEGIN:VEVENT\r
        UID:evt-002\r
        SUMMARY:元旦放假\r
        DTSTART;VALUE=DATE:20270101\r
        END:VEVENT\r
        END:VCALENDAR
        """

        let parsed = ICSParser.parse(ics, calendarName: "飞书订阅", colorHex: "#A288FF")
        #expect(parsed.count == 2)
        #expect(parsed[0].title == "v1.0.0 正式发布评审会, 全体参加")
        #expect(parsed[0].meetingProvider == "腾讯会议")
        #expect(parsed[0].meetingURL == "https://meeting.tencent.com/dm/abc999")
        #expect(!parsed[0].isAllDay)
        #expect(parsed[1].title == "元旦放假")
        #expect(parsed[1].isAllDay)

        #expect(ICSParser.validateSubscriptionURL("webcal://calendar.example.com/feed.ics")?.absoluteString == "https://calendar.example.com/feed.ics")
        #expect(ICSParser.validateSubscriptionURL("https://calendar.example.com/feed.ics") != nil)
        #expect(ICSParser.validateSubscriptionURL("http://insecure.example.com/feed.ics") == nil)
    }

    @Test("SHA256ChecksumParser verifies 64-hex digests and DaozaiBackupEnvelope strips Keychain slots")
    func checksumAndBackupSafety() {
        let validDigest = String(repeating: "a1", count: 32)
        let sums = """
        \(validDigest)  Daozai-v1.0.0-macos-universal.zip
        0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef  Daozai-v1.0.0-macos-universal.dmg
        """
        #expect(SHA256ChecksumParser.expectedDigest(forFileName: "Daozai-v1.0.0-macos-universal.zip", in: sums) == validDigest)
        #expect(SHA256ChecksumParser.expectedDigest(forFileName: "other.zip", in: sums) == nil)
        #expect(SHA256ChecksumParser.expectedDigest(forFileName: "bad.zip", in: "short  bad.zip") == nil)

        var settings = AppSettings()
        settings.qweatherKeySlot = "secret-slot-hex-1234"
        let backup = DaozaiBackupEnvelope(
            settings: settings,
            todos: [TodoItem(title: "Keep me")],
            quickNotes: [QuickNoteItem(content: "Note")],
            localCalendarEvents: []
        ).sanitizedForExport()
        #expect(backup.settings.qweatherKeySlot.isEmpty)
        #expect(backup.todos.count == 1)
        #expect(backup.quickNotes.count == 1)
    }

    @Test("AppSettings v1.0.0 migration adds Workbench & Toolbox once, preserves onboarding skip for upgrades, and formats ResidentPerfMetric")
    func appSettingsV10MigrationAndPerfMetrics() throws {
        // Fresh install defaults to onboarding not completed yet
        let fresh = AppSettings()
        #expect(fresh.hasCompletedOnboarding == false)
        #expect(IslandPage.allCases.count == 14)

        // Existing v0.7.0 config upgrading to v1.0.0 auto-skips onboarding & migrates .workbench + .toolbox
        let v07JSON = #"{"hasMigratedTimeIsland":true,"hasMigratedV06Pages":true,"enabledPages":["music","weather"]}"#
        let upgraded = try JSONDecoder().decode(AppSettings.self, from: Data(v07JSON.utf8))
        #expect(upgraded.hasCompletedOnboarding == true)
        #expect(upgraded.enabledPages.contains(.workbench))
        #expect(upgraded.enabledPages.contains(.toolbox))

        // Already-migrated v1.0.0 config where user turned off .toolbox stays off
        let optedOutJSON = #"{"hasMigratedTimeIsland":true,"hasMigratedV06Pages":true,"hasMigratedV10Pages":true,"enabledPages":["music","workbench"],"language":"en"}"#
        let optedOut = try JSONDecoder().decode(AppSettings.self, from: Data(optedOutJSON.utf8))
        #expect(!optedOut.enabledPages.contains(.toolbox))
        #expect(optedOut.language == .en)
        #expect(optedOut.language.resolvedIsEnglish == true)

        // ResidentPerfMetric formatting
        var snap = PerformanceSnapshot()
        snap.cpuUsage = 33
        snap.memoryPercent = 64
        snap.netDownKBs = 2048
        snap.systemPowerWatts = 14.2
        #expect(ResidentPerfMetric.cpu.formatCollapsed(snapshot: snap, compact: false) == "CPU 33%")
        #expect(ResidentPerfMetric.memory.formatCollapsed(snapshot: snap, compact: true) == "M64%")
        #expect(ResidentPerfMetric.network.formatCollapsed(snapshot: snap, compact: true) == "↓2.0M")
        #expect(ResidentPerfMetric.power.formatCollapsed(snapshot: snap, compact: true) == "14W")
    }
}
