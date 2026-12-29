import Foundation

// MARK: - daozai:// URL Scheme Router

public enum DaozaiURLRoute: Equatable, Sendable {
    case toast(IslandToast)
    case openPage(IslandPage)
    case startTimer(minutes: Int, label: String?)
    case runCommand(String)
    case toggleExpand
    case expand
    case collapse
    case toggleMinimal
    case toggleClickThrough
    case toggleKeepAwake
    case pickColor
    case openSettings
}

public enum DaozaiURLRouter {
    /// Parses a `daozai://` URL into a validated, safe in-app route.
    /// Rejects non-`daozai` schemes, non-HTTPS action URLs, and out-of-range numeric inputs.
    public static func parse(_ url: URL) -> DaozaiURLRoute? {
        guard url.scheme?.lowercased() == "daozai" else { return nil }
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let host = (comps?.host ?? "").lowercased()
        let pathSegments = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        let query = Dictionary(
            (comps?.queryItems ?? []).compactMap { item -> (String, String)? in
                guard let val = item.value else { return nil }
                return (item.name.lowercased(), val)
            },
            uniquingKeysWith: { first, _ in first }
        )

        switch host {
        case "toast", "notify":
            let rawTitle = (query["title"] ?? pathSegments.first ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawTitle.isEmpty else { return nil }
            let title = String(rawTitle.prefix(80))
            let detail = String((query["detail"] ?? query["body"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))
            let icon = sanitizeSFSymbol(query["icon"]) ?? "bell.badge.fill"
            let color = sanitizeHex(query["color"]) ?? "#3EACF8"
            let duration = min(15.0, max(1.2, Double(query["duration"] ?? "") ?? 4.0))
            let progress: Double? = Double(query["progress"] ?? "").map { min(1.0, max(0.0, $0)) }
            let actionCopy = query["copy"].map { String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(128)) }.flatMap { $0.isEmpty ? nil : $0 }
            let actionURL = sanitizeHTTPSURL(query["url"])
            let actionTitle: String? = {
                if let custom = query["action"], !custom.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return String(custom.trimmingCharacters(in: .whitespacesAndNewlines).prefix(16))
                }
                if actionURL != nil { return "打开" }
                if actionCopy != nil { return "复制" }
                return nil
            }()
            return .toast(IslandToast(
                icon: icon,
                title: title,
                detail: detail,
                progress: progress,
                accentHex: color,
                duration: duration,
                actionTitle: actionTitle,
                actionURL: actionURL,
                actionCopyText: actionCopy
            ))

        case "page", "open":
            let rawPage = (pathSegments.first ?? query["name"] ?? query["id"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard let page = matchPage(rawPage) else { return nil }
            return .openPage(page)

        case "timer", "countdown":
            let rawMin = query["m"] ?? query["min"] ?? query["minutes"] ?? pathSegments.first ?? ""
            guard let mins = Int(rawMin), (1...240).contains(mins) else { return nil }
            let label = (query["label"] ?? query["name"])?.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanLabel = (label?.isEmpty == false) ? String(label!.prefix(40)) : nil
            return .startTimer(minutes: mins, label: cleanLabel)

        case "cmd", "command":
            let rawCmd = (query["q"] ?? query["text"] ?? pathSegments.joined(separator: " ")).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawCmd.isEmpty else { return nil }
            return .runCommand(String(rawCmd.prefix(160)))

        case "toggle":
            return .toggleExpand
        case "expand", "show":
            return .expand
        case "collapse", "hide":
            return .collapse
        case "minimal":
            return .toggleMinimal
        case "passthrough", "clickthrough":
            return .toggleClickThrough
        case "awake", "caffeinate":
            return .toggleKeepAwake
        case "color", "pickcolor", "eyedropper":
            return .pickColor
        case "settings", "preferences":
            return .openSettings
        default:
            return nil
        }
    }

    private static func matchPage(_ raw: String) -> IslandPage? {
        let low = raw.lowercased()
        if let exact = IslandPage.allCases.first(where: { $0.rawValue.lowercased() == low }) {
            return exact
        }
        switch low {
        case "pomodoro": return .focus
        case "water": return .health
        case "clipboard": return .shelf
        case "todos": return .todo
        case "events": return .calendar
        case "time", "timeline": return .timeIsland
        case "perf", "stats": return .performance
        case "bluetooth", "bt": return .wireless
        case "quota", "ai": return .aiQuota
        case "inbox", "email": return .mail
        case "work", "notes": return .workbench
        case "tools", "clock": return .toolbox
        default: return nil
        }
    }

    private static func sanitizeSFSymbol(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 48,
              trimmed.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == ".") })
        else { return nil }
        return trimmed
    }

    private static func sanitizeHex(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard cleaned.count == 6, cleaned.allSatisfy(\.isHexDigit) else { return nil }
        return "#\(cleaned.uppercased())"
    }

    private static func sanitizeHTTPSURL(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let comps = URLComponents(string: trimmed),
              comps.scheme?.lowercased() == "https",
              comps.user == nil,
              comps.password == nil,
              let host = comps.host, !host.isEmpty
        else { return nil }
        return trimmed
    }
}

