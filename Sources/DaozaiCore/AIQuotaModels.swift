import Foundation
import CryptoKit

// MARK: - Provider & Account Models

public enum AIQuotaProvider: String, Codable, CaseIterable, Identifiable, Sendable {
    case codex
    case claudeCode
    case kimi
    case kiro
    case deepseek
    case openCodeGo
    case minimax
    case glm
    case newApi
    case oneApi
    case sub2Api
    case relayGeneral

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .codex: return "Codex"
        case .claudeCode: return "Claude Code"
        case .kimi: return "Kimi"
        case .kiro: return "Kiro"
        case .deepseek: return "DeepSeek"
        case .openCodeGo: return "OpenCode Go"
        case .minimax: return "MiniMax"
        case .glm: return "GLM"
        case .newApi: return "New API"
        case .oneApi: return "One API"
        case .sub2Api: return "Sub2API"
        case .relayGeneral: return "通用余额"
        }
    }

    public var isLocalCLIProvider: Bool {
        switch self {
        case .codex, .claudeCode, .kimi, .kiro:
            return true
        default:
            return false
        }
    }

    public var isRelayProvider: Bool {
        switch self {
        case .newApi, .oneApi, .sub2Api, .relayGeneral:
            return true
        default:
            return false
        }
    }

    public var isAPIKeyProvider: Bool {
        switch self {
        case .deepseek, .openCodeGo, .minimax, .glm, .newApi, .oneApi, .sub2Api, .relayGeneral:
            return true
        case .codex, .claudeCode, .kimi, .kiro:
            return false
        }
    }

    public var supportsRegion: Bool {
        self == .minimax || self == .glm
    }
}

public struct AIQuotaAccount: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var provider: AIQuotaProvider
    public var alias: String
    /// `"cn"` / `"global"`, HTTPS base URL, or local file path.
    public var source: String
    /// Opaque Keychain slot or local identity hash; never stores a secret.
    public var keychainSlot: String?
    /// Optional numeric user ID for NewAPI User-Token mode.
    public var userID: String?
    public var enabled: Bool
    public var pinned: Bool

    public init(
        id: String,
        provider: AIQuotaProvider,
        alias: String,
        source: String,
        keychainSlot: String? = nil,
        userID: String? = nil,
        enabled: Bool = true,
        pinned: Bool = false
    ) {
        self.id = id
        self.provider = provider
        self.alias = alias
        self.source = source
        self.keychainSlot = keychainSlot
        self.userID = userID
        self.enabled = enabled
        self.pinned = pinned
    }
}

public struct AIQuotaStoreConfig: Codable, Equatable, Sendable {
    public var selectedAccountID: String = ""
    public var accounts: [AIQuotaAccount] = []

    public init(selectedAccountID: String = "", accounts: [AIQuotaAccount] = []) {
        self.selectedAccountID = selectedAccountID
        self.accounts = accounts
    }
}

// MARK: - Snapshot Models

public struct AIQuotaWindow: Codable, Equatable, Sendable {
    public var label: String
    public var periodSeconds: Int?
    public var remainingPercent: Double
    public var resetAt: Date?
    public var amountRemaining: Double?
    public var amountLimit: Double?
    public var unit: String?

    public init(
        label: String,
        periodSeconds: Int? = nil,
        remainingPercent: Double,
        resetAt: Date? = nil,
        amountRemaining: Double? = nil,
        amountLimit: Double? = nil,
        unit: String? = nil
    ) {
        self.label = label
        self.periodSeconds = periodSeconds
        self.remainingPercent = remainingPercent
        self.resetAt = resetAt
        self.amountRemaining = amountRemaining
        self.amountLimit = amountLimit
        self.unit = unit
    }

    public var shortAmountText: String? {
        guard let amountRemaining else { return nil }
        if amountRemaining >= 100 {
            return String(format: "%.0f", amountRemaining)
        }
        return Self.formatCreditNumber(amountRemaining)
    }

    public var fullAmountText: String? {
        guard let amountRemaining, let amountLimit else { return nil }
        return "\(Self.formatCreditNumber(amountRemaining)) / \(Self.formatCreditNumber(amountLimit))"
    }

    public var valueText: String {
        if let fullAmountText {
            return fullAmountText
        }
        if remainingPercent > 0 && remainingPercent < 1 {
            return "<1%"
        }
        return String(format: "%.0f%%", remainingPercent)
    }

    public var summaryText: String {
        "\(label)剩余 \(valueText)"
    }

    private static func formatCreditNumber(_ v: Double) -> String {
        let digits = v < 1.0 ? 2 : 1
        let factor = pow(10.0, Double(digits))
        let rounded = (v * factor).rounded() / factor
        if rounded >= 1000.0 || rounded.truncatingRemainder(dividingBy: 1.0) == 0 {
            return String(format: "%.0f", rounded)
        }
        return String(format: "%.\(digits)f", rounded)
    }
}

public enum AIQuotaBalanceScope: String, Codable, Equatable, Sendable {
    case account
    case subscription
    case key
    case reported
    case billing
    case unknown
}

public struct AIQuotaBalance: Codable, Equatable, Sendable {
    public var label: String
    public var currencyOrUnit: String
    public var remaining: Double?
    public var used: Double?
    public var limit: Double?
    public var unlimited: Bool
    public var scope: AIQuotaBalanceScope

    public init(
        label: String,
        currencyOrUnit: String,
        remaining: Double? = nil,
        used: Double? = nil,
        limit: Double? = nil,
        unlimited: Bool = false,
        scope: AIQuotaBalanceScope = .account
    ) {
        self.label = label
        self.currencyOrUnit = currencyOrUnit
        self.remaining = remaining
        self.used = used
        self.limit = limit
        self.unlimited = unlimited
        self.scope = scope
    }

    public var currencySymbol: String {
        switch currencyOrUnit.uppercased() {
        case "CNY": return "¥"
        case "USD": return "$"
        default: return ""
        }
    }

    public var isPercentLimit: Bool {
        scope == .subscription || scope == .billing
    }

    public var isDisplayable: Bool {
        guard !unlimited, let remaining, remaining.isFinite else { return false }
        switch scope {
        case .account, .reported:
            return true
        case .subscription, .billing:
            return limit.map { $0.isFinite && $0 > 0 } ?? false
        case .key, .unknown:
            return false
        }
    }

    /// DeepSeek-style compact currency formatting (`¥28.6`, `¥1.28k`, `¥1.28万`, `¥1亿`) or unit-based formatting.
    public var compactCurrencyText: String {
        guard let remaining else { return "余额暂不可查询" }
        let sym = currencySymbol
        if sym.isEmpty {
            return remainingText
        }
        let mag = abs(remaining)
        let (value, suffix): (Double, String)
        if mag >= 100_000_000 {
            (value, suffix) = (remaining / 100_000_000.0, "亿")
        } else if mag >= 10_000 {
            (value, suffix) = (remaining / 10_000.0, "万")
        } else if mag >= 1000 {
            (value, suffix) = (remaining / 1000.0, "k")
        } else {
            (value, suffix) = (remaining, "")
        }

        let digits: Int
        if suffix.isEmpty {
            digits = mag < 100 ? 1 : 0
        } else {
            digits = abs(value) < 10 ? 2 : 1
        }
        let factor = pow(10.0, Double(digits))
        let truncated = (value * factor).rounded(.towardZero) / factor
        var text = String(format: "%.\(digits)f", truncated)
        if text.contains(".") {
            while text.last == "0" { text.removeLast() }
            if text.last == "." { text.removeLast() }
        }
        return "\(sym)\(text)\(suffix)"
    }

    public func fullGroupedCurrencyText(_ value: Double, decimalPlaces: Int = 2) -> String {
        let clampedDecimals = max(0, min(4, decimalPlaces))
        let sym = currencySymbol
        let sign = value < 0 ? "-" : ""
        let raw = String(format: "%.\(clampedDecimals)f", abs(value))
        let parts = raw.split(separator: ".", maxSplits: 1).map(String.init)
        let whole = parts.first ?? "0"
        var grouped = ""
        for (i, ch) in whole.enumerated() {
            if i > 0 && (whole.count - i) % 3 == 0 {
                grouped.append(",")
            }
            grouped.append(ch)
        }
        if clampedDecimals == 0 {
            return "\(sym)\(sign)\(grouped)"
        }
        let decimal = parts.count > 1 ? parts[1] : String(repeating: "0", count: clampedDecimals)
        return "\(sym)\(sign)\(grouped).\(decimal)"
    }

    public var remainingText: String {
        guard isDisplayable, let remaining else {
            return "额度暂不可查询"
        }
        if isPercentLimit, let limit, limit > 0 {
            let pct = min(100.0, max(0.0, (remaining / limit) * 100.0))
            return String(format: "%.0f%%", pct)
        }
        return "\(Self.formatPlainNumber(remaining)) \(currencyOrUnit)"
    }

    public var compactRelayText: String {
        guard isDisplayable else {
            return scope == .subscription ? "额度暂不可查询" : "余额暂不可查询"
        }
        if isPercentLimit {
            return "\(label)剩余 \(remainingText)"
        }
        return remainingText
    }

    public static func formatPlainNumber(_ n: Double) -> String {
        if abs(n) >= 1e12 || (n != 0 && abs(n) < 0.0001) {
            return String(format: "%.3e", n)
        }
        var raw = String(format: "%.4f", n)
        if raw.contains(".") {
            while raw.last == "0" { raw.removeLast() }
            if raw.last == "." { raw.removeLast() }
        }
        return raw
    }
}

public struct AIQuotaSnapshot: Codable, Equatable, Sendable {
    public var providerName: String
    public var planTitle: String
    public var windows: [AIQuotaWindow]
    public var extraWindows: [AIQuotaWindow]
    public var balances: [AIQuotaBalance]
    public var expiresAt: Date?
    public var updatedAt: Date
    public var isAvailable: Bool?
    public var kiroOwnerHash: String?

