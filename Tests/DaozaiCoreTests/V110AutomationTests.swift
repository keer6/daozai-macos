import Foundation
import Testing
@testable import DaozaiCore

@Suite("v1.1.0 Ecosystem, Focus, Reminder & AI Assist")
struct V110AutomationTests {

    // MARK: - daozai:// URL Scheme Router

    @Test("URL router parses toast with sanitized symbol, color, duration, HTTPS url, and copy text")
    func urlRouterToast() {
        let url = URL(string: "daozai://toast?title=Build%20Done&detail=0%20warnings&icon=checkmark.circle.fill&color=30d158&duration=6&progress=0.85&url=https://github.com/keer6/daozai-macos&copy=abc123")!
        guard case let .toast(toast)? = DaozaiURLRouter.parse(url) else {
            Issue.record("Expected .toast route")
            return
        }
        #expect(toast.title == "Build Done")
        #expect(toast.detail == "0 warnings")
        #expect(toast.icon == "checkmark.circle.fill")
        #expect(toast.accentHex == "#30D158")
        #expect(toast.duration == 6.0)
        #expect(toast.progress == 0.85)
        #expect(toast.actionURL == "https://github.com/keer6/daozai-macos")
        #expect(toast.actionCopyText == "abc123")
        #expect(toast.actionTitle == "打开")
    }

    @Test("URL router rejects non-daozai schemes, non-HTTPS action URLs, and invalid symbol names")
    func urlRouterSecurityValidation() {
        #expect(DaozaiURLRouter.parse(URL(string: "https://example.com/toast?title=Hi")!) == nil)
        #expect(DaozaiURLRouter.parse(URL(string: "daozai://toast?title=")!) == nil)
        #expect(DaozaiURLRouter.parse(URL(string: "daozai://timer?m=999")!) == nil)
        #expect(DaozaiURLRouter.parse(URL(string: "daozai://timer?m=0")!) == nil)

        let unsafeURL = URL(string: "daozai://toast?title=Check&icon=bad%20icon!&color=zzzzzz&url=javascript:alert(1)&duration=99")!
        guard case let .toast(toast)? = DaozaiURLRouter.parse(unsafeURL) else {
            Issue.record("Expected sanitized .toast route")
            return
        }
        #expect(toast.icon == "bell.badge.fill")
        #expect(toast.accentHex == "#3EACF8")
        #expect(toast.actionURL == nil)
        #expect(toast.duration == 15.0)
    }

    @Test("URL router resolves pages, aliases, timers, workbench commands, and quick toggles")
    func urlRouterRoutes() {
        #expect(DaozaiURLRouter.parse(URL(string: "daozai://page/workbench")!) == .openPage(.workbench))
        #expect(DaozaiURLRouter.parse(URL(string: "daozai://open/bt")!) == .openPage(.wireless))
        #expect(DaozaiURLRouter.parse(URL(string: "daozai://page/ai")!) == .openPage(.aiQuota))
        #expect(DaozaiURLRouter.parse(URL(string: "daozai://timer?m=15&label=Coffee")!) == .startTimer(minutes: 15, label: "Coffee"))
        #expect(DaozaiURLRouter.parse(URL(string: "daozai://cmd?q=focus%2025")!) == .runCommand("focus 25"))
        #expect(DaozaiURLRouter.parse(URL(string: "daozai://toggle")!) == .toggleExpand)
        #expect(DaozaiURLRouter.parse(URL(string: "daozai://expand")!) == .expand)
        #expect(DaozaiURLRouter.parse(URL(string: "daozai://collapse")!) == .collapse)
        #expect(DaozaiURLRouter.parse(URL(string: "daozai://minimal")!) == .toggleMinimal)
        #expect(DaozaiURLRouter.parse(URL(string: "daozai://passthrough")!) == .toggleClickThrough)
        #expect(DaozaiURLRouter.parse(URL(string: "daozai://awake")!) == .toggleKeepAwake)
        #expect(DaozaiURLRouter.parse(URL(string: "daozai://pickcolor")!) == .pickColor)
        #expect(DaozaiURLRouter.parse(URL(string: "daozai://settings")!) == .openSettings)
    }

    // MARK: - macOS Focus Mode Assertions Parser

    @Test("FocusModeAssertionParser detects active Do Not Disturb and Work Focus modes")
    func focusModeParserActive() {
        let dndJSON = """
        {
          "data": [
            {
              "storeAssertionRecords": [
                {
                  "assertionDetails": {
                    "assertionDetailsModeIdentifier": "com.apple.donotdisturb.mode.default"
                  }
                }
              ]
            }
          ]
        }
        """.data(using: .utf8)!
        let state = FocusModeAssertionParser.parseAssertionsJSON(dndJSON)
        #expect(state.isActive)
        #expect(state.displayName == "勿扰模式")

        let workJSON = """
        {
          "data": [
            {
              "storeAssertionRecords": [
                {
                  "assertionDetails": {
                    "assertionDetailsModeIdentifier": "com.apple.focus.work"
                  }
                }
              ]
            }
          ]
        }
        """.data(using: .utf8)!
        let workState = FocusModeAssertionParser.parseAssertionsJSON(workJSON)
        #expect(workState.isActive)
        #expect(workState.displayName == "工作专注")
    }

