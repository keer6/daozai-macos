import Foundation
import SwiftUI
import DaozaiCore

// MARK: - Redirect-Blocking, 1 MiB Capped HTTP Client

private final class AIQuotaRedirectBlocker: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

private enum AIQuotaHTTPClient {
    static let maxResponseBytes = 1_048_576 // 1 MiB
    static let maxProbeRequests = 5
    static let probeTotalBudgetSeconds: TimeInterval = 15.0

    private static let delegate = AIQuotaRedirectBlocker()
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 15
        return URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
    }()

    static func send(
        url: URL,
        method: String = "GET",
        headers: [String: String],
        body: Data? = nil,
        timeout: TimeInterval = 12,
        provider: AIQuotaProvider
    ) async throws -> (statusCode: Int, data: Data, headers: [AnyHashable: Any]) {
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = method
        request.httpShouldHandleCookies = false
        request.httpBody = body
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }

        let bytesStream: URLSession.AsyncBytes
        let response: URLResponse
        do {
            (bytesStream, response) = try await session.bytes(for: request)
        } catch let urlErr as URLError where urlErr.code == .cancelled {
            throw AIQuotaError("已取消请求", retryAfterSeconds: 0)
        } catch let urlErr as URLError where urlErr.code == .timedOut {
            throw AIQuotaError("请求超时，请检查网络连接", retryAfterSeconds: 30)
        } catch {
            throw AIQuotaError("无法连接额度服务，请检查网络或代理", retryAfterSeconds: 30)
        }

        guard let http = response as? HTTPURLResponse else {
            throw AIQuotaError("额度服务返回了无效响应", retryAfterSeconds: 30)
        }

        if (300...399).contains(http.statusCode) {
            throw AIQuotaParser.httpStatusError(
                status: http.statusCode,
                provider: provider,
                retryAfterHeader: http.value(forHTTPHeaderField: "Retry-After"),
                responseData: nil
            )
        }

        if http.expectedContentLength > Int64(maxResponseBytes) {
            throw AIQuotaError("额度响应体积超过 1 MiB 上限，已停止读取", retryAfterSeconds: 60)
        }

        var buffer = Data()
        buffer.reserveCapacity(min(65_536, max(0, Int(http.expectedContentLength))))
        do {
            for try await byte in bytesStream {
                if buffer.count >= maxResponseBytes {
                    throw AIQuotaError("额度响应体积超过 1 MiB 上限，已停止读取", retryAfterSeconds: 60)
                }
                buffer.append(byte)
            }
        } catch let err as AIQuotaError {
            throw err
        } catch {
            throw AIQuotaError("读取额度响应失败，请稍后重试", retryAfterSeconds: 30)
        }

        return (http.statusCode, buffer, http.allHeaderFields)
    }
}

// MARK: - AI Quota Store

@MainActor
public final class AIQuotaStore: ObservableObject {
    @Published public var accounts: [AIQuotaAccount] = []
    @Published public var snapshots: [String: AIQuotaSnapshot] = [:]
    @Published public var errors: [String: String] = [:]
    @Published public var isRefreshing: Bool = false
    @Published public var selectedAccountID: String = ""

    private let previewMode: Bool
    private let vault: SecretVault
    private let configURL: URL
    private let journalURL: URL
    private var inFlightAccountIDs: Set<String> = []
    private var activeRefreshAllTask: Task<Void, Never>?

    public init(
        previewMode: Bool = false,
        vault: SecretVault = KeychainSecretVault.shared,
        configURL: URL = DaozaiStorage.fileURL(AIQuotaVaultCleanupJournal.defaultConfigFileName),
        journalURL: URL = DaozaiStorage.fileURL(AIQuotaVaultCleanupJournal.defaultJournalFileName)
    ) {
        self.previewMode = previewMode
        self.vault = vault
        self.configURL = configURL
        self.journalURL = journalURL

        guard !previewMode else { return }

        if let loaded = Self.loadConfig(from: configURL) {
            self.accounts = loaded.accounts
            self.selectedAccountID = loaded.selectedAccountID
        }
        ensureValidSelectedAccount()

        // Safe orphan cleanup: never deletes any Keychain slot if `ai-quota.json` is missing or invalid.
        if FileManager.default.fileExists(atPath: journalURL.path) {
            let activeSlots = accounts.compactMap(\.keychainSlot)
            _ = try? AIQuotaVaultCleanupJournal.cleanupPending(
                accountsConfigURL: configURL,
                journalURL: journalURL,
                activeMemorySlots: activeSlots,
                vault: vault,
                service: KeychainService.aiQuota
            )
        }
    }

    // MARK: - Public Actions