    public init(
        providerName: String,
        planTitle: String = "",
        windows: [AIQuotaWindow] = [],
        extraWindows: [AIQuotaWindow] = [],
        balances: [AIQuotaBalance] = [],
        expiresAt: Date? = nil,
        updatedAt: Date = Date(),
        isAvailable: Bool? = nil,
        kiroOwnerHash: String? = nil
    ) {
        self.providerName = providerName
        self.planTitle = planTitle
        self.windows = windows
        self.extraWindows = extraWindows
        self.balances = balances
        self.expiresAt = expiresAt
        self.updatedAt = updatedAt
        self.isAvailable = isAvailable
        self.kiroOwnerHash = kiroOwnerHash
    }

    public func isStale(refreshMinutes: Int, now: Date = Date()) -> Bool {
        let threshold = TimeInterval(max(15, refreshMinutes * 3) * 60)
        return now.timeIntervalSince(updatedAt) > threshold
    }

    public func rings(maxCount: Int = 2) -> [AIQuotaWindow] {
        let sorted = windows.sorted { lhs, rhs in
            (lhs.periodSeconds ?? Int.max) < (rhs.periodSeconds ?? Int.max)
        }
        return Array(sorted.prefix(maxCount))
    }

    public func primaryBalance() -> AIQuotaBalance? {
        if let cny = balances.first(where: { $0.currencyOrUnit == "CNY" && $0.isDisplayable }) {
            return cny
        }
        if let acct = balances.first(where: { $0.scope == .account && $0.isDisplayable }) {
            return acct
        }
        return balances.filter(\.isDisplayable).min { ($0.remaining ?? .infinity) < ($1.remaining ?? .infinity) }
    }

    public func compactSummary() -> String? {
        if let ring = rings(maxCount: 1).first {
            if let short = ring.shortAmountText {
                return short
            }
            return ring.remainingPercent > 0 && ring.remainingPercent < 1
                ? "<1%"
                : String(format: "%.0f%%", ring.remainingPercent)
        }
        if let balance = primaryBalance() {
            if balance.currencyOrUnit == "CNY" || balance.currencyOrUnit == "USD" {
                return balance.compactCurrencyText
            }
            return balance.compactRelayText
        }
        return nil
    }
}

// MARK: - Sanitized Errors

public struct AIQuotaError: Error, LocalizedError, Equatable, Sendable {
    public let message: String
    public let retryAfterSeconds: Int
    public let isUnsupportedEndpoint: Bool

    public init(_ message: String, retryAfterSeconds: Int = 30, isUnsupportedEndpoint: Bool = false) {
        self.message = message
        self.retryAfterSeconds = retryAfterSeconds
        self.isUnsupportedEndpoint = isUnsupportedEndpoint
    }

    public var errorDescription: String? { message }
}

// MARK: - URL, Key & Region Validation

public enum AIQuotaURLValidator {
    /// Validates HTTPS-only relay site URLs, rejecting userinfo/query/fragment/backslash/whitespace while preserving tenant path prefixes verbatim.
    public static func validateRelayBaseURL(_ raw: String) throws -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.contains("\\"),
              !trimmed.unicodeScalars.contains(where: { CharacterSet.whitespacesAndNewlines.contains($0) || CharacterSet.controlCharacters.contains($0) })
        else {
            throw AIQuotaError("请输入有效的站点地址", retryAfterSeconds: 0)
        }
        guard let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              let host = components.host,
              !host.isEmpty
        else {
            throw AIQuotaError("请输入完整的站点地址", retryAfterSeconds: 0)
        }
        guard scheme == "https" else {
            throw AIQuotaError("站点地址必须使用 HTTPS", retryAfterSeconds: 0)
        }
        guard components.user == nil,
              components.password == nil,
              components.query == nil,
              components.percentEncodedQuery == nil,
              components.fragment == nil
        else {
            throw AIQuotaError("站点地址需要有效主机，且不能包含账号、查询参数或片段", retryAfterSeconds: 0)
        }
        var result = components.string ?? trimmed
        while result.hasSuffix("/") {
            result.removeLast()
        }
        return result
    }

    public static func validateAPIKey(_ raw: String) throws -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed.count <= 8192,
              !trimmed.unicodeScalars.contains(where: { CharacterSet.whitespacesAndNewlines.contains($0) || CharacterSet.controlCharacters.contains($0) })
        else {
            throw AIQuotaError("请输入有效的 API Key", retryAfterSeconds: 0)
        }
        return trimmed
    }

    public static func validateRegion(_ raw: String) throws -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch trimmed {
        case "", "cn":
            return "cn"
        case "global":
            return "global"
        default:
            throw AIQuotaError("请选择中国区或国际区，密钥不会自动跨区重试", retryAfterSeconds: 0)
        }
    }

    public static func validateUnit(_ raw: String) throws -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed.count <= 16,
              !trimmed.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
        else {
            throw AIQuotaError("站点返回了无效的额度单位", retryAfterSeconds: 60)
        }
        return trimmed
    }

    public static func relayEndpointURL(baseURL: String, path: String) -> String {
        var effectiveBase = baseURL
        if path == "/v1/usage", effectiveBase.hasSuffix("/v1") {
            effectiveBase.removeLast(3)
        }
        return effectiveBase + path
    }
}

// MARK: - Local CLI Credentials Models

public struct CodexAuthCredentials: Equatable, Sendable {
    public let accessToken: String
    public let accountID: String?
}

public struct KimiAuthCredentials: Equatable, Sendable {
    public let accessToken: String
}

public struct KiroLoginCredentials: Equatable, Sendable {
    public let accessToken: String
    public let profileARN: String?
    public let region: String
    public var endpointURL: String {
        switch region {
        case "eu-central-1": return "https://q.eu-central-1.amazonaws.com/"
        default: return "https://codewhisperer.us-east-1.amazonaws.com/"
        }
    }
}

// MARK: - JSON Helpers & Parsers

public enum AIQuotaParser {
    // MARK: Sanitized HTTP Errors

    public static func httpStatusError(
        status: Int,
        provider: AIQuotaProvider,
        retryAfterHeader: String? = nil,
        responseData: Data? = nil
    ) -> AIQuotaError {
        if provider == .glm {
            return glmHTTPError(status: status, data: responseData)
        }
        if provider == .kiro {
            switch status {
            case 401, 403:
                return AIQuotaError("Kiro 登录已过期，请打开 Kiro 重新登录后刷新额度", retryAfterSeconds: 0)
            case 429:
                let parsed = retryAfterHeader.flatMap { Int($0.trimmingCharacters(in: .whitespaces)) } ?? 180
                return AIQuotaError("Kiro 请求过于频繁，稍后自动重试", retryAfterSeconds: min(3600, max(30, parsed)))
            default:
                return AIQuotaError("Kiro 额度服务返回 \(status)", retryAfterSeconds: 60)
            }
        }
        if provider.isRelayProvider {
            switch status {
            case 401: return AIQuotaError("站点认证失败（401），请核对 API Key", retryAfterSeconds: 0)
            case 403: return AIQuotaError("站点拒绝额度查询（403），请检查权限", retryAfterSeconds: 60)
            case 404, 405: return AIQuotaError("站点没有该额度接口（\(status)），请核对类型、地址和版本", retryAfterSeconds: 60, isUnsupportedEndpoint: true)
            case 429: return AIQuotaError("站点请求过于频繁，请稍后重试", retryAfterSeconds: 180)
            case 300...399: return AIQuotaError("站点要求重定向；为保护 API Key 已停止，请填写最终 HTTPS 地址", retryAfterSeconds: 0)
            default: return AIQuotaError("站点额度服务暂不可用（\(status)）", retryAfterSeconds: 30)
            }
        }
        switch status {
        case 401:
            return AIQuotaError("本次认证失败（401），请检查密钥或登录后重试", retryAfterSeconds: 0)
        case 403:
            return AIQuotaError("查询被拒绝（403），请检查网络或权限", retryAfterSeconds: 60)
        case 429:
            return AIQuotaError("请求过于频繁，稍后自动重试", retryAfterSeconds: 180)
        case 300...399:
            return AIQuotaError("服务发生重定向，已停止以保护密钥；请检查地区", retryAfterSeconds: 0)
        default:
            return AIQuotaError("额度服务暂不可用（\(status)），请稍后重试", retryAfterSeconds: 30)
        }
    }

    // MARK: DeepSeek

    public static func parseDeepSeek(data: Data, now: Date = Date()) throws -> AIQuotaSnapshot {
        let root = try decodeJSONObject(data, invalidMessage: "余额响应无效")
        guard let available = jsonBool(root["is_available"]) else {
            throw AIQuotaError("余额响应缺少账户状态", retryAfterSeconds: 30)
        }
        guard let rows = root["balance_infos"] as? [[String: Any]], !rows.isEmpty else {
            throw AIQuotaError("服务未返回余额", retryAfterSeconds: 30)
        }

        var balances: [AIQuotaBalance] = []
        var seenCurrencies = Set<String>()
        for row in rows {
            guard let currency = jsonString(row["currency"]), currency == "CNY" || currency == "USD" else {
                throw AIQuotaError("暂不支持该余额币种", retryAfterSeconds: 30)
            }
            guard seenCurrencies.insert(currency).inserted else {
                throw AIQuotaError("余额币种重复", retryAfterSeconds: 30)
            }
            guard let total = jsonStringNumber(row["total_balance"]),
                  let granted = jsonStringNumber(row["granted_balance"]),
                  let toppedUp = jsonStringNumber(row["topped_up_balance"])
            else {
                throw AIQuotaError("余额字段无效，请稍后刷新", retryAfterSeconds: 30)
            }
            let usedOrDiff = max(0, (granted + toppedUp) - total)
            balances.append(AIQuotaBalance(
                label: "账户余额",
                currencyOrUnit: currency,
                remaining: total,
                used: usedOrDiff > 0 ? usedOrDiff : nil,
                limit: nil,
                unlimited: false,
                scope: .account
            ))
        }

        return AIQuotaSnapshot(
            providerName: AIQuotaProvider.deepseek.displayName,
            planTitle: available ? "可用余额" : "余额不足",
            windows: [],
            extraWindows: [],
            balances: balances,
            expiresAt: nil,
            updatedAt: now,
            isAvailable: available
        )
    }

