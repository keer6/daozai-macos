import Foundation
import CryptoKit
import CoreFoundation

// MARK: - Providers & Accounts

public enum MailProvider: String, Codable, CaseIterable, Identifiable, Sendable {
    case qq
    case netease163 = "163"
    case netease126 = "126"
    case exmail
    case icloud
    case gmail
    case microsoft
    case custom

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .qq: return "QQ 邮箱"
        case .netease163: return "163 邮箱"
        case .netease126: return "126 邮箱"
        case .exmail: return "腾讯企业邮"
        case .icloud: return "iCloud 邮箱"
        case .gmail: return "Gmail"
        case .microsoft: return "Outlook / Hotmail（暂不支持）"
        case .custom: return "自定义 IMAP"
        }
    }

    public var host: String {
        switch self {
        case .qq: return "imap.qq.com"
        case .netease163: return "imap.163.com"
        case .netease126: return "imap.126.com"
        case .exmail: return "imap.exmail.qq.com"
        case .icloud: return "imap.mail.me.com"
        case .gmail: return "imap.gmail.com"
        case .microsoft: return "outlook.office365.com"
        case .custom: return ""
        }
    }

    public var port: Int { 993 }

    /// 163 / 126 require RFC 2971 `ID` prior to `LOGIN`.
    public var needsPreLoginID: Bool {
        self == .netease163 || self == .netease126
    }

    public var setupHint: String {
        switch self {
        case .microsoft:
            return MailError.microsoftUnsupportedMessage
        case .custom:
            return "向管理员确认 IMAP 主机、TLS 端口（通常 993）及用户名。仅支持连接即加密的 IMAP over TLS 与应用专用密码，不支持明文 143 或 STARTTLS。"
        case .qq:
            return "登录 QQ 邮箱网页版 → 设置 → 账号与安全 → 开启 IMAP/SMTP 服务并生成授权码。"
        case .netease163, .netease126:
            return "登录网易邮箱网页版 → 设置 → POP3/SMTP/IMAP → 开启 IMAP 服务并新增客户端授权密码。"
        case .exmail:
            return "登录腾讯企业邮网页版 → 设置 → 邮箱绑定/客户端专用密码 → 生成专用密码。"
        case .icloud:
            return "登录 account.apple.com → 登录和安全 → App 专用密码，填写完整 iCloud 邮箱和专用密码。"
        case .gmail:
            return "在 Google 账户开启两步验证后，于「应用专用密码」页面生成 16 位专用密码。"
        }
    }

    public var setupURL: String? {
        switch self {
        case .qq: return "https://mail.qq.com/"
        case .netease163: return "https://mail.163.com/"
        case .netease126: return "https://mail.126.com/"
        case .exmail: return "https://exmail.qq.com/"
        case .icloud: return "https://account.apple.com/"
        case .gmail: return "https://myaccount.google.com/apppasswords"
        case .microsoft: return "https://outlook.live.com/mail/"
        case .custom: return nil
        }
    }

    public var webmailURL: String? {
        switch self {
        case .qq: return "https://mail.qq.com/"
        case .netease163: return "https://mail.163.com/"
        case .netease126: return "https://mail.126.com/"
        case .exmail: return "https://exmail.qq.com/"
        case .icloud: return "https://www.icloud.com/mail/"
        case .gmail: return "https://mail.google.com/"
        case .microsoft, .custom: return nil
        }
    }
}

public enum MailError: Error, LocalizedError, Equatable, Sendable {
    case microsoftUnsupported
    case invalidConfiguration(String)
    case insecurePortRejected
    case protocolError(String)
    case authRejected(String)
    case uidValidityChanged
    case trashFolderNotFound
    case connectionLost(String)

    public static let microsoftUnsupportedMessage =
        "MICROSOFT_UNSUPPORTED：Outlook、Hotmail、Live 和 Microsoft 365 云邮箱需要 OAuth 授权，岛仔暂不支持密码直连。"

    public var errorDescription: String? {
        switch self {
        case .microsoftUnsupported:
            return Self.microsoftUnsupportedMessage
        case .invalidConfiguration(let msg):
            return msg
        case .insecurePortRejected:
            return "仅支持 IMAP over TLS（通常 993），不支持 143/STARTTLS 或明文连接"
        case .protocolError(let msg):
            return msg
        case .authRejected(let msg):
            return msg
        case .uidValidityChanged:
            return "邮件列表已变化，请刷新后重试"
        case .trashFolderNotFound:
            return "未识别到邮箱回收站，请先在邮箱客户端确认回收站文件夹"
        case .connectionLost(let msg):
            return msg
        }
    }
}

public struct MailEndpoint: Equatable, Sendable {
    public let host: String
    public let port: Int
    public let username: String

    public init(host: String, port: Int, username: String) {
        self.host = host
        self.port = port
        self.username = username
    }
}

