import Foundation
import SwiftUI
import Network
import DaozaiCore

// MARK: - Pure Network.framework IMAP4rev1 Client

private enum IMAPCommandRejected: Error {
    case no(String)
    case bad(String)

    var message: String {
        switch self {
        case .no(let detail): return detail.isEmpty ? "服务器拒绝操作" : detail
        case .bad(let detail): return detail.isEmpty ? "服务器不支持该操作" : detail
        }
    }
}

private final class IMAPContinuationGate<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T, Error>?
    private var timeoutWork: DispatchWorkItem?

    init(_ continuation: CheckedContinuation<T, Error>) {
        self.continuation = continuation
    }

    func armTimeout(seconds: TimeInterval, queue: DispatchQueue, onTimeout: @escaping () -> Void) {
        let work = DispatchWorkItem {
            onTimeout()
        }
        lock.lock()
        self.timeoutWork = work
        lock.unlock()
        queue.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    func resume(with result: Result<T, Error>) {
        lock.lock()
        let cont = continuation
        continuation = nil
        let work = timeoutWork
        timeoutWork = nil
        lock.unlock()
        work?.cancel()
        cont?.resume(with: result)
    }
}

private final class IMAPClientSession: @unchecked Sendable {
    static let operationTimeoutSeconds: TimeInterval = 20.0

    private let endpoint: MailEndpoint
    private let queue: DispatchQueue
    private let stateLock = NSLock()
    private var connection: NWConnection?
    private var wireBuffer = IMAPWireBuffer()
    private var frameQueue: [IMAPResponseFrame] = []
    private var tagCounter = 0
    private var isInvalidated = false
    private(set) var capabilities: Set<String> = []

    init(endpoint: MailEndpoint) {
        self.endpoint = endpoint
        self.queue = DispatchQueue(label: "com.daozai.imap-session.\(UUID().uuidString)")
    }

    deinit {
        invalidate()
    }

    func nextTag() -> String {
        tagCounter += 1
        return "a\(tagCounter)"
    }