    public func refreshAll() {
        guard !previewMode else { return }
        if activeRefreshAllTask != nil { return }
        let enabledIDs = accounts.filter(\.enabled).map(\.id)
        guard !enabledIDs.isEmpty else {
            isRefreshing = false
            return
        }

        isRefreshing = true
        activeRefreshAllTask = Task { [weak self] in
            guard let self else { return }
            defer {
                self.isRefreshing = false
                self.activeRefreshAllTask = nil
            }
            for id in enabledIDs {
                if Task.isCancelled { break }
                await self.performRefresh(accountID: id)
            }
        }
    }

    public func refresh(accountID: String) {
        guard !previewMode else { return }
        guard !inFlightAccountIDs.contains(accountID) else { return }
        Task { [weak self] in
            await self?.performRefresh(accountID: accountID)
        }
    }

    @discardableResult
    public func discoverLocalCLIs() -> Int {
        guard !previewMode else { return 0 }
        var added = 0
        let home = FileManager.default.homeDirectoryForCurrentUser

        // 1. Codex
        let codexPath: URL = {
            if let env = ProcessInfo.processInfo.environment["CODEX_HOME"], !env.isEmpty {
                return URL(fileURLWithPath: env, isDirectory: true).appendingPathComponent("auth.json")
            }
            return home.appendingPathComponent(".codex/auth.json")
        }()
        if FileManager.default.isReadableFile(atPath: codexPath.path),
           !accounts.contains(where: { $0.provider == .codex && $0.source == codexPath.path }) {
            let account = AIQuotaAccount(
                id: "cli-codex-\(UUID().uuidString.prefix(8))",
                provider: .codex,
                alias: "Codex",
                source: codexPath.path,
                enabled: true,
                pinned: accounts.isEmpty
            )
            accounts.append(account)
            added += 1
        }

        // 2. Kimi
        let kimiCandidates = [
            home.appendingPathComponent(".kimi/credentials/kimi-code.json"),
            home.appendingPathComponent(".kimi-code/credentials/kimi-code.json")
        ]
        if let kimiURL = kimiCandidates.first(where: { FileManager.default.isReadableFile(atPath: $0.path) }),
           !accounts.contains(where: { $0.provider == .kimi && $0.source == kimiURL.path }) {
            let account = AIQuotaAccount(
                id: "cli-kimi-\(UUID().uuidString.prefix(8))",
                provider: .kimi,
                alias: "Kimi Code",
                source: kimiURL.path,
                enabled: true,
                pinned: accounts.isEmpty
            )
            accounts.append(account)
            added += 1
        }

        // 3. Kiro
        let kiroURL = home.appendingPathComponent(".aws/sso/cache/kiro-auth-token.json")
        if FileManager.default.isReadableFile(atPath: kiroURL.path),
           !accounts.contains(where: { $0.provider == .kiro && $0.source == kiroURL.path }) {
            let account = AIQuotaAccount(
                id: "cli-kiro-\(UUID().uuidString.prefix(8))",
                provider: .kiro,
                alias: "Kiro",
                source: kiroURL.path,
                enabled: true,
                pinned: accounts.isEmpty
            )
            accounts.append(account)
            added += 1
        }

        // 4. Claude Code (pure local read-only JSON)
        let claudeUsageURL = Self.claudeCodeUsageURL()
        let claudeIdentityExists = Self.claudeCodeIdentityURL(usageURL: claudeUsageURL) != nil
        if (FileManager.default.isReadableFile(atPath: claudeUsageURL.path) || claudeIdentityExists),
           !accounts.contains(where: { $0.provider == .claudeCode && $0.source == claudeUsageURL.path }) {
            let account = AIQuotaAccount(
                id: "cli-claude-\(UUID().uuidString.prefix(8))",
                provider: .claudeCode,
                alias: "Claude Code",
                source: claudeUsageURL.path,
                enabled: true,
                pinned: accounts.isEmpty
            )
            accounts.append(account)
            added += 1
        }

        if added > 0 {
            ensureValidSelectedAccount()
            persistConfig()
            refreshAll()
        }
        return added
    }

