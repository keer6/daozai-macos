import SwiftUI
import AppKit
import DaozaiCore

public struct MailPageView: View {
    @ObservedObject private var store: MailStore
    private let palette: SkinPalette
    @Binding private var isEditingInput: Bool
    private let onCopyCode: (String) -> Void
    private let onOpenSettings: () -> Void
    private let hideExpiredCodes: Bool
    private let isEnglish: Bool

    private func t(_ zh: String, _ en: String) -> String { isEnglish ? en : zh }

    @State private var searchText: String = ""
    @State private var onlyUnreadFilter: Bool = false
    @State private var onlyCodesFilter: Bool = false
    @State private var copiedFeedbackKey: String? = nil
    @State private var revealedExpiredIDs: Set<String> = []
    @FocusState private var searchFocused: Bool

    private static let timeFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    public init(
        store: MailStore,
        palette: SkinPalette,
        isEditingInput: Binding<Bool>,
        onCopyCode: @escaping (String) -> Void = { _ in },
        onOpenSettings: @escaping () -> Void = {},
        hideExpiredCodes: Bool = false,
        isEnglish: Bool = false
    ) {
        self.store = store
        self.palette = palette
        self._isEditingInput = isEditingInput
        self.onCopyCode = onCopyCode
        self.onOpenSettings = onOpenSettings
        self.hideExpiredCodes = hideExpiredCodes
        self.isEnglish = isEnglish
    }

    private var enabledAccounts: [MailAccount] {
        store.accounts.filter(\.enabled)
    }