    private func currentConnection() -> NWConnection? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return isInvalidated ? nil : connection
    }

    func invalidate() {
        let conn: NWConnection?
        stateLock.lock()
        if isInvalidated {
            conn = nil
        } else {
            isInvalidated = true
            conn = connection
            connection = nil
        }
        stateLock.unlock()
        conn?.stateUpdateHandler = nil
        conn?.cancel()
    }

    private func setConnection(_ conn: NWConnection) -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        if isInvalidated { return false }
        self.connection = conn
        return true
    }

    func connect() async throws {
        guard let port = NWEndpoint.Port(rawValue: UInt16(endpoint.port)) else {
            throw MailError.insecurePortRejected
        }

        let tlsOptions = NWProtocolTLS.Options()
        sec_protocol_options_set_min_tls_protocol_version(tlsOptions.securityProtocolOptions, .TLSv12)
        let tcpOptions = NWProtocolTCP.Options()
        tcpOptions.connectionTimeout = Int(Self.operationTimeoutSeconds)
        let parameters = NWParameters(tls: tlsOptions, tcp: tcpOptions)

        let conn = NWConnection(host: NWEndpoint.Host(endpoint.host), port: port, using: parameters)
        guard setConnection(conn) else {
            conn.cancel()
            throw MailError.connectionLost("连接已关闭")
        }

        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            let gate = IMAPContinuationGate(cont)
            gate.armTimeout(seconds: Self.operationTimeoutSeconds, queue: self.queue) { [weak self] in
                self?.invalidate()
                gate.resume(with: .failure(MailError.connectionLost("连接邮箱超时（20s）")))
            }

            conn.stateUpdateHandler = { [weak self] state in
                switch state {
                case .ready:
                    conn.stateUpdateHandler = { [weak self] lateState in
                        if case .failed = lateState {
                            self?.invalidate()
                        } else if case .cancelled = lateState {
                            self?.invalidate()
                        }
                    }
                    gate.resume(with: .success(()))
                case .failed:
                    self?.invalidate()
                    gate.resume(with: .failure(MailError.connectionLost("TLS 连接失败，请检查网络或服务器配置")))
                case .cancelled:
                    self?.invalidate()
                    gate.resume(with: .failure(MailError.connectionLost("连接已取消")))
                case .waiting(let err):
                    if case .posix(let code) = err, code == .ECONNREFUSED {
                        self?.invalidate()
                        gate.resume(with: .failure(MailError.connectionLost("邮箱服务器拒绝连接")))
                    }
                default:
                    break
                }
            }
            conn.start(queue: self.queue)
        }

        // Consume initial server greeting (* OK / * PREAUTH / * BYE)
        let greeting = try await readNextFrame()
        if IMAPProtocolCodec.isByeResponse(greeting) {
            invalidate()
            throw MailError.connectionLost("服务器拒绝了本次连接")
        }
        capabilities.formUnion(IMAPProtocolCodec.parseCapabilities(from: [greeting]))
    }

    func sendRaw(_ data: Data) async throws {
        guard let conn = currentConnection() else {
            throw MailError.connectionLost("连接已断开")
        }
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            let gate = IMAPContinuationGate(cont)
            gate.armTimeout(seconds: Self.operationTimeoutSeconds, queue: self.queue) { [weak self] in
                self?.invalidate()
                gate.resume(with: .failure(MailError.connectionLost("发送指令超时（20s）")))
            }
            conn.send(content: data, completion: .contentProcessed { [weak self] error in
                if error != nil {
                    self?.invalidate()
                    gate.resume(with: .failure(MailError.connectionLost("网络发送失败")))
                } else {
                    gate.resume(with: .success(()))
                }
            })
        }
    }

    func readNextFrame() async throws -> IMAPResponseFrame {
        if !frameQueue.isEmpty {
            return frameQueue.removeFirst()
        }
        guard currentConnection() != nil else {
            throw MailError.connectionLost("连接已断开")
        }

        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<IMAPResponseFrame, Error>) in
            let gate = IMAPContinuationGate(cont)
            gate.armTimeout(seconds: Self.operationTimeoutSeconds, queue: self.queue) { [weak self] in
                self?.invalidate()
                gate.resume(with: .failure(MailError.connectionLost("读取服务器响应超时（20s）")))
            }

            func receiveMore() {
                guard let activeConn = self.currentConnection() else {
                    gate.resume(with: .failure(MailError.connectionLost("连接已断开")))
                    return
                }
                activeConn.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] content, _, isComplete, error in
                    guard let self else {
                        gate.resume(with: .failure(MailError.connectionLost("会话已释放")))
                        return
                    }
                    guard self.currentConnection() != nil else {
                        gate.resume(with: .failure(MailError.connectionLost("连接已断开")))
                        return
                    }
                    if error != nil {
                        self.invalidate()
                        gate.resume(with: .failure(MailError.connectionLost("接收邮箱响应中断")))
                        return
                    }
                    if let chunk = content, !chunk.isEmpty {
                        do {
                            let frames = try self.wireBuffer.append(chunk)
                            self.frameQueue.append(contentsOf: frames)
                        } catch {
                            self.invalidate()
                            gate.resume(with: .failure(error))
                            return
                        }
                    }
                    if !self.frameQueue.isEmpty {
                        let next = self.frameQueue.removeFirst()
                        gate.resume(with: .success(next))
                        return
                    }
                    if isComplete {
                        do {
                            try self.wireBuffer.assertSynchronizedAtEOF()
                            self.invalidate()
                            gate.resume(with: .failure(MailError.connectionLost("服务器关闭了连接")))
                        } catch {
                            self.invalidate()
                            gate.resume(with: .failure(error))
                        }
                        return
                    }
                    receiveMore()
                }
            }

            receiveMore()
        }
    }

    @discardableResult
    func runTaggedCommand(tag: String, command: Data) async throws -> [IMAPResponseFrame] {
        try await sendRaw(command)
        var untagged: [IMAPResponseFrame] = []
        while true {
            let frame = try await readNextFrame()
            if IMAPProtocolCodec.isByeResponse(frame) {
                invalidate()
                throw MailError.connectionLost("服务器断开了连接")
            }
            if let status = IMAPProtocolCodec.parseTaggedStatus(frame, expectedTag: tag) {
                capabilities.formUnion(IMAPProtocolCodec.parseCapabilities(from: untagged + [frame]))
                switch status {
                case .ok:
                    return untagged
                case .no(let detail):
                    throw IMAPCommandRejected.no(detail)
                case .bad(let detail):
                    throw IMAPCommandRejected.bad(detail)
                case .tagMismatch:
                    invalidate()
                    throw MailError.protocolError("IMAP 响应标签不匹配")
                }
            }
            untagged.append(frame)
        }
    }

    func sendPreLoginIDIfNeeded(provider: MailProvider) async throws {
        guard provider.needsPreLoginID else { return }
        let tag = nextTag()
        do {
            _ = try await runTaggedCommand(tag: tag, command: IMAPProtocolCodec.idCommand(tag: tag))
        } catch is IMAPCommandRejected {
            // Non-fatal if a compatible server rejects ID
        }
    }

    func login(password: String) async throws {
        let tag = nextTag()
        let segments = IMAPProtocolCodec.loginCommandSegments(
            tag: tag,
            username: endpoint.username,
            password: password
        )
        guard let first = segments.first else {
            throw MailError.invalidConfiguration("登录命令生成失败")
        }

        try await sendRaw(first)
        var untagged: [IMAPResponseFrame] = []

        for nextChunk in segments.dropFirst() {
            while true {
                let frame = try await readNextFrame()
                if IMAPProtocolCodec.isByeResponse(frame) {
                    invalidate()
                    throw MailError.connectionLost("服务器在登录时断开连接")
                }
                if IMAPProtocolCodec.isContinuation(frame) {
                    break
                }
                if let status = IMAPProtocolCodec.parseTaggedStatus(frame, expectedTag: tag) {
                    switch status {
                    case .no, .bad:
                        throw MailError.authRejected("邮箱账号或授权码认证失败，请核对凭据")
                    case .ok:
                        break
                    case .tagMismatch:
                        invalidate()
                        throw MailError.protocolError("IMAP 登录响应标签不匹配")
                    }
                }
                untagged.append(frame)
            }
            try await sendRaw(nextChunk)
        }

        while true {
            let frame = try await readNextFrame()
            if IMAPProtocolCodec.isByeResponse(frame) {
                invalidate()
                throw MailError.connectionLost("服务器断开了连接")
            }
            if let status = IMAPProtocolCodec.parseTaggedStatus(frame, expectedTag: tag) {
                capabilities.formUnion(IMAPProtocolCodec.parseCapabilities(from: untagged + [frame]))
                switch status {
                case .ok:
                    return
                case .no, .bad:
                    throw MailError.authRejected("邮箱账号或授权码认证失败，请核对凭据")
                case .tagMismatch:
                    invalidate()
                    throw MailError.protocolError("IMAP 登录响应标签不匹配")
                }
            }
            untagged.append(frame)
        }
    }

    func ensureCapabilities() async throws {
        if !capabilities.isEmpty { return }
        let tag = nextTag()
        do {
            let frames = try await runTaggedCommand(tag: tag, command: IMAPProtocolCodec.capabilityCommand(tag: tag))
            capabilities.formUnion(IMAPProtocolCodec.parseCapabilities(from: frames))
        } catch is IMAPCommandRejected {
            // Leave empty if rejected
        }
    }

    func openMailbox(name: String, readOnly: Bool) async throws -> (uidValidity: UInt32, exists: Int) {
        let tag = nextTag()
        let cmd = readOnly
            ? IMAPProtocolCodec.examineCommand(tag: tag, mailbox: name)
            : IMAPProtocolCodec.selectCommand(tag: tag, mailbox: name)
        let frames: [IMAPResponseFrame]
        do {
            frames = try await runTaggedCommand(tag: tag, command: cmd)
        } catch let rejected as IMAPCommandRejected {
            throw MailError.protocolError("打开邮件文件夹失败：\(rejected.message)")
        }
        guard let validity = IMAPProtocolCodec.parseUIDValidity(from: frames), validity > 0 else {
            throw MailError.protocolError("邮箱未提供稳定的 UIDVALIDITY，暂不能安全同步")
        }
        let exists = IMAPProtocolCodec.parseExistsCount(from: frames) ?? 0
        return (validity, exists)
    }

    func logoutSafely() async {
        guard currentConnection() != nil else { return }
        let tag = nextTag()
        _ = try? await runTaggedCommand(tag: tag, command: IMAPProtocolCodec.logoutCommand(tag: tag))
        invalidate()
    }
}