    /// Saves a validated API-key or relay account immediately (Keychain secret stored strictly via opaque 48-hex slot).
    @discardableResult
    public func addAPIKeyAccount(
        provider: AIQuotaProvider,
        alias: String,
        source: String,
        apiKey: String,
        userID: String? = nil,
        pinned: Bool = false
    ) throws -> AIQuotaAccount {
        guard provider.isAPIKeyProvider else {
            throw AIQuotaError("该服务不支持通过 API Key 添加", retryAfterSeconds: 0)
        }

        let normalizedSource = try Self.validatedSource(provider: provider, rawSource: source)
        let validatedKey = try AIQuotaURLValidator.validateAPIKey(apiKey)
        let trimmedUserID = userID?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let uid = trimmedUserID, !uid.isEmpty {
            guard UInt64(uid) != nil, UInt64(uid)! > 0 else {
                throw AIQuotaError("请输入有效的数字用户 ID", retryAfterSeconds: 0)
            }
        }

        let slot = KeychainSlotGenerator.generateSlotHex()
        if !previewMode {
            try AIQuotaVaultCleanupJournal.queueCleanup(slot: slot, journalURL: journalURL)
            try vault.save(service: KeychainService.aiQuota, account: slot, secret: validatedKey)
        }

        let trimmedAlias = alias.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedAlias: String
        if !trimmedAlias.isEmpty {
            resolvedAlias = trimmedAlias
        } else if provider.isRelayProvider, let host = URL(string: normalizedSource)?.host {
            resolvedAlias = host
        } else {
            resolvedAlias = provider.displayName
        }

        let account = AIQuotaAccount(
            id: "api-\(slot.prefix(16))",
            provider: provider,
            alias: resolvedAlias,
            source: normalizedSource,
            keychainSlot: slot,
            userID: (trimmedUserID?.isEmpty == false) ? trimmedUserID : nil,
            enabled: true,
            pinned: pinned || accounts.isEmpty
        )

        accounts.append(account)
        selectedAccountID = account.id
        persistConfig()
        refresh(accountID: account.id)
        return account
    }

    /// Validates credentials over the network BEFORE persisting to Keychain or `ai-quota.json`.
    public func connectAndAddAPIKeyAccount(
        provider: AIQuotaProvider,
        alias: String,
        source: String,
        apiKey: String,
        userID: String? = nil,
        autoDetectRelay: Bool = false
    ) async -> Result<AIQuotaAccount, AIQuotaError> {
        do {
            let validatedKey = try AIQuotaURLValidator.validateAPIKey(apiKey)
            let resolvedProvider: AIQuotaProvider
            let normalizedSource: String
            let snapshot: AIQuotaSnapshot
            let trimmedUserID = userID?.trimmingCharacters(in: .whitespacesAndNewlines)

            if autoDetectRelay {
                normalizedSource = try AIQuotaURLValidator.validateRelayBaseURL(source)
                let (detected, snap) = try await Self.probeRelay(baseURL: normalizedSource, apiKey: validatedKey)
                resolvedProvider = detected
                snapshot = snap
            } else {
                resolvedProvider = provider
                normalizedSource = try Self.validatedSource(provider: provider, rawSource: source)
                let dummy = AIQuotaAccount(
                    id: "probe",
                    provider: provider,
                    alias: alias,
                    source: normalizedSource,
                    keychainSlot: nil,
                    userID: (trimmedUserID?.isEmpty == false) ? trimmedUserID : nil
                )
                snapshot = try await Self.fetchAPIKeySnapshot(account: dummy, secret: validatedKey)
            }

            let slot = KeychainSlotGenerator.generateSlotHex()
            if !previewMode {
                try AIQuotaVaultCleanupJournal.queueCleanup(slot: slot, journalURL: journalURL)
                try vault.save(service: KeychainService.aiQuota, account: slot, secret: validatedKey)
            }

            let trimmedAlias = alias.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedAlias: String
            if !trimmedAlias.isEmpty {
                resolvedAlias = trimmedAlias
            } else if resolvedProvider.isRelayProvider, let host = URL(string: normalizedSource)?.host {
                resolvedAlias = host
            } else {
                resolvedAlias = resolvedProvider.displayName
            }

            let account = AIQuotaAccount(
                id: "api-\(slot.prefix(16))",
                provider: resolvedProvider,
                alias: resolvedAlias,
                source: normalizedSource,
                keychainSlot: slot,
                userID: (trimmedUserID?.isEmpty == false) ? trimmedUserID : nil,
                enabled: true,
                pinned: accounts.isEmpty
            )

            accounts.append(account)
            snapshots[account.id] = snapshot
            errors.removeValue(forKey: account.id)
            selectedAccountID = account.id
            persistConfig()
            return .success(account)
        } catch let err as AIQuotaError {
            return .failure(err)
        } catch {
            return .failure(AIQuotaError(error.localizedDescription, retryAfterSeconds: 30))
        }
    }

    public func removeAccount(id: String) {
        guard let idx = accounts.firstIndex(where: { $0.id == id }) else { return }
        let removed = accounts.remove(at: idx)
        snapshots.removeValue(forKey: id)
        errors.removeValue(forKey: id)

        if selectedAccountID == id {
            selectedAccountID = accounts.first(where: \.enabled)?.id ?? accounts.first?.id ?? ""
        }
        persistConfig()

        if !previewMode,
           removed.provider.isAPIKeyProvider,
           let slot = removed.keychainSlot, !slot.isEmpty {
            try? AIQuotaVaultCleanupJournal.queueCleanup(slot: slot, journalURL: journalURL)
            let activeSlots = accounts.compactMap(\.keychainSlot)
            _ = try? AIQuotaVaultCleanupJournal.cleanupPending(
                accountsConfigURL: configURL,
                journalURL: journalURL,
                activeMemorySlots: activeSlots,
                vault: vault,
                service: KeychainService.aiQuota
            )
        }
    }