    private var filteredMessages: [MailMessage] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return store.messages.filter { msg in
            if onlyUnreadFilter && msg.seen {
                return false
            }
            if onlyCodesFilter && (visibleCode(for: msg) == nil && msg.code == nil) {
                return false
            }
            guard !query.isEmpty else { return true }
            return msg.subject.lowercased().contains(query)
                || msg.from.lowercased().contains(query)
                || msg.accountEmail.lowercased().contains(query)
                || (msg.code?.lowercased().contains(query) ?? false)
                || msg.plainBody.lowercased().contains(query)
        }
    }

    private var primaryWebmailURL: URL? {
        for account in enabledAccounts {
            if let str = account.provider.webmailURL, let url = URL(string: str) {
                return url
            }
        }
        return nil
    }

    private var latestStatusAlert: String? {
        for account in enabledAccounts {
            if let status = store.statuses[account.id.uuidString],
               !status.isEmpty,
               !status.hasPrefix("已同步"),
               !status.hasPrefix("已移入") {
                return "\(account.email): \(status)"
            }
        }
        return nil
    }

    public var body: some View {
        Group {
            if let selected = store.selectedMessage {
                MailReaderView(
                    message: selected,
                    palette: palette,
                    isEnglish: isEnglish,
                    visibleCode: visibleCode(for: selected),
                    hasHiddenExpiredCode: isCodeHidden(for: selected),
                    copiedFeedback: copiedFeedbackKey == selected.id,
                    onBack: {
                        store.selectMessage(nil)
                    },
                    onToggleRead: {
                        store.markRead(selected, seen: !selected.seen)
                    },
                    onMoveToTrash: {
                        store.moveToTrash(selected)
                    },
                    onCopyCode: { code in
                        triggerCopy(code: code, key: selected.id)
                    },
                    onRevealExpiredCode: {
                        revealedExpiredIDs.insert(selected.id)
                    }
                )
            } else {
                inboxBody
            }
        }
        .padding(.horizontal, 4)
        .onChange(of: searchFocused) { _, focused in
            if isEditingInput != focused {
                isEditingInput = focused
            }
        }
        .onChange(of: store.selectedMessage?.id) { _, newValue in
            if newValue != nil && (searchFocused || isEditingInput) {
                searchFocused = false
                isEditingInput = false
            }
        }
        .onDisappear {
            if searchFocused || isEditingInput {
                searchFocused = false
                isEditingInput = false
            }
        }
    }

    // MARK: - Inbox View

    private var inboxBody: some View {
        VStack(spacing: 6) {
            if enabledAccounts.isEmpty {
                emptyAccountsState
            } else {
                inboxToolbar

                if let alert = latestStatusAlert {
                    HStack(spacing: 5) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.system(size: 9.5))
                            .foregroundStyle(DaozaiColors.orange)
                        Text(alert)
                            .font(.system(size: 9.5))
                            .foregroundStyle(palette.primaryText)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Button(t("设置", "Settings"), action: onOpenSettings)
                            .buttonStyle(.plain)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(DaozaiColors.blue)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(DaozaiColors.orange.opacity(palette.isLight ? 0.14 : 0.12))
                    )
                }

                if store.messages.isEmpty {
                    emptyInboxState
                } else if filteredMessages.isEmpty {
                    VStack(spacing: 5) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 16))
                            .foregroundStyle(palette.dimText)
                        Text(t("未找到匹配的邮件", "No matching messages"))
                            .font(.system(size: 11))
                            .foregroundStyle(palette.secondaryText)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 4) {
                            ForEach(filteredMessages) { msg in
                                messageRow(msg)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    private var inboxToolbar: some View {
        HStack(spacing: 5) {
            // Search box bound to `isEditingInput`
            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 9.5))
                    .foregroundStyle(palette.dimText)

                TextField(t("搜索发件人、主题或验证码…", "Search sender, subject, or OTP…"), text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.primaryText)
                    .focused($searchFocused)
                    .onSubmit {
                        searchFocused = false
                        isEditingInput = false
                    }

                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                        searchFocused = false
                        isEditingInput = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 9.5))
                            .foregroundStyle(palette.dimText)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(palette.buttonBackground))
            .onTapGesture {
                searchFocused = true
                isEditingInput = true
            }

            Button {
                onlyUnreadFilter.toggle()
            } label: {
                Text(t("未读", "Unread"))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(onlyUnreadFilter ? .white : palette.secondaryText)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(onlyUnreadFilter ? DaozaiColors.blue : palette.buttonBackground))
            }
            .buttonStyle(.plain)
            .help(t("仅显示未读邮件", "Show unread only"))

            Button {
                onlyCodesFilter.toggle()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "number")
                        .font(.system(size: 9, weight: .bold))
                    Text(t("验证码", "OTP"))
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .foregroundStyle(onlyCodesFilter ? .white : palette.secondaryText)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(Capsule().fill(onlyCodesFilter ? DaozaiColors.green : palette.buttonBackground))
            }
            .buttonStyle(.plain)
            .help(t("仅显示包含验证码的邮件", "Show OTP messages only"))

            if let webmailURL = primaryWebmailURL {
                Button {
                    NSWorkspace.shared.open(webmailURL)
                } label: {
                    Image(systemName: "safari")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.secondaryText)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(palette.buttonBackground))
                }
                .buttonStyle(.plain)
                .help(t("在浏览器中打开网页版邮箱", "Open Webmail"))
            }

            Button {
                store.syncAll()
            } label: {
                Group {
                    if store.isSyncing {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.secondaryText)
                    }
                }
                .frame(width: 22, height: 22)
                .background(Circle().fill(palette.buttonBackground))
            }
            .buttonStyle(.plain)
            .disabled(store.isSyncing)
            .help(t("同步收件箱", "Sync Inbox"))

            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.secondaryText)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(palette.buttonBackground))
            }
            .buttonStyle(.plain)
            .help(t("在设置中管理邮箱账号", "Manage Mail Accounts"))
        }
    }

    private func messageRow(_ msg: MailMessage) -> some View {
        let code = visibleCode(for: msg)
        let copied = copiedFeedbackKey == msg.id

        return HStack(spacing: 7) {
            Circle()
                .fill(msg.seen ? Color.clear : DaozaiColors.blue)
                .frame(width: 6, height: 6)

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 5) {
                    Text(msg.from)
                        .font(.system(size: 10, weight: msg.seen ? .medium : .bold))
                        .foregroundStyle(msg.seen ? palette.secondaryText : palette.primaryText)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Text(relativeTimeText(for: msg))
                        .font(.system(size: 9, design: .rounded))
                        .foregroundStyle(palette.dimText)
                }

                Text(msg.subject)
                    .font(.system(size: 11, weight: msg.seen ? .regular : .semibold))
                    .foregroundStyle(msg.seen ? palette.secondaryText : palette.primaryText)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let code {
                Button {
                    triggerCopy(code: code, key: msg.id)
                } label: {
                    HStack(spacing: 3) {
                        Text(copied ? t("已复制", "Copied") : code)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 8.5, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(copied ? DaozaiColors.blue : DaozaiColors.green)
                    )
                }
                .buttonStyle(.plain)
                .help(t("点击复制验证码 \(code)", "Copy OTP \(code)"))
            } else if isCodeHidden(for: msg) {
                Text(t("已隐藏", "Hidden"))
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(palette.dimText)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.buttonBackground))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5.5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(palette.cardBackground)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            searchFocused = false
            isEditingInput = false
            store.selectMessage(msg)
        }
    }

    private var emptyAccountsState: some View {
        VStack(spacing: 7) {
            Image(systemName: "envelope.badge")
                .font(.system(size: 22))
                .foregroundStyle(DaozaiColors.blue)

            Text(t("暂未连接邮箱账号", "No Mail Accounts Connected"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.primaryText)

            Text(t("支持 QQ / 163 / 126 / 腾讯企业邮 / iCloud / Gmail / 自定义 IMAP over TLS，自动识别并一键复制验证码",
                   "Supports QQ / 163 / iCloud / Gmail / custom IMAP over TLS with automatic 1-click OTP extraction"))
                .font(.system(size: 10))
                .foregroundStyle(palette.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)

            Button(action: onOpenSettings) {
                Label(t("前往设置添加邮箱", "Add Account in Settings"), systemImage: "gearshape.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(DaozaiColors.blue))
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(palette.cardBackground))
    }

    private var emptyInboxState: some View {
        VStack(spacing: 7) {
            if store.isSyncing {
                ProgressView().controlSize(.small)
                Text(t("正在同步收件箱…", "Syncing inbox…"))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondaryText)
            } else {
                Image(systemName: "tray")
                    .font(.system(size: 20))
                    .foregroundStyle(palette.dimText)
                Text(t("收件箱暂无最近邮件", "No recent messages"))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondaryText)
                Button(t("立即同步", "Sync Now")) {
                    store.syncAll()
                }
                .buttonStyle(.plain)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 11)
                .padding(.vertical, 4)
                .background(Capsule().fill(DaozaiColors.blue))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(palette.cardBackground))
    }

    // MARK: - Helpers

    private func visibleCode(for message: MailMessage) -> String? {
        guard let code = message.code, !code.isEmpty else { return nil }
        if isCodeHidden(for: message) {
            return nil
        }
        return code
    }

    private func isCodeHidden(for message: MailMessage) -> Bool {
        guard hideExpiredCodes,
              let code = message.code, !code.isEmpty,
              let receivedAt = message.receivedAt,
              !revealedExpiredIDs.contains(message.id)
        else {
            return false
        }
        return Date().timeIntervalSince(receivedAt) > 900
    }

    private func triggerCopy(code: String, key: String) {
        onCopyCode(code)
        copiedFeedbackKey = key
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            if copiedFeedbackKey == key {
                copiedFeedbackKey = nil
            }
        }
    }

    private func relativeTimeText(for msg: MailMessage) -> String {
        guard let date = msg.receivedAt else {
            return msg.timeText.isEmpty ? "--:--" : msg.timeText
        }
        let delta = max(0, Int(Date().timeIntervalSince(date)))
        if delta < 60 { return t("刚刚", "Now") }
        if delta < 3600 { return isEnglish ? "\(delta / 60)m ago" : "\(delta / 60) 分钟前" }
        if Calendar.current.isDateInToday(date) {
            return Self.timeFmt.string(from: date)
        }
        return msg.timeText.isEmpty ? (isEnglish ? "\(delta / 86_400)d ago" : "\(delta / 86_400) 天前") : msg.timeText
    }
}