// MARK: - Mail Store

@MainActor
public final class MailStore: ObservableObject {
    @Published public var accounts: [MailAccount] = []
    @Published public var messages: [MailMessage] = []
    @Published public var selectedMessage: MailMessage? = nil
    @Published public var statuses: [String: String] = [:]
    @Published public var isSyncing: Bool = false
    @Published public var unreadCount: Int = 0
    @Published public var activeFreshCode: (code: String, account: String, subject: String)? = nil

    private let previewMode: Bool
    private let vault: SecretVault
    private let accountsURL: URL

    /// In-memory body cache keyed by `accountID|uidValidity|uid` (bodies are NEVER written to disk).
    private var messageCache: [String: [UInt32: MailMessage]] = [:]
    private var accountUIDValidity: [String: UInt32] = [:]
    private var notifiedCodeKeys: Set<String> = []
    private var activeSyncTask: Task<Void, Never>?
    private var activeAccountTasks: Set<String> = []

    public init(
        previewMode: Bool = false,
        vault: SecretVault = KeychainSecretVault.shared,
        accountsURL: URL = DaozaiStorage.fileURL("mail-accounts.json")
    ) {
        self.previewMode = previewMode
        self.vault = vault
        self.accountsURL = accountsURL

        guard !previewMode else { return }
        if let loaded = Self.loadAccounts(from: accountsURL) {
            self.accounts = loaded
        }
    }

