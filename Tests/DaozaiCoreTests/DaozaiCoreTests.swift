import Foundation
import CoreGraphics
import Testing
@testable import DaozaiCore

@Suite("DaozaiCore Tests")
struct DaozaiCoreTests {

    @Test("Synced LRC parser handles offsets and multi-timestamp lines")
    func lrcParserSyncedAndMultiTimestamp() {
        let raw = """
        [ti:Demo Song]
        [offset:500]
        [00:05.00]第一句歌词
        [00:10.50][00:20.50]重复副歌
        [00:15.00]间奏之后
        """
        let parsed = LyricsParser.parseLRC(raw)
        #expect(parsed.isSynced)
        #expect(parsed.lines.count == 4)
        #expect(parsed.lines[0].text == "第一句歌词")
        #expect(abs(parsed.lines[0].time - 4.5) < 0.01)
        #expect(parsed.lines[1].text == "重复副歌")
        #expect(abs(parsed.lines[1].time - 10.0) < 0.01)
        #expect(parsed.lines[2].text == "间奏之后")
        #expect(parsed.lines[3].text == "重复副歌")
        #expect(abs(parsed.lines[3].time - 20.0) < 0.01)

        #expect(parsed.activeIndex(at: 2.0) == nil)
        #expect(parsed.activeIndex(at: 5.0) == 0)
        #expect(parsed.activeIndex(at: 11.0) == 1)
        #expect(parsed.activeIndex(at: 22.0) == 3)
    }

    @Test("Plain lyrics fallback works when timestamps are absent")
    func lrcParserPlainFallback() {
        let parsed = LyricsParser.parseLRC("第一行\n第二行")
        #expect(!parsed.isSynced)
        #expect(parsed.lines.count == 2)
        #expect(parsed.activeIndex(at: 5.0) == 0)
    }

    @Test("OTP detector extracts verification codes and ignores years")
    func otpDetectorExtractsCodes() {
        #expect(OTPDetector.extractCode(from: "【岛仔】您的验证码为 482913，5分钟内有效。") == "482913")
        #expect(OTPDetector.extractCode(from: "Your login verification code is 904122") == "904122")
        #expect(OTPDetector.extractCode(from: "639201") == "639201")
        #expect(OTPDetector.extractCode(from: "2026年 验证码：8841") == "8841")
        #expect(OTPDetector.extractCode(from: "今天天气不错，下午三点开会") == nil)
    }

    @Test("Repeating todos reset on scheduled next days")
    func todoRepeatResetOnNextDay() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        let day1 = cal.date(from: DateComponents(year: 2026, month: 12, day: 18))! // Friday
        let day2 = cal.date(from: DateComponents(year: 2026, month: 12, day: 19))! // Saturday
        let day3 = cal.date(from: DateComponents(year: 2026, month: 12, day: 21))! // Monday

        var dailyTodo = TodoItem(
            title: "每日打卡",
            completed: true,
            repeatRule: .daily,
            lastCompletedDayKey: TodoItem.dayKey(for: day1, calendar: cal)
        )
        dailyTodo.resetIfNeeded(for: day1, calendar: cal)
        #expect(dailyTodo.completed)
        dailyTodo.resetIfNeeded(for: day2, calendar: cal)
        #expect(!dailyTodo.completed)