public struct MailAccount: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var email: String
    public var provider: MailProvider
    public var customHost: String
    public var customPort: Int
    public var customUsername: String
    public var enabled: Bool

    public init(
        id: UUID = UUID(),
        email: String,
        provider: MailProvider = .qq,
        customHost: String = "",
        customPort: Int = 993,
        customUsername: String = "",
        enabled: Bool = true
    ) {
        self.id = id
        self.email = email
        self.provider = provider
        self.customHost = customHost
        self.customPort = customPort
        self.customUsername = customUsername
        self.enabled = enabled
    }

    public var normalizedEmail: String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    public var requiresMicrosoftOAuth: Bool {
        if provider == .microsoft { return true }
        let domain = normalizedEmail.split(separator: "@", maxSplits: 1).last.map(String.init) ?? ""
        if ["outlook.com", "hotmail.com", "live.com", "msn.com"].contains(domain) {
            return true
        }
        if provider == .custom {
            let h = customHost.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if ["outlook.office365.com", "imap-mail.outlook.com", "outlook.live.com", "imap.outlook.com"].contains(h) {
                return true
            }
        }
        return false
    }

    public func validatedEndpoint() throws -> MailEndpoint {
        if requiresMicrosoftOAuth {
            throw MailError.microsoftUnsupported
        }
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty,
              !trimmedEmail.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
        else {
            throw MailError.invalidConfiguration("请输入有效的邮箱地址")
        }

        if provider != .custom {
            return MailEndpoint(host: provider.host, port: provider.port, username: trimmedEmail)
        }

        let host = customHost.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        let validHost = !host.isEmpty
            && host.count <= 253
            && labels.allSatisfy { label in
                !label.isEmpty
                    && label.count <= 63
                    && !label.hasPrefix("-")
                    && !label.hasSuffix("-")
                    && label.utf8.allSatisfy { b in
                        (b >= 48 && b <= 57) || (b >= 97 && b <= 122) || b == 45
                    }
            }
        guard validHost else {
            throw MailError.invalidConfiguration("IMAP 主机必须是域名或 IPv4 地址，不要填写网址、端口、路径或账号")
        }

        if customPort == 0 || customPort == 143 || customPort > 65535 {
            throw MailError.insecurePortRejected
        }

        let rawUser = customUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        let user = rawUser.isEmpty ? trimmedEmail : rawUser
        guard !user.isEmpty,
              user.count <= 256,
              !user.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
        else {
            throw MailError.invalidConfiguration("IMAP 用户名无效")
        }
        return MailEndpoint(host: host, port: customPort, username: user)
    }

    /// Keychain account identifier. Custom servers bind the credential to the exact endpoint & username.
    public var credentialKey: String {
        let base = normalizedEmail
        guard provider == .custom else { return base }
        let identity: String
        if let ep = try? validatedEndpoint() {
            identity = "\(base)\u{0000}\(ep.host)\u{0000}\(ep.port)\u{0000}\(ep.username)"
        } else {
            identity = "invalid-custom-endpoint"
        }
        let digest = SHA256.hash(data: Data(identity.utf8))
        return "custom-" + digest.map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - Message & Body Models (Bodies In-Memory Only)

public struct MailLink: Equatable, Identifiable, Sendable {
    public var id: String { url }
    public var label: String
    public var url: String

    public init(label: String, url: String) {
        self.label = label
        self.url = url
    }
}

public enum MailBodyLineKind: Equatable, Sendable {
    case title
    case heading
    case body
    case bullet
    case numbered
    case quote
    case gap
    case divider
}

public struct MailBodyLine: Equatable, Identifiable, Sendable {
    public let id: Int
    public var kind: MailBodyLineKind
    public var text: String
    public var rich: Bool

    public init(id: Int = 0, kind: MailBodyLineKind, text: String, rich: Bool = false) {
        self.id = id
        self.kind = kind
        self.text = text
        self.rich = rich
    }
}

public struct MailMessage: Identifiable, Equatable, Sendable {
    public var id: String { "\(accountEmail.lowercased())#\(uidValidity)#\(uid)" }
    public var uid: UInt32
    public var uidValidity: UInt32
    public var accountEmail: String
    public var from: String
    public var subject: String
    public var receivedAt: Date?
    public var timeText: String
    public var seen: Bool
    public var code: String?
    /// In-memory only; never written to disk.
    public var plainBody: String
    /// In-memory only; never written to disk.
    public var htmlBody: String
    public var links: [MailLink]

    public init(
        uid: UInt32,
        uidValidity: UInt32 = 0,
        accountEmail: String,
        from: String,
        subject: String,
        receivedAt: Date? = nil,
        timeText: String = "",
        seen: Bool = false,
        code: String? = nil,
        plainBody: String = "",
        htmlBody: String = "",
        links: [MailLink] = []
    ) {
        self.uid = uid
        self.uidValidity = uidValidity
        self.accountEmail = accountEmail
        self.from = from
        self.subject = subject
        self.receivedAt = receivedAt
        self.timeText = timeText
        self.seen = seen
        self.code = code
        self.plainBody = plainBody
        self.htmlBody = htmlBody
        self.links = links
    }
}

// MARK: - IMAP Wire Protocol Codec

public enum IMAPTaggedStatus: Equatable, Sendable {
    case ok(String)
    case no(String)
    case bad(String)
    case tagMismatch(foundTag: String)
}

public struct IMAPMailboxEntry: Equatable, Sendable {
    public let attributes: [String]
    public let delimiter: String?
    public let name: String

    public init(attributes: [String], delimiter: String?, name: String) {
        self.attributes = attributes
        self.delimiter = delimiter
        self.name = name
    }

    public var isNoSelect: Bool {
        attributes.contains { $0.caseInsensitiveCompare("\\Noselect") == .orderedSame }
    }

    public var isTrashSpecialUse: Bool {
        attributes.contains { $0.caseInsensitiveCompare("\\Trash") == .orderedSame }
    }
}

public struct IMAPFetchSummary: Equatable, Sendable {
    public let uid: UInt32
    public let seen: Bool
    public let deleted: Bool
    public let internalDate: Date?

    public init(uid: UInt32, seen: Bool, deleted: Bool, internalDate: Date? = nil) {
        self.uid = uid
        self.seen = seen
        self.deleted = deleted
        self.internalDate = internalDate
    }
}

public enum IMAPFrameSegment: Equatable, Sendable {
    case text(String)
    case literal(Data)
}

public struct IMAPResponseFrame: Equatable, Sendable {
    public let segments: [IMAPFrameSegment]

    public init(segments: [IMAPFrameSegment]) {
        self.segments = segments
    }

    public var lineText: String {
        segments.map { seg in
            switch seg {
            case .text(let s): return s
            case .literal(let d): return "{\(d.count)}"
            }
        }.joined()
    }
}

public struct IMAPFetchedBody: Equatable, Sendable {
    public let uid: UInt32?
    public let internalDate: Date?
    public let bodyStructureRaw: String?
    public let sections: [String: Data]
}

/// Incremental IMAP response frame parser supporting `{N}\r\n` literals across arbitrary TCP/TLS chunks.
public struct IMAPWireBuffer: Sendable {
    public static let maxLineBytes = 128 * 1024
    public static let maxLiteralBytes = 25 * 1024 * 1024

    private var buffer = Data()
    private var currentSegments: [IMAPFrameSegment] = []
    private var pendingLiteralLength: Int?

    public init() {}

    public mutating func append(_ chunk: Data) throws -> [IMAPResponseFrame] {
        buffer.append(chunk)
        var completed: [IMAPResponseFrame] = []

        while true {
            if let literalLen = pendingLiteralLength {
                guard buffer.count >= literalLen else { break }
                let litData = Data(buffer.prefix(literalLen))
                buffer.removeFirst(literalLen)
                currentSegments.append(.literal(litData))
                pendingLiteralLength = nil
                continue
            }

            guard let crlfRange = buffer.range(of: Data([0x0D, 0x0A])) else {
                if buffer.count > Self.maxLineBytes {
                    throw MailError.protocolError("服务器响应行过长")
                }
                break
            }

            let lineData = Data(buffer[..<crlfRange.lowerBound])
            buffer.removeSubrange(..<crlfRange.upperBound)
            if lineData.count > Self.maxLineBytes {
                throw MailError.protocolError("服务器响应行过长")
            }

            let lineText = String(data: lineData, encoding: .utf8)
                ?? String(decoding: lineData, as: UTF8.self)

            if let litCount = Self.trailingLiteralCount(in: lineText) {
                guard litCount <= Self.maxLiteralBytes else {
                    throw MailError.protocolError("邮件数据块过大")
                }
                let prefixEnd = lineText.lastIndex(of: "{") ?? lineText.endIndex
                let prefix = String(lineText[..<prefixEnd])
                if !prefix.isEmpty {
                    currentSegments.append(.text(prefix))
                }
                pendingLiteralLength = litCount
                continue
            }

            if !lineText.isEmpty {
                currentSegments.append(.text(lineText))
            }
            completed.append(IMAPResponseFrame(segments: currentSegments))
            currentSegments.removeAll(keepingCapacity: true)
        }

        return completed
    }

    public func assertSynchronizedAtEOF() throws {
        if pendingLiteralLength != nil || !currentSegments.isEmpty || !buffer.isEmpty {
            throw MailError.connectionLost("IMAP 响应截断，连接已关闭")
        }
    }

    private static func trailingLiteralCount(in line: String) -> Int? {
        guard line.hasSuffix("}"),
              let openIdx = line.lastIndex(of: "{")
        else { return nil }
        let innerStart = line.index(after: openIdx)
        let innerEnd = line.index(before: line.endIndex)
        guard innerStart < innerEnd else { return nil }
        var digitStr = String(line[innerStart..<innerEnd])
        if digitStr.hasSuffix("+") {
            digitStr.removeLast()
        }
        guard !digitStr.isEmpty, digitStr.allSatisfy(\.isASCII), digitStr.allSatisfy(\.isNumber) else {
            return nil
        }
        return Int(digitStr)
    }
}

public enum IMAPProtocolCodec {
    /// Escapes an IMAP quoted string (`\` -> `\\`, `"` -> `\"`).
    /// Rejects CR/LF/NUL/non-ASCII; callers should use `encodeCommandArgument` or `loginSegments` for general values.
    public static func encodeQuotedString(_ value: String) -> String? {
        guard !value.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value >= 0x7F }) else {
            return nil
        }
        var out = "\""
        for ch in value {
            if ch == "\\" || ch == "\"" {
                out.append("\\")
            }
            out.append(ch)
        }
        out.append("\"")
        return out
    }

    /// Formats an IMAP command into 1 or more continuation-separated wire chunks.
    /// Printable ASCII credentials use properly escaped quoted strings; non-ASCII or control characters use `{N}\r\n` literals.
    public static func loginCommandSegments(
        tag: String,
        username: String,
        password: String,
        forceLiterals: Bool = false
    ) -> [Data] {
        var chunks: [Data] = []
        var current = Data("\(tag) LOGIN ".utf8)

        let appendArg: (String) -> Void = { arg in
            if !forceLiterals, let quoted = encodeQuotedString(arg) {
                current.append(Data(quoted.utf8))
            } else {
                let rawBytes = Data(arg.utf8)
                current.append(Data("{\(rawBytes.count)}\r\n".utf8))
                chunks.append(current)
                current = Data(rawBytes)
            }
        }

        appendArg(username)
        current.append(Data(" ".utf8))
        appendArg(password)
        current.append(Data("\r\n".utf8))
        chunks.append(current)
        return chunks
    }

    public static func idCommand(
        tag: String,
        name: String = "daozai",
        version: String = "0.6.0",
        vendor: String = "daozai"
    ) -> Data {
        let n = encodeQuotedString(name) ?? "\"daozai\""
        let v = encodeQuotedString(version) ?? "\"0.6.0\""
        let d = encodeQuotedString(vendor) ?? "\"daozai\""
        return Data("\(tag) ID (\"name\" \(n) \"version\" \(v) \"vendor\" \(d))\r\n".utf8)
    }

    public static func examineCommand(tag: String, mailbox: String = "INBOX") -> Data {
        let box = encodeQuotedString(mailbox) ?? "\"INBOX\""
        return Data("\(tag) EXAMINE \(box)\r\n".utf8)
    }

    public static func selectCommand(tag: String, mailbox: String) -> Data {
        let box = encodeQuotedString(mailbox) ?? "\"\(mailbox)\""
        return Data("\(tag) SELECT \(box)\r\n".utf8)
    }

    public static func capabilityCommand(tag: String) -> Data {
        Data("\(tag) CAPABILITY\r\n".utf8)
    }

    public static func listCommand(tag: String, reference: String = "", pattern: String = "*") -> Data {
        let ref = encodeQuotedString(reference) ?? "\"\""
        let pat = encodeQuotedString(pattern) ?? "\"*\""
        return Data("\(tag) LIST \(ref) \(pat)\r\n".utf8)
    }

    public static func recentSequenceRange(exists: Int, maxCount: Int = 30) -> String? {
        guard exists > 0, maxCount > 0 else { return nil }
        let start = max(1, exists - (maxCount - 1))
        return "\(start):*"
    }

    public static func fetchUIDFlagsCommand(tag: String, sequenceRange: String) -> Data {
        Data("\(tag) FETCH \(sequenceRange) (UID FLAGS)\r\n".utf8)
    }

    public static func uidFetchUIDFlagsCommand(tag: String, uids: [UInt32]) -> Data {
        let set = uids.map(String.init).joined(separator: ",")
        return Data("\(tag) UID FETCH \(set) (UID FLAGS)\r\n".utf8)
    }

    public static func uidFetchStructureAndHeaderCommand(tag: String, uid: UInt32) -> Data {
        Data("\(tag) UID FETCH \(uid) (UID INTERNALDATE BODYSTRUCTURE BODY.PEEK[HEADER])\r\n".utf8)
    }

    public static func uidFetchPartCommand(tag: String, uid: UInt32, partPath: String) -> Data {
        Data("\(tag) UID FETCH \(uid) (UID BODY.PEEK[\(partPath).MIME] BODY.PEEK[\(partPath)])\r\n".utf8)
    }

    public static func uidFetchLegacyCommand(tag: String, uid: UInt32) -> Data {
        Data("\(tag) UID FETCH \(uid) (UID INTERNALDATE BODY.PEEK[HEADER] BODY.PEEK[TEXT])\r\n".utf8)
    }

    public static func uidSearchCommand(tag: String, criteria: String) -> Data {
        Data("\(tag) UID SEARCH \(criteria)\r\n".utf8)
    }

    public static func uidStoreSeenCommand(tag: String, uids: [UInt32], seen: Bool) -> Data {
        let set = uids.map(String.init).joined(separator: ",")
        let op = seen ? "+FLAGS.SILENT (\\Seen)" : "-FLAGS.SILENT (\\Seen)"
        return Data("\(tag) UID STORE \(set) \(op)\r\n".utf8)
    }

    public static func moveToFolderCommands(
        nextTag: () -> String,
        uid: UInt32,
        destination: String,
        capabilities: Set<String>
    ) -> [Data] {
        let upperCaps = Set(capabilities.map { $0.uppercased() })
        let destQuoted = encodeQuotedString(destination) ?? "\"\(destination)\""
        if upperCaps.contains("MOVE") {
            return [Data("\(nextTag()) UID MOVE \(uid) \(destQuoted)\r\n".utf8)]
        }
        var cmds: [Data] = [
            Data("\(nextTag()) UID COPY \(uid) \(destQuoted)\r\n".utf8),
            Data("\(nextTag()) UID STORE \(uid) +FLAGS.SILENT (\\Deleted)\r\n".utf8)
        ]
        if upperCaps.contains("UIDPLUS") {
            cmds.append(Data("\(nextTag()) UID EXPUNGE \(uid)\r\n".utf8))
        } else {
            cmds.append(Data("\(nextTag()) EXPUNGE\r\n".utf8))
        }
        return cmds
    }

    public static func logoutCommand(tag: String) -> Data {
        Data("\(tag) LOGOUT\r\n".utf8)
    }

    // MARK: Response Parsing

    public static func isByeResponse(_ frame: IMAPResponseFrame) -> Bool {
        frame.lineText.uppercased().hasPrefix("* BYE")
    }

    public static func isContinuation(_ frame: IMAPResponseFrame) -> Bool {
        frame.lineText.hasPrefix("+")
    }

    public static func parseTaggedStatus(_ frame: IMAPResponseFrame, expectedTag: String) -> IMAPTaggedStatus? {
        let line = frame.lineText
        if line.hasPrefix("* ") || line.hasPrefix("+") {
            return nil
        }
        let parts = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
        guard parts.count >= 2 else { return nil }
        let tag = String(parts[0])
        if tag != expectedTag {
            return .tagMismatch(foundTag: tag)
        }
        let status = String(parts[1]).uppercased()
        let detail = parts.count > 2 ? String(parts[2]) : ""
        switch status {
        case "OK": return .ok(detail)
        case "NO": return .no(detail)
        case "BAD": return .bad(detail)
        default: return .tagMismatch(foundTag: tag)
        }
    }

    public static func parseUIDValidity(from frames: [IMAPResponseFrame]) -> UInt32? {
        for frame in frames {
            let text = frame.lineText
            if let range = text.range(of: #"\[UIDVALIDITY\s+(\d+)\]"#, options: [.regularExpression, .caseInsensitive]) {
                let sub = text[range]
                let digits = sub.filter(\.isNumber)
                if let val = UInt32(digits), val > 0 {
                    return val
                }
            }
        }
        return nil
    }

    public static func parseExistsCount(from frames: [IMAPResponseFrame]) -> Int? {
        var result: Int?
        for frame in frames {
            let text = frame.lineText.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.hasPrefix("* "), text.uppercased().hasSuffix(" EXISTS") {
                let parts = text.split(separator: " ")
                if parts.count == 3, let n = Int(parts[1]), n >= 0 {
                    result = n
                }
            }
        }
        return result
    }

    public static func parseCapabilities(from frames: [IMAPResponseFrame]) -> Set<String> {
        var caps = Set<String>()
        for frame in frames {
            let text = frame.lineText
            if let start = text.range(of: "[CAPABILITY ", options: .caseInsensitive),
               let end = text[start.upperBound...].firstIndex(of: "]") {
                let slice = text[start.upperBound..<end]
                for tok in slice.split(separator: " ") {
                    caps.insert(String(tok).uppercased())
                }
            } else if text.uppercased().hasPrefix("* CAPABILITY ") {
                let slice = text.dropFirst("* CAPABILITY ".count)
                for tok in slice.split(separator: " ") {
                    caps.insert(String(tok).uppercased())
                }
            }
        }
        return caps
    }

    public static func parseUIDSearchResults(from frames: [IMAPResponseFrame]) -> [UInt32] {
        var uids: [UInt32] = []
        for frame in frames {
            let text = frame.lineText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard text.uppercased().hasPrefix("* SEARCH") else { continue }
            let tokens = text.dropFirst("* SEARCH".count).split(separator: " ")
            for tok in tokens {
                if let u = UInt32(tok), u > 0 {
                    uids.append(u)
                }
            }
        }
        return uids
    }

    public static func parseListEntries(from frames: [IMAPResponseFrame]) -> [IMAPMailboxEntry] {
        var entries: [IMAPMailboxEntry] = []
        for frame in frames {
            let line = frame.lineText
            guard line.uppercased().hasPrefix("* LIST "),
                  let openParen = line.firstIndex(of: "("),
                  let closeParen = line[openParen...].firstIndex(of: ")")
            else { continue }
            let attrRaw = line[line.index(after: openParen)..<closeParen]
            let attrs = attrRaw.split(separator: " ").map(String.init)
            var remainder = String(line[line.index(after: closeParen)...]).trimmingCharacters(in: .whitespaces)
            var delimiter: String?
            if remainder.hasPrefix("\"") {
                remainder.removeFirst()
                if let qEnd = remainder.firstIndex(of: "\"") {
                    delimiter = String(remainder[..<qEnd])
                    remainder = String(remainder[remainder.index(after: qEnd)...]).trimmingCharacters(in: .whitespaces)
                }
            } else if remainder.uppercased().hasPrefix("NIL") {
                remainder = String(remainder.dropFirst(3)).trimmingCharacters(in: .whitespaces)
            }
            let mailboxName: String
            if let lastLit = frame.segments.last, case .literal(let data) = lastLit {
                mailboxName = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
            } else {
                mailboxName = unquoteIMAPString(remainder)
            }
            guard !mailboxName.isEmpty else { continue }
            entries.append(IMAPMailboxEntry(attributes: attrs, delimiter: delimiter, name: mailboxName))
        }
        return entries
    }

    public static func resolveTrashFolder(from entries: [IMAPMailboxEntry]) -> String? {
        let selectable = entries.filter { !$0.isNoSelect }
        if let special = selectable.first(where: { $0.isTrashSpecialUse }) {
            return special.name
        }
        let aliases = [
            "Trash", "Deleted Messages", "Deleted Items",
            "INBOX.Trash", "INBOX/Trash", "[Gmail]/Trash",
            "已删除", "已删除邮件", "垃圾箱", "废纸篓", "废件箱"
        ]
        for entry in selectable {
            let decodedName = decodeModifiedUTF7(entry.name)
            if aliases.contains(where: {
                $0.caseInsensitiveCompare(entry.name) == .orderedSame
                    || $0.caseInsensitiveCompare(decodedName) == .orderedSame
            }) {
                return entry.name
            }
        }
        return nil
    }

    public static func decodeModifiedUTF7(_ input: String) -> String {
        guard input.contains("&") else { return input }
        var out = ""
        var i = input.startIndex
        while i < input.endIndex {
            if input[i] == "&" {
                let next = input.index(after: i)
                if next < input.endIndex, input[next] == "-" {
                    out.append("&")
                    i = input.index(after: next)
                    continue
                }
                if let dash = input[next...].firstIndex(of: "-") {
                    var b64 = String(input[next..<dash]).replacingOccurrences(of: ",", with: "/")
                    while b64.count % 4 != 0 { b64.append("=") }
                    if let raw = Data(base64Encoded: b64),
                       let utf16 = String(data: raw, encoding: .utf16BigEndian) {
                        out.append(utf16)
                        i = input.index(after: dash)
                        continue
                    }
                }
            }
            out.append(input[i])
            i = input.index(after: i)
        }
        return out
    }

    public static func parseFetchSummaries(from frames: [IMAPResponseFrame]) -> [IMAPFetchSummary] {
        var summaries: [IMAPFetchSummary] = []
        for frame in frames {
            let text = frame.lineText
            guard text.hasPrefix("* "), text.uppercased().contains(" FETCH ") else { continue }
            guard let uid = extractUID(from: text) else { continue }
            let flagsStr = extractParenthesizedFlags(from: text) ?? ""
            let upperFlags = flagsStr.uppercased()
            let seen = upperFlags.contains("\\SEEN")
            let deleted = upperFlags.contains("\\DELETED")
            let date = extractInternalDate(from: text)
            summaries.append(IMAPFetchSummary(uid: uid, seen: seen, deleted: deleted, internalDate: date))
        }
        return summaries
    }

    /// Parses an IMAP `BODYSTRUCTURE` s-expression and returns part paths (`[1]`, `[1, 1]`, `[3]`, etc.)
    /// for `text/plain`, `text/html`, `text/calendar`, and `application/ics` parts while skipping binary attachments.
    public static func parseBodyStructurePartPaths(_ raw: String) -> [[Int]] {
        let tokens = tokenizeSExpression(raw)
        var index = 0
        guard let root = parseSExprNode(tokens, index: &index) else {
            return []
        }
        var out: [[Int]] = []
        var path: [Int] = []
        collectTextOrCalendarParts(root, path: &path, out: &out)
        return out
    }

    public static func parseFetchBody(from frames: [IMAPResponseFrame], targetUID: UInt32) -> IMAPFetchedBody? {
        for frame in frames {
            let line = frame.lineText
            guard line.hasPrefix("* "), line.uppercased().contains(" FETCH ") else { continue }
            guard let uid = extractUID(from: line), uid == targetUID else { continue }

            let internalDate = extractInternalDate(from: line)
            let bodyStructure = extractBodyStructure(from: line)
            var sections: [String: Data] = [:]

            for (idx, seg) in frame.segments.enumerated() {
                guard case .text(let s) = seg else { continue }
                if idx + 1 < frame.segments.count,
                   case .literal(let litData) = frame.segments[idx + 1],
                   let sectionName = trailingBodySectionKey(in: s) {
                    sections[sectionName.uppercased()] = litData
                }
            }
            return IMAPFetchedBody(
                uid: uid,
                internalDate: internalDate,
                bodyStructureRaw: bodyStructure,
                sections: sections
            )
        }
        return nil
    }

    // MARK: S-Expression & Token Helpers

    private enum SExpr {
        case atom(String)
        case string(String)
        case list([SExpr])
    }

    private enum SExprToken {
        case lParen
        case rParen
        case string(String)
        case atom(String)
    }

    private static func tokenizeSExpression(_ input: String) -> [SExprToken] {
        var tokens: [SExprToken] = []
        let chars = Array(input)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c.isWhitespace {
                i += 1
                continue
            }
            if c == "(" {
                tokens.append(.lParen)
                i += 1
            } else if c == ")" {
                tokens.append(.rParen)
                i += 1
            } else if c == "\"" {
                i += 1
                var str = ""
                while i < chars.count {
                    let ch = chars[i]
                    if ch == "\\", i + 1 < chars.count {
                        str.append(chars[i + 1])
                        i += 2
                    } else if ch == "\"" {
                        i += 1
                        break
                    } else {
                        str.append(ch)
                        i += 1
                    }
                }
                tokens.append(.string(str))
            } else {
                var atom = ""
                while i < chars.count {
                    let ch = chars[i]
                    if ch.isWhitespace || ch == "(" || ch == ")" || ch == "\"" { break }
                    atom.append(ch)
                    i += 1
                }
                tokens.append(.atom(atom))
            }
        }
        return tokens
    }

    private static func parseSExprNode(_ tokens: [SExprToken], index: inout Int) -> SExpr? {
        guard index < tokens.count else { return nil }
        switch tokens[index] {
        case .lParen:
            index += 1
            var items: [SExpr] = []
            while index < tokens.count {
                if case .rParen = tokens[index] {
                    index += 1
                    return .list(items)
                }
                if let child = parseSExprNode(tokens, index: &index) {
                    items.append(child)
                } else {
                    break
                }
            }
            return .list(items)
        case .rParen:
            index += 1
            return nil
        case .string(let s):
            index += 1
            return .string(s)
        case .atom(let a):
            index += 1
            return .atom(a)
        }
    }

    private static func collectTextOrCalendarParts(_ node: SExpr, path: inout [Int], out: inout [[Int]]) {
        guard case .list(let items) = node, !items.isEmpty else { return }
        if case .list = items[0] {
            // Multipart: consecutive sub-parts are `.list` nodes until the subtype string.
            for (idx, child) in items.enumerated() {
                if case .list = child {
                    path.append(idx + 1)
                    collectTextOrCalendarParts(child, path: &path, out: &out)
                    path.removeLast()
                } else {
                    break
                }
            }
            return
        }

        // Single body part: first two elements are type and subtype strings.
        guard items.count >= 2,
              let ty = sExprString(items[0])?.lowercased(),
              let sub = sExprString(items[1])?.lowercased()
        else { return }

        if (ty == "text" && (sub == "plain" || sub == "html" || sub == "calendar"))
            || (ty == "application" && sub == "ics") {
            out.append(path.isEmpty ? [1] : path)
        }
    }

    private static func sExprString(_ node: SExpr) -> String? {
        switch node {
        case .string(let s): return s
        case .atom(let a): return a.uppercased() == "NIL" ? nil : a
        case .list: return nil
        }
    }

    private static func unquoteIMAPString(_ s: String) -> String {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("\""), trimmed.hasSuffix("\""), trimmed.count >= 2 else {
            return trimmed
        }
        var out = ""
        let chars = Array(trimmed.dropFirst().dropLast())
        var i = 0
        while i < chars.count {
            if chars[i] == "\\", i + 1 < chars.count {
                out.append(chars[i + 1])
                i += 2
            } else {
                out.append(chars[i])
                i += 1
            }
        }
        return out
    }

    private static func extractUID(from text: String) -> UInt32? {
        guard let regex = try? NSRegularExpression(pattern: #"\bUID\s+(\d+)"#, options: .caseInsensitive) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let r = Range(match.range(at: 1), in: text)
        else { return nil }
        return UInt32(text[r])
    }

    private static func extractParenthesizedFlags(from text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: #"\bFLAGS\s*\(([^)]*)\)"#, options: .caseInsensitive) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let r = Range(match.range(at: 1), in: text)
        else { return nil }
        return String(text[r])
    }

    private static func extractInternalDate(from text: String) -> Date? {
        guard let regex = try? NSRegularExpression(pattern: #"\bINTERNALDATE\s+"([^"]+)""#, options: .caseInsensitive) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let r = Range(match.range(at: 1), in: text)
        else { return nil }
        let raw = String(text[r])
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "d-MMM-yyyy HH:mm:ss Z"
        return fmt.date(from: raw)
    }

    private static func extractBodyStructure(from text: String) -> String? {
        guard let r = text.range(of: "BODYSTRUCTURE ", options: .caseInsensitive) else { return nil }
        let slice = text[r.upperBound...]
        guard slice.first == "(" else { return nil }
        var depth = 0
        var inQuote = false
        var escape = false
        var endIdx = slice.startIndex
        while endIdx < slice.endIndex {
            let ch = slice[endIdx]
            if escape {
                escape = false
            } else if inQuote {
                if ch == "\\" { escape = true }
                else if ch == "\"" { inQuote = false }
            } else {
                if ch == "\"" { inQuote = true }
                else if ch == "(" { depth += 1 }
                else if ch == ")" {
                    depth -= 1
                    if depth == 0 {
                        return String(slice[...endIdx])
                    }
                }
            }
            endIdx = slice.index(after: endIdx)
        }
        return nil
    }

    private static func trailingBodySectionKey(in segmentText: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: #"BODY\[([^\]]*)\]\s*$"#, options: .caseInsensitive) else {
            return nil
        }
        let range = NSRange(segmentText.startIndex..<segmentText.endIndex, in: segmentText)
        guard let match = regex.firstMatch(in: segmentText, range: range),
              let r = Range(match.range(at: 1), in: segmentText)
        else { return nil }
        return String(segmentText[r])
    }
}