// MARK: - macOS Focus Mode (Do Not Disturb) Assertions Parser

public struct SystemFocusState: Equatable, Sendable {
    public let isActive: Bool
    public let modeIdentifier: String?
    public let displayName: String?

    public init(isActive: Bool, modeIdentifier: String? = nil, displayName: String? = nil) {
        self.isActive = isActive
        self.modeIdentifier = modeIdentifier
        self.displayName = displayName
    }

    public static let inactive = SystemFocusState(isActive: false)
}

public enum FocusModeAssertionParser {
    /// Parses macOS `~/Library/DoNotDisturb/DB/Assertions.json` without needing any special permissions.
    public static func parseAssertionsJSON(_ data: Data) -> SystemFocusState {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dataArray = root["data"] as? [[String: Any]]
        else {
            return .inactive
        }

        for entry in dataArray {
            guard let records = entry["storeAssertionRecords"] as? [[String: Any]], !records.isEmpty else {
                continue
            }
            for rec in records {
                let details = rec["assertionDetails"] as? [String: Any]
                let modeID = details?["assertionDetailsModeIdentifier"] as? String
                return SystemFocusState(
                    isActive: true,
                    modeIdentifier: modeID,
                    displayName: friendlyFocusName(for: modeID)
                )
            }
        }
        return .inactive
    }

    public static func friendlyFocusName(for modeIdentifier: String?) -> String {
        guard let id = modeIdentifier?.lowercased(), !id.isEmpty else {
            return "专注模式"
        }
        if id.contains("donotdisturb") || id.contains("default") { return "勿扰模式" }
        if id.contains("sleep") { return "睡眠专注" }
        if id.contains("work") { return "工作专注" }
        if id.contains("personal") { return "个人专注" }
        if id.contains("driving") { return "驾驶专注" }
        if id.contains("gaming") { return "游戏专注" }
        if id.contains("reading") { return "阅读专注" }
        if id.contains("mindfulness") { return "正念专注" }
        return "专注模式"
    }
}

// MARK: - Todo Reminder Formatting & Sorting

public enum TodoReminderHelper {
    public static func formatMinutes(_ minutes: Int) -> String {
        let clamped = max(0, min(23 * 60 + 59, minutes))
        return String(format: "%02d:%02d", clamped / 60, clamped % 60)
    }

    /// Sorts incomplete todos with scheduled reminder times chronologically first, followed by unscheduled incomplete, then completed.
    public static func sorted(_ todos: [TodoItem], byReminder: Bool) -> [TodoItem] {
        guard byReminder else { return todos }
        return todos.sorted { lhs, rhs in
            if lhs.completed != rhs.completed {
                return !lhs.completed
            }
            switch (lhs.reminderTimeMinutes, rhs.reminderTimeMinutes) {
            case let (l?, r?):
                if l != r { return l < r }
                return lhs.createdAt > rhs.createdAt
            case (.some, .none):
                return true
            case (.none, .some):
                return false
            case (.none, .none):
                return lhs.createdAt > rhs.createdAt
            }
        }
    }

