import SwiftUI
import DaozaiCore

public struct AIQuotaPageView: View {
    @ObservedObject private var store: AIQuotaStore
    private let palette: SkinPalette
    private let decimalPlaces: Int
    private let refreshMinutes: Int
    private let onOpenSettings: () -> Void

    private static let timeFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()
    private static let dateFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM/dd"
        return f
    }()

    public init(
        store: AIQuotaStore,
        palette: SkinPalette,
        decimalPlaces: Int = 2,
        refreshMinutes: Int = 5,
        onOpenSettings: @escaping () -> Void = {}
    ) {
        self.store = store
        self.palette = palette
        self.decimalPlaces = decimalPlaces
        self.refreshMinutes = refreshMinutes
        self.onOpenSettings = onOpenSettings
    }

    private var enabledAccounts: [AIQuotaAccount] {
        store.accounts.filter(\.enabled)
    }

    private var activeAccount: AIQuotaAccount? {
        if !store.selectedAccountID.isEmpty,
           let matched = enabledAccounts.first(where: { $0.id == store.selectedAccountID }) {
            return matched
        }
        return enabledAccounts.first
    }

    public var body: some View {
        VStack(spacing: 6) {
            if enabledAccounts.isEmpty {
                emptyState
            } else {
                accountSwitcherBar
                if let account = activeAccount {
                    accountDetailBody(for: account)
                }
            }
        }
        .padding(.horizontal, 4)
    }

    // MARK: - Account Switcher Bar

    private var accountSwitcherBar: some View {
        HStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(enabledAccounts) { account in
                        let selected = account.id == activeAccount?.id
                        let hasError = store.errors[account.id] != nil
                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                store.selectAccount(id: account.id)
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: providerSymbol(account.provider))
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(selected ? .white : providerAccent(account.provider))

                                Text(account.alias)
                                    .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                                    .foregroundStyle(selected ? .white : palette.primaryText)
                                    .lineLimit(1)

                                if account.pinned {
                                    Image(systemName: "pin.fill")
                                        .font(.system(size: 8))
                                        .foregroundStyle(selected ? Color.white.opacity(0.9) : DaozaiColors.yellow)
                                }

                                if hasError {
                                    Circle()
                                        .fill(DaozaiColors.orange)
                                        .frame(width: 5, height: 5)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(
                                Capsule().fill(
                                    selected
                                        ? DaozaiColors.purple.opacity(0.9)
                                        : palette.buttonBackground
                                )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 4) {
                if let account = activeAccount {
                    Button {
                        store.togglePinned(id: account.id)
                    } label: {
                        Image(systemName: account.pinned ? "pin.fill" : "pin")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(account.pinned ? DaozaiColors.yellow : palette.secondaryText)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(account.pinned ? DaozaiColors.yellow.opacity(0.18) : palette.buttonBackground))
                    }
                    .buttonStyle(.plain)
                    .help(account.pinned ? "已固定为常驻摘要账号" : "固定到收起状态摘要")
                }

                Button {
                    if let account = activeAccount {
                        store.refresh(accountID: account.id)
                    } else {
                        store.refreshAll()
                    }
                } label: {
                    Group {
                        if store.isRefreshing {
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
                .disabled(store.isRefreshing)
                .help("刷新当前额度")

                Button(action: onOpenSettings) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.secondaryText)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(palette.buttonBackground))
                }
                .buttonStyle(.plain)
                .help("在设置中管理 AI 额度账号")
            }
        }
    }

    // MARK: - Detail Body

    private func accountDetailBody(for account: AIQuotaAccount) -> some View {
        let snapshot = store.snapshots[account.id]
        let errorMessage = store.errors[account.id]
        let accent = providerAccent(account.provider)

        return TimelineView(.periodic(from: .now, by: 60)) { context in
            let now = context.date
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 6) {
                    if let errorMessage {
                        errorBanner(message: errorMessage, account: account)
                    }

                    if let snapshot {
                        snapshotHeader(snapshot: snapshot, account: account, accent: accent)

                        if !snapshot.windows.isEmpty {
                            windowsSection(snapshot: snapshot, accent: accent, now: now)
                        }

                        if !snapshot.extraWindows.isEmpty {
                            VStack(spacing: 4) {
                                ForEach(Array(snapshot.extraWindows.enumerated()), id: \.offset) { _, win in
                                    windowBarRow(window: win, accent: DaozaiColors.cyan, now: now)
                                }
                            }
                        }

                        if !snapshot.balances.isEmpty {
                            balancesSection(balances: snapshot.balances, accent: accent)
                        }

                        if snapshot.windows.isEmpty && snapshot.extraWindows.isEmpty && snapshot.balances.isEmpty {
                            Text("暂未返回可展示的额度数据")
                                .font(.system(size: 11))
                                .foregroundStyle(palette.secondaryText)
                                .frame(maxWidth: .infinity, minHeight: 72)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))
                        }
                    } else if errorMessage == nil {
                        loadingOrPendingCard(for: account, accent: accent)
                    } else if account.provider == .claudeCode {
                        claudeCodeHintCard
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func snapshotHeader(snapshot: AIQuotaSnapshot, account: AIQuotaAccount, accent: Color) -> some View {
        HStack(spacing: 6) {
            Text(snapshot.providerName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.primaryText)

            if !snapshot.planTitle.isEmpty {
                Text(snapshot.planTitle)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(accent.opacity(0.16)))
            }

            if snapshot.isAvailable == false {
                Text("余额不足")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(DaozaiColors.red.opacity(0.85)))
            }

            if let expiresAt = snapshot.expiresAt {
                Text("到期 \(shortDateText(expiresAt))")
                    .font(.system(size: 9.5))
                    .foregroundStyle(palette.dimText)
            }

            Spacer(minLength: 4)

            if snapshot.isStale(refreshMinutes: refreshMinutes) {
                Text("数据较旧")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(DaozaiColors.orange)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(DaozaiColors.orange.opacity(0.16)))
            }

            Text("更新 \(shortTimeText(snapshot.updatedAt))")
                .font(.system(size: 9.5, design: .monospaced))
                .foregroundStyle(palette.dimText)
        }
        .padding(.horizontal, 2)
    }

    @ViewBuilder
    private func windowsSection(snapshot: AIQuotaSnapshot, accent: Color, now: Date) -> some View {
        let rings = snapshot.rings(maxCount: 2)
        let ringLabels = Set(rings.map(\.label))
        let overflowWindows = snapshot.windows.filter { !ringLabels.contains($0.label) }

        HStack(spacing: 7) {
            ForEach(Array(rings.enumerated()), id: \.offset) { _, window in
                ringCard(window: window, accent: accent, now: now)
            }
        }

        if !overflowWindows.isEmpty {
            VStack(spacing: 4) {
                ForEach(Array(overflowWindows.enumerated()), id: \.offset) { _, win in
                    windowBarRow(window: win, accent: accent, now: now)
                }
            }
        }
    }

    private func ringCard(window: AIQuotaWindow, accent: Color, now: Date) -> some View {
        let pct = max(0, min(100, window.remainingPercent))
        let meterColor = statusColor(forRemainingPercent: pct, defaultAccent: accent)

        return HStack(spacing: 10) {
            ZStack {
                Circle()
                    .stroke(palette.trackBackground, lineWidth: 5)
                Circle()
                    .trim(from: 0, to: CGFloat(pct / 100.0))
                    .stroke(meterColor, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))

                Text(pct > 0 && pct < 1 ? "<1%" : String(format: "%.0f%%", pct))
                    .font(.system(size: 10.5, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(palette.primaryText)
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 2.5) {
                Text(window.label)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                    .lineLimit(1)

                if let fullAmount = window.fullAmountText {
                    Text(fullAmount)
                        .font(.system(size: 10.5, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(meterColor)
                        .lineLimit(1)
                } else {
                    Text("剩余 \(window.valueText)")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(meterColor)
                        .lineLimit(1)
                }

                if let resetAt = window.resetAt {
                    Text(resetCountdownText(to: resetAt, from: now))
                        .font(.system(size: 9.5, design: .rounded))
                        .foregroundStyle(palette.dimText)
                        .lineLimit(1)
                } else {
                    Text("重置时间未知")
                        .font(.system(size: 9.5))
                        .foregroundStyle(palette.dimText)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))
    }

    private func windowBarRow(window: AIQuotaWindow, accent: Color, now: Date) -> some View {
        let pct = max(0, min(100, window.remainingPercent))
        let meterColor = statusColor(forRemainingPercent: pct, defaultAccent: accent)

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(window.label)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if let resetAt = window.resetAt {
                    Text(resetCountdownText(to: resetAt, from: now))
                        .font(.system(size: 9.5))
                        .foregroundStyle(palette.dimText)
                }

                Text(window.valueText)
                    .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(meterColor)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.trackBackground)
                    Capsule()
                        .fill(meterColor)
                        .frame(width: max(4, geo.size.width * CGFloat(pct / 100.0)))
                }
            }
            .frame(height: 5)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(palette.cardBackground))
    }

    private func balancesSection(balances: [AIQuotaBalance], accent: Color) -> some View {
        let displayBalances = balances.filter(\.isDisplayable) + balances.filter { !$0.isDisplayable }
        return VStack(spacing: 5) {
            ForEach(Array(displayBalances.prefix(3).enumerated()), id: \.offset) { _, balance in
                balanceCard(balance: balance, accent: accent)
            }
        }
    }

    private func balanceCard(balance: AIQuotaBalance, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(balance.label)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.secondaryText)

                if balance.unlimited {
                    Text("无限额度")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(DaozaiColors.green)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(DaozaiColors.green.opacity(0.16)))
                }

                Spacer(minLength: 4)

                if !balance.unlimited {
                    Text(balancePrimaryText(balance))
                        .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(balance.isDisplayable ? palette.primaryText : palette.dimText)
                }
            }

            if let limit = balance.limit, limit > 0, let remaining = balance.remaining, !balance.unlimited {
                let ratio = max(0, min(1, remaining / limit))
                let meterColor = statusColor(forRemainingPercent: ratio * 100, defaultAccent: accent)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.trackBackground)
                        Capsule()
                            .fill(meterColor)
                            .frame(width: max(4, geo.size.width * CGFloat(ratio)))
                    }
                }
                .frame(height: 4.5)
            }

            HStack(spacing: 10) {
                if let used = balance.used {
                    Text("已用 \(formatBalanceValue(used, balance: balance))")
                        .font(.system(size: 9.5, design: .rounded))
                        .foregroundStyle(palette.dimText)
                }
                if let limit = balance.limit, limit > 0, !balance.unlimited {
                    Text("总额 \(formatBalanceValue(limit, balance: balance))")
                        .font(.system(size: 9.5, design: .rounded))
                        .foregroundStyle(palette.dimText)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))
    }

    // MARK: - Error, Loading & Empty States

    private func errorBanner(message: String, account: AIQuotaAccount) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10.5))
                .foregroundStyle(DaozaiColors.orange)

            Text(message)
                .font(.system(size: 10.5))
                .foregroundStyle(palette.primaryText)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button("重试") {
                store.refresh(accountID: account.id)
            }
            .buttonStyle(.plain)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(DaozaiColors.orange.opacity(0.9)))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(DaozaiColors.orange.opacity(palette.isLight ? 0.14 : 0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(DaozaiColors.orange.opacity(0.32), lineWidth: 0.8)
                )
        )
    }

    private func loadingOrPendingCard(for account: AIQuotaAccount, accent: Color) -> some View {
        VStack(spacing: 7) {
            if store.isRefreshing {
                ProgressView().controlSize(.small)
                Text("正在查询 \(account.alias) 额度…")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondaryText)
            } else if account.provider == .claudeCode {
                claudeCodeHintCard
            } else {
                Image(systemName: "sparkles")
                    .font(.system(size: 18))
                    .foregroundStyle(accent)
                Text("等待刷新 \(account.alias) 额度")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondaryText)
                Button("立即查询") {
                    store.refresh(accountID: account.id)
                }
                .buttonStyle(.plain)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(accent))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 110)
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(palette.cardBackground))
    }

    private var claudeCodeHintCard: some View {
        VStack(spacing: 6) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 18))
                .foregroundStyle(DaozaiColors.orange)
            Text("未检测到 Claude Code 本地用量文件（~/.claude/daozai-usage.json）")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.primaryText)
                .multilineTextAlignment(.center)
            Text("岛仔采用纯本地只读方式读取该文件（不发起任何 Claude 网络请求），请先配置本地用量导出或等待下次对话生成。")
                .font(.system(size: 10))
                .foregroundStyle(palette.secondaryText)
                .multilineTextAlignment(.center)
            HStack(spacing: 8) {
                Button("重新检测") {
                    _ = store.discoverLocalCLIs()
                    store.refreshAll()
                }
                .buttonStyle(.plain)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(DaozaiColors.orange))

                Button("前往设置", action: onOpenSettings)
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.buttonBackground))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(palette.cardBackground))
    }

    private var emptyState: some View {
        VStack(spacing: 7) {
            Image(systemName: "sparkles")
                .font(.system(size: 22))
                .foregroundStyle(DaozaiColors.purple)

            Text("暂未配置 AI 额度账号")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.primaryText)

            Text("支持扫描本机 Codex / Kimi / Kiro / Claude Code（~/.claude/daozai-usage.json），或在设置中添加 DeepSeek / GLM / MiniMax / 中转站 API Key")
                .font(.system(size: 10))
                .foregroundStyle(palette.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)

            HStack(spacing: 8) {
                Button {
                    _ = store.discoverLocalCLIs()
                } label: {
                    Label("扫描本机 CLI", systemImage: "magnifyingglass")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4.5)
                        .background(Capsule().fill(DaozaiColors.purple))
                }
                .buttonStyle(.plain)

                Button(action: onOpenSettings) {
                    Label("在设置中添加", systemImage: "plus.circle")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.primaryText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4.5)
                        .background(Capsule().fill(palette.buttonBackground))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(palette.cardBackground))
    }

    // MARK: - Formatting Helpers

    private func providerSymbol(_ provider: AIQuotaProvider) -> String {
        switch provider {
        case .codex, .claudeCode, .kimi, .kiro:
            return "terminal.fill"
        case .deepseek, .glm, .minimax, .openCodeGo:
            return "sparkles"
        case .newApi, .oneApi, .sub2Api, .relayGeneral:
            return "server.rack"
        }
    }

    private func providerAccent(_ provider: AIQuotaProvider) -> Color {
        switch provider {
        case .deepseek: return DaozaiColors.blue
        case .claudeCode: return DaozaiColors.orange
        case .glm, .kimi: return DaozaiColors.cyan
        case .minimax: return DaozaiColors.redTop
        case .codex, .openCodeGo, .kiro: return DaozaiColors.purple
        case .newApi, .oneApi, .sub2Api, .relayGeneral: return DaozaiColors.mint
        }
    }

    private func statusColor(forRemainingPercent pct: Double, defaultAccent: Color) -> Color {
        if pct <= 10 { return DaozaiColors.red }
        if pct <= 25 { return DaozaiColors.orange }
        return defaultAccent
    }

    private func resetCountdownText(to date: Date, from now: Date) -> String {
        let diff = Int(date.timeIntervalSince(now))
        if diff <= 0 {
            return "即将重置"
        }
        let days = diff / 86_400
        let hours = (diff % 86_400) / 3_600
        let mins = (diff % 3_600) / 60
        if days > 0 {
            return "\(days)天\(hours)h 后重置"
        }
        if hours > 0 {
            return "\(hours)h \(mins)m 后重置"
        }
        return "\(max(1, mins)) 分钟后重置"
    }

    private func balancePrimaryText(_ balance: AIQuotaBalance) -> String {
        guard balance.isDisplayable, let remaining = balance.remaining else {
            return balance.scope == .subscription ? "额度暂不可查询" : "余额暂不可查询"
        }
        if !balance.currencySymbol.isEmpty {
            return balance.fullGroupedCurrencyText(remaining, decimalPlaces: decimalPlaces)
        }
        return balance.remainingText
    }

    private func formatBalanceValue(_ value: Double, balance: AIQuotaBalance) -> String {
        if !balance.currencySymbol.isEmpty {
            return balance.fullGroupedCurrencyText(value, decimalPlaces: decimalPlaces)
        }
        return "\(AIQuotaBalance.formatPlainNumber(value)) \(balance.currencyOrUnit)"
    }

    private func shortTimeText(_ date: Date) -> String {
        Self.timeFmt.string(from: date)
    }

    private func shortDateText(_ date: Date) -> String {
        Self.dateFmt.string(from: date)
    }
}