// MARK: - MIME, RFC 2047 & Charset Decoder

public struct MailParsedMessage: Equatable, Sendable {
    public var from: String
    public var subject: String
    public var plainBody: String
    public var htmlBody: String
    public var calendarBody: String
    public var emphasized: [String]

    public init(
        from: String = "",
        subject: String = "",
        plainBody: String = "",
        htmlBody: String = "",
        calendarBody: String = "",
        emphasized: [String] = []
    ) {
        self.from = from
        self.subject = subject
        self.plainBody = plainBody
        self.htmlBody = htmlBody
        self.calendarBody = calendarBody
        self.emphasized = emphasized
    }
}

public enum MIMEParser {
    public static func parseMessage(raw: Data) -> MailParsedMessage {
        let (headers, body) = splitHeadersAndBody(raw)
        let subject = decodeRFC2047(headers["subject"] ?? "")
        let from = displayAddress(decodeRFC2047(headers["from"] ?? ""))

        var result = MailParsedMessage(from: from, subject: subject)
        collectMIMEPayload(headers: headers, body: body, into: &result)

        if result.plainBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           !result.htmlBody.isEmpty {
            result.emphasized = MailBodyFormatter.emphasizedSegments(in: result.htmlBody)
        }
        return result
    }

    public static func parsePart(mimeHeaderData: Data, bodyData: Data) -> MailParsedMessage {
        let (headers, _) = splitHeadersAndBody(mimeHeaderData)
        var result = MailParsedMessage()
        collectMIMEPayload(headers: headers, body: bodyData, into: &result)
        return result
    }