    @Test("FocusModeAssertionParser returns inactive for empty assertion arrays or malformed JSON")
    func focusModeParserInactive() {
        let emptyJSON = #"{"data":[{"storeAssertionRecords":[]}]}"#.data(using: .utf8)!
        #expect(!FocusModeAssertionParser.parseAssertionsJSON(emptyJSON).isActive)
        #expect(!FocusModeAssertionParser.parseAssertionsJSON(Data("not json".utf8)).isActive)
    }

    // MARK: - Todo Scheduled Reminders & Backward Compatibility

    @Test("TodoReminderHelper formats HH:mm, sorts chronologically, and fires once per day in window")
    func todoReminderSortingAndFiring() {
        #expect(TodoReminderHelper.formatMinutes(9 * 60 + 5) == "09:05")
        #expect(TodoReminderHelper.formatMinutes(23 * 60 + 59) == "23:59")

        let late = TodoItem(title: "Late", reminderTimeMinutes: 18 * 60)
        let early = TodoItem(title: "Early", reminderTimeMinutes: 9 * 60 + 30)
        let unscheduled = TodoItem(title: "No time")
        let done = TodoItem(title: "Done", completed: true, reminderTimeMinutes: 8 * 60)

        let sorted = TodoReminderHelper.sorted([done, unscheduled, late, early], byReminder: true)
        #expect(sorted.map(\.title) == ["Early", "Late", "No time", "Done"])

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let at930 = cal.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 9, minute: 30))!
        let at929 = cal.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 9, minute: 29))!
        #expect(TodoReminderHelper.shouldFireReminder(for: early, at: at930, calendar: cal))
        #expect(!TodoReminderHelper.shouldFireReminder(for: early, at: at929, calendar: cal))

        var alreadyReminded = early
        alreadyReminded.lastRemindedDayKey = TodoItem.dayKey(for: at930, calendar: cal)
        #expect(!TodoReminderHelper.shouldFireReminder(for: alreadyReminded, at: at930, calendar: cal))
    }

    @Test("Legacy TodoItem JSON without reminderTimeMinutes decodes cleanly")
    func legacyTodoDecoding() throws {
        let json = """
        {
          "id": "11111111-1111-1111-1111-111111111111",
          "title": "Legacy task",
          "completed": false,
          "repeatRule": "daily",
          "createdAt": 100000
        }
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(TodoItem.self, from: json)
        #expect(decoded.title == "Legacy task")
        #expect(decoded.reminderTimeMinutes == nil)
        #expect(decoded.lastRemindedDayKey == nil)
    }

    // MARK: - Opt-In AI Text Assist Planner

    @Test("AITextAssistPlanner resolves DeepSeek & HTTPS relay accounts and skips local CLIs")
    func aiTextAssistPlanner() throws {
        let cliAccount = AIQuotaAccount(id: "cli", provider: .codex, alias: "Codex", source: "~/.codex", keychainSlot: nil, enabled: true)
        let deepseek = AIQuotaAccount(id: "ds", provider: .deepseek, alias: "DeepSeek", source: "", keychainSlot: "slot-ds", enabled: true)
        let relay = AIQuotaAccount(id: "rel", provider: .newApi, alias: "MyRelay", source: "https://relay.example.com/", keychainSlot: "slot-rel", enabled: true)

        #expect(AITextAssistPlanner.resolveEndpoint(from: [cliAccount]) == nil)

        let dsEndpoint = AITextAssistPlanner.resolveEndpoint(from: [cliAccount, deepseek])
        #expect(dsEndpoint?.chatCompletionsURL.absoluteString == "https://api.deepseek.com/chat/completions")
        #expect(dsEndpoint?.modelName == "deepseek-chat")

        let relayEndpoint = AITextAssistPlanner.resolveEndpoint(from: [relay])
        #expect(relayEndpoint?.chatCompletionsURL.absoluteString == "https://relay.example.com/v1/chat/completions")

        let body = try AITextAssistPlanner.buildRequestBody(text: "Hello world", mode: .translateToChinese, model: "deepseek-chat")
        let parsedBody = try JSONSerialization.jsonObject(with: body) as? [String: Any]
        #expect(parsedBody?["model"] as? String == "deepseek-chat")

        let completionJSON = #"{"choices":[{"message":{"content":"你好，世界"}}]}"#.data(using: .utf8)!
        #expect(AITextAssistPlanner.parseCompletionResponse(completionJSON) == "你好，世界")
    }

    // MARK: - AppSettings v1.1.0 Backward-Compatible Decoding

    @Test("Legacy AppSettings JSON decodes with sensible v1.1.0 defaults")
    func legacyAppSettingsV110Defaults() throws {
        let legacyJSON = #"{"skin":"classicBlack","form":"notch"}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(AppSettings.self, from: legacyJSON)
        #expect(decoded.showCollapsedMiniArtwork == true)
        #expect(decoded.respectSystemFocusMode == true)
        #expect(decoded.sortTodosByReminder == false)
        #expect(decoded.secondaryHotkeysEnabled == false)
        #expect(decoded.pinnedShortcuts.isEmpty)

        // Verify v1.1.0 search entries exist in SettingsSearchIndex
        #expect(!SettingsSearchIndex.search("daozai://").isEmpty)
        #expect(!SettingsSearchIndex.search("专注模式").isEmpty)
        #expect(!SettingsSearchIndex.search("迷你封面").isEmpty)
    }
}
