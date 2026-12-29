import Foundation
import CoreGraphics
import Testing
@testable import DaozaiCore

@Suite("v0.7.0 Productivity, Skins & Reliability Tests")
struct V070ProductivityTests {

    @Test("CalendarGridCalculator covers 6-week months completely without truncating 30/31")
    func calendarSixWeekMonthCoverage() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        cal.firstWeekday = 2

        // August 2026 starts on Saturday (6-week Monday-first grid: 5 leading + 31 days = 36 -> 42 cells)
        let aug2026 = cal.date(from: DateComponents(year: 2026, month: 8, day: 15))!
        let augCells = CalendarGridCalculator.monthGridDates(for: aug2026, calendar: cal)
        #expect(augCells.count == 42)
        let augDaysInMonth = augCells.filter { cal.component(.month, from: $0) == 8 }.map { cal.component(.day, from: $0) }
        #expect(augDaysInMonth.first == 1)
        #expect(augDaysInMonth.last == 31)
        #expect(augDaysInMonth.count == 31)

        // November 2026 starts on Sunday (6 leading + 30 days = 36 -> 42 cells)
        let nov2026 = cal.date(from: DateComponents(year: 2026, month: 11, day: 10))!
        let novCells = CalendarGridCalculator.monthGridDates(for: nov2026, calendar: cal)
        #expect(novCells.count == 42)
        let novDaysInMonth = novCells.filter { cal.component(.month, from: $0) == 11 }.map { cal.component(.day, from: $0) }
        #expect(novDaysInMonth.last == 30)