    public func togglePinned(id: String) {
        guard let idx = accounts.firstIndex(where: { $0.id == id }) else { return }
        let newState = !accounts[idx].pinned
        if newState {
            for i in accounts.indices {
                accounts[i].pinned = (i == idx)
            }
        } else {
            accounts[idx].pinned = false
        }
        persistConfig()
    }

    public func moveAccount(id: String, by delta: Int) {
        guard let fromIdx = accounts.firstIndex(where: { $0.id == id }) else { return }
        let targetIdx = max(0, min(accounts.count - 1, fromIdx + delta))
        guard fromIdx != targetIdx else { return }
        let item = accounts.remove(at: fromIdx)
        accounts.insert(item, at: targetIdx)
        persistConfig()
    }

    public func toggleEnabled(id: String) {
        guard let idx = accounts.firstIndex(where: { $0.id == id }) else { return }
        accounts[idx].enabled.toggle()
        persistConfig()
    }

    public func selectAccount(id: String) {
        guard accounts.contains(where: { $0.id == id }) else { return }
        selectedAccountID = id
        persistConfig()
    }

    public func primaryResidentSummary() -> String? {
        if let pinned = accounts.first(where: { $0.enabled && $0.pinned }),
           let snap = snapshots[pinned.id],
           let text = snap.compactSummary() {
            return text
        }
        if !selectedAccountID.isEmpty,
           let selected = accounts.first(where: { $0.id == selectedAccountID && $0.enabled }),
           let snap = snapshots[selected.id],
           let text = snap.compactSummary() {
            return text
        }
        for account in accounts where account.enabled {
            if let snap = snapshots[account.id], let text = snap.compactSummary() {
                return text
            }
        }
        return nil
    }

    // MARK: - Refresh Internals

    private func performRefresh(accountID: String) async {
        guard !previewMode else { return }
        guard let account = accounts.first(where: { $0.id == accountID }), account.enabled else { return }
        guard !inFlightAccountIDs.contains(accountID) else { return }

        inFlightAccountIDs.insert(accountID)
        defer { inFlightAccountIDs.remove(accountID) }

        do {
            let snapshot: AIQuotaSnapshot
            if account.provider.isLocalCLIProvider {
                snapshot = try await fetchLocalCLISnapshot(account: account)
                if account.provider == .kiro,
                   let ownerHash = snapshot.kiroOwnerHash,
                   account.keychainSlot == nil,
                   let idx = accounts.firstIndex(where: { $0.id == accountID }) {
                    accounts[idx].keychainSlot = ownerHash
                    persistConfig()
                }
            } else {
                guard let slot = account.keychainSlot, !slot.isEmpty else {
                    throw AIQuotaError("未绑定 API Key 凭据，请在设置中重新连接", retryAfterSeconds: 0)
                }
                guard let secret = vault.load(service: KeychainService.aiQuota, account: slot), !secret.isEmpty else {
                    throw AIQuotaError("无法读取钥匙串中的 API Key，请重新连接", retryAfterSeconds: 0)
                }
                snapshot = try await Self.fetchAPIKeySnapshot(account: account, secret: secret)
            }

            snapshots[accountID] = snapshot
            errors.removeValue(forKey: accountID)
        } catch let err as AIQuotaError {
            errors[accountID] = err.message
        } catch {
            errors[accountID] = "查询额度失败，请稍后重试"
        }
    }