    // MARK: - Public Actions

    public func syncAll() {
        guard !previewMode else { return }
        if activeSyncTask != nil { return }
        let enabled = accounts.filter(\.enabled)
        guard !enabled.isEmpty else {
            isSyncing = false
            return
        }

        isSyncing = true
        activeSyncTask = Task { [weak self] in
            guard let self else { return }
            defer {
                self.isSyncing = false
                self.activeSyncTask = nil
            }
            for account in enabled {
                if Task.isCancelled { break }
                await self.syncAccount(account)
            }
        }
    }

    public func markRead(_ message: MailMessage, seen: Bool) {
        guard !previewMode else { return }
        guard let account = accountForMessage(message) else { return }

        Task { [weak self] in
            guard let self else { return }
            let accountKey = account.id.uuidString
            guard !self.activeAccountTasks.contains(accountKey) else { return }
            self.activeAccountTasks.insert(accountKey)
            defer { self.activeAccountTasks.remove(accountKey) }

            do {
                let endpoint = try account.validatedEndpoint()
                guard let password = self.vault.load(service: KeychainService.mail, account: account.credentialKey),
                      !password.isEmpty
                else {
                    throw MailError.authRejected("未找到邮箱授权码，请在设置中重新填写")
                }

                let session = IMAPClientSession(endpoint: endpoint)
                defer { session.invalidate() }
                try await session.connect()
                try await session.sendPreLoginIDIfNeeded(provider: account.provider)
                try await session.login(password: password)

                let (validity, _) = try await session.openMailbox(name: "INBOX", readOnly: false)
                guard message.uidValidity == 0 || validity == message.uidValidity else {
                    throw MailError.uidValidityChanged
                }

                let searchTag = session.nextTag()
                let searchFrames = try await session.runTaggedCommand(
                    tag: searchTag,
                    command: IMAPProtocolCodec.uidSearchCommand(tag: searchTag, criteria: "UID \(message.uid)")
                )
                let foundUIDs = IMAPProtocolCodec.parseUIDSearchResults(from: searchFrames)
                guard foundUIDs.contains(message.uid) else {
                    throw MailError.protocolError("这封邮件已被其他客户端移走，请刷新")
                }

                let storeTag = session.nextTag()
                _ = try await session.runTaggedCommand(
                    tag: storeTag,
                    command: IMAPProtocolCodec.uidStoreSeenCommand(tag: storeTag, uids: [message.uid], seen: seen)
                )
                await session.logoutSafely()

                self.updateLocalMessageSeen(message, seen: seen)
                self.statuses[accountKey] = "已同步"
            } catch let err as MailError {
                self.statuses[accountKey] = err.errorDescription ?? "操作失败"
            } catch let rejected as IMAPCommandRejected {
                self.statuses[accountKey] = "服务器拒绝操作：\(rejected.message)"
            } catch {
                self.statuses[accountKey] = "更新已读状态失败，请刷新后重试"
            }
        }
    }