// MARK: - Inline Full-Body Mail Reader

private struct MailReaderView: View {
    let message: MailMessage
    let palette: SkinPalette
    let isEnglish: Bool
    let visibleCode: String?
    let hasHiddenExpiredCode: Bool
    let copiedFeedback: Bool
    let onBack: () -> Void
    let onToggleRead: () -> Void
    let onMoveToTrash: () -> Void
    let onCopyCode: (String) -> Void
    let onRevealExpiredCode: () -> Void

    private func t(_ zh: String, _ en: String) -> String { isEnglish ? en : zh }

    private var bodyLines: [MailBodyLine] {
        MailBodyFormatter.lines(html: message.htmlBody, plain: message.plainBody)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Top action bar
            HStack(spacing: 5) {
                Button(action: onBack) {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 9, weight: .bold))
                        Text(t("收件箱", "Inbox"))
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(palette.primaryText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(palette.buttonBackground))
                }
                .buttonStyle(.plain)

                Spacer(minLength: 4)

                if let code = visibleCode {
                    Button {
                        onCopyCode(code)
                    } label: {
                        HStack(spacing: 3) {
                            Text(copiedFeedback ? "\(t("已复制", "Copied")) \(code)" : "\(t("验证码", "OTP")) \(code)")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                            Image(systemName: copiedFeedback ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 8.5, weight: .semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(copiedFeedback ? DaozaiColors.blue : DaozaiColors.green))
                    }
                    .buttonStyle(.plain)
                } else if hasHiddenExpiredCode {
                    Button(t("显示过期验证码", "Show Expired OTP"), action: onRevealExpiredCode)
                        .buttonStyle(.plain)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(DaozaiColors.orange)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(DaozaiColors.orange.opacity(0.16)))
                }