    private func fetchLocalCLISnapshot(account: AIQuotaAccount) async throws -> AIQuotaSnapshot {
        switch account.provider {
        case .codex:
            let path = account.source
            let data = try Self.readLocalFile(at: path, missingMessage: "未找到 Codex 登录文件（~/.codex/auth.json）")
            let creds = try AIQuotaParser.parseCodexAuthFile(data: data)
            guard let url = URL(string: "https://chatgpt.com/backend-api/wham/usage") else {
                throw AIQuotaError("Codex 接口地址无效", retryAfterSeconds: 0)
            }
            var headers = [
                "Authorization": "Bearer \(creds.accessToken)",
                "Accept": "application/json"
            ]
            if let acct = creds.accountID {
                headers["ChatGPT-Account-Id"] = acct
            }
            let (status, respData, respHeaders) = try await AIQuotaHTTPClient.send(
                url: url,
                headers: headers,
                provider: .codex
            )
            guard (200..<300).contains(status) else {
                throw AIQuotaParser.httpStatusError(
                    status: status,
                    provider: .codex,
                    retryAfterHeader: respHeaders["Retry-After"] as? String,
                    responseData: respData
                )
            }
            return try AIQuotaParser.parseCodexUsage(data: respData)

        case .kimi:
            let data = try Self.readLocalFile(at: account.source, missingMessage: "未找到 Kimi 凭据文件")
            let creds = try AIQuotaParser.parseKimiCredentialsFile(data: data)
            guard let url = URL(string: "https://api.kimi.com/coding/v1/usages") else {
                throw AIQuotaError("Kimi 接口地址无效", retryAfterSeconds: 0)
            }
            let (status, respData, respHeaders) = try await AIQuotaHTTPClient.send(
                url: url,
                headers: [
                    "Authorization": "Bearer \(creds.accessToken)",
                    "Accept": "application/json"
                ],
                provider: .kimi
            )
            guard (200..<300).contains(status) else {
                throw AIQuotaParser.httpStatusError(
                    status: status,
                    provider: .kimi,
                    retryAfterHeader: respHeaders["Retry-After"] as? String,
                    responseData: respData
                )
            }
            return try AIQuotaParser.parseKimiUsage(data: respData)

        case .kiro:
            let data = try Self.readLocalFile(at: account.source, missingMessage: "未找到 Kiro 登录缓存，请先在 Kiro 中登录")
            let creds = try AIQuotaParser.parseKiroAuthFile(data: data)
            guard let url = URL(string: creds.endpointURL) else {
                throw AIQuotaError("Kiro 接口地址无效", retryAfterSeconds: 0)
            }
            var bodyObj: [String: Any] = [:]
            if let arn = creds.profileARN, !arn.isEmpty {
                bodyObj["profileArn"] = arn
            }
            let bodyData = try JSONSerialization.data(withJSONObject: bodyObj)
            let (status, respData, respHeaders) = try await AIQuotaHTTPClient.send(
                url: url,
                method: "POST",
                headers: [
                    "Authorization": "Bearer \(creds.accessToken)",
                    "Content-Type": "application/x-amz-json-1.0",
                    "X-Amz-Target": "AmazonCodeWhispererService.GetUsageLimits",
                    "Accept": "application/json"
                ],
                body: bodyData,
                provider: .kiro
            )
            guard (200..<300).contains(status) else {
                throw AIQuotaParser.httpStatusError(
                    status: status,
                    provider: .kiro,
                    retryAfterHeader: respHeaders["Retry-After"] as? String,
                    responseData: respData
                )
            }
            return try AIQuotaParser.parseKiroUsage(data: respData, expectedOwnerHash: account.keychainSlot)

        case .claudeCode:
            // Pure local read-only JSON; zero network requests.
            let usageURL = URL(fileURLWithPath: account.source)
            guard FileManager.default.isReadableFile(atPath: usageURL.path),
                  let usageData = try? Data(contentsOf: usageURL)
            else {
                throw AIQuotaError(
                    "未检测到 Claude Code 本地用量文件（~/.claude/daozai-usage.json），请先配置本地用量导出或等待下次对话生成",
                    retryAfterSeconds: 0
                )
            }
            var identityHash: String?
            if let idURL = Self.claudeCodeIdentityURL(usageURL: usageURL),
               let idData = try? Data(contentsOf: idURL) {
                identityHash = AIQuotaParser.claudeCodeIdentityHash(claudeJSONData: idData)
            }
            return try AIQuotaParser.parseClaudeCodeUsage(data: usageData, expectedIdentityHash: identityHash)

        default:
            throw AIQuotaError("不支持的本地 CLI 类型", retryAfterSeconds: 0)
        }
    }

    // MARK: - API Key & Relay Fetching