    // MARK: GLM Coding Plan

    public static func glmHTTPError(status: Int, data: Data?) -> AIQuotaError {
        let obj = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        return glmBusinessError(obj ?? [:], httpStatus: status)
    }

    public static func parseGLM(data: Data, httpStatus: Int = 200, now: Date = Date()) throws -> AIQuotaSnapshot {
        if !(200..<300).contains(httpStatus) {
            throw glmHTTPError(status: httpStatus, data: data)
        }
        let root = try decodeJSONObject(data, invalidMessage: "GLM 额度响应不是有效 JSON")
        let hasErrorObj = root["error"] != nil && !(root["error"] is NSNull)
        let successFalse = jsonBool(root["success"]) == false
        let rawCode = jsonNonNegativeNumber(root["code"])
        let codeFailed = root["code"] != nil && !(root["code"] is NSNull) && rawCode != 200 && rawCode != 0
        if hasErrorObj || successFalse || codeFailed {
            throw glmBusinessError(root, httpStatus: nil)
        }

        let payload = (root["data"] as? [String: Any]) ?? root
        guard let rows = payload["limits"] as? [[String: Any]] else {
            throw AIQuotaError("GLM 额度响应缺少限制列表", retryAfterSeconds: 30)
        }
        guard rows.count <= 16 else {
            throw AIQuotaError("GLM 返回过多额度窗口，请检查响应版本", retryAfterSeconds: 30)
        }

        var windows: [AIQuotaWindow] = []
        var extraWindows: [AIQuotaWindow] = []

        for row in rows {
            guard let usedPct = jsonNonNegativeNumber(row["percentage"]), usedPct <= 100.0 else {
                continue
            }
            let unitMultiplier: Int?
            switch jsonInt(row["unit"]) {
            case 1: unitMultiplier = 86_400
            case 3: unitMultiplier = 3_600
            case 5: unitMultiplier = 60
            case 6: unitMultiplier = 604_800
            default: unitMultiplier = nil
            }
            let seconds: Int?
            if let num = jsonInt(row["number"]), num > 0, let mult = unitMultiplier {
                let (product, overflow) = num.multipliedReportingOverflow(by: mult)
                seconds = overflow ? nil : product
            } else {
                seconds = nil
            }
            let resetAt: Date?
            if let rawReset = jsonInt64(row["nextResetTime"]), rawReset > 0 {
                let epoch = rawReset > 10_000_000_000 ? rawReset / 1000 : rawReset
                resetAt = Date(timeIntervalSince1970: TimeInterval(epoch))
            } else {
                resetAt = nil
            }
            let remaining = max(0, 100.0 - usedPct)
            switch jsonString(row["type"]) {
            case "TOKENS_LIMIT", "CREDIT_LIMIT":
                windows.append(AIQuotaWindow(
                    label: cadenceLabel(seconds: seconds),
                    periodSeconds: seconds,
                    remainingPercent: remaining,
                    resetAt: resetAt
                ))
            case "TIME_LIMIT":
                extraWindows.append(AIQuotaWindow(
                    label: "工具调用",
                    periodSeconds: seconds,
                    remainingPercent: remaining,
                    resetAt: resetAt
                ))
            default:
                continue
            }
        }

        guard !windows.isEmpty else {
            throw AIQuotaError("GLM 未返回可识别的编程额度（工具额度不能代替编程额度）", retryAfterSeconds: 30)
        }

        let level = jsonString(payload["level"])?.trimmingCharacters(in: .whitespacesAndNewlines)
        let plan = (level != nil && !level!.isEmpty && level!.count <= 64) ? level! : "Coding Plan"

        return AIQuotaSnapshot(
            providerName: AIQuotaProvider.glm.displayName,
            planTitle: plan,
            windows: windows,
            extraWindows: extraWindows,
            balances: [],
            updatedAt: now
        )
    }

    private static func glmBusinessError(_ v: [String: Any], httpStatus: Int?) -> AIQuotaError {
        let errorObj = v["error"] as? [String: Any]
        let code = errorObj.flatMap { jsonUInt64($0["code"]) } ?? jsonUInt64(v["code"])
        let reason = (
            jsonString(v["msg"])
            ?? jsonString(v["message"])
            ?? errorObj.flatMap { jsonString($0["message"]) }
            ?? ""
        ).lowercased()

        switch code {
        case 1003:
            return AIQuotaError("GLM 密钥已过期，请在所选地区控制台重新获取套餐 Key", retryAfterSeconds: 0)
        case 401, 1000, 1001:
            return AIQuotaError("GLM 密钥认证失败，请核对 Key、有效期及所选地区", retryAfterSeconds: 0)
        case 1005:
            return AIQuotaError("GLM 账号需要二次认证，请在所选地区控制台完成验证后重试", retryAfterSeconds: 60)
        case 403, 1220:
            return AIQuotaError("GLM 额度查询无权限，请核对所选地区及 Coding Plan 套餐 Key", retryAfterSeconds: 60)
        case 1309, 1314:
            return AIQuotaError("GLM 套餐已到期或失效，请在所选地区控制台核对套餐状态", retryAfterSeconds: 60)
        case 1315:
            return AIQuotaError("GLM 密钥类型不匹配，请使用当前地区 Coding Plan 的套餐 Key", retryAfterSeconds: 60)
        case 1311:
            return AIQuotaError("GLM 套餐权限不足，请在所选地区控制台核对套餐权益", retryAfterSeconds: 60)
        case 1113:
            return AIQuotaError("GLM 账号当前欠费，请在所选地区控制台核对账户状态", retryAfterSeconds: 60)
        case 429, 1302:
            return AIQuotaError("GLM 额度查询过于频繁，请稍后重试", retryAfterSeconds: 180)
        case 1305:
            return AIQuotaError("GLM 服务当前繁忙，请稍后重试", retryAfterSeconds: 180)
        case .some(1308), .some(1310), .some(1316...1321):
            return AIQuotaError("GLM 当前套餐额度已用尽，请在控制台查看恢复时间", retryAfterSeconds: 180)
        default:
            break
        }

        let noPlanMarkers = ["不存在coding plan", "不存在 coding plan", "no coding plan", "coding plan not found", "未开通coding plan", "套餐不存在"]
        if noPlanMarkers.contains(where: { reason.contains($0) }) {
            return AIQuotaError("GLM 未查询到有效的 Coding Plan，请确认套餐已开通并使用套餐 Key", retryAfterSeconds: 60)
        }
        if reason.contains("token expired") || reason.contains("invalid api key") {
            return AIQuotaError("GLM 密钥无效或已过期，请重新获取套餐 Key 并核对所选地区", retryAfterSeconds: 0)
        }

        switch httpStatus {
        case 401:
            return AIQuotaError("GLM 密钥认证失败，请核对 Key、有效期及所选地区", retryAfterSeconds: 0)
        case 403:
            return AIQuotaError("GLM 额度查询被拒绝（403），请检查账号权限、地区和网络访问情况", retryAfterSeconds: 60)
        case 429:
            return AIQuotaError("GLM 额度查询过于频繁，请稍后重试", retryAfterSeconds: 180)
        case .some(let s):
            return AIQuotaError("GLM 额度服务暂不可用（HTTP \(s)），请稍后重试", retryAfterSeconds: 30)
        case nil:
            if let code, code < 10_000 {
                return AIQuotaError("GLM 额度查询失败（业务码 \(code)），请到所选地区控制台核对套餐状态", retryAfterSeconds: 30)
            }
            return AIQuotaError("GLM 额度查询失败，请到所选地区控制台核对套餐 Key 和套餐状态", retryAfterSeconds: 30)
        }
    }

    // MARK: MiniMax Coding Plan

    public static func parseMiniMax(data: Data, now: Date = Date()) throws -> AIQuotaSnapshot {
        let root = try decodeJSONObject(data, invalidMessage: "套餐额度响应不是有效 JSON")
        if let baseResp = root["base_resp"] as? [String: Any],
           let statusCode = baseResp["status_code"],
           !(statusCode is NSNull),
           jsonNonNegativeNumber(statusCode) != 0 {
            throw AIQuotaError("MiniMax 未返回可用套餐额度，请检查套餐密钥和地区", retryAfterSeconds: 30)
        }

        guard let rows = root["model_remains"] as? [[String: Any]] else {
            throw AIQuotaError("MiniMax 额度响应缺少模型列表", retryAfterSeconds: 30)
        }

        guard let row = rows.first(where: { jsonString($0["model_name"]) == "general" })
            ?? rows.first(where: { jsonString($0["model_name"]) == "MiniMax-M*" })
        else {
            throw AIQuotaError("MiniMax 未返回可识别的编程套餐额度", retryAfterSeconds: 30)
        }

        var windows: [AIQuotaWindow] = []
        let specs: [(prefix: String, startKey: String, endKey: String, label: String)] = [
            ("current_interval", "start_time", "end_time", "当前周期"),
            ("current_weekly", "weekly_start_time", "weekly_end_time", "本周")
        ]

        for spec in specs {
            guard var pct = minimaxRemainingPercent(row: row, prefix: spec.prefix) else {
                continue
            }
            if spec.prefix == "current_weekly",
               let rawBoost = row["weekly_boost_permille"],
               !(rawBoost is NSNull) {
                guard let boost = jsonNonNegativeNumber(rawBoost), boost > 0, boost <= 10_000 else {
                    throw AIQuotaError("MiniMax 周额度倍率无效", retryAfterSeconds: 30)
                }
                pct *= (boost / 1000.0)
            }
            let resetUnix = epochSecondsFromMillis(row[spec.endKey])
            let startUnix = epochSecondsFromMillis(row[spec.startKey])
            let duration: Int?
            if let startUnix, let resetUnix, resetUnix > startUnix {
                duration = Int(resetUnix - startUnix)
            } else {
                duration = nil
            }
            windows.append(AIQuotaWindow(
                label: spec.label,
                periodSeconds: duration,
                remainingPercent: pct,
                resetAt: resetUnix.map { Date(timeIntervalSince1970: TimeInterval($0)) }
            ))
        }

        guard !windows.isEmpty else {
            throw AIQuotaError("服务未返回可识别的有限套餐额度；未知或无限额度不显示为零", retryAfterSeconds: 30)
        }

        return AIQuotaSnapshot(
            providerName: AIQuotaProvider.minimax.displayName,
            planTitle: "编程套餐",
            windows: windows,
            updatedAt: now
        )
    }