                Button(action: onToggleRead) {
                    Image(systemName: message.seen ? "envelope.badge" : "envelope.open")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.secondaryText)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(palette.buttonBackground))
                }
                .buttonStyle(.plain)
                .help(message.seen ? t("标为未读", "Mark Unread") : t("标为已读", "Mark Read"))

                Button(action: onMoveToTrash) {
                    Image(systemName: "trash")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(DaozaiColors.redTop)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(DaozaiColors.red.opacity(0.14)))
                }
                .buttonStyle(.plain)
                .help(t("移入回收站", "Move to Trash"))
            }

            // Scrollable header + formatted body + link chips
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 6) {
                    VStack(alignment: .leading, spacing: 2.5) {
                        Text(message.subject)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(palette.primaryText)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 6) {
                            Text(message.from)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(palette.secondaryText)
                                .lineLimit(1)
                            Text("·")
                                .foregroundStyle(palette.dimText)
                            Text(message.accountEmail)
                                .font(.system(size: 9.5))
                                .foregroundStyle(palette.dimText)
                                .lineLimit(1)
                            Spacer(minLength: 2)
                            if !message.timeText.isEmpty {
                                Text(message.timeText)
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(palette.dimText)
                            }
                        }
                    }

                    Divider().overlay(palette.strokeBorder)

                    if bodyLines.isEmpty {
                        Text(t("（这封邮件没有可显示的文本正文）", "(No displayable text content)"))
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.dimText)
                            .padding(.vertical, 6)
                    } else {
                        VStack(alignment: .leading, spacing: 3.5) {
                            ForEach(bodyLines) { line in
                                bodyLineView(line)
                            }
                        }
                    }

                    if !message.links.isEmpty {
                        Divider().overlay(palette.strokeBorder)
                            .padding(.top, 2)

                        Text(t("邮件中的链接", "Links in Message"))
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(palette.secondaryText)

                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(message.links.prefix(8)) { link in
                                if let safeURLString = MailBodyFormatter.validatedWebURL(link.url),
                                   let url = URL(string: safeURLString) {
                                    Button {
                                        NSWorkspace.shared.open(url)
                                    } label: {
                                        HStack(spacing: 4) {
                                            Image(systemName: "link")
                                                .font(.system(size: 9, weight: .semibold))
                                            Text(link.label)
                                                .font(.system(size: 10, weight: .medium))
                                                .lineLimit(1)
                                            Spacer(minLength: 0)
                                            Image(systemName: "arrow.up.right")
                                                .font(.system(size: 8.5, weight: .bold))
                                        }
                                        .foregroundStyle(DaozaiColors.blue)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 4)
                                        .background(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .fill(DaozaiColors.blue.opacity(palette.isLight ? 0.12 : 0.14))
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .help(safeURLString)
                                }
                            }
                        }
                    }
                }
                .padding(9)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))
        }
    }

    @ViewBuilder
    private func bodyLineView(_ line: MailBodyLine) -> some View {
        switch line.kind {
        case .title:
            richText(line.text, size: 12, color: palette.primaryText, baseBold: true, parseBold: line.rich)
                .padding(.top, 2)
        case .heading:
            richText(line.text, size: 11, color: palette.primaryText, baseBold: true, parseBold: line.rich)
                .padding(.top, 2)
        case .body:
            richText(line.text, size: 10.5, color: palette.primaryText.opacity(0.92), baseBold: false, parseBold: line.rich)
        case .bullet:
            HStack(alignment: .top, spacing: 5) {
                Text("•")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(DaozaiColors.blue)
                richText(line.text, size: 10.5, color: palette.primaryText.opacity(0.92), baseBold: false, parseBold: line.rich)
            }
            .padding(.leading, 4)
        case .numbered:
            richText(line.text, size: 10.5, color: palette.primaryText.opacity(0.92), baseBold: false, parseBold: line.rich)
                .padding(.leading, 4)
        case .quote:
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 1)
                    .fill(palette.dimText)
                    .frame(width: 2)
                richText(line.text, size: 10, color: palette.secondaryText, baseBold: false, parseBold: line.rich)
            }
            .padding(.leading, 3)
        case .gap:
            Spacer().frame(height: 3)
        case .divider:
            Divider().overlay(palette.strokeBorder)
                .padding(.vertical, 2)
        }
    }

    private func richText(
        _ raw: String,
        size: CGFloat,
        color: Color,
        baseBold: Bool,
        parseBold: Bool
    ) -> Text {
        guard parseBold, raw.contains("**") else {
            return Text(raw)
                .font(.system(size: size, weight: baseBold ? .bold : .regular))
                .foregroundColor(color)
        }
        let segments = raw.components(separatedBy: "**")
        var combined = Text("")
        for (idx, part) in segments.enumerated() where !part.isEmpty {
            let bold = baseBold || (idx % 2 == 1)
            combined = combined + Text(part)
                .font(.system(size: size, weight: bold ? .bold : .regular))
                .foregroundColor(color)
        }
        return combined
    }
}