    private static func fetchAPIKeySnapshot(account: AIQuotaAccount, secret: String) async throws -> AIQuotaSnapshot {
        switch account.provider {
        case .deepseek:
            guard let url = URL(string: "https://api.deepseek.com/user/balance") else {
                throw AIQuotaError("DeepSeek 地址无效", retryAfterSeconds: 0)
            }
            let (status, data, headers) = try await AIQuotaHTTPClient.send(
                url: url,
                headers: ["Authorization": "Bearer \(secret)", "Accept": "application/json"],
                provider: .deepseek
            )
            guard (200..<300).contains(status) else {
                throw AIQuotaParser.httpStatusError(
                    status: status,
                    provider: .deepseek,
                    retryAfterHeader: headers["Retry-After"] as? String,
                    responseData: data
                )
            }
            return try AIQuotaParser.parseDeepSeek(data: data)

        case .glm:
            let region = try AIQuotaURLValidator.validateRegion(account.source)
            let urlStr = region == "global"
                ? "https://api.z.ai/api/monitor/usage/quota/limit"
                : "https://open.bigmodel.cn/api/monitor/usage/quota/limit"
            guard let url = URL(string: urlStr) else {
                throw AIQuotaError("GLM 接口地址无效", retryAfterSeconds: 0)
            }
            // GLM uses raw Authorization header without Bearer prefix.
            let (status, data, _) = try await AIQuotaHTTPClient.send(
                url: url,
                headers: ["Authorization": secret, "Accept": "application/json"],
                provider: .glm
            )
            return try AIQuotaParser.parseGLM(data: data, httpStatus: status)

        case .minimax:
            let region = try AIQuotaURLValidator.validateRegion(account.source)
            let urlStr = region == "global"
                ? "https://api.minimax.io/v1/token_plan/remains"
                : "https://api.minimax.cn/v1/token_plan/remains"
            guard let url = URL(string: urlStr) else {
                throw AIQuotaError("MiniMax 接口地址无效", retryAfterSeconds: 0)
            }
            let (status, data, headers) = try await AIQuotaHTTPClient.send(
                url: url,
                headers: [
                    "Authorization": "Bearer \(secret)",
                    "Content-Type": "application/json",
                    "Accept": "application/json"
                ],
                provider: .minimax
            )
            guard (200..<300).contains(status) else {
                throw AIQuotaParser.httpStatusError(
                    status: status,
                    provider: .minimax,
                    retryAfterHeader: headers["Retry-After"] as? String,
                    responseData: data
                )
            }
            return try AIQuotaParser.parseMiniMax(data: data)

        case .openCodeGo:
            guard let url = URL(string: "https://opencode.ai/zen/go/v1/usage") else {
                throw AIQuotaError("OpenCode Go 地址无效", retryAfterSeconds: 0)
            }
            let (status, data, headers) = try await AIQuotaHTTPClient.send(
                url: url,
                headers: ["Authorization": "Bearer \(secret)", "Accept": "application/json"],
                provider: .openCodeGo
            )
            guard (200..<300).contains(status) else {
                throw AIQuotaParser.httpStatusError(
                    status: status,
                    provider: .openCodeGo,
                    retryAfterHeader: headers["Retry-After"] as? String,
                    responseData: data
                )
            }
            return try AIQuotaParser.parseOpenCodeGo(data: data)

        case .newApi:
            let base = try AIQuotaURLValidator.validateRelayBaseURL(account.source)
            if let uidStr = account.userID, !uidStr.isEmpty, let expectedUID = UInt64(uidStr) {
                guard let selfURL = URL(string: AIQuotaURLValidator.relayEndpointURL(baseURL: base, path: "/api/user/self")) else {
                    throw AIQuotaError("站点地址无效", retryAfterSeconds: 0)
                }
                let (status, userData, headers) = try await AIQuotaHTTPClient.send(
                    url: selfURL,
                    headers: [
                        "Authorization": "Bearer \(secret)",
                        "New-Api-User": uidStr,
                        "Accept": "application/json"
                    ],
                    provider: .newApi
                )
                guard (200..<300).contains(status) else {
                    let mapped = AIQuotaParser.httpStatusError(
                        status: status,
                        provider: .newApi,
                        retryAfterHeader: headers["Retry-After"] as? String,
                        responseData: userData
                    )
                    if status == 401 {
                        throw AIQuotaError("用户认证失败（401），请核对 Access Token 和用户 ID；API Key 无法读取账户余额", retryAfterSeconds: 0)
                    }
                    throw mapped
                }
                var statusData: Data?
                if let statusURL = URL(string: AIQuotaURLValidator.relayEndpointURL(baseURL: base, path: "/api/status")) {
                    // Never send Authorization header to public /api/status endpoint.
                    if let (sCode, sBody, _) = try? await AIQuotaHTTPClient.send(
                        url: statusURL,
                        headers: ["Accept": "application/json"],
                        timeout: 6,
                        provider: .newApi
                    ), (200..<300).contains(sCode) {
                        statusData = sBody
                    }
                }
                return try AIQuotaParser.parseNewAPIUser(userData: userData, statusData: statusData, expectedUserID: expectedUID)
            } else {
                guard let url = URL(string: AIQuotaURLValidator.relayEndpointURL(baseURL: base, path: "/api/usage/token/")) else {
                    throw AIQuotaError("站点地址无效", retryAfterSeconds: 0)
                }
                let (status, data, headers) = try await AIQuotaHTTPClient.send(
                    url: url,
                    headers: ["Authorization": "Bearer \(secret)", "Accept": "application/json"],
                    provider: .newApi
                )
                guard (200..<300).contains(status) else {
                    throw AIQuotaParser.httpStatusError(
                        status: status,
                        provider: .newApi,
                        retryAfterHeader: headers["Retry-After"] as? String,
                        responseData: data
                    )
                }
                return try AIQuotaParser.parseNewAPI(data: data)
            }

        case .oneApi:
            let base = try AIQuotaURLValidator.validateRelayBaseURL(account.source)
            guard let subURL = URL(string: AIQuotaURLValidator.relayEndpointURL(baseURL: base, path: "/dashboard/billing/subscription")),
                  let usageURL = URL(string: AIQuotaURLValidator.relayEndpointURL(baseURL: base, path: "/dashboard/billing/usage"))
            else {
                throw AIQuotaError("站点地址无效", retryAfterSeconds: 0)
            }
            let (subStatus, subData, subHeaders) = try await AIQuotaHTTPClient.send(
                url: subURL,
                headers: ["Authorization": "Bearer \(secret)", "Accept": "application/json"],
                provider: .oneApi
            )
            guard (200..<300).contains(subStatus) else {
                throw AIQuotaParser.httpStatusError(
                    status: subStatus,
                    provider: .oneApi,
                    retryAfterHeader: subHeaders["Retry-After"] as? String,
                    responseData: subData
                )
            }
            let (usageStatus, usageData, usageHeaders) = try await AIQuotaHTTPClient.send(
                url: usageURL,
                headers: ["Authorization": "Bearer \(secret)", "Accept": "application/json"],
                provider: .oneApi
            )
            guard (200..<300).contains(usageStatus) else {
                throw AIQuotaParser.httpStatusError(
                    status: usageStatus,
                    provider: .oneApi,
                    retryAfterHeader: usageHeaders["Retry-After"] as? String,
                    responseData: usageData
                )
            }
            return try AIQuotaParser.parseOneAPI(subscriptionData: subData, usageData: usageData)

        case .sub2Api:
            let base = try AIQuotaURLValidator.validateRelayBaseURL(account.source)
            guard let url = URL(string: AIQuotaURLValidator.relayEndpointURL(baseURL: base, path: "/v1/usage")) else {
                throw AIQuotaError("站点地址无效", retryAfterSeconds: 0)
            }
            let (status, data, headers) = try await AIQuotaHTTPClient.send(
                url: url,
                headers: ["Authorization": "Bearer \(secret)", "Accept": "application/json"],
                provider: .sub2Api
            )
            guard (200..<300).contains(status) else {
                throw AIQuotaParser.httpStatusError(
                    status: status,
                    provider: .sub2Api,
                    retryAfterHeader: headers["Retry-After"] as? String,
                    responseData: data
                )
            }
            return try AIQuotaParser.parseSub2API(data: data)

        case .relayGeneral:
            let base = try AIQuotaURLValidator.validateRelayBaseURL(account.source)
            guard let url = URL(string: AIQuotaURLValidator.relayEndpointURL(baseURL: base, path: "/user/balance")) else {
                throw AIQuotaError("站点地址无效", retryAfterSeconds: 0)
            }
            let (status, data, headers) = try await AIQuotaHTTPClient.send(
                url: url,
                headers: ["Authorization": "Bearer \(secret)", "Accept": "application/json"],
                provider: .relayGeneral
            )
            guard (200..<300).contains(status) else {
                throw AIQuotaParser.httpStatusError(
                    status: status,
                    provider: .relayGeneral,
                    retryAfterHeader: headers["Retry-After"] as? String,
                    responseData: data
                )
            }
            return try AIQuotaParser.parseRelayGeneral(data: data)

        case .codex, .claudeCode, .kimi, .kiro:
            throw AIQuotaError("本地 CLI 账号无需 API Key", retryAfterSeconds: 0)
        }
    }