    private static func minimaxRemainingPercent(row: [String: Any], prefix: String) -> Double? {
        if let status = row["\(prefix)_status"], !(status is NSNull) {
            guard let code = jsonUInt64(status), code == 1 || code == 2 else {
                return nil
            }
        }
        if let explicit = row["\(prefix)_remaining_percent"], !(explicit is NSNull) {
            guard let pct = jsonNonNegativeNumber(explicit), pct <= 100.0 else { return nil }
            return pct
        }
        // Legacy protocol: usage_count is remaining count, NOT used count.
        guard let total = jsonNonNegativeNumber(row["\(prefix)_total_count"]), total > 0,
              let remaining = jsonNonNegativeNumber(row["\(prefix)_usage_count"]), remaining <= total
        else {
            return nil
        }
        return (remaining / total) * 100.0
    }

    // MARK: OpenCode Go

    public static func parseOpenCodeGo(data: Data, now: Date = Date()) throws -> AIQuotaSnapshot {
        let root = try decodeJSONObject(data, invalidMessage: "套餐额度响应不是有效 JSON")
        if let err = root["error"], !(err is NSNull) {
            throw AIQuotaError("OpenCode Go 未返回可用套餐额度", retryAfterSeconds: 30)
        }
        let usage = root["usage"] as? [String: Any] ?? [:]
        var windows: [AIQuotaWindow] = []
        for (key, label) in [("rolling", "滚动"), ("weekly", "本周"), ("monthly", "本月")] {
            guard let row = usage[key] as? [String: Any],
                  let usedPct = jsonNonNegativeNumber(row["percent"]),
                  usedPct <= 100.0
            else {
                continue
            }
            let resetAt = parseISO8601Date(row["resetsAt"])
            windows.append(AIQuotaWindow(
                label: label,
                periodSeconds: nil,
                remainingPercent: max(0, 100.0 - usedPct),
                resetAt: resetAt
            ))
        }
        guard !windows.isEmpty else {
            throw AIQuotaError("服务未返回可识别的有限套餐额度；未知或无限额度不显示为零", retryAfterSeconds: 30)
        }
        return AIQuotaSnapshot(
            providerName: AIQuotaProvider.openCodeGo.displayName,
            planTitle: "订阅额度",
            windows: windows,
            updatedAt: now
        )
    }

    // MARK: New API (Token & User Modes)

    public static func parseNewAPI(data: Data, now: Date = Date()) throws -> AIQuotaSnapshot {
        let root = try decodeJSONObject(data, invalidMessage: "站点未返回有效的 JSON 额度响应")
        let codeBool = jsonBool(root["code"])
        let successBool = jsonBool(root["success"])
        let rootObj = jsonString(root["object"])
        let hasError = root["error"] != nil && !(root["error"] is NSNull)
        if (codeBool != true && rootObj != "token_usage") || codeBool == false || successBool == false || hasError {
            throw AIQuotaError("站点未返回有效的令牌额度", retryAfterSeconds: 60)
        }
        let d: [String: Any]
        if rootObj == "token_usage" {
            d = root
        } else if let dataObj = root["data"] as? [String: Any] {
            d = dataObj
        } else {
            throw AIQuotaError("该站点版本不支持 New API 令牌额度接口", retryAfterSeconds: 60)
        }
        guard jsonString(d["object"]) == "token_usage" else {
            throw AIQuotaError("该站点版本不支持 New API 令牌额度接口", retryAfterSeconds: 60)
        }
        if let unitVal = d["unit"], !(unitVal is NSNull), jsonString(unitVal) != "quota" {
            throw AIQuotaError("站点额度单位与 New API 令牌协议不一致", retryAfterSeconds: 60)
        }
        guard let unlimited = jsonBool(d["unlimited_quota"]) else {
            throw AIQuotaError("站点未返回令牌限额状态", retryAfterSeconds: 60)
        }
        guard let used = jsonNonNegativeNumber(d["total_used"]) else {
            throw AIQuotaError("站点返回的额度字段无效", retryAfterSeconds: 60)
        }

        let remaining: Double?
        let limit: Double?
        if unlimited {
            remaining = nil
            limit = nil
        } else {
            guard let avail = jsonFiniteNumber(d["total_available"]),
                  let granted = jsonNonNegativeNumber(d["total_granted"])
            else {
                throw AIQuotaError("站点返回的额度字段缺失或无效", retryAfterSeconds: 60)
            }
            remaining = avail
            limit = granted
        }

        var windows: [AIQuotaWindow] = []
        if let remaining, let limit, limit > 0 {
            let pct = min(1.0, max(0.0, remaining / limit)) * 100.0
            windows.append(AIQuotaWindow(label: "令牌额度", periodSeconds: nil, remainingPercent: pct))
        }

        var balances: [AIQuotaBalance] = [
            AIQuotaBalance(
                label: "令牌额度",
                currencyOrUnit: "站点配额",
                remaining: remaining,
                used: used,
                limit: limit,
                unlimited: unlimited,
                scope: .key
            )
        ]

        if let userQuota = d["user_quota"] as? [String: Any] {
            if let unitVal = userQuota["unit"], !(unitVal is NSNull), jsonString(unitVal) != "quota" {
                throw AIQuotaError("站点账户额度单位与令牌额度不一致", retryAfterSeconds: 60)
            }
            guard let userAvail = jsonFiniteNumber(userQuota["total_available"]),
                  let userUsed = jsonNonNegativeNumber(userQuota["total_used"])
            else {
                throw AIQuotaError("站点返回的额度字段无效", retryAfterSeconds: 60)
            }
            balances.append(AIQuotaBalance(
                label: "账户额度",
                currencyOrUnit: "站点配额",
                remaining: userAvail,
                used: userUsed,
                limit: nil,
                unlimited: false,
                scope: .account
            ))
        }

        return AIQuotaSnapshot(
            providerName: AIQuotaProvider.newApi.displayName,
            planTitle: AIQuotaProvider.newApi.displayName,
            windows: windows,
            balances: balances,
            expiresAt: parseExpiryDate(d["expires_at"]),
            updatedAt: now
        )
    }

    public static func parseNewAPIUser(
        userData: Data,
        statusData: Data?,
        expectedUserID: UInt64? = nil,
        now: Date = Date()
    ) throws -> AIQuotaSnapshot {
        let root = try decodeJSONObject(userData, invalidMessage: "无法读取账户余额，请核对用户 Token、用户 ID 和查询权限")
        let hasError = root["error"] != nil && !(root["error"] is NSNull)
        guard jsonBool(root["success"]) == true, !hasError,
              let d = root["data"] as? [String: Any]
        else {
            throw AIQuotaError("无法读取账户余额，请核对用户 Token、用户 ID 和查询权限", retryAfterSeconds: 60)
        }
        if let expectedUserID, let actualID = jsonUInt64(d["id"]), actualID != expectedUserID {
            throw AIQuotaError("站点返回的用户 ID 与填写值不一致，请核对账号", retryAfterSeconds: 0)
        }
        guard let remaining = jsonFiniteNumber(d["quota"]),
              let used = jsonNonNegativeNumber(d["used_quota"])
        else {
            throw AIQuotaError("站点返回的额度字段缺失或无效", retryAfterSeconds: 60)
        }

        var factor = 1.0
        var unit = "站点配额"
        var converted = false

        if let statusData,
           let statusRoot = try? JSONSerialization.jsonObject(with: statusData) as? [String: Any],
           jsonBool(statusRoot["success"]) == true,
           let s = statusRoot["data"] as? [String: Any],
           let per = jsonFiniteNumber(s["quota_per_unit"]), per > 0 {
            let display: String?
            if let dt = jsonString(s["quota_display_type"]) {
                display = dt
            } else if let inCurrency = jsonBool(s["display_in_currency"]) {
                display = inCurrency ? "USD" : "TOKENS"
            } else {
                display = nil
            }

            if let display {
                let candidate: (Double, String)?
                switch display {
                case "USD":
                    candidate = (1.0, "USD")
                case "CNY":
                    if let rate = jsonFiniteNumber(s["usd_exchange_rate"]) {
                        candidate = (rate, "CNY")
                    } else {
                        candidate = nil
                    }
                case "CUSTOM":
                    if let rate = jsonFiniteNumber(s["custom_currency_exchange_rate"]),
                       let sym = jsonString(s["custom_currency_symbol"]),
                       !sym.isEmpty,
                       sym.count <= 12,
                       !sym.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) {
                        candidate = (rate, sym)
                    } else {
                        candidate = nil
                    }
                default:
                    candidate = nil
                }

                if let (rate, resolvedUnit) = candidate,
                   rate > 0,
                   (rate / per).isFinite,
                   (rate / per) > 0,
                   (remaining * (rate / per)).isFinite,
                   (used * (rate / per)).isFinite {
                    factor = rate / per
                    unit = resolvedUnit
                    converted = true
                }
            }
        }