    /// Checks whether a todo's scheduled reminder should fire at `now` (within the scheduled minute, once per day).
    public static func shouldFireReminder(
        for item: TodoItem,
        at now: Date,
        calendar: Calendar = .current
    ) -> Bool {
        guard !item.completed,
              let targetMinutes = item.reminderTimeMinutes
        else { return false }

        let todayKey = TodoItem.dayKey(for: now, calendar: calendar)
        guard item.lastRemindedDayKey != todayKey else { return false }

        let nowMinutes = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        return nowMinutes >= targetMinutes && nowMinutes <= targetMinutes + 2
    }
}

// MARK: - Opt-In AI Text Assist Planner (Explicit User Confirmation Only)

public enum AITextAssistMode: String, CaseIterable, Identifiable, Sendable {
    case translateToChinese
    case translateToEnglish
    case polish

    public var id: String { rawValue }

    public func displayName(english: Bool) -> String {
        switch self {
        case .translateToChinese: return english ? "Translate → ZH" : "译为中文"
        case .translateToEnglish: return english ? "Translate → EN" : "译为英文"
        case .polish: return english ? "Polish & Tighten" : "润色精简"
        }
    }

    public var systemPrompt: String {
        switch self {
        case .translateToChinese:
            return "You are a concise translator. Translate the user's text into natural Simplified Chinese. Return only the translation without extra commentary."
        case .translateToEnglish:
            return "You are a concise translator. Translate the user's text into clear, natural English. Return only the translation without extra commentary."
        case .polish:
            return "You are a concise editor. Polish and tighten the user's text in its original language for clarity and professionalism. Return only the revised text."
        }
    }
}

public struct AITextAssistEndpoint: Equatable, Sendable {
    public let accountID: String
    public let alias: String
    public let chatCompletionsURL: URL
    public let modelName: String
    public let keychainSlot: String

    public init(accountID: String, alias: String, chatCompletionsURL: URL, modelName: String, keychainSlot: String) {
        self.accountID = accountID
        self.alias = alias
        self.chatCompletionsURL = chatCompletionsURL
        self.modelName = modelName
        self.keychainSlot = keychainSlot
    }
}

public enum AITextAssistPlanner {
    /// Resolves the first enabled OpenAI-compatible API key account (DeepSeek or HTTPS Relay) for opt-in text assist.
    public static func resolveEndpoint(from accounts: [AIQuotaAccount]) -> AITextAssistEndpoint? {
        for acct in accounts where acct.enabled {
            guard let slot = acct.keychainSlot, !slot.isEmpty else { continue }
            switch acct.provider {
            case .deepseek:
                if let url = URL(string: "https://api.deepseek.com/chat/completions") {
                    return AITextAssistEndpoint(
                        accountID: acct.id,
                        alias: acct.alias,
                        chatCompletionsURL: url,
                        modelName: "deepseek-chat",
                        keychainSlot: slot
                    )
                }
            case .newApi, .oneApi, .sub2Api, .relayGeneral:
                if let base = try? AIQuotaURLValidator.validateRelayBaseURL(acct.source),
                   let url = URL(string: "\(base)/v1/chat/completions") {
                    return AITextAssistEndpoint(
                        accountID: acct.id,
                        alias: acct.alias,
                        chatCompletionsURL: url,
                        modelName: "gpt-4o-mini",
                        keychainSlot: slot
                    )
                }
            default:
                continue
            }
        }
        return nil
    }

    public static func buildRequestBody(text: String, mode: AITextAssistMode, model: String) throws -> Data {
        let clipped = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(3_000))
        let payload: [String: Any] = [
            "model": model,
            "temperature": 0.3,
            "max_tokens": 1024,
            "messages": [
                ["role": "system", "content": mode.systemPrompt],
                ["role": "user", "content": clipped]
            ]
        ]
        return try JSONSerialization.data(withJSONObject: payload)
    }

    public static func parseCompletionResponse(_ data: Data) -> String? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = root["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any],
              let content = message["content"] as? String
        else { return nil }
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