    /// Bounded relay auto-detection: max 5 requests, 15s total budget.
    /// Stops immediately on 401/403/429/3xx, explicit business failure, or broken recognized schema.
    public static func probeRelay(baseURL: String, apiKey: String) async throws -> (AIQuotaProvider, AIQuotaSnapshot) {
        let base = try AIQuotaURLValidator.validateRelayBaseURL(baseURL)
        let key = try AIQuotaURLValidator.validateAPIKey(apiKey)
        let deadline = Date().addingTimeInterval(AIQuotaHTTPClient.probeTotalBudgetSeconds)
        var requestCount = 0

        func nextJSON(path: String, provider: AIQuotaProvider) async throws -> [String: Any]? {
            if Task.isCancelled { throw AIQuotaError("已取消连接", retryAfterSeconds: 0) }
            let remaining = deadline.timeIntervalSinceNow
            guard remaining > 0.1 else {
                throw AIQuotaError("自动识别超时，请稍后重试或在设置中手动选择类型", retryAfterSeconds: 30)
            }
            guard requestCount < AIQuotaHTTPClient.maxProbeRequests else {
                throw AIQuotaError("已达到自动识别请求上限", retryAfterSeconds: 60)
            }
            requestCount += 1

            let endpointStr = AIQuotaURLValidator.relayEndpointURL(baseURL: base, path: path)
            guard let url = URL(string: endpointStr) else {
                throw AIQuotaError("站点地址无效", retryAfterSeconds: 0)
            }
            let (status, data, headers) = try await AIQuotaHTTPClient.send(
                url: url,
                headers: ["Authorization": "Bearer \(key)", "Accept": "application/json"],
                timeout: min(8.0, remaining),
                provider: provider
            )

            if status == 404 || status == 405 {
                return nil
            }
            if !(200..<300).contains(status) {
                throw AIQuotaParser.httpStatusError(
                    status: status,
                    provider: provider,
                    retryAfterHeader: headers["Retry-After"] as? String,
                    responseData: data
                )
            }
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return nil
            }
            if isExplicitFailure(obj) {
                throw AIQuotaError("站点拒绝额度查询，请核对 API Key 与查询权限", retryAfterSeconds: 60)
            }
            return obj
        }