        return AIQuotaSnapshot(
            providerName: AIQuotaProvider.newApi.displayName,
            planTitle: AIQuotaProvider.newApi.displayName,
            windows: [],
            balances: [
                AIQuotaBalance(
                    label: converted ? "账户余额" : "账户额度",
                    currencyOrUnit: unit,
                    remaining: remaining * factor,
                    used: used * factor,
                    limit: nil,
                    unlimited: false,
                    scope: .account
                )
            ],
            updatedAt: now
        )
    }

    // MARK: One API

    public static func parseOneAPI(subscriptionData: Data, usageData: Data, now: Date = Date()) throws -> AIQuotaSnapshot {
        let sub = try decodeJSONObject(subscriptionData, invalidMessage: "该站点未返回有效的 One API 计费额度")
        let usage = try decodeJSONObject(usageData, invalidMessage: "该站点未返回有效的 One API 计费额度")

        let subErr = sub["error"] != nil && !(sub["error"] is NSNull)
        let usageErr = usage["error"] != nil && !(usage["error"] is NSNull)
        guard !subErr, !usageErr,
              jsonString(sub["object"]) == "billing_subscription",
              jsonString(usage["object"]) == "list"
        else {
            throw AIQuotaError("该站点未返回有效的 One API 计费额度", retryAfterSeconds: 60)
        }

        guard let limit = jsonNonNegativeNumber(sub["hard_limit_usd"]),
              let rawUsage = jsonNonNegativeNumber(usage["total_usage"])
        else {
            throw AIQuotaError("站点返回的额度字段缺失或无效", retryAfterSeconds: 60)
        }

        let used = rawUsage / 100.0
        // Official One API uses 100,000,000 as an unlimited sentinel; treat as ambiguous/unknown rather than $100M.
        let ambiguous = (limit == 100_000_000.0)
        let remaining: Double? = ambiguous ? nil : (limit - used)
        let resolvedLimit: Double? = ambiguous ? nil : limit

        var windows: [AIQuotaWindow] = []
        if let remaining, limit > 0 {
            let pct = min(1.0, max(0.0, remaining / limit)) * 100.0
            windows.append(AIQuotaWindow(label: "计费额度", periodSeconds: nil, remainingPercent: pct))
        }

        return AIQuotaSnapshot(
            providerName: "兼容计费接口",
            planTitle: "兼容计费接口",
            windows: windows,
            balances: [
                AIQuotaBalance(
                    label: "计费额度",
                    currencyOrUnit: "站点单位",
                    remaining: remaining,
                    used: used,
                    limit: resolvedLimit,
                    unlimited: false,
                    scope: .billing
                )
            ],
            expiresAt: parseExpiryDate(sub["access_until"]),
            updatedAt: now
        )
    }

    // MARK: Sub2API

    public static func parseSub2API(data: Data, now: Date = Date()) throws -> AIQuotaSnapshot {
        let root = try decodeJSONObject(data, invalidMessage: "站点未返回有效的 Sub2API 额度")
        let validRaw = root["isValid"]
        let isValidBad: Bool
        if validRaw == nil || validRaw is NSNull {
            isValidBad = false
        } else if let b = jsonBool(validRaw) {
            isValidBad = !b
        } else {
            isValidBad = true
        }
        let hasError = root["error"] != nil && !(root["error"] is NSNull)
        if isValidBad || jsonBool(root["success"]) == false || hasError {
            throw AIQuotaError("站点未返回有效的 Sub2API 额度", retryAfterSeconds: 60)
        }

        // Mode-less compact format
        if root["mode"] == nil || root["mode"] is NSNull {
            let quotaObj = root["quota"] as? [String: Any]
            let unitRaw = jsonString(root["unit"]) ?? quotaObj.flatMap { jsonString($0["unit"]) } ?? "USD"
            let unit = try AIQuotaURLValidator.validateUnit(unitRaw)
            let rem = jsonNonNegativeNumber(root["remaining"])
            let quotaLimit = quotaObj.flatMap { jsonNonNegativeNumber($0["limit"]) }.flatMap { $0 > 0 ? $0 : nil }
            let quotaUsed = quotaObj.flatMap { jsonNonNegativeNumber($0["used"]) }
            if rem == nil && quotaObj == nil {
                throw AIQuotaError("站点未返回 Sub2API 额度字段", retryAfterSeconds: 60)
            }
            var balances: [AIQuotaBalance] = []
            var windows: [AIQuotaWindow] = []
            if let rem {
                balances.append(AIQuotaBalance(
                    label: "API Key 额度",
                    currencyOrUnit: unit,
                    remaining: rem,
                    used: quotaUsed,
                    limit: quotaLimit,
                    unlimited: false,
                    scope: .reported
                ))
            }
            if let quotaLimit {
                let effRem = rem ?? max(0, quotaLimit - (quotaUsed ?? 0))
                let pct = min(1.0, max(0.0, effRem / quotaLimit)) * 100.0
                windows.append(AIQuotaWindow(label: "API Key 额度", periodSeconds: nil, remainingPercent: pct))
                if rem == nil {
                    balances.append(AIQuotaBalance(
                        label: "API Key 额度",
                        currencyOrUnit: unit,
                        remaining: effRem,
                        used: quotaUsed,
                        limit: quotaLimit,
                        unlimited: false,
                        scope: .subscription
                    ))
                }
            }
            return AIQuotaSnapshot(
                providerName: AIQuotaProvider.sub2Api.displayName,
                planTitle: "API Key 额度",
                windows: windows,
                balances: balances,
                expiresAt: parseExpiryDate(root["expires_at"]),
                updatedAt: now
            )
        }

        if let unitVal = root["unit"], !(unitVal is NSNull), jsonString(unitVal) != "USD" {
            throw AIQuotaError("站点返回了未知的额度单位", retryAfterSeconds: 60)
        }

        var balances: [AIQuotaBalance] = []
        var windows: [AIQuotaWindow] = []
        let mode = jsonString(root["mode"])

        switch mode {
        case "quota_limited":
            if let q = root["quota"] as? [String: Any] {
                guard jsonString(q["unit"]) == "USD" else {
                    throw AIQuotaError("站点返回了未知的额度单位", retryAfterSeconds: 60)
                }
                guard let limit = jsonNonNegativeNumber(q["limit"]),
                      let used = jsonNonNegativeNumber(q["used"]),
                      let remaining = jsonFiniteNumber(q["remaining"])
                else {
                    throw AIQuotaError("站点返回的额度字段缺失或无效", retryAfterSeconds: 60)
                }
                balances.append(AIQuotaBalance(
                    label: "API Key 总额度",
                    currencyOrUnit: "USD",
                    remaining: remaining,
                    used: used,
                    limit: limit,
                    unlimited: false,
                    scope: .key
                ))
                if limit > 0 {
                    let pct = min(1.0, max(0.0, remaining / limit)) * 100.0
                    windows.append(AIQuotaWindow(label: "总额度", periodSeconds: nil, remainingPercent: pct))
                }
            }
            if let rows = root["rate_limits"] as? [[String: Any]] {
                guard rows.count <= 3 else {
                    throw AIQuotaError("站点返回了重复或过多的限额周期", retryAfterSeconds: 60)
                }
                var seenSeconds = Set<Int>()
                for row in rows {
                    if let unitVal = row["unit"], !(unitVal is NSNull), jsonString(unitVal) != "USD" {
                        throw AIQuotaError("站点返回了未知的额度单位", retryAfterSeconds: 60)
                    }
                    let label: String
                    let seconds: Int
                    switch jsonString(row["window"]) {
                    case "5h": (label, seconds) = ("5 小时", 18_000)
                    case "1d": (label, seconds) = ("每日", 86_400)
                    case "7d": (label, seconds) = ("每周", 604_800)
                    default:
                        throw AIQuotaError("站点返回了未知的限额周期", retryAfterSeconds: 60)
                    }
                    guard seenSeconds.insert(seconds).inserted else {
                        throw AIQuotaError("站点返回了重复的限额周期", retryAfterSeconds: 60)
                    }
                    guard let limit = jsonNonNegativeNumber(row["limit"]),
                          let used = jsonNonNegativeNumber(row["used"]),
                          let remaining = jsonFiniteNumber(row["remaining"])
                    else {
                        throw AIQuotaError("站点返回的额度字段缺失或无效", retryAfterSeconds: 60)
                    }
                    balances.append(AIQuotaBalance(
                        label: label,
                        currencyOrUnit: "USD",
                        remaining: remaining,
                        used: used,
                        limit: limit,
                        unlimited: false,
                        scope: .key
                    ))
                    if limit > 0 {
                        let pct = min(1.0, max(0.0, remaining / limit)) * 100.0
                        windows.append(AIQuotaWindow(
                            label: label,
                            periodSeconds: seconds,
                            remainingPercent: pct,
                            resetAt: parseExpiryDate(row["reset_at"])
                        ))
                    }
                }
            }
            if let reportedRemaining = jsonNonNegativeNumber(root["remaining"]) {
                balances.insert(AIQuotaBalance(
                    label: "API Key 剩余额度",
                    currencyOrUnit: "USD",
                    remaining: reportedRemaining,
                    used: nil,
                    limit: nil,
                    unlimited: false,
                    scope: .reported
                ), at: 0)
            }

        case "unrestricted":
            guard jsonString(root["unit"]) == "USD" else {
                throw AIQuotaError("站点返回了未知的额度单位", retryAfterSeconds: 60)
            }
            if let sub = root["subscription"] as? [String: Any] {
                let specs: [(prefix: String, label: String, seconds: Int)] = [
                    ("daily", "每日", 86_400),
                    ("weekly", "每周", 604_800),
                    ("monthly", "每月", 2_592_000)
                ]
                for spec in specs {
                    let limitKey = "\(spec.prefix)_limit_usd"
                    guard let rawLimit = sub[limitKey], !(rawLimit is NSNull) else { continue }
                    guard let limit = jsonNonNegativeNumber(rawLimit) else {
                        throw AIQuotaError("站点返回的额度字段无效", retryAfterSeconds: 60)
                    }
                    if limit == 0 { continue }
                    guard let used = jsonNonNegativeNumber(sub["\(spec.prefix)_usage_usd"]) else {
                        throw AIQuotaError("站点返回的额度字段无效", retryAfterSeconds: 60)
                    }
                    let remaining = max(0.0, limit - used)
                    balances.append(AIQuotaBalance(
                        label: spec.label,
                        currencyOrUnit: "USD",
                        remaining: remaining,
                        used: used,
                        limit: limit,
                        unlimited: false,
                        scope: .subscription
                    ))
                    let pct = min(1.0, max(0.0, remaining / limit)) * 100.0
                    windows.append(AIQuotaWindow(label: spec.label, periodSeconds: spec.seconds, remainingPercent: pct))
                }
                if balances.isEmpty {
                    if jsonFiniteNumber(root["remaining"]) == -1.0 {
                        balances.append(AIQuotaBalance(
                            label: "订阅额度",
                            currencyOrUnit: "USD",
                            remaining: nil,
                            used: nil,
                            limit: nil,
                            unlimited: true,
                            scope: .subscription
                        ))
                    } else {
                        throw AIQuotaError("站点未返回可用的订阅限额明细", retryAfterSeconds: 60)
                    }
                }
            } else if let balanceVal = root["balance"], !(balanceVal is NSNull) {
                guard let bal = jsonFiniteNumber(balanceVal) else {
                    throw AIQuotaError("站点返回的额度字段无效", retryAfterSeconds: 60)
                }
                balances.append(AIQuotaBalance(
                    label: "账户余额",
                    currencyOrUnit: "USD",
                    remaining: bal,
                    used: nil,
                    limit: nil,
                    unlimited: false,
                    scope: .account
                ))
            } else {
                throw AIQuotaError("站点未返回订阅限额或钱包余额，请检查站点版本与权限", retryAfterSeconds: 60)
            }

        default:
            throw AIQuotaError("该站点版本不支持当前 Sub2API 额度协议", retryAfterSeconds: 60)
        }

        guard !balances.isEmpty else {
            throw AIQuotaError("站点未返回可用的额度明细", retryAfterSeconds: 60)
        }

        let subObj = root["subscription"] as? [String: Any]
        let expiresAt = parseExpiryDate(root["expires_at"]) ?? subObj.flatMap { parseExpiryDate($0["expires_at"]) }

        return AIQuotaSnapshot(
            providerName: AIQuotaProvider.sub2Api.displayName,
            planTitle: AIQuotaProvider.sub2Api.displayName,
            windows: windows,
            balances: balances,
            expiresAt: expiresAt,
            updatedAt: now
        )
    }

    // MARK: Relay General

    public static func parseRelayGeneral(data: Data, now: Date = Date()) throws -> AIQuotaSnapshot {
        let root = try decodeJSONObject(data, invalidMessage: "站点未返回可用余额，请核对账号与权限")
        let hasError = root["error"] != nil && !(root["error"] is NSNull)
        if jsonBool(root["is_active"]) == false || jsonBool(root["success"]) == false || jsonBool(root["isValid"]) == false || hasError {
            throw AIQuotaError("站点未返回可用余额，请核对账号与权限", retryAfterSeconds: 60)
        }
        guard let remaining = jsonFiniteNumber(root["balance"]) else {
            throw AIQuotaError("站点返回的额度字段缺失或无效", retryAfterSeconds: 60)
        }
        let rawUnit = jsonString(root["unit"]) ?? "USD"
        let unit = try AIQuotaURLValidator.validateUnit(rawUnit)
        return AIQuotaSnapshot(
            providerName: AIQuotaProvider.relayGeneral.displayName,
            planTitle: AIQuotaProvider.relayGeneral.displayName,
            windows: [],
            balances: [
                AIQuotaBalance(
                    label: "账户余额",
                    currencyOrUnit: unit,
                    remaining: remaining,
                    used: nil,
                    limit: nil,
                    unlimited: false,
                    scope: .account
                )
            ],
            updatedAt: now
        )
    }

    // MARK: Local CLI Parsers (Codex, Kimi, Kiro, Claude Code)

    public static func parseCodexAuthFile(data: Data) throws -> CodexAuthCredentials {
        let root = try decodeJSONObject(data, invalidMessage: "Codex 登录配置格式无效")
        let tokens = (root["tokens"] as? [String: Any]) ?? root
        guard let token = jsonString(tokens["access_token"])?.trimmingCharacters(in: .whitespacesAndNewlines),
              !token.isEmpty
        else {
            throw AIQuotaError("未在 Codex 登录文件中找到 access_token", retryAfterSeconds: 0)
        }
        let accountID = jsonString(tokens["account_id"])?.trimmingCharacters(in: .whitespacesAndNewlines)
        return CodexAuthCredentials(accessToken: token, accountID: (accountID?.isEmpty == false) ? accountID : nil)
    }

    public static func parseCodexUsage(data: Data, now: Date = Date()) throws -> AIQuotaSnapshot {
        let root = try decodeJSONObject(data, invalidMessage: "Codex 额度响应格式无效")
        guard let rateLimit = root["rate_limit"] as? [String: Any] else {
            throw AIQuotaError("服务没有返回额度信息", retryAfterSeconds: 30)
        }

        var windows: [AIQuotaWindow] = []
        for key in ["primary_window", "secondary_window"] {
            if let winObj = rateLimit[key], !(winObj is NSNull) {
                guard let dict = winObj as? [String: Any], let w = parseCodexWindow(dict) else {
                    throw AIQuotaError("额度字段不完整，暂时无法判断周期", retryAfterSeconds: 30)
                }
                windows.append(w)
            }
        }

        var extraWindows: [AIQuotaWindow] = []
        if let extras = root["additional_rate_limits"] as? [[String: Any]] {
            for extra in extras {
                let extraName = jsonString(extra["limit_name"]) ?? jsonString(extra["limit_id"]) ?? "额外额度"
                if let subRate = extra["rate_limit"] as? [String: Any] {
                    for key in ["primary_window", "secondary_window"] {
                        if let dict = subRate[key] as? [String: Any], var w = parseCodexWindow(dict) {
                            w.label = "\(extraName) · \(w.label)"
                            extraWindows.append(w)
                        }
                    }
                }
            }
        }

        let plan = jsonString(root["plan_type"]) ?? "Codex"
        return AIQuotaSnapshot(
            providerName: AIQuotaProvider.codex.displayName,
            planTitle: plan,
            windows: windows,
            extraWindows: extraWindows,
            updatedAt: now
        )
    }

    private static func parseCodexWindow(_ dict: [String: Any]) -> AIQuotaWindow? {
        guard let used = jsonFiniteNumber(dict["used_percent"]) else { return nil }
        let seconds = jsonInt(dict["limit_window_seconds"]).flatMap { $0 > 0 ? $0 : nil }
        let remaining = min(100.0, max(0.0, 100.0 - used))
        return AIQuotaWindow(
            label: cadenceLabel(seconds: seconds),
            periodSeconds: seconds,
            remainingPercent: remaining,
            resetAt: parseExpiryDate(dict["reset_at"])
        )
    }

    public static func parseKimiCredentialsFile(data: Data) throws -> KimiAuthCredentials {
        let root = try decodeJSONObject(data, invalidMessage: "Kimi 登录配置格式无效")
        guard let token = jsonString(root["access_token"])?.trimmingCharacters(in: .whitespacesAndNewlines),
              !token.isEmpty
        else {
            throw AIQuotaError("未在 Kimi 凭据文件中找到 access_token", retryAfterSeconds: 0)
        }
        return KimiAuthCredentials(accessToken: token)
    }

    public static func parseKimiUsage(data: Data, now: Date = Date()) throws -> AIQuotaSnapshot {
        let root = try decodeJSONObject(data, invalidMessage: "Kimi 额度响应格式无效")
        guard let usages = root["usages"] as? [String: Any] else {
            throw AIQuotaError("Kimi 未返回可用额度信息", retryAfterSeconds: 30)
        }
        let specs: [(key: String, label: String, seconds: Int?)] = [
            ("limit_5h", "5 小时", 18_000),
            ("limit_7d", "本周", 604_800),
            ("limit_month_total", "本月总额度", nil),
            ("limit_month_code", "本月编程", nil)
        ]
        var windows: [AIQuotaWindow] = []
        for spec in specs {
            guard let entry = usages[spec.key] as? [String: Any],
                  let usedRatio = jsonNonNegativeNumber(entry["used_ratio"]),
                  usedRatio <= 1.0
            else {
                continue
            }
            windows.append(AIQuotaWindow(
                label: spec.label,
                periodSeconds: spec.seconds,
                remainingPercent: max(0.0, min(100.0, (1.0 - usedRatio) * 100.0)),
                resetAt: parseExpiryDate(entry["reset_time"])
            ))
        }
        guard !windows.isEmpty else {
            throw AIQuotaError("Kimi 未返回有效的额度周期", retryAfterSeconds: 30)
        }
        return AIQuotaSnapshot(
            providerName: AIQuotaProvider.kimi.displayName,
            planTitle: "Kimi Code",
            windows: windows,
            updatedAt: now
        )
    }

    public static func parseKiroAuthFile(data: Data) throws -> KiroLoginCredentials {
        let root = try decodeJSONObject(data, invalidMessage: "Kiro 登录缓存格式无效")
        for field in ["profileArn", "region"] {
            if let val = root[field], !(val is NSNull), !(val is String) {
                throw AIQuotaError("Kiro 登录区域或 profileArn 字段无效", retryAfterSeconds: 0)
            }
        }
        guard let token = jsonString(root["accessToken"]),
              !token.isEmpty,
              token.count <= 65_536,
              token.utf8.allSatisfy({ $0 > 32 && $0 < 127 })
        else {
            throw AIQuotaError("未找到有效的 Kiro 登录凭据，请先在 Kiro 中登录", retryAfterSeconds: 0)
        }
        let profileARN = jsonString(root["profileArn"])?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveARN = (profileARN?.isEmpty == false) ? profileARN : nil
        var arnRegion: String?
        if let effectiveARN {
            let parts = effectiveARN.split(separator: ":", maxSplits: 5, omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 6,
                  parts[0] == "arn",
                  parts[1] == "aws",
                  parts[2] == "codewhisperer" || parts[2] == "qdeveloper",
                  !parts[3].isEmpty
            else {
                throw AIQuotaError("Kiro 登录中的 profileArn 无效", retryAfterSeconds: 0)
            }
            arnRegion = parts[3]
        }
        let explicitRegionRaw = jsonString(root["region"])?.trimmingCharacters(in: .whitespacesAndNewlines)
        let explicitRegion = (explicitRegionRaw?.isEmpty == false) ? explicitRegionRaw : nil
        if let explicitRegion, let arnRegion, explicitRegion != arnRegion {
            throw AIQuotaError("Kiro 登录区域与 profileArn 不一致，请在 Kiro 中重新登录", retryAfterSeconds: 0)
        }
        let region = arnRegion ?? explicitRegion ?? "us-east-1"
        guard region == "us-east-1" || region == "eu-central-1" else {
            throw AIQuotaError("暂不支持此 Kiro 区域，请使用美国东部或欧洲中部区域的登录", retryAfterSeconds: 0)
        }
        if let expiresVal = root["expiresAt"], !(expiresVal is NSNull) {
            if parseISO8601Date(expiresVal) == nil {
                throw AIQuotaError("Kiro 登录过期时间无效，请在 Kiro 中重新登录", retryAfterSeconds: 0)
            }
        }
        return KiroLoginCredentials(accessToken: token, profileARN: effectiveARN, region: region)
    }

    public static func parseKiroUsage(
        data: Data,
        expectedOwnerHash: String? = nil,
        now: Date = Date()
    ) throws -> AIQuotaSnapshot {
        let root = try decodeJSONObject(data, invalidMessage: "Kiro 额度响应无效")
        let userInfo = root["userInfo"] as? [String: Any]
        guard let rawUserID = jsonString(userInfo?["userId"])?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawUserID.isEmpty,
              rawUserID.count <= 4096
        else {
            throw AIQuotaError("Kiro 未返回可核验的用户标识，暂不显示此账号额度", retryAfterSeconds: 0)
        }
        let ownerHash = "kiro-user:" + sha256Hex(rawUserID)
        if let expectedOwnerHash, !expectedOwnerHash.isEmpty, expectedOwnerHash != ownerHash {
            throw AIQuotaError("Kiro 已切换账号或身份尚未核验，请重新连接对应账号", retryAfterSeconds: 0)
        }

        guard let rows = root["usageBreakdownList"] as? [[String: Any]] else {
            throw AIQuotaError("Kiro 未返回用量明细", retryAfterSeconds: 60)
        }
        guard let credit = rows.first(where: { jsonString($0["resourceType"]) == "CREDIT" }) else {
            throw AIQuotaError("Kiro 未返回套餐额度", retryAfterSeconds: 60)
        }

        let limit = try kiroAmountField(credit, precise: "usageLimitWithPrecision", integer: "usageLimit")
        let used = try kiroAmountField(credit, precise: "currentUsageWithPrecision", integer: "currentUsage")
        let overage: Double
        let hasPreciseOverage = credit["currentOveragesWithPrecision"] != nil && !(credit["currentOveragesWithPrecision"] is NSNull)
        let hasIntOverage = credit["currentOverages"] != nil && !(credit["currentOverages"] is NSNull)
        if hasPreciseOverage || hasIntOverage {
            overage = try kiroAmountField(credit, precise: "currentOveragesWithPrecision", integer: "currentOverages")
        } else {
            overage = 0.0
        }

        let resetAt = kiroTimestamp(credit["nextDateReset"]) ?? kiroTimestamp(root["nextDateReset"])
        let monthlyRemaining = min(limit, max(0.0, limit - max(0.0, used - overage)))
        var totalRemaining = monthlyRemaining
        var totalLimit = limit
        var poolCount = 1

        if let trial = credit["freeTrialInfo"] as? [String: Any] {
            if let (rem, lim) = try kiroActivePool(trial, statusKey: "freeTrialStatus", expiryKey: "freeTrialExpiry", now: now) {
                totalRemaining += rem
                totalLimit += lim
                poolCount += 1
            }
        } else if let trial = credit["freeTrialInfo"], !(trial is NSNull) {
            throw AIQuotaError("Kiro 积分池状态未知，暂时无法显示完整点数", retryAfterSeconds: 60)
        }

        if let bonusesRaw = credit["bonuses"], !(bonusesRaw is NSNull) {
            let bonusList: [[String: Any]]
            if let arr = bonusesRaw as? [[String: Any]] {
                bonusList = arr
            } else if let single = bonusesRaw as? [String: Any] {
                bonusList = [single]
            } else {
                throw AIQuotaError("Kiro 赠送额度格式异常，暂时无法显示完整点数", retryAfterSeconds: 60)
            }
            for bonus in bonusList {
                if let (rem, lim) = try kiroActivePool(bonus, statusKey: "status", expiryKey: "expiresAt", now: now) {
                    totalRemaining += rem
                    totalLimit += lim
                    poolCount += 1
                }
            }
        }

        let clampedTotalRem = min(totalLimit, max(0.0, totalRemaining))
        let pct = totalLimit > 0 ? (clampedTotalRem / totalLimit) * 100.0 : 0.0
        var windows: [AIQuotaWindow] = [
            AIQuotaWindow(
                label: poolCount > 1 ? "可用点数" : "月度额度",
                periodSeconds: nil,
                remainingPercent: pct,
                resetAt: poolCount > 1 ? nil : resetAt,
                amountRemaining: clampedTotalRem,
                amountLimit: totalLimit,
                unit: "点数"
            )
        ]

        if let overageCfg = root["overageConfiguration"] as? [String: Any],
           jsonString(overageCfg["overageStatus"])?.caseInsensitiveCompare("ENABLED") == .orderedSame {
            let hasPreciseCap = credit["overageCapWithPrecision"] != nil && !(credit["overageCapWithPrecision"] is NSNull)
            let hasIntCap = credit["overageCap"] != nil && !(credit["overageCap"] is NSNull)
            if hasPreciseCap || hasIntCap {
                let cap = try kiroAmountField(credit, precise: "overageCapWithPrecision", integer: "overageCap")
                if cap > 0 {
                    let left = max(0.0, cap - overage)
                    windows.append(AIQuotaWindow(
                        label: "超额上限余量",
                        periodSeconds: nil,
                        remainingPercent: min(100.0, max(0.0, (left / cap) * 100.0)),
                        resetAt: resetAt,
                        amountRemaining: min(cap, left),
                        amountLimit: cap,
                        unit: "点数"
                    ))
                }
            }
        }

        let subInfo = root["subscriptionInfo"] as? [String: Any]
        let planRaw = jsonString(subInfo?["subscriptionTitle"])?.trimmingCharacters(in: .whitespacesAndNewlines)
        let plan = (planRaw?.isEmpty == false) ? planRaw! : "Kiro"

        return AIQuotaSnapshot(
            providerName: AIQuotaProvider.kiro.displayName,
            planTitle: plan,
            windows: windows,
            updatedAt: now,
            kiroOwnerHash: ownerHash
        )
    }

    private static func kiroAmountField(_ obj: [String: Any], precise: String, integer: String) throws -> Double {
        let candidate = (obj[precise] != nil && !(obj[precise] is NSNull)) ? obj[precise] : obj[integer]
        guard let value = jsonNonNegativeNumber(candidate) else {
            throw AIQuotaError("Kiro 额度字段无效，暂时无法显示", retryAfterSeconds: 60)
        }
        return value
    }

    private static func kiroActivePool(
        _ obj: [String: Any],
        statusKey: String,
        expiryKey: String,
        now: Date
    ) throws -> (Double, Double)? {
        guard let status = jsonString(obj[statusKey]) else {
            throw AIQuotaError("Kiro 积分池状态缺失，暂时无法显示完整点数", retryAfterSeconds: 60)
        }
        let upper = status.uppercased()
        if upper == "EXPIRED" || upper == "INACTIVE" {
            return nil
        }
        guard upper == "ACTIVE" else {
            throw AIQuotaError("Kiro 积分池状态未知，暂时无法显示完整点数", retryAfterSeconds: 60)
        }
        if let expRaw = obj[expiryKey], !(expRaw is NSNull) {
            guard let expDate = kiroTimestamp(expRaw) else {
                throw AIQuotaError("Kiro 额度到期时间无效", retryAfterSeconds: 60)
            }
            if expDate <= now {
                return nil
            }
        }
        let limit = try kiroAmountField(obj, precise: "usageLimitWithPrecision", integer: "usageLimit")
        let used = try kiroAmountField(obj, precise: "currentUsageWithPrecision", integer: "currentUsage")
        return (min(limit, max(0.0, limit - used)), limit)
    }

    private static func kiroTimestamp(_ value: Any?) -> Date? {
        if let iso = parseISO8601Date(value) {
            let t = iso.timeIntervalSince1970
            return (t > 0 && t <= 4_102_444_800) ? iso : nil
        }
        guard let num = jsonFiniteNumber(value) else { return nil }
        let sec = num >= 1_000_000_000_000.0 ? num / 1000.0 : num
        guard sec > 0, sec <= 4_102_444_800.0 else { return nil }
        return Date(timeIntervalSince1970: sec)
    }

    public static func claudeCodeIdentityHash(claudeJSONData: Data) -> String? {
        let stripped = stripUTF8BOM(claudeJSONData)
        guard let root = try? JSONSerialization.jsonObject(with: stripped) as? [String: Any],
              let oauth = root["oauthAccount"] as? [String: Any],
              let owner = jsonString(oauth["accountUuid"]), !owner.isEmpty,
              let org = jsonString(oauth["organizationUuid"]), !org.isEmpty
        else {
            return nil
        }
        return "code-" + sha256Hex("\(owner)|\(org)")
    }

    public static func parseClaudeCodeUsage(
        data: Data,
        expectedIdentityHash: String? = nil,
        now: Date = Date()
    ) throws -> AIQuotaSnapshot {
        let root = try decodeJSONObject(data, invalidMessage: "Claude 本地用量记录暂不可读，等待客户端更新")
        guard jsonInt(root["version"]) == 1 else {
            throw AIQuotaError("Claude Code 本地记录格式不匹配，请检查本地用量导出格式", retryAfterSeconds: 0)
        }
        if let expectedIdentityHash, !expectedIdentityHash.isEmpty {
            let acct = jsonString(root["account"]) ?? ""
            let org = jsonString(root["organization"]) ?? ""
            let actualHash = "code-" + sha256Hex("\(acct)|\(org)")
            guard actualHash == expectedIdentityHash else {
                throw AIQuotaError("Claude Code 账号已变化，等待新账号的本地记录", retryAfterSeconds: 0)
            }
        }
        guard let atSec = jsonInt64(root["at"]),
              atSec > 0,
              TimeInterval(atSec) <= now.timeIntervalSince1970 + 60
        else {
            throw AIQuotaError("Claude 本地记录时间无效", retryAfterSeconds: 0)
        }
        let rateLimits = root["rate_limits"] as? [String: Any] ?? [:]
        let specs: [(key: String, label: String, seconds: Int)] = [
            ("five_hour", "5 小时", 18_000),
            ("seven_day", "本周", 604_800)
        ]
        var windows: [AIQuotaWindow] = []
        for spec in specs {
            guard let row = rateLimits[spec.key] as? [String: Any],
                  let usedPct = jsonNonNegativeNumber(row["used_percentage"]),
                  usedPct <= 100.0
            else {
                continue
            }
            let resetAt = parseExpiryDate(row["resets_at"])
            if let resetAt, resetAt <= now {
                continue
            }
            windows.append(AIQuotaWindow(
                label: spec.label,
                periodSeconds: spec.seconds,
                remainingPercent: max(0.0, 100.0 - usedPct),
                resetAt: resetAt
            ))
        }
        guard !windows.isEmpty else {
            throw AIQuotaError("尚无有效的 Claude Code 本地额度，等待下一次使用", retryAfterSeconds: 0)
        }
        return AIQuotaSnapshot(
            providerName: AIQuotaProvider.claudeCode.displayName,
            planTitle: "Claude Code 本地",
            windows: windows,
            updatedAt: Date(timeIntervalSince1970: TimeInterval(atSec))
        )
    }

    // MARK: Private JSON Primitives

    private static func stripUTF8BOM(_ data: Data) -> Data {
        if data.starts(with: [0xEF, 0xBB, 0xBF]) {
            return data.dropFirst(3)
        }
        return data
    }

    private static func decodeJSONObject(_ data: Data, invalidMessage: String) throws -> [String: Any] {
        let stripped = stripUTF8BOM(data)
        guard let obj = try? JSONSerialization.jsonObject(with: stripped) as? [String: Any] else {
            throw AIQuotaError(invalidMessage, retryAfterSeconds: 30)
        }
        return obj
    }

    private static func jsonBool(_ value: Any?) -> Bool? {
        guard let num = value as? NSNumber, CFGetTypeID(num) == CFBooleanGetTypeID() else {
            return nil
        }
        return num.boolValue
    }

    private static func jsonFiniteNumber(_ value: Any?) -> Double? {
        if let num = value as? NSNumber {
            if CFGetTypeID(num) == CFBooleanGetTypeID() { return nil }
            let d = num.doubleValue
            return d.isFinite ? d : nil
        }
        return nil
    }

    private static func jsonNonNegativeNumber(_ value: Any?) -> Double? {
        if let d = jsonFiniteNumber(value), d >= 0 {
            return d
        }
        if let s = value as? String, let d = Double(s.trimmingCharacters(in: .whitespaces)), d.isFinite, d >= 0 {
            return d
        }
        return nil
    }

    private static func jsonStringNumber(_ value: Any?) -> Double? {
        if let s = value as? String, let d = Double(s.trimmingCharacters(in: .whitespaces)), d.isFinite {
            return d
        }
        return jsonFiniteNumber(value)
    }

    private static func jsonInt(_ value: Any?) -> Int? {
        guard let d = jsonFiniteNumber(value) else { return nil }
        guard d >= Double(Int.min), d <= Double(Int.max), d.rounded(.towardZero) == d else { return nil }
        return Int(d)
    }

    private static func jsonInt64(_ value: Any?) -> Int64? {
        guard let d = jsonFiniteNumber(value) else { return nil }
        guard d >= Double(Int64.min), d <= Double(Int64.max), d.rounded(.towardZero) == d else { return nil }
        return Int64(d)
    }

    private static func jsonUInt64(_ value: Any?) -> UInt64? {
        if let d = jsonFiniteNumber(value), d >= 0, d <= Double(UInt64.max), d.rounded(.towardZero) == d {
            return UInt64(d)
        }
        if let s = value as? String, let u = UInt64(s.trimmingCharacters(in: .whitespaces)) {
            return u
        }
        return nil
    }

    private static func jsonString(_ value: Any?) -> String? {
        value as? String
    }

    private static func parseISO8601Date(_ value: Any?) -> Date? {
        guard let str = value as? String else { return nil }
        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let fmtFrac = ISO8601DateFormatter()
        fmtFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = fmtFrac.date(from: trimmed) { return d }
        let fmt = ISO8601DateFormatter()
        fmt.formatOptions = [.withInternetDateTime]
        return fmt.date(from: trimmed)
    }

    private static func parseExpiryDate(_ value: Any?) -> Date? {
        if let n = jsonInt64(value), n > 0 {
            return Date(timeIntervalSince1970: TimeInterval(n))
        }
        if let d = parseISO8601Date(value), d.timeIntervalSince1970 > 0 {
            return d
        }
        return nil
    }

    private static func epochSecondsFromMillis(_ value: Any?) -> Int64? {
        guard let n = jsonNonNegativeNumber(value),
              n >= 1_000_000_000_000.0,
              n <= 253_402_300_799_000.0
        else {
            return nil
        }
        return Int64(n / 1000.0)
    }

    private static func cadenceLabel(seconds: Int?) -> String {
        switch seconds {
        case 18_000: return "5 小时"
        case 604_800: return "本周"
        case 86_400: return "今日"
        case .some(let s) where s > 0 && s % 86_400 == 0: return "\(s / 86_400) 天"
        case .some(let s) where s > 0 && s % 3_600 == 0: return "\(s / 3_600) 小时"
        case .some(let s) where s > 0: return "\(s / 60) 分钟"
        default: return "额度周期"
        }
    }

    private static func sha256Hex(_ input: String) -> String {
        let digest = SHA256.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - Vault Orphan Cleanup Journal

public struct AIQuotaCleanupResult: Equatable, Sendable {
    public let deletedSlots: [String]
    public let retainedSlots: [String]

    public init(deletedSlots: [String], retainedSlots: [String]) {
        self.deletedSlots = deletedSlots
        self.retainedSlots = retainedSlots
    }
}

public enum AIQuotaVaultCleanupJournal {
    public static let defaultConfigFileName = "ai-quota.json"
    public static let defaultJournalFileName = "ai-quota-vault-cleanup.json"

    public static func queueCleanup(
        slot: String,
        journalURL: URL = DaozaiStorage.fileURL(defaultJournalFileName)
    ) throws {
        let trimmed = slot.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var slots = try readJournal(at: journalURL)
        if !slots.contains(trimmed) {
            slots.append(trimmed)
            try saveJournal(slots, to: journalURL)
        }
    }

    /// Reads persisted `ai-quota.json` strictly from disk before deleting any queued Keychain slots.
    /// If `ai-quota.json` is missing, unreadable, malformed, or contains unknown/incomplete rows,
    /// cleanup aborts without deleting a single slot.
    public static func cleanupPending(
        accountsConfigURL: URL = DaozaiStorage.fileURL(defaultConfigFileName),
        journalURL: URL = DaozaiStorage.fileURL(defaultJournalFileName),
        activeMemorySlots: [String] = [],
        vault: SecretVault = KeychainSecretVault.shared,
        service: String = KeychainService.aiQuota
    ) throws -> AIQuotaCleanupResult {
        let pending = try readJournal(at: journalURL)
        guard !pending.isEmpty else {
            return AIQuotaCleanupResult(deletedSlots: [], retainedSlots: [])
        }

        let persistedSlots = try readPersistedActiveSlots(at: accountsConfigURL)
        let activeSet = Set(activeMemorySlots).union(persistedSlots)

        var deleted: [String] = []
        var retained: [String] = []

        for slot in pending {
            if activeSet.contains(slot) {
                continue
            }
            do {
                try vault.delete(service: service, account: slot)
                deleted.append(slot)
            } catch {
                retained.append(slot)
            }
        }

        try saveJournal(retained, to: journalURL)
        return AIQuotaCleanupResult(deletedSlots: deleted, retainedSlots: retained)
    }

    public static func readPersistedActiveSlots(at configURL: URL) throws -> [String] {
        guard let raw = try? Data(contentsOf: configURL) else {
            throw AIQuotaError("无法确认已保存账号，已暂停凭据清理", retryAfterSeconds: 0)
        }
        guard let root = try? JSONSerialization.jsonObject(with: raw) as? [String: Any],
              let accounts = root["accounts"] as? [[String: Any]]
        else {
            throw AIQuotaError("额度配置损坏，已暂停凭据清理", retryAfterSeconds: 0)
        }
        var slots: [String] = []
        for row in accounts {
            guard let providerRaw = row["provider"] as? String,
                  let provider = AIQuotaProvider(rawValue: providerRaw),
                  row["id"] is String,
                  row["alias"] is String,
                  row["source"] is String
            else {
                throw AIQuotaError("额度配置含未知或残缺账号，已暂停凭据清理", retryAfterSeconds: 0)
            }
            if provider.isAPIKeyProvider {
                guard let slot = row["keychainSlot"] as? String, !slot.isEmpty else {
                    throw AIQuotaError("额度凭据引用缺失，已暂停清理", retryAfterSeconds: 0)
                }
                slots.append(slot)
            }
        }
        return slots
    }

    private static func readJournal(at url: URL) throws -> [String] {
        if !FileManager.default.fileExists(atPath: url.path) {
            return []
        }
        guard let raw = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String].self, from: raw)
        else {
            throw AIQuotaError("凭据清理记录损坏，请先检查数据目录", retryAfterSeconds: 0)
        }
        return decoded
    }

    private static func saveJournal(_ slots: [String], to url: URL) throws {
        let dir = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(slots)
        try data.write(to: url, options: .atomic)
    }
}