        // December 2026 starts on Tuesday (1 leading + 31 days = 32 -> 35 cells)
        let dec2026 = cal.date(from: DateComponents(year: 2026, month: 12, day: 1))!
        let decCells = CalendarGridCalculator.monthGridDates(for: dec2026, calendar: cal)
        #expect(decCells.count == 35)
    }

    @Test("MeetingLinkExtractor recognizes major video providers and rejects unsafe schemes")
    func meetingLinkExtraction() {
        let tencent = MeetingLinkExtractor.extract(
            notes: "周会链接：https://meeting.tencent.com/dm/abc123XYZ，准时参加！"
        )
        #expect(tencent?.providerName == "腾讯会议")
        #expect(tencent?.urlString == "https://meeting.tencent.com/dm/abc123XYZ")

        let feishu = MeetingLinkExtractor.extract(location: "https://vc.feishu.cn/j/987654321")
        #expect(feishu?.providerName == "飞书会议")

        let zoom = MeetingLinkExtractor.extract(url: "https://us06web.zoom.us/j/1234567890?pwd=abc")
        #expect(zoom?.providerName == "Zoom")

        let meet = MeetingLinkExtractor.extract(notes: "Join at https://meet.google.com/abc-defg-hij.")
        #expect(meet?.providerName == "Google Meet")
        #expect(meet?.urlString == "https://meet.google.com/abc-defg-hij")

        // Rejects unsafe schemes, plain HTTP, embedded credentials, and non-meeting URLs
        #expect(MeetingLinkExtractor.extract(url: "javascript:alert(1)") == nil)
        #expect(MeetingLinkExtractor.extract(url: "http://meeting.tencent.com/dm/123") == nil)
        #expect(MeetingLinkExtractor.extract(url: "https://user:pass@zoom.us/j/123") == nil)
        #expect(MeetingLinkExtractor.extract(url: "https://example.com/docs") == nil)
    }

    @Test("TextExtractionHelper cleans OCR/PDF text and produces deduplicated todo candidates")
    func textExtractionAndTodoCandidates() {
        let raw = """
        - 完成 v0.7.0 发布说明

        • 1. 测试落雪和细雨动态皮肤
        2. 校验 Homebrew Cask SHA256
        https://github.com/keer6/daozai-macos
        2026-12-29
        - 完成 v0.7.0 发布说明
        TODO: 同步推送 Git 标签
        """

        let cleaned = TextExtractionHelper.cleanText(raw)
        #expect(!cleaned.contains("\n\n\n"))

        let todos = TextExtractionHelper.extractTodoCandidates(from: raw, limit: 5)
        #expect(todos.count == 4)
        #expect(todos[0] == "完成 v0.7.0 发布说明")
        #expect(todos[1] == "测试落雪和细雨动态皮肤")
        #expect(todos[2] == "校验 Homebrew Cask SHA256")
        #expect(todos[3] == "同步推送 Git 标签")
    }

    @Test("BluetoothBatteryCache preserves last-known battery across transient nil reads and debounces reconnects")
    func bluetoothBatteryCacheAndDebounce() {
        var cache = BluetoothBatteryCache()
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)

        // Initial warm-up scan does not fire connect toasts
        let airpodsFresh = BluetoothDeviceInfo(
            id: "AA:BB:CC",
            name: "AirPods Pro",
            leftBattery: 85,
            rightBattery: 80,
            caseBattery: 65
        )
        let first = cache.merge(scanned: [airpodsFresh], now: t0)
        #expect(first.toastCandidates.isEmpty)
        #expect(first.devices.first?.isBatteryCached == false)
        #expect(first.devices.first?.caseBattery == 65)

        // Transient poll misses battery values -> cache preserves last-known reading cleanly
        let airpodsTransientNil = BluetoothDeviceInfo(id: "AA:BB:CC", name: "AirPods Pro")
        let second = cache.merge(scanned: [airpodsTransientNil], now: t0.addingTimeInterval(30))
        #expect(second.devices.first?.leftBattery == 85)
        #expect(second.devices.first?.rightBattery == 80)
        #expect(second.devices.first?.caseBattery == 65)
        #expect(second.devices.first?.isBatteryCached == true)

        // New device connects -> fires toast once
        let mouse = BluetoothDeviceInfo(id: "DD:EE:FF", name: "Magic Mouse", batteryPercent: 72)
        let third = cache.merge(scanned: [airpodsFresh, mouse], now: t0.addingTimeInterval(60))
        #expect(third.toastCandidates.map(\.id) == ["DD:EE:FF"])

        // Brief disconnect + immediate reconnect within 60s cooldown does NOT re-spam toast
        _ = cache.merge(scanned: [airpodsFresh], now: t0.addingTimeInterval(70))
        let fourth = cache.merge(scanned: [airpodsFresh, mouse], now: t0.addingTimeInterval(85))
        #expect(fourth.toastCandidates.isEmpty)

        // Reconnect after 60s cooldown fires toast again
        _ = cache.merge(scanned: [airpodsFresh], now: t0.addingTimeInterval(130))
        let fifth = cache.merge(scanned: [airpodsFresh, mouse], now: t0.addingTimeInterval(150))
        #expect(fifth.toastCandidates.map(\.id) == ["DD:EE:FF"])
    }

    @Test("SettingsSearchIndex matches Chinese, English, and multi-term queries across tabs")
    func settingsSearchIndex() {
        #expect(SettingsSearchIndex.search("oled").first?.tabID == "appearance")
        #expect(SettingsSearchIndex.search("验证码").contains(where: { $0.tabID == "mail" }))
        #expect(SettingsSearchIndex.search("落雪").first?.id == "skin")
        #expect(SettingsSearchIndex.search("鼠标穿透").first?.id == "clickThrough")
        #expect(SettingsSearchIndex.search("meeting quiet").first?.id == "hud")
        #expect(SettingsSearchIndex.search("   ").isEmpty)
    }

    @Test("v0.7.0 skins, AppSettings defaults/clamping, AIQuota decimals/staleness, Mail webmailURL, and ScreenFitScale")
    func v070ModelsAndGuards() throws {
        // 8 skins registered, dynamic atmospheric flag accurate
        #expect(IslandSkin.allCases.count == 8)
        #expect(IslandSkin.snowfall.isDynamicAtmospheric)
        #expect(IslandSkin.gentleRain.isDynamicAtmospheric)
        #expect(!IslandSkin.classicBlack.isDynamicAtmospheric)

        // AppSettings backward-compatible decoding + clamping for v0.7.0 fields
        let json = #"{"skin":"snowfall","clickThroughEnabled":true,"hoverPageDotsToSwitch":true,"aiQuotaDecimalPlaces":9,"externalToastDuration":99}"#
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        #expect(decoded.skin == .snowfall)
        #expect(decoded.clickThroughEnabled == true)
        #expect(decoded.hoverPageDotsToSwitch == true)
        #expect(decoded.autoQuietDuringMeetings == true)
        #expect(decoded.aiQuotaDecimalPlaces == 2)   // invalid 9 -> fallback 2
        #expect(decoded.externalToastDuration == 4.0) // invalid 99 -> fallback 4.0

        // AIQuotaBalance custom decimal places & snapshot staleness
        let bal = AIQuotaBalance(label: "余额", currencyOrUnit: "CNY", remaining: 1234.5678, scope: .account)
        #expect(bal.fullGroupedCurrencyText(1234.5678, decimalPlaces: 0) == "¥1,235")
        #expect(bal.fullGroupedCurrencyText(1234.5678, decimalPlaces: 2) == "¥1,234.57")
        #expect(bal.fullGroupedCurrencyText(1234.5678, decimalPlaces: 4) == "¥1,234.5678")

        let staleSnap = AIQuotaSnapshot(providerName: "DeepSeek", updatedAt: Date().addingTimeInterval(-3600))
        #expect(staleSnap.isStale(refreshMinutes: 5))
        let freshSnap = AIQuotaSnapshot(providerName: "DeepSeek", updatedAt: Date().addingTimeInterval(-60))
        #expect(!freshSnap.isStale(refreshMinutes: 5))

        // MailProvider webmail URLs
        #expect(MailProvider.qq.webmailURL == "https://mail.qq.com/")
        #expect(MailProvider.gmail.webmailURL == "https://mail.google.com/")
        #expect(MailProvider.custom.webmailURL == nil)

        // ScreenFitScaleCalculator prevents overflow on small displays
        let smallScreenScale = ScreenFitScaleCalculator.clampedScale(
            requestedScale: 1.4,
            canvasSize: CGSize(width: 620, height: 340),
            screenVisibleSize: CGSize(width: 800, height: 500)
        )
        #expect(smallScreenScale < 1.4)
        #expect(620 * smallScreenScale <= 800 - 48 + 0.01)

        // Minimal mode forgiving hover height vs standard zero-overhang
        let minimalRect = IslandHitGeometry.collapsedHoverExpandRect(
            canvasSize: CGSize(width: 620, height: 340),
            activeSize: CGSize(width: 68, height: 14),
            edgeOffset: 0,
            dockEdge: .top,
            hasHardwareNotch: false,
            hardwareNotchHeight: 0,
            isNotchForm: false,
            hasActiveToast: false,
            isMinimal: true
        )
        #expect(minimalRect.height >= 24)
        #expect(minimalRect.width >= 84)
    }
}