    public func moveToTrash(_ message: MailMessage) {
        guard !previewMode else { return }
        guard let account = accountForMessage(message) else { return }

        Task { [weak self] in
            guard let self else { return }
            let accountKey = account.id.uuidString
            guard !self.activeAccountTasks.contains(accountKey) else { return }
            self.activeAccountTasks.insert(accountKey)
            defer { self.activeAccountTasks.remove(accountKey) }

            do {
                let endpoint = try account.validatedEndpoint()
                guard let password = self.vault.load(service: KeychainService.mail, account: account.credentialKey),
                      !password.isEmpty
                else {
                    throw MailError.authRejected("未找到邮箱授权码，请在设置中重新填写")
                }

                let session = IMAPClientSession(endpoint: endpoint)
                defer { session.invalidate() }
                try await session.connect()
                try await session.sendPreLoginIDIfNeeded(provider: account.provider)
                try await session.login(password: password)
                try await session.ensureCapabilities()

                let listTag = session.nextTag()
                let listFrames = try await session.runTaggedCommand(
                    tag: listTag,
                    command: IMAPProtocolCodec.listCommand(tag: listTag)
                )
                let entries = IMAPProtocolCodec.parseListEntries(from: listFrames)
                guard let trashFolder = IMAPProtocolCodec.resolveTrashFolder(from: entries) else {
                    throw MailError.trashFolderNotFound
                }

                let (validity, _) = try await session.openMailbox(name: "INBOX", readOnly: false)
                guard message.uidValidity == 0 || validity == message.uidValidity else {
                    throw MailError.uidValidityChanged
                }

                let searchTag = session.nextTag()
                let searchFrames = try await session.runTaggedCommand(
                    tag: searchTag,
                    command: IMAPProtocolCodec.uidSearchCommand(tag: searchTag, criteria: "UID \(message.uid)")
                )
                let foundUIDs = IMAPProtocolCodec.parseUIDSearchResults(from: searchFrames)
                guard foundUIDs.contains(message.uid) else {
                    throw MailError.protocolError("这封邮件已被其他客户端移走，请刷新")
                }

                let moveCommands = IMAPProtocolCodec.moveToFolderCommands(
                    nextTag: { session.nextTag() },
                    uid: message.uid,
                    destination: trashFolder,
                    capabilities: session.capabilities
                )
                for cmd in moveCommands {
                    let cmdText = String(decoding: cmd, as: UTF8.self)
                    let tag = String(cmdText.split(separator: " ", maxSplits: 1).first ?? "")
                    _ = try await session.runTaggedCommand(tag: tag, command: cmd)
                }
                await session.logoutSafely()

                self.removeLocalMessage(message)
                self.statuses[accountKey] = "已移入回收站"
            } catch let err as MailError {
                self.statuses[accountKey] = err.errorDescription ?? "移动失败"
            } catch let rejected as IMAPCommandRejected {
                self.statuses[accountKey] = "移入回收站失败：\(rejected.message)"
            } catch {
                self.statuses[accountKey] = "移入回收站失败，请刷新后重试"
            }
        }
    }

    public func testConnection(_ account: MailAccount, password: String) async -> Result<String, Error> {
        let trimmedPass = password.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPass.isEmpty else {
            return .failure(MailError.invalidConfiguration("请输入邮箱授权码或应用专用密码"))
        }
        do {
            let endpoint = try account.validatedEndpoint()
            let session = IMAPClientSession(endpoint: endpoint)
            defer { session.invalidate() }
            try await session.connect()
            try await session.sendPreLoginIDIfNeeded(provider: account.provider)
            try await session.login(password: trimmedPass)
            let (_, exists) = try await session.openMailbox(name: "INBOX", readOnly: true)
            await session.logoutSafely()
            return .success("连接成功，收件箱共有 \(exists) 封邮件")
        } catch let rejected as IMAPCommandRejected {
            return .failure(MailError.protocolError("服务器拒绝请求：\(rejected.message)"))
        } catch {
            return .failure(error)
        }
    }

    public func addAccount(_ account: MailAccount, password: String) throws {
        _ = try account.validatedEndpoint()
        let trimmedPass = password.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPass.isEmpty else {
            throw MailError.invalidConfiguration("请输入邮箱授权码或应用专用密码")
        }

        if !previewMode {
            try vault.save(service: KeychainService.mail, account: account.credentialKey, secret: trimmedPass)
        }

        if let idx = accounts.firstIndex(where: { $0.id == account.id || $0.credentialKey == account.credentialKey }) {
            accounts[idx] = account
        } else {
            accounts.append(account)
        }
        persistAccounts()
        if account.enabled {
            syncAll()
        }
    }

    public func removeAccount(id: String) {
        if let uuid = UUID(uuidString: id) {
            removeAccount(id: uuid)
        } else if let account = accounts.first(where: { $0.id.uuidString == id }) {
            removeAccount(id: account.id)
        }
    }