        let candidates: [(AIQuotaProvider, String)] = [
            (.relayGeneral, "/user/balance"),
            (.newApi, "/api/usage/token/"),
            (.sub2Api, "/v1/usage"),
            (.oneApi, "/dashboard/billing/subscription")
        ]

        for (candidate, path) in candidates {
            guard let obj = try await nextJSON(path: path, provider: candidate) else { continue }
            let rawData = try JSONSerialization.data(withJSONObject: obj)
            switch candidate {
            case .relayGeneral:
                if obj["balance"] != nil {
                    return (.relayGeneral, try AIQuotaParser.parseRelayGeneral(data: rawData))
                }
            case .newApi:
                let dataDict = obj["data"] as? [String: Any]
                if (obj["object"] as? String) == "token_usage" || (dataDict?["object"] as? String) == "token_usage" {
                    return (.newApi, try AIQuotaParser.parseNewAPI(data: rawData))
                }
            case .sub2Api:
                if obj["mode"] != nil || obj["remaining"] != nil || obj["quota"] != nil {
                    return (.sub2Api, try AIQuotaParser.parseSub2API(data: rawData))
                }
            case .oneApi:
                if (obj["object"] as? String) == "billing_subscription" {
                    guard let usageObj = try await nextJSON(path: "/dashboard/billing/usage", provider: .oneApi) else {
                        throw AIQuotaError("计费额度明细不完整，请核对站点版本或手动选择类型", retryAfterSeconds: 60)
                    }
                    let usageData = try JSONSerialization.data(withJSONObject: usageObj)
                    return (.oneApi, try AIQuotaParser.parseOneAPI(subscriptionData: rawData, usageData: usageData))
                }
            default:
                break
            }
        }

        throw AIQuotaError("暂时无法自动识别额度接口，请核对站点地址或手动选择类型", retryAfterSeconds: 60)
    }

    // MARK: - Helpers & Persistence

    private static func isExplicitFailure(_ obj: [String: Any]) -> Bool {
        if let err = obj["error"], !(err is NSNull) { return true }
        for key in ["code", "success", "isValid"] {
            if let num = obj[key] as? NSNumber, CFGetTypeID(num) == CFBooleanGetTypeID(), !num.boolValue {
                return true
            }
        }
        return false
    }

    private static func validatedSource(provider: AIQuotaProvider, rawSource: String) throws -> String {
        if provider.isRelayProvider {
            return try AIQuotaURLValidator.validateRelayBaseURL(rawSource)
        }
        if provider.supportsRegion {
            return try AIQuotaURLValidator.validateRegion(rawSource)
        }
        return ""
    }

    private static func readLocalFile(at path: String, missingMessage: String) throws -> Data {
        guard FileManager.default.isReadableFile(atPath: path),
              let data = try? Data(contentsOf: URL(fileURLWithPath: path))
        else {
            throw AIQuotaError(missingMessage, retryAfterSeconds: 0)
        }
        return data
    }

    private static func claudeCodeUsageURL() -> URL {
        let dir: URL
        if let custom = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"], !custom.isEmpty {
            dir = URL(fileURLWithPath: custom, isDirectory: true)
        } else {
            dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude", isDirectory: true)
        }
        return dir.appendingPathComponent("daozai-usage.json")
    }

    private static func claudeCodeIdentityURL(usageURL: URL) -> URL? {
        let dir = usageURL.deletingLastPathComponent()
        let direct = dir.appendingPathComponent(".claude.json")
        if FileManager.default.isReadableFile(atPath: direct.path) { return direct }
        if dir.lastPathComponent == ".claude" {
            let sibling = dir.deletingLastPathComponent().appendingPathComponent(".claude.json")
            if FileManager.default.isReadableFile(atPath: sibling.path) { return sibling }
        }
        let homeCandidate = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude.json")
        return FileManager.default.isReadableFile(atPath: homeCandidate.path) ? homeCandidate : nil
    }

    private func ensureValidSelectedAccount() {
        if selectedAccountID.isEmpty || !accounts.contains(where: { $0.id == selectedAccountID }) {
            selectedAccountID = accounts.first(where: \.enabled)?.id ?? accounts.first?.id ?? ""
        }
    }

    private func persistConfig() {
        guard !previewMode else { return }
        let config = AIQuotaStoreConfig(selectedAccountID: selectedAccountID, accounts: accounts)
        let dir = configURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(config) {
            try? data.write(to: configURL, options: .atomic)
        }
    }

    private static func loadConfig(from url: URL) -> AIQuotaStoreConfig? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(AIQuotaStoreConfig.self, from: data)
    }
}