        var weekdayTodo = TodoItem(
            title: "站会",
            completed: true,
            repeatRule: .weekdays,
            lastCompletedDayKey: TodoItem.dayKey(for: day1, calendar: cal)
        )
        weekdayTodo.resetIfNeeded(for: day2, calendar: cal) // Saturday stays completed
        #expect(weekdayTodo.completed)
        weekdayTodo.resetIfNeeded(for: day3, calendar: cal) // Monday resets
        #expect(!weekdayTodo.completed)
    }

    @Test("Water tracker drink, undo, and daily reset")
    func waterStateDrinkUndoAndReset() {
        var water = WaterState(dayKey: "2026-12-18")
        let today = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 18))!
        let tomorrow = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 19))!

        water.drink(ml: 250, now: today)
        water.drink(ml: 300, now: today)
        #expect(water.consumedML == 550)

        water.undoLast()
        #expect(water.consumedML == 250)

        water.resetIfNewDay(now: tomorrow)
        #expect(water.consumedML == 0)
        #expect(water.historyML.isEmpty)
    }

    @Test("Chinese Lunar Calendar detects Spring Festival")
    func lunarCalendarRecognizesSpringFestival() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        let cny = cal.date(from: DateComponents(year: 2026, month: 2, day: 17, hour: 12))!
        let info = LunarCalendar.info(for: cny)
        #expect(info.month == 1)
        #expect(info.day == 1)
        #expect(info.festival == "春节")
        #expect(info.shortLabel == "春节")
    }

    @Test("Pet engine clamps gaze and selects environment props properly")
    func petEngineGazeAndProps() {
        let gaze = PetEngine.pointerGaze(dx: 9000, dy: -3000)
        #expect(gaze.0 <= 4.5)
        #expect(gaze.1 >= -2.5)

        var pet = PetEngine()
        pet.updateEnvironment(lowBattery: false, cpuUsage: 20, hour: 14)
        pet.state = .awake
        #expect(pet.activeProp == nil)

        pet.updateEnvironment(lowBattery: false, cpuUsage: 90, hour: 14)
        #expect(pet.activeProp == .fan)

        pet.state = .sleeping
        pet.updateEnvironment(lowBattery: false, cpuUsage: 10, hour: 23)
        #expect(pet.activeProp == .blanket)

        pet.state = .worried
        pet.updateEnvironment(lowBattery: true, cpuUsage: 10, hour: 14)
        #expect(pet.activeProp == .battery)
    }

    @Test("Weather WMO code mapping")
    func weatherWMOCodeMapping() {
        #expect(WeatherConditionKind.from(wmoCode: 0, isDay: true) == .clearDay)
        #expect(WeatherConditionKind.from(wmoCode: 0, isDay: false) == .clearNight)
        #expect(WeatherConditionKind.describe(wmoCode: 61) == "小雨")
        #expect(WeatherConditionKind.describe(wmoCode: 95) == "雷阵雨")
    }

    @Test("Messenger Dock badge matching and unread count parsing")
    func messengerDockBadgeMatching() {
        #expect(MessengerKind.match(title: "微信") == .wechat)
        #expect(MessengerKind.match(title: "WeChat") == .wechat)
        #expect(MessengerKind.match(title: "QQ") == .qq)
        #expect(MessengerKind.match(title: "飞书") == .feishu)
        #expect(MessengerKind.match(title: "钉钉") == .dingtalk)
        #expect(MessengerKind.match(title: "Telegram") == .telegram)
        #expect(MessengerKind.match(title: "Finder") == nil)

        let badge = MessengerUnreadBadge(kind: .wechat, label: "12")
        #expect(badge.count == 12)
        let dotBadge = MessengerUnreadBadge(kind: .slack, label: "•")
        #expect(dotBadge.count == nil)
    }

    @Test("Liquid Glass skin is registered in IslandSkin")
    func liquidGlassSkinRegistered() {
        #expect(IslandSkin.allCases.contains(.liquidGlass))
        #expect(IslandSkin.liquidGlass.displayName == "液态玻璃")
    }

    @Test("Semantic version comparator handles v-prefix and multi-segment versions")
    func versionComparator() {
        #expect(VersionComparator.isNewer("v0.3.0", than: "0.2.0"))
        #expect(VersionComparator.isNewer("0.10.0", than: "0.2.9"))
        #expect(VersionComparator.isNewer("v1.0.0", than: "v0.9.9"))
        #expect(!VersionComparator.isNewer("v0.3.0", than: "0.3.0"))
        #expect(!VersionComparator.isNewer("v0.2.1", than: "0.3.0"))
    }

    @Test("AppSettings backward-compatible decoding preserves legacy values and populates v0.4 defaults")
    func appSettingsBackwardCompatibleDecoding() throws {
        let legacyJSON = #"{"skin":"cream","weatherCity":"上海","globalHotkeyEnabled":false}"#
        let data = try #require(legacyJSON.data(using: .utf8))
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        #expect(decoded.skin == .cream)
        #expect(decoded.weatherCity == "上海")
        #expect(decoded.globalHotkey == .disabled)
        #expect(decoded.uniformExpandedSize == true)
        #expect(decoded.brightnessHUDEnabled == true)
        #expect(decoded.bluetoothConnectToast == true)
        #expect(decoded.upcomingEventAlertMinutes == 5)
    }

    @Test("Process output parser extracts friendly app names and sorts by CPU or memory")
    func processOutputParser() {
        let sample = """
          101  42.5  512000 /Applications/Xcode.app/Contents/MacOS/Xcode
          202   4.0 2097152 /Applications/Google Chrome.app/Contents/MacOS/Google Chrome
          303  12.0  102400 /usr/libexec/logd
        """
        let byCPU = ProcessOutputParser.parsePSOutput(sample, sortByCPU: true, limit: 2)
        #expect(byCPU.count == 2)
        #expect(byCPU[0].name == "Xcode")
        #expect(byCPU[1].name == "logd")

        let byMem = ProcessOutputParser.parsePSOutput(sample, sortByCPU: false, limit: 2)
        #expect(byMem.count == 2)
        #expect(byMem[0].name == "Google Chrome")
        #expect(abs(byMem[0].memoryMB - 2048.0) < 0.1)
    }

    @Test("Image clipboard entry reports isImage and skips OTP extraction")
    func imageClipboardEntry() {
        let img = ClipboardEntry(text: "图片 1920×1080", imageFileName: "test.png", imageWidth: 1920, imageHeight: 1080)
        #expect(img.isImage)
        #expect(img.detectedCode == nil)
    }

    @Test("Input source classifier distinguishes Chinese, English, Japanese, and Korean")
    func inputSourceClassifier() {
        let zh = InputSourceClassifier.classify(sourceID: "com.apple.inputmethod.SCIM.ITABC", localizedName: "简体拼音")
        #expect(zh.shortBadge == "拼")

        let en = InputSourceClassifier.classify(sourceID: "com.apple.keylayout.ABC", localizedName: "ABC")
        #expect(en.shortBadge == "ABC")

        let jp = InputSourceClassifier.classify(sourceID: "com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese", localizedName: "日本語")
        #expect(jp.shortBadge == "あ")

        let kr = InputSourceClassifier.classify(sourceID: "com.apple.inputmethod.Korean.2SetKorean", localizedName: "한국어")
        #expect(kr.shortBadge == "한")
    }

    @Test("Solar arc calculator computes progress and daylight duration")
    func solarArcCalculator() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        let noon = cal.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 12, minute: 0))!
        let state = SolarArcCalculator.compute(sunrise: "06:00", sunset: "18:00", now: noon, calendar: cal)
        #expect(state.isDaytime)
        #expect(abs(state.progress - 0.5) < 0.01)
        #expect(state.daylightDurationText == "日照 12小时0分")

        let night = cal.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 21, minute: 0))!
        let nightState = SolarArcCalculator.compute(sunrise: "06:00", sunset: "18:00", now: night, calendar: cal)
        #expect(!nightState.isDaytime)
        #expect(nightState.progress == 1.0)
    }

    @Test("Legacy settings auto-migrate Time Island into pageOrder and enabledPages")
    func legacySettingsMigrateTimeIsland() throws {
        let legacyJSON = #"{"enabledPages":["music","weather"]}"#
        let data = try #require(legacyJSON.data(using: .utf8))
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        #expect(decoded.pageOrder.contains(.timeIsland))
        #expect(decoded.enabledPages.contains(.timeIsland))
        #expect(decoded.inputSourceHUDEnabled == true)
        #expect(decoded.bluetoothLowBatteryAlert == true)
    }

    @Test("Collapsed island hover zone has zero bottom overhang and protects notched lyrics/toasts")
    func islandHitGeometryAntiMisTrigger() {
        // Notched display with lyrics bar hanging below (height 68pt, hardware notch 38pt)
        let hoverRect = IslandHitGeometry.collapsedHoverExpandRect(
            canvasWidth: 620,
            activeSize: CGSize(width: 404, height: 68),
            topOffset: 0,
            hasHardwareNotch: true,
            hardwareNotchHeight: 38,
            isNotchForm: true,
            hasActiveToast: false
        )
        // Must NOT trigger below the 38pt notch/menu bar (where browser tabs live)
        #expect(!hoverRect.contains(CGPoint(x: 310, y: 42)))
        #expect(!hoverRect.contains(CGPoint(x: 310, y: 60)))
        // Must trigger cleanly inside the visible top island bar
        #expect(hoverRect.contains(CGPoint(x: 310, y: 20)))

        // Transient HUD toast must never trigger hover-expand
        let toastRect = IslandHitGeometry.collapsedHoverExpandRect(
            canvasWidth: 620,
            activeSize: CGSize(width: 310, height: 68),
            topOffset: 0,
            hasHardwareNotch: true,
            hardwareNotchHeight: 38,
            isNotchForm: true,
            hasActiveToast: true
        )
        #expect(toastRect.isNull)

        // Interactive click rect while collapsed has zero overhang below activeSize.height
        let clickRect = IslandHitGeometry.interactiveRect(
            canvasWidth: 620,
            activeSize: CGSize(width: 340, height: 38),
            topOffset: 0,
            isExpanded: false
        )
        #expect(!clickRect.contains(CGPoint(x: 310, y: 40)))
        #expect(clickRect.contains(CGPoint(x: 310, y: 20)))
    }
}