    public func removeAccount(id: UUID) {
        guard let idx = accounts.firstIndex(where: { $0.id == id }) else { return }
        let removed = accounts.remove(at: idx)
        let accountKey = removed.id.uuidString
        statuses.removeValue(forKey: accountKey)
        messageCache.removeValue(forKey: accountKey)
        accountUIDValidity.removeValue(forKey: accountKey)
        messages.removeAll { $0.accountEmail.caseInsensitiveCompare(removed.email) == .orderedSame }
        if let sel = selectedMessage, sel.accountEmail.caseInsensitiveCompare(removed.email) == .orderedSame {
            selectedMessage = nil
        }
        recomputeUnreadAndCodes()
        persistAccounts()

        if !previewMode {
            let stillReferenced = accounts.contains { $0.credentialKey == removed.credentialKey }
            if !stillReferenced {
                try? vault.delete(service: KeychainService.mail, account: removed.credentialKey)
            }
        }
    }

    public func toggleAccountEnabled(id: UUID) {
        guard let idx = accounts.firstIndex(where: { $0.id == id }) else { return }
        accounts[idx].enabled.toggle()
        persistAccounts()
        if !accounts[idx].enabled {
            let email = accounts[idx].email
            messages.removeAll { $0.accountEmail.caseInsensitiveCompare(email) == .orderedSame }
            recomputeUnreadAndCodes()
        } else {
            syncAll()
        }
    }

    public func selectMessage(_ message: MailMessage?) {
        selectedMessage = message
    }

    public func dismissFreshCode() {
        activeFreshCode = nil
    }

    // MARK: - IMAP Sync Implementation

    private func syncAccount(_ account: MailAccount) async {
        let accountKey = account.id.uuidString
        guard !activeAccountTasks.contains(accountKey) else { return }
        activeAccountTasks.insert(accountKey)
        defer { activeAccountTasks.remove(accountKey) }

        do {
            let endpoint = try account.validatedEndpoint()
            guard let password = vault.load(service: KeychainService.mail, account: account.credentialKey),
                  !password.isEmpty
            else {
                throw MailError.authRejected("未找到邮箱授权码，请在设置中重新填写")
            }

            let session = IMAPClientSession(endpoint: endpoint)
            defer { session.invalidate() }
            try await session.connect()
            try await session.sendPreLoginIDIfNeeded(provider: account.provider)
            try await session.login(password: password)

            let (validity, exists) = try await session.openMailbox(name: "INBOX", readOnly: true)
            if accountUIDValidity[accountKey] != validity {
                messageCache[accountKey] = [:]
                accountUIDValidity[accountKey] = validity
            }

            var cachedForAccount = messageCache[accountKey] ?? [:]
            var syncedMessages: [MailMessage] = []

            if exists > 0, let seqRange = IMAPProtocolCodec.recentSequenceRange(exists: exists, maxCount: 30) {
                let flagsTag = session.nextTag()
                let flagsFrames = try await session.runTaggedCommand(
                    tag: flagsTag,
                    command: IMAPProtocolCodec.fetchUIDFlagsCommand(tag: flagsTag, sequenceRange: seqRange)
                )
                let summaries = IMAPProtocolCodec.parseFetchSummaries(from: flagsFrames)
                    .filter { !$0.deleted && $0.uid > 0 }
                    .sorted { $0.uid > $1.uid }

                let currentUIDSet = Set(summaries.map(\.uid))
                cachedForAccount = cachedForAccount.filter { currentUIDSet.contains($0.key) }

                for summary in summaries {
                    if var existing = cachedForAccount[summary.uid] {
                        existing.seen = summary.seen
                        cachedForAccount[summary.uid] = existing
                        syncedMessages.append(existing)
                    } else if let fetched = try await fetchSingleMessage(
                        session: session,
                        uid: summary.uid,
                        uidValidity: validity,
                        seen: summary.seen,
                        account: account
                    ) {
                        cachedForAccount[summary.uid] = fetched
                        syncedMessages.append(fetched)
                    }
                }
            } else {
                cachedForAccount = [:]
            }

            await session.logoutSafely()

            messageCache[accountKey] = cachedForAccount
            replaceMessages(for: account, with: syncedMessages)
            statuses[accountKey] = "已同步（\(syncedMessages.count) 封）"
        } catch let err as MailError {
            statuses[accountKey] = err.errorDescription ?? "同步失败"
        } catch let rejected as IMAPCommandRejected {
            statuses[accountKey] = "服务器拒绝读取：\(rejected.message)"
        } catch {
            statuses[accountKey] = "同步失败，请稍后重试"
        }
    }