    public static func decodeRFC2047(_ raw: String) -> String {
        guard raw.contains("=?") else { return raw }
        let pattern = #"=\?([^?]+)\?([BQbq])\?([^?]*)\?="#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return raw }

        // Remove linear whitespace separating adjacent encoded words per RFC 2047 §6.2.
        let collapsed = raw.replacingOccurrences(
            of: #"\?=\s+=\?"#,
            with: "?==?",
            options: .regularExpression
        )
        let ns = collapsed as NSString
        let matches = regex.matches(in: collapsed, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return raw }

        var output = ""
        var cursor = 0
        for match in matches {
            if match.range.location > cursor {
                output += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            }
            let charset = ns.substring(with: match.range(at: 1))
            let encoding = ns.substring(with: match.range(at: 2)).uppercased()
            let payload = ns.substring(with: match.range(at: 3))

            let decodedData: Data?
            if encoding == "B" {
                var b64 = payload
                while b64.count % 4 != 0 { b64.append("=") }
                decodedData = Data(base64Encoded: b64)
            } else {
                // RFC 2047 Q-encoding treats `_` as space `0x20`.
                let normalized = payload.replacingOccurrences(of: "_", with: " ")
                decodedData = decodeQuotedPrintable(Data(normalized.utf8))
            }

            if let decodedData {
                output += decodeCharsetData(decodedData, charset: charset)
            } else {
                output += ns.substring(with: match.range)
            }
            cursor = match.range.location + match.range.length
        }
        if cursor < ns.length {
            output += ns.substring(from: cursor)
        }
        return output
    }

    public static func decodeQuotedPrintable(_ data: Data) -> Data {
        var out = Data()
        out.reserveCapacity(data.count)
        let bytes = [UInt8](data)
        var i = 0
        while i < bytes.count {
            let b = bytes[i]
            if b == 0x3D { // '='
                if i + 1 < bytes.count, bytes[i + 1] == 0x0D, i + 2 < bytes.count, bytes[i + 2] == 0x0A {
                    i += 3
                    continue
                }
                if i + 1 < bytes.count, bytes[i + 1] == 0x0A {
                    i += 2
                    continue
                }
                if i + 2 < bytes.count,
                   let hi = hexValue(bytes[i + 1]),
                   let lo = hexValue(bytes[i + 2]) {
                    out.append((hi << 4) | lo)
                    i += 3
                    continue
                }
            }
            out.append(b)
            i += 1
        }
        return out
    }

    public static func decodeBase64(_ data: Data) -> Data {
        let filtered = Data(data.filter { byte in
            byte != 0x0D && byte != 0x0A && byte != 0x20 && byte != 0x09
        })
        if let decoded = Data(base64Encoded: filtered, options: .ignoreUnknownCharacters) {
            return decoded
        }
        return data
    }

    public static func decodeCharsetData(_ data: Data, charset: String) -> String {
        let clean = charset.trimmingCharacters(in: CharacterSet(charactersIn: "\"' \t\r\n")).lowercased()
        if clean.isEmpty || clean == "utf-8" || clean == "utf8" {
            return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
        }
        if clean == "us-ascii" || clean == "ascii" {
            return String(data: data, encoding: .ascii) ?? String(decoding: data, as: UTF8.self)
        }
        if clean == "iso-8859-1" || clean == "latin1" {
            return String(data: data, encoding: .isoLatin1) ?? String(decoding: data, as: UTF8.self)
        }

        // Map GBK / GB2312 -> GB_18030_2000 for maximal Chinese compatibility.
        let ianaName: String
        switch clean {
        case "gb2312", "gbk", "cp936", "ms936":
            ianaName = "GB18030"
        default:
            ianaName = clean
        }

        let cfEnc = CFStringConvertIANACharSetNameToEncoding(ianaName as CFString)
        if cfEnc != kCFStringEncodingInvalidId {
            let nsEnc = CFStringConvertEncodingToNSStringEncoding(cfEnc)
            if let str = String(data: data, encoding: String.Encoding(rawValue: nsEnc)) {
                return str
            }
        }
        return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }

    public static func displayAddress(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if let lt = trimmed.firstIndex(of: "<"),
           let gt = trimmed[lt...].firstIndex(of: ">") {
            let display = trimmed[..<lt].trimmingCharacters(in: CharacterSet(charactersIn: "\"' \t"))
            if !display.isEmpty {
                return display
            }
            return String(trimmed[trimmed.index(after: lt)..<gt]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
    }

    // MARK: Private MIME Helpers

    private static func splitHeadersAndBody(_ data: Data) -> ([String: String], Data) {
        let separatorRange = data.range(of: Data([0x0D, 0x0A, 0x0D, 0x0A]))
            ?? data.range(of: Data([0x0A, 0x0A]))

        let headerData: Data
        let bodyData: Data
        if let sep = separatorRange {
            headerData = Data(data[..<sep.lowerBound])
            bodyData = Data(data[sep.upperBound...])
        } else {
            headerData = data
            bodyData = Data()
        }

        let headerText = String(data: headerData, encoding: .utf8) ?? String(decoding: headerData, as: UTF8.self)
        var unfoldedLines: [String] = []
        for rawLine in headerText.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(rawLine)
            if (line.hasPrefix(" ") || line.hasPrefix("\t")), !unfoldedLines.isEmpty {
                unfoldedLines[unfoldedLines.count - 1] += " " + line.trimmingCharacters(in: .whitespaces)
            } else {
                unfoldedLines.append(line)
            }
        }

        var map: [String: String] = [:]
        for line in unfoldedLines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let val = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            map[key] = val
        }
        return (map, bodyData)
    }

    private static func collectMIMEPayload(headers: [String: String], body: Data, into result: inout MailParsedMessage) {
        let contentTypeRaw = headers["content-type"] ?? "text/plain; charset=utf-8"
        let (mimeType, params) = parseContentType(contentTypeRaw)

        if mimeType.hasPrefix("multipart/"), let boundary = params["boundary"], !boundary.isEmpty {
            let parts = splitMultipart(body: body, boundary: boundary)
            for partData in parts {
                let (partHeaders, partBody) = splitHeadersAndBody(partData)
                collectMIMEPayload(headers: partHeaders, body: partBody, into: &result)
            }
            return
        }

        let encoding = (headers["content-transfer-encoding"] ?? "7bit")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let decodedBytes: Data
        switch encoding {
        case "base64":
            decodedBytes = decodeBase64(body)
        case "quoted-printable":
            decodedBytes = decodeQuotedPrintable(body)
        default:
            decodedBytes = body
        }

        let charset = params["charset"] ?? "utf-8"
        let text = decodeCharsetData(decodedBytes, charset: charset)

        switch mimeType {
        case "text/plain":
            result.plainBody += text
            if !text.hasSuffix("\n") { result.plainBody += "\n" }
        case "text/html":
            result.htmlBody += text
            if !text.hasSuffix("\n") { result.htmlBody += "\n" }
        case "text/calendar", "application/ics":
            result.calendarBody += text
            if !text.hasSuffix("\n") { result.calendarBody += "\n" }
        default:
            break
        }
    }

    private static func parseContentType(_ raw: String) -> (String, [String: String]) {
        let segments = raw.split(separator: ";").map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
        let mime = (segments.first ?? "text/plain").lowercased()
        var params: [String: String] = [:]
        for seg in segments.dropFirst() {
            guard let eq = seg.firstIndex(of: "=") else { continue }
            let k = seg[..<eq].trimmingCharacters(in: .whitespaces).lowercased()
            let v = seg[seg.index(after: eq)...].trimmingCharacters(in: CharacterSet(charactersIn: "\"' \t"))
            params[k] = v
        }
        return (mime, params)
    }

    private static func splitMultipart(body: Data, boundary: String) -> [Data] {
        let marker = Data("--\(boundary)".utf8)
        var parts: [Data] = []
        var searchStart = body.startIndex

        while let range = body.range(of: marker, in: searchStart..<body.endIndex) {
            let afterMarker = range.upperBound
            if searchStart > body.startIndex {
                var sliceEnd = range.lowerBound
                if sliceEnd >= 2, body[sliceEnd - 2] == 0x0D, body[sliceEnd - 1] == 0x0A {
                    sliceEnd -= 2
                } else if sliceEnd >= 1, body[sliceEnd - 1] == 0x0A {
                    sliceEnd -= 1
                }
                if sliceEnd >= searchStart {
                    parts.append(Data(body[searchStart..<sliceEnd]))
                }
            }
            // Check closing "--"
            if afterMarker + 1 < body.endIndex, body[afterMarker] == 0x2D, body[afterMarker + 1] == 0x2D {
                break
            }
            if afterMarker + 1 < body.endIndex, body[afterMarker] == 0x0D, body[afterMarker + 1] == 0x0A {
                searchStart = afterMarker + 2
            } else if afterMarker < body.endIndex, body[afterMarker] == 0x0A {
                searchStart = afterMarker + 1
            } else {
                searchStart = afterMarker
            }
        }
        return parts
    }

    private static func hexValue(_ ascii: UInt8) -> UInt8? {
        switch ascii {
        case 48...57: return ascii - 48
        case 65...70: return ascii - 55
        case 97...102: return ascii - 87
        default: return nil
        }
    }
}

// MARK: - Body Formatter & Link Extractor

public enum MailBodyFormatter {
    private static let zeroWidthScalars: Set<Unicode.Scalar> = [
        Unicode.Scalar(0x200B)!,
        Unicode.Scalar(0x200C)!,
        Unicode.Scalar(0x200D)!,
        Unicode.Scalar(0x2060)!,
        Unicode.Scalar(0xFEFF)!,
        Unicode.Scalar(0x00AD)!
    ]

    public static func lines(html: String, plain: String) -> [MailBodyLine] {
        let cleanHTML = stripZeroWidth(html)
        let cleanPlain = stripZeroWidth(plain)

        let plainLines = cleanPlain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? [] : fromPlainText(cleanPlain)
        let richLines = cleanHTML.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? [] : fromHTML(cleanHTML)

        func textWeight(_ items: [MailBodyLine]) -> Int {
            items.filter { $0.kind != .gap && $0.kind != .divider }
                .reduce(0) { $0 + $1.text.count }
        }

        if richLines.isEmpty || textWeight(richLines) * 2 < textWeight(plainLines) {
            return reindex(plainLines)
        }
        return reindex(richLines)
    }

    public static func visibleHTML(_ html: String) -> String {
        let tagPattern = #"(?is)<\s*(/?)\s*([a-z][a-z0-9:-]*)\b((?:"[^"]*"|'[^']*'|[^'">])*)>"#
        let hiddenPattern = #"(?is)(?:^|\s)hidden(?:\s|=|/|$)|\bstyle\s*=\s*["'][^"']*(?:display\s*:\s*none|mso-hide\s*:\s*all|visibility\s*:\s*hidden)[^"']*["']"#
        guard let tagRegex = try? NSRegularExpression(pattern: tagPattern),
              let hiddenRegex = try? NSRegularExpression(pattern: hiddenPattern)
        else {
            return html
        }

        let voidTags: Set<String> = [
            "area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param", "source", "track", "wbr"
        ]
        let ns = html as NSString
        let matches = tagRegex.matches(in: html, range: NSRange(location: 0, length: ns.length))
        var out = ""
        var stack: [String] = []
        var cursor = 0

        for match in matches {
            let fullRange = match.range
            if stack.isEmpty && fullRange.location > cursor {
                out += ns.substring(with: NSRange(location: cursor, length: fullRange.location - cursor))
            }
            let slash = ns.substring(with: match.range(at: 1))
            let name = ns.substring(with: match.range(at: 2)).lowercased()
            let attrs = ns.substring(with: match.range(at: 3))

            if slash == "/" {
                if let idx = stack.lastIndex(of: name) {
                    stack.removeSubrange(idx..<stack.count)
                } else if stack.isEmpty {
                    out += ns.substring(with: fullRange)
                }
            } else {
                let attrsRange = NSRange(location: 0, length: (attrs as NSString).length)
                let isHidden = hiddenRegex.firstMatch(in: attrs, range: attrsRange) != nil
                let skip = !stack.isEmpty || isHidden
                if !skip {
                    out += ns.substring(with: fullRange)
                }
                let selfClosing = attrs.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("/") || voidTags.contains(name)
                if skip && !selfClosing {
                    stack.append(name)
                }
            }
            cursor = fullRange.location + fullRange.length
        }

        if stack.isEmpty && cursor < ns.length {
            out += ns.substring(from: cursor)
        }
        return out
    }