    private func fetchSingleMessage(
        session: IMAPClientSession,
        uid: UInt32,
        uidValidity: UInt32,
        seen: Bool,
        account: MailAccount
    ) async throws -> MailMessage? {
        let structTag = session.nextTag()
        do {
            let frames = try await session.runTaggedCommand(
                tag: structTag,
                command: IMAPProtocolCodec.uidFetchStructureAndHeaderCommand(tag: structTag, uid: uid)
            )
            guard let bodyInfo = IMAPProtocolCodec.parseFetchBody(from: frames, targetUID: uid),
                  let bodyStructureRaw = bodyInfo.bodyStructureRaw,
                  let headerData = bodyInfo.sections["HEADER"]
            else {
                return try await fetchLegacyMessage(
                    session: session,
                    uid: uid,
                    uidValidity: uidValidity,
                    seen: seen,
                    account: account
                )
            }

            let partPaths = IMAPProtocolCodec.parseBodyStructurePartPaths(bodyStructureRaw)
            if partPaths.isEmpty {
                return try await fetchLegacyMessage(
                    session: session,
                    uid: uid,
                    uidValidity: uidValidity,
                    seen: seen,
                    account: account
                )
            }

            var parsed = MIMEParser.parseMessage(raw: headerData)
            for path in partPaths {
                let section = path.map(String.init).joined(separator: ".")
                let partTag = session.nextTag()
                let partFrames: [IMAPResponseFrame]
                do {
                    partFrames = try await session.runTaggedCommand(
                        tag: partTag,
                        command: IMAPProtocolCodec.uidFetchPartCommand(tag: partTag, uid: uid, partPath: section)
                    )
                } catch is IMAPCommandRejected {
                    return try await fetchLegacyMessage(
                        session: session,
                        uid: uid,
                        uidValidity: uidValidity,
                        seen: seen,
                        account: account
                    )
                }

                guard let partFetch = IMAPProtocolCodec.parseFetchBody(from: partFrames, targetUID: uid),
                      let partMime = partFetch.sections["\(section).MIME"],
                      let partBody = partFetch.sections[section]
                else {
                    return try await fetchLegacyMessage(
                        session: session,
                        uid: uid,
                        uidValidity: uidValidity,
                        seen: seen,
                        account: account
                    )
                }

                let partParsed = MIMEParser.parsePart(mimeHeaderData: partMime, bodyData: partBody)
                parsed.plainBody += partParsed.plainBody
                parsed.htmlBody += partParsed.htmlBody
                parsed.calendarBody += partParsed.calendarBody
                parsed.emphasized.append(contentsOf: partParsed.emphasized)
            }

            if !parsed.plainBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                parsed.emphasized = []
            } else if !parsed.htmlBody.isEmpty {
                parsed.emphasized = MailBodyFormatter.emphasizedSegments(in: parsed.htmlBody)
            }

            return buildMailMessage(
                parsed: parsed,
                uid: uid,
                uidValidity: uidValidity,
                internalDate: bodyInfo.internalDate,
                seen: seen,
                account: account
            )
        } catch is IMAPCommandRejected {
            return try await fetchLegacyMessage(
                session: session,
                uid: uid,
                uidValidity: uidValidity,
                seen: seen,
                account: account
            )
        }
    }

    private func fetchLegacyMessage(
        session: IMAPClientSession,
        uid: UInt32,
        uidValidity: UInt32,
        seen: Bool,
        account: MailAccount
    ) async throws -> MailMessage? {
        let tag = session.nextTag()
        let frames: [IMAPResponseFrame]
        do {
            frames = try await session.runTaggedCommand(
                tag: tag,
                command: IMAPProtocolCodec.uidFetchLegacyCommand(tag: tag, uid: uid)
            )
        } catch is IMAPCommandRejected {
            return nil
        }

        guard let fetched = IMAPProtocolCodec.parseFetchBody(from: frames, targetUID: uid),
              let header = fetched.sections["HEADER"]
        else {
            return nil
        }

        var raw = header
        raw.append(Data("\r\n".utf8))
        if let text = fetched.sections["TEXT"] {
            raw.append(text)
        }
        let parsed = MIMEParser.parseMessage(raw: raw)
        return buildMailMessage(
            parsed: parsed,
            uid: uid,
            uidValidity: uidValidity,
            internalDate: fetched.internalDate,
            seen: seen,
            account: account
        )
    }

    private func buildMailMessage(
        parsed: MailParsedMessage,
        uid: UInt32,
        uidValidity: UInt32,
        internalDate: Date?,
        seen: Bool,
        account: MailAccount
    ) -> MailMessage {
        let bodyForOTP: String
        if !parsed.plainBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            bodyForOTP = parsed.plainBody
        } else if !parsed.htmlBody.isEmpty {
            bodyForOTP = MailBodyFormatter.htmlToText(parsed.htmlBody)
        } else {
            bodyForOTP = parsed.calendarBody
        }

        let from = parsed.from.isEmpty ? account.email : parsed.from
        let subject = parsed.subject.isEmpty ? "（无主题）" : parsed.subject
        let code = MailOTPExtractor.extract(
            subject: subject,
            body: bodyForOTP,
            emphasized: parsed.emphasized
        )?.code
        let links = MailBodyFormatter.extractLinks(html: parsed.htmlBody, plain: parsed.plainBody)
        let timeText = internalDate.map { Self.formatMessageTime($0) } ?? ""

        return MailMessage(
            uid: uid,
            uidValidity: uidValidity,
            accountEmail: account.email,
            from: from,
            subject: subject,
            receivedAt: internalDate,
            timeText: timeText,
            seen: seen,
            code: code,
            plainBody: parsed.plainBody,
            htmlBody: parsed.htmlBody,
            links: links
        )
    }

    // MARK: - In-Memory State Management

    private func replaceMessages(for account: MailAccount, with newMessages: [MailMessage]) {
        var remaining = messages.filter { $0.accountEmail.caseInsensitiveCompare(account.email) != .orderedSame }
        remaining.append(contentsOf: newMessages)
        remaining.sort { lhs, rhs in
            let lDate = lhs.receivedAt ?? .distantPast
            let rDate = rhs.receivedAt ?? .distantPast
            if lDate != rDate { return lDate > rDate }
            return lhs.uid > rhs.uid
        }
        messages = remaining

        if let sel = selectedMessage,
           let updatedSel = messages.first(where: { $0.id == sel.id }) {
            selectedMessage = updatedSel
        }
        recomputeUnreadAndCodes()
    }

    private func updateLocalMessageSeen(_ message: MailMessage, seen: Bool) {
        if let idx = messages.firstIndex(where: { $0.id == message.id }) {
            messages[idx].seen = seen
        }
        if selectedMessage?.id == message.id {
            selectedMessage?.seen = seen
        }
        if let account = accountForMessage(message) {
            messageCache[account.id.uuidString]?[message.uid]?.seen = seen
        }
        recomputeUnreadAndCodes()
    }

    private func removeLocalMessage(_ message: MailMessage) {
        messages.removeAll { $0.id == message.id }
        if selectedMessage?.id == message.id {
            selectedMessage = nil
        }
        if let account = accountForMessage(message) {
            messageCache[account.id.uuidString]?.removeValue(forKey: message.uid)
        }
        recomputeUnreadAndCodes()
    }

    private func recomputeUnreadAndCodes() {
        unreadCount = messages.filter { !$0.seen }.count
        let now = Date()
        for msg in messages {
            guard !msg.seen,
                  let code = msg.code, !code.isEmpty,
                  let received = msg.receivedAt,
                  now.timeIntervalSince(received) <= 900
            else { continue }

            let dedupKey = "\(msg.id)#\(code)"
            if notifiedCodeKeys.insert(dedupKey).inserted {
                activeFreshCode = (code: code, account: msg.accountEmail, subject: msg.subject)
                break
            }
        }
    }

    private func accountForMessage(_ message: MailMessage) -> MailAccount? {
        accounts.first { $0.email.caseInsensitiveCompare(message.accountEmail) == .orderedSame }
    }

    private func persistAccounts() {
        guard !previewMode else { return }
        let dir = accountsURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(accounts) {
            try? data.write(to: accountsURL, options: .atomic)
        }
    }

    private static func loadAccounts(from url: URL) -> [MailAccount]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode([MailAccount].self, from: data)
    }

    private static func formatMessageTime(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = .current
        fmt.dateFormat = "MM-dd HH:mm"
        return fmt.string(from: date)
    }
}