    public static func decodeHTMLEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var out = ""
        out.reserveCapacity(text.count)
        let scalars = Array(text.unicodeScalars)
        var i = 0
        while i < scalars.count {
            if scalars[i] == "&" {
                var semiIdx: Int?
                let limit = min(scalars.count, i + 12)
                for j in (i + 1)..<limit {
                    if scalars[j] == ";" {
                        semiIdx = j
                        break
                    }
                    if scalars[j] == "&" || CharacterSet.whitespacesAndNewlines.contains(scalars[j]) {
                        break
                    }
                }
                if let end = semiIdx {
                    let entity = String(String.UnicodeScalarView(scalars[(i + 1)..<end]))
                    if let replacement = decodeSingleEntity(entity) {
                        out.unicodeScalars.append(replacement)
                        i = end + 1
                        continue
                    }
                }
            }
            out.unicodeScalars.append(scalars[i])
            i += 1
        }
        return out
    }

    public static func htmlToText(_ html: String) -> String {
        var s = visibleHTML(html)
        s = replaceRegex(s, pattern: #"(?is)<(?:script|style|head)[^>]*>.*?</(?:script|style|head)>"#, with: " ")
        s = replaceRegex(s, pattern: #"(?i)<br\s*/?>|</p>|</div>|</tr>|</li>|</h[1-6]>"#, with: "\n")
        s = replaceRegex(s, pattern: #"(?s)<[^>]+>"#, with: "")
        s = decodeHTMLEntities(s)
        var lines: [String] = []
        for raw in s.components(separatedBy: .newlines) {
            let collapsed = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            if !collapsed.isEmpty {
                lines.append(collapsed)
            }
        }
        return lines.joined(separator: "\n") + (lines.isEmpty ? "" : "\n")
    }

    public static func emphasizedSegments(in html: String) -> [String] {
        let pattern = #"(?is)<(?:b|strong|h[1-6])[^>]*>(.*?)</(?:b|strong|h[1-6])>|<span[^>]*font-size:\s*(?:2\d|3\d|4\d)px[^>]*>(.*?)</span>"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = html as NSString
        var out: [String] = []
        for match in regex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let range = match.range(at: 1).location != NSNotFound ? match.range(at: 1) : match.range(at: 2)
            guard range.location != NSNotFound else { continue }
            let text = htmlToText(ns.substring(with: range)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                out.append(text)
            }
        }
        return out
    }

    public static func extractLinks(html: String, plain: String) -> [MailLink] {
        var links: [MailLink] = []
        var seen = Set<String>()

        func add(_ rawURL: String, label: String) {
            let decoded = decodeHTMLEntities(rawURL).trimmingCharacters(in: .whitespacesAndNewlines)
            guard let normalized = validatedWebURL(decoded) else { return }
            guard seen.insert(normalized).inserted else { return }
            let cleanLabel = decodeHTMLEntities(label).trimmingCharacters(in: .whitespacesAndNewlines)
            links.append(MailLink(label: cleanLabel.isEmpty ? normalized : cleanLabel, url: normalized))
        }

        let anchorPattern = #"(?is)<a\b[^>]*?\s+href\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))[^>]*>(.*?)</a\s*>"#
        if let anchorRegex = try? NSRegularExpression(pattern: anchorPattern) {
            let ns = html as NSString
            for match in anchorRegex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
                let hrefRange = [1, 2, 3].lazy.map { match.range(at: $0) }.first { $0.location != NSNotFound }
                if let hrefRange {
                    let href = ns.substring(with: hrefRange)
                    let label = htmlToText(ns.substring(with: match.range(at: 4)))
                    add(href, label: label)
                }
            }
        }

        let urlPattern = #"(?i)https?://[^\s<>"'，。；！？、]+"#
        if let urlRegex = try? NSRegularExpression(pattern: urlPattern) {
            for source in [plain, htmlToText(html)] {
                let ns = source as NSString
                for match in urlRegex.matches(in: source, range: NSRange(location: 0, length: ns.length)) {
                    var target = ns.substring(with: match.range)
                    let trailingPunct: Set<Character> = [".", ",", ";", ":", "!", "，", "。", "；", "！", "？", "）", "】", "》"]
                    while let last = target.last, trailingPunct.contains(last) {
                        target.removeLast()
                    }
                    for (open, close) in [(Character("("), Character(")")), ("[", "]"), ("{", "}")] {
                        while target.last == close,
                              target.filter({ $0 == close }).count > target.filter({ $0 == open }).count {
                            target.removeLast()
                        }
                    }
                    add(target, label: target)
                }
            }
        }

        return links
    }

    public static func validatedWebURL(_ raw: String) -> String? {
        guard let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              let host = url.host,
              !host.isEmpty
        else {
            return nil
        }
        return url.absoluteString
    }

    // MARK: Private Formatter Helpers

    private static func fromPlainText(_ text: String) -> [MailBodyLine] {
        var out: [MailBodyLine] = []
        var pendingGap = false
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        for rawLine in normalized.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                pendingGap = true
                continue
            }
            let (kind, body) = splitMarkedLine(line)
            if kind == .divider {
                if !out.isEmpty, out.last?.kind != .divider {
                    out.append(MailBodyLine(kind: .divider, text: "", rich: false))
                }
                pendingGap = false
                continue
            }
            let trimmedBody = body.trimmingCharacters(in: .whitespaces)
            if trimmedBody.isEmpty {
                pendingGap = true
                continue
            }
            let listRun = (kind == .bullet && out.last?.kind == .bullet) || (kind == .numbered && out.last?.kind == .numbered)
            if pendingGap && !listRun && !out.isEmpty && out.last?.kind != .gap && out.last?.kind != .divider {
                out.append(MailBodyLine(kind: .gap, text: "", rich: false))
            }
            pendingGap = false
            out.append(MailBodyLine(kind: kind, text: trimmedBody, rich: false))
        }
        while let last = out.last, last.kind == .gap || last.kind == .divider {
            out.removeLast()
        }
        return out
    }

    private static func fromHTML(_ html: String) -> [MailBodyLine] {
        var s = replaceRegex(html, pattern: #"(?s)<!--.*?-->"#, with: " ")
        s = visibleHTML(s)

        if let tableRegex = try? NSRegularExpression(pattern: #"(?is)<table\b([^>]*)>(.*?)</table\s*>"#) {
            let ns = s as NSString
            let matches = tableRegex.matches(in: s, range: NSRange(location: 0, length: ns.length))
            var rebuilt = ""
            var cursor = 0
            for m in matches {
                if m.range.location > cursor {
                    rebuilt += ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
                }
                let attrs = ns.substring(with: m.range(at: 1))
                let inner = ns.substring(with: m.range(at: 2))
                if isLayoutTable(attrs: attrs) {
                    rebuilt += replaceRegex(inner, pattern: #"(?i)</t[dh]>"#, with: "\n")
                } else {
                    rebuilt += ns.substring(with: m.range)
                }
                cursor = m.range.location + m.range.length
            }
            if cursor < ns.length { rebuilt += ns.substring(from: cursor) }
            s = rebuilt
        }

        s = replaceRegex(s, pattern: #"(?is)<(?:script|style|head)[^>]*>.*?</(?:script|style|head)>"#, with: " ")

        if let olRegex = try? NSRegularExpression(pattern: #"(?is)<ol\b[^>]*>(.*?)</ol\s*>"#),
           let liRegex = try? NSRegularExpression(pattern: #"(?is)<li\b[^>]*>"#) {
            let ns = s as NSString
            let matches = olRegex.matches(in: s, range: NSRange(location: 0, length: ns.length))
            var rebuilt = ""
            var cursor = 0
            for m in matches {
                if m.range.location > cursor {
                    rebuilt += ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
                }
                let inner = ns.substring(with: m.range(at: 1))
                let innerNS = inner as NSString
                let liMatches = liRegex.matches(in: inner, range: NSRange(location: 0, length: innerNS.length))
                var olOut = ""
                var innerCursor = 0
                for (idx, lm) in liMatches.enumerated() {
                    if lm.range.location > innerCursor {
                        olOut += innerNS.substring(with: NSRange(location: innerCursor, length: lm.range.location - innerCursor))
                    }
                    olOut += "\n\(idx + 1). "
                    innerCursor = lm.range.location + lm.range.length
                }
                if innerCursor < innerNS.length { olOut += innerNS.substring(from: innerCursor) }
                rebuilt += olOut
                cursor = m.range.location + m.range.length
            }
            if cursor < ns.length { rebuilt += ns.substring(from: cursor) }
            s = rebuilt
        }

        s = transformMatches(s, pattern: #"(?is)<hr\s*/?>|<h[12][^>]*>|<h[3-6][^>]*>|<li[^>]*>|<blockquote[^>]*>"#) { raw in
            let lower = raw.lowercased()
            if lower.hasPrefix("<hr") { return "\n\n---\n\n" }
            if lower.hasPrefix("<h1") || lower.hasPrefix("<h2") { return "\n\n# " }
            if lower.hasPrefix("<h") { return "\n\n## " }
            if lower.hasPrefix("<li") { return "\n• " }
            return "\n> "
        }

        s = replaceRegex(s, pattern: #"(?i)</?(?:strong|b)\b[^>]*>"#, with: "**")
        s = transformMatches(s, pattern: #"(?is)<img\b[^>]*>"#) { tag in
            imageAlt(tag).map { "[图片：\($0)]" } ?? ""
        }
        s = transformMatches(s, pattern: #"(?i)<th\b[^>]*>|</th\s*>"#) { tag in
            tag.hasPrefix("</") ? "** · " : "**"
        }
        s = replaceRegex(s, pattern: #"(?i)</t[dh]>"#, with: " · ")
        s = replaceRegex(s, pattern: #"(?i)</p>|</h[1-6]>|</blockquote>|</table>|</ul>|</ol>|</pre>"#, with: "\n\n")
        s = replaceRegex(s, pattern: #"(?i)<br\s*/?>|</div>|</tr>|</li>"#, with: "\n")
        s = replaceRegex(s, pattern: #"(?s)<[^>]+>"#, with: "")
        s = decodeHTMLEntities(s)
        s = stripZeroWidth(s)

        var out: [MailBodyLine] = []
        var pendingGap = false
        for raw in s.split(separator: "\n", omittingEmptySubsequences: false) {
            let joined = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            var trimmed = joined.trimmingCharacters(in: .whitespaces)
            while trimmed.hasSuffix("·") {
                trimmed.removeLast()
                trimmed = trimmed.trimmingCharacters(in: .whitespaces)
            }
            if trimmed.isEmpty {
                pendingGap = true
                continue
            }
            let (kind, body) = splitMarkedLine(trimmed)
            if kind == .divider {
                if !out.isEmpty, out.last?.kind != .divider {
                    out.append(MailBodyLine(kind: .divider, text: "", rich: true))
                }
                pendingGap = false
                continue
            }
            let listRun = (kind == .bullet && out.last?.kind == .bullet) || (kind == .numbered && out.last?.kind == .numbered)
            if pendingGap && !listRun && !out.isEmpty && out.last?.kind != .gap && out.last?.kind != .divider {
                out.append(MailBodyLine(kind: .gap, text: "", rich: true))
            }
            pendingGap = false
            out.append(MailBodyLine(kind: kind, text: body, rich: true))
        }
        while let last = out.last, last.kind == .gap || last.kind == .divider {
            out.removeLast()
        }
        return out
    }

    private static func splitMarkedLine(_ line: String) -> (MailBodyLineKind, String) {
        if line.hasPrefix("## ") {
            return (.heading, String(line.dropFirst(3)))
        } else if line.hasPrefix("• ") {
            return (.bullet, String(line.dropFirst(2)))
        } else if isNumberedList(line) {
            return (.numbered, line)
        } else if line.hasPrefix("> ") {
            return (.quote, String(line.dropFirst(2)))
        } else if line.hasPrefix("# ") {
            return (.title, String(line.dropFirst(2)))
        } else if line == "---" {
            return (.divider, "")
        } else {
            return (.body, line)
        }
    }

    private static func isNumberedList(_ line: String) -> Bool {
        let digits = line.prefix(while: { $0.isASCII && $0.isNumber })
        guard !digits.isEmpty && digits.count <= 3 else { return false }
        return line.dropFirst(digits.count).hasPrefix(". ")
    }

    private static func isLayoutTable(attrs: String) -> Bool {
        let lower = attrs.lowercased()
        if lower.contains("presentation") { return true }
        if let borderRegex = try? NSRegularExpression(pattern: #"(?i)\bborder\s*=\s*["']?([0-9]+)"#) {
            let ns = lower as NSString
            if let m = borderRegex.firstMatch(in: lower, range: NSRange(location: 0, length: ns.length)),
               let w = Int(ns.substring(with: m.range(at: 1))), w > 0 {
                return false
            }
        }
        if lower.range(of: #"(?i)\bborder\s*:\s*[1-9]"#, options: .regularExpression) != nil {
            return false
        }
        return lower.range(of: #"(?i)\b(?:cellpadding|cellspacing)\s*=\s*["']?0\b"#, options: .regularExpression) != nil
    }

    private static func imageAlt(_ tag: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: #"(?is)\balt\s*=\s*["']([^"']*)["']"#) else {
            return nil
        }
        let ns = tag as NSString
        guard let match = regex.firstMatch(in: tag, range: NSRange(location: 0, length: ns.length)) else {
            return nil
        }
        let text = ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased()
        let noise: Set<String> = ["logo", "icon", "spacer", "pixel", "banner", "avatar", "image", "图片", "图标", "头像", "配图"]
        if text.count < 2 || noise.contains(lower) {
            return nil
        }
        return text
    }

    private static func decodeSingleEntity(_ entity: String) -> Unicode.Scalar? {
        switch entity {
        case "nbsp", "#160", "ensp", "emsp", "thinsp", "#8194", "#8195", "#8201": return " "
        case "amp": return "&"
        case "lt": return "<"
        case "gt": return ">"
        case "quot": return "\""
        case "apos", "#39": return "'"
        case "middot", "#183", "bull", "#8226": return "·"
        case "mdash": return "—"
        case "ndash": return "–"
        case "hellip": return "…"
        case "copy": return "©"
        case "reg": return "®"
        case "zwnj": return Unicode.Scalar(0x200C)
        case "zwj": return Unicode.Scalar(0x200D)
        case "shy": return Unicode.Scalar(0x00AD)
        default:
            if entity.hasPrefix("#x") || entity.hasPrefix("#X") {
                if let code = UInt32(entity.dropFirst(2), radix: 16), let scalar = Unicode.Scalar(code) {
                    return scalar
                }
            } else if entity.hasPrefix("#") {
                if let code = UInt32(entity.dropFirst(1), radix: 10), let scalar = Unicode.Scalar(code) {
                    return scalar
                }
            }
            return nil
        }
    }

    private static func stripZeroWidth(_ text: String) -> String {
        guard text.unicodeScalars.contains(where: { zeroWidthScalars.contains($0) }) else {
            return text
        }
        return String(String.UnicodeScalarView(text.unicodeScalars.filter { !zeroWidthScalars.contains($0) }))
    }

    private static func replaceRegex(_ text: String, pattern: String, with replacement: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(location: 0, length: (text as NSString).length)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: replacement)
    }

    private static func transformMatches(_ text: String, pattern: String, transform: (String) -> String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return text }
        var out = ""
        var cursor = 0
        for m in matches {
            if m.range.location > cursor {
                out += ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
            }
            out += transform(ns.substring(with: m.range))
            cursor = m.range.location + m.range.length
        }
        if cursor < ns.length {
            out += ns.substring(from: cursor)
        }
        return out
    }

    private static func reindex(_ items: [MailBodyLine]) -> [MailBodyLine] {
        items.enumerated().map { MailBodyLine(id: $0.offset, kind: $0.element.kind, text: $0.element.text, rich: $0.element.rich) }
    }
}

// MARK: - Weighted OTP Verification Code Extractor

public struct MailOTPMatch: Equatable, Sendable {
    public let code: String
    public let score: Int

    public init(code: String, score: Int) {
        self.code = code
        self.score = score
    }
}

public enum MailOTPExtractor {
    public static let threshold = 65

    private static let strongPattern =
        #"(?i)[验驗][证證][码碼]|校[验驗][码碼]|[确確][认認][码碼]|[动動][态態](?:密)?[码碼]|安全[码碼]|登[录錄入][码碼]|激活[码碼]|一次性(?:密[码碼]|口令)|otp|one[-\s]?time\s+(?:code|password|passcode)|verification\s+code|security\s+code|auth(?:entication)?\s+code|passcode|\bcode\b|認証コード|인증번호"#
    private static let weakPattern =
        #"(?i)登[录錄入陆陸]|[验驗][证證]|校[验驗]|身份|[确確][认認]|安全|sign[-\s]?in|log[-\s]?in|verify|verification|confirm|authenticate"#
    private static let candidatePattern =
        #"(?:[A-Za-z]{1,3}-)?(?:\d{3,4}[- ]\d{3,4}|\d{4}-\d{4}|[A-Za-z0-9]{3,4}-[A-Za-z0-9]{3,4}|\d{4,8}|[A-Za-z0-9]{4,8})"#
    private static let clockPattern = #"\d{1,2}:\d{2}"#

    private static let orderWords = [
        "订单", "单号", "快递", "运单", "物流", "包裹", "编号", "序号", "发票", "金额", "合计",
        "实付", "应付", "电话", "手机号", "会议号", "会议", "卡尾号", "尾号", "邮编", "sku",
        "訂單", "單號", "快遞", "運單", "編號", "序號", "發票", "金額", "合計", "實付", "應付", "電話", "手機號", "會議", "尾號", "郵編",
        "order", "track", "invoice", "amount", "phone", "meeting", "card ending"
    ]
    private static let moneyWords = ["¥", "￥", "$", "€", "元", "价格", "金额", "合计", "实付", "应付", "價格", "金額", "合計", "實付", "應付"]
    private static let promoWords = ["优惠", "折扣", "促销", "满减", "券", "红包", "coupon", "promo", "discount", "sale", "優惠", "促銷", "滿減", "紅包"]
    private static let expireWords = ["有效", "过期", "失效", "expire", "valid", "minutes", "分钟", "小时内", "過期", "分鐘", "小時內"]

    private static let proseWords: Set<String> = [
        "please", "verify", "confirm", "code", "your", "this", "that", "enter", "click", "continue",
        "account", "email", "password", "security", "valid", "invalid", "expired", "expires", "expire",
        "required", "secret", "secure", "private", "unique", "ready", "active", "inactive", "pending", "sent", "received",
        "request", "requested", "welcome", "thanks", "thank", "regards", "dear", "hello", "team",
        "support", "help", "here", "open", "login", "signin", "sign", "will", "soon", "sample", "example",
        "test", "token", "success", "failure", "correct", "check", "located", "below", "above",
        "copy", "paste", "next", "back", "cancel", "close", "submit", "resend", "retry", "start", "finish",
        "send", "reset", "refresh", "change", "update", "updated", "enabled", "disabled", "complete",
        "only", "none", "normal", "unknown", "missing", "allowed", "denied", "blocked",
        "google", "github", "openai", "apple", "amazon"
    ]

    public static func normalize(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x200B, 0x200C, 0x200D, 0xFEFF, 0x2060:
                continue
            case 0x3000:
                out.append(" ")
            case 0xFF01...0xFF5E:
                if let half = Unicode.Scalar(scalar.value - 0xFEE0) {
                    out.unicodeScalars.append(half)
                } else {
                    out.unicodeScalars.append(scalar)
                }
            default:
                out.unicodeScalars.append(scalar)
            }
        }
        return out
    }

    public static func extract(subject: String, body: String, emphasized: [String] = []) -> MailOTPMatch? {
        let normSubject = normalize(subject)
        let normBody = normalize(String(body.prefix(6000)))
        let hay = "\(normSubject)\n\(normBody)"
        let subjectEndOffset = normSubject.count + 1
        let emph = emphasized.map { normalize($0) }

        guard let candRegex = try? NSRegularExpression(pattern: candidatePattern) else { return nil }
        let fullRange = NSRange(hay.startIndex..<hay.endIndex, in: hay)
        let matches = candRegex.matches(in: hay, range: fullRange)

        var best: (score: Int, pos: Int, inSubject: Bool, match: MailOTPMatch)?
        var alphabetic: MailOTPMatch?
        var alphabeticAmbiguous = false

        for m in matches {
            guard let range = Range(m.range, in: hay) else { continue }
            let prevChar = range.lowerBound > hay.startIndex ? hay[hay.index(before: range.lowerBound)] : nil
            let nextChar = range.upperBound < hay.endIndex ? hay[range.upperBound] : nil
            if (prevChar?.isASCII == true && prevChar?.isLetter == true || prevChar?.isASCII == true && prevChar?.isNumber == true)
                || (nextChar?.isASCII == true && nextChar?.isLetter == true || nextChar?.isASCII == true && nextChar?.isNumber == true) {
                continue
            }

            let text = String(hay[range])
            let isPureAlpha = text.utf8.allSatisfy { ($0 >= 65 && $0 <= 90) || ($0 >= 97 && $0 <= 122) || $0 == 45 || $0 == 32 }
            if isPureAlpha {
                if alphabeticCodeAt(hay: hay, range: range, text: text, emphasized: emph) {
                    if let prev = alphabetic {
                        if prev.code != text { alphabeticAmbiguous = true }
                    } else {
                        alphabetic = MailOTPMatch(code: text, score: threshold)
                    }
                }
                continue
            }

            guard let (score, strongSignal) = scoreAt(
                hay: hay,
                range: range,
                text: text,
                subjectEndOffset: subjectEndOffset,
                emphasized: emph
            ), strongSignal else {
                continue
            }

            let charPos = hay.distance(from: hay.startIndex, to: range.lowerBound)
            let inSubject = charPos < subjectEndOffset
            let candidateMatch = MailOTPMatch(code: text, score: score)

            let isBetter: Bool
            if let currentBest = best {
                isBetter = score > currentBest.score
                    || (score == currentBest.score && inSubject && !currentBest.inSubject)
                    || (score == currentBest.score && inSubject == currentBest.inSubject && charPos < currentBest.pos)
            } else {
                isBetter = true
            }
            if isBetter {
                best = (score, charPos, inSubject, candidateMatch)
            }
        }

        if let bestMatch = best?.match, bestMatch.score >= threshold {
            return bestMatch
        }
        return alphabeticAmbiguous ? nil : alphabetic
    }

    private static func alphabeticCodeAt(
        hay: String,
        range: Range<String.Index>,
        text: String,
        emphasized: [String]
    ) -> Bool {
        let core = text.replacingOccurrences(of: "-", with: "").replacingOccurrences(of: " ", with: "")
        guard (4...8).contains(core.count),
              core.utf8.allSatisfy({ ($0 >= 65 && $0 <= 90) || ($0 >= 97 && $0 <= 122) }),
              !proseWords.contains(core.lowercased())
        else { return false }

        let prefix = sliceBefore(hay, at: range.lowerBound, count: 64)
        guard let strongRe = try? NSRegularExpression(pattern: strongPattern) else { return false }
        let prefixNS = prefix as NSString
        let matches = strongRe.matches(in: prefix, range: NSRange(location: 0, length: prefixNS.length))
        guard let lastLabel = matches.last(where: { m in
            guard let r = Range(m.range, in: prefix) else { return false }
            let word = String(prefix[r])
            if word.caseInsensitiveCompare("code") == .orderedSame { return false }
            let beforeChar = r.lowerBound > prefix.startIndex ? prefix[prefix.index(before: r.lowerBound)] : nil
            let afterChar = r.upperBound < prefix.endIndex ? prefix[r.upperBound] : nil
            let beforeAlnum = beforeChar?.isASCII == true && (beforeChar!.isLetter || beforeChar!.isNumber)
            let afterAlnum = afterChar?.isASCII == true && (afterChar!.isLetter || afterChar!.isNumber)
            return !beforeAlnum && !afterAlnum
        }), let labelRange = Range(lastLabel.range, in: prefix) else {
            return false
        }

        let quotes = CharacterSet(charactersIn: "\"'“”‘’「」`")
        let rawGap = String(prefix[labelRange.upperBound...])
        var gap = rawGap.trimmingCharacters(in: .whitespacesAndNewlines)
        gap = gap.trimmingCharacters(in: quotes).trimmingCharacters(in: .whitespacesAndNewlines)
        gap = gap.trimmingCharacters(in: CharacterSet(charactersIn: ":：=")).trimmingCharacters(in: .whitespacesAndNewlines)
        gap = gap.lowercased()
        guard ["", "is", "为", "為", "是"].contains(gap) else { return false }

        let tailRaw = String(hay[range.upperBound...])
        let tailTrimmedQuotes = trimLeading(tailRaw, in: quotes)
        let tail = trimLeading(tailTrimmedQuotes, in: CharacterSet(charactersIn: " \t"))
        if let first = tail.first, ["@", "/", "\\", "_", "-"].contains(first) { return false }
        if tail.hasPrefix("."), let second = tail.dropFirst().first, second.isASCII && (second.isLetter || second.isNumber) {
            return false
        }
        let terminalChars: Set<Character> = ["\r", "\n", ".", ",", "，", "。", ";", "；", "!", "！", ")", "）"]
        let isTerminal = tail.isEmpty || (tail.first.map { terminalChars.contains($0) } ?? false)

        let lineStart = hay[..<range.lowerBound].lastIndex(of: "\n").map { hay.index(after: $0) } ?? hay.startIndex
        let lineEnd = hay[range.upperBound...].firstIndex(of: "\n") ?? hay.endIndex
        let ownLine = hay[lineStart..<lineEnd].trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: quotes) == text
        let exactEmphasis = emphasized.contains { $0.trimmingCharacters(in: .whitespacesAndNewlines) == text }

        if !isTerminal && !exactEmphasis { return false }
        if rawGap.contains("\n") {
            if !ownLine && !exactEmphasis { return false }
        } else if !rawGap.contains(":") && !rawGap.contains("：") && !rawGap.contains("=")
                    && !(gap != "" && core.filter(\.isUppercase).count >= 2)
                    && !exactEmphasis {
            return false
        }

        let around6 = sliceAround(hay, start: range.lowerBound, end: range.upperBound, count: 6)
        let before20 = sliceBefore(hay, at: range.lowerBound, count: 20)
        let after8 = sliceAfter(hay, at: range.upperBound, count: 8)
        let around40 = sliceAround(hay, start: range.lowerBound, end: range.upperBound, count: 40)

        return !containsAny(around6, words: moneyWords)
            && !containsAny(before20, words: orderWords)
            && !containsAny(after8, words: orderWords)
            && !containsAny(around40, words: promoWords)
    }

    private static func scoreAt(
        hay: String,
        range: Range<String.Index>,
        text: String,
        subjectEndOffset: Int,
        emphasized: [String]
    ) -> (Int, Bool)? {
        let core = text.filter { $0.isLetter || $0.isNumber }
        let digits = core.filter { $0.isASCII && $0.isNumber }.count
        let letters = core.filter { $0.isASCII && $0.isLetter }.count
        guard digits > 0 else { return nil }

        let mixed = letters > 0
        let separated = text.contains("-") || text.contains(" ")
        let len = core.count

        var score: Int
        if mixed {
            guard len >= 5 else { return nil }
            if len == 6 { score = 20 }
            else if separated { score = 22 }
            else { score = 14 }
        } else {
            switch len {
            case 6: score = separated ? 28 : 30
            case 7, 8: score = separated ? 22 : 18
            case 5: score = 20
            case 4: score = 16
            default: return nil
            }
        }

        let b40 = sliceBefore(hay, at: range.lowerBound, count: 40)
        let b250 = sliceBefore(hay, at: range.lowerBound, count: 250)
        let b60 = sliceBefore(hay, at: range.lowerBound, count: 60)
        let a40 = sliceAfter(hay, at: range.upperBound, count: 40)

        // Hard rejects: URL / email / date & clock / money / order
        var tokenStart = range.lowerBound
        while tokenStart > hay.startIndex {
            let prev = hay.index(before: tokenStart)
            if hay[prev].isWhitespace { break }
            tokenStart = prev
        }
        var tokenEnd = range.upperBound
        while tokenEnd < hay.endIndex, !hay[tokenEnd].isWhitespace {
            tokenEnd = hay.index(after: tokenEnd)
        }
        let token = String(hay[tokenStart..<tokenEnd])
        let tl = token.lowercased()
        if tl.contains("http") || tl.contains("www.") || token.contains("/") || token.contains("@") {
            return nil
        }

        let dateWin = sliceAround(hay, start: range.lowerBound, end: range.upperBound, count: 6)
        if containsAny(dateWin, words: ["年", "月", "日", "有效期至"])
            || matchesRegex(dateWin, pattern: clockPattern)
            || matchesRegex(sliceBefore(hay, at: range.lowerBound, count: 8), pattern: clockPattern) {
            return nil
        }

        if containsAny(sliceAround(hay, start: range.lowerBound, end: range.upperBound, count: 6), words: moneyWords) {
            return nil
        }
        if containsAny(sliceBefore(hay, at: range.lowerBound, count: 20), words: orderWords)
            || containsAny(sliceAfter(hay, at: range.upperBound, count: 8), words: orderWords) {
            return nil
        }

        if len == 4, !mixed, let year = Int(core), (1900...2100).contains(year) {
            score -= 35
        }

        let strongBefore = matchesRegex(b40, pattern: strongPattern)
        let strongAfter = matchesRegex(a40, pattern: strongPattern)
        if strongBefore {
            score += 40
        } else if matchesRegex(b250, pattern: strongPattern) {
            score += 22
        } else if matchesRegex(b60, pattern: weakPattern) {
            score += 15
        }
        if strongAfter {
            score += 28
        }

        let lineStart = hay[..<range.lowerBound].lastIndex(of: "\n").map { hay.index(after: $0) } ?? hay.startIndex
        let lineEnd = hay[range.lowerBound...].firstIndex(of: "\n") ?? hay.endIndex
        let lineTrimChars = CharacterSet(charactersIn: "。，,.！!、;； \t\r")
        let ownLine = hay[lineStart..<lineEnd].trimmingCharacters(in: lineTrimChars) == text
        let colon = hay[..<range.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix(":")
        let charPos = hay.distance(from: hay.startIndex, to: range.lowerBound)
        let inSubject = charPos < subjectEndOffset
        let isEmph = emphasized.contains { $0.contains(text) }

        if mixed && !(ownLine || colon || inSubject || isEmph) {
            return nil
        }

        if ownLine { score += 15 }
        if colon { score += 10 }
        if inSubject { score += 15 }
        if isEmph { score += 25 }

        if containsAny(b40, words: ["验证码是", "验证码为", "校验码是", "驗證碼是", "驗證碼為", "校驗碼是", "code is", "code:"]) {
            score += 5
        }
        if containsAny(a40, words: expireWords) || containsAny(b60, words: expireWords) {
            score += 5
        }
        if containsAny(sliceAround(hay, start: range.lowerBound, end: range.upperBound, count: 40), words: promoWords) {
            score -= 30
        }

        let strongSignal = strongBefore || strongAfter || inSubject || isEmph || ownLine || colon
        return (score, strongSignal)
    }

    private static func sliceBefore(_ text: String, at index: String.Index, count: Int) -> String {
        var idx = index
        var remaining = count
        while idx > text.startIndex && remaining > 0 {
            idx = text.index(before: idx)
            remaining -= 1
        }
        return String(text[idx..<index])
    }

    private static func sliceAfter(_ text: String, at index: String.Index, count: Int) -> String {
        var idx = index
        var remaining = count
        while idx < text.endIndex && remaining > 0 {
            idx = text.index(after: idx)
            remaining -= 1
        }
        return String(text[index..<idx])
    }

    private static func sliceAround(_ text: String, start: String.Index, end: String.Index, count: Int) -> String {
        sliceBefore(text, at: start, count: count) + sliceAfter(text, at: end, count: count)
    }

    private static func containsAny(_ text: String, words: [String]) -> Bool {
        let lower = text.lowercased()
        return words.contains { lower.contains($0) }
    }

    private static func matchesRegex(_ text: String, pattern: String) -> Bool {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return false }
        let range = NSRange(location: 0, length: (text as NSString).length)
        return re.firstMatch(in: text, range: range) != nil
    }

    private static func trimLeading(_ text: String, in set: CharacterSet) -> String {
        var idx = text.startIndex
        while idx < text.endIndex {
            let scalar = text[idx].unicodeScalars.first
            if let scalar, set.contains(scalar), text[idx].unicodeScalars.count == 1 {
                idx = text.index(after: idx)
            } else {
                break
            }
        }
        return String(text[idx...])
    }
}
