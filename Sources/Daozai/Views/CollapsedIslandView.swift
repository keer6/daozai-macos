import SwiftUI
import AppKit
import DaozaiCore

/// Collapsed Daozai island bar: wraps around a MacBook hardware notch with customizable wings,
/// renders as a compact horizontal pill on external displays / capsule mode, or stacks vertically
/// on `.left` / `.right` screen edges.
public struct CollapsedIslandView: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette
    let aiQuotaStore: AIQuotaStore?
    let mailStore: MailStore?
    let isOccluded: Bool

    public init(
        vm: DaozaiViewModel,
        palette: SkinPalette,
        aiQuotaStore: AIQuotaStore? = nil,
        mailStore: MailStore? = nil,
        isOccluded: Bool = false
    ) {
        self.vm = vm
        self.palette = palette
        self.aiQuotaStore = aiQuotaStore
        self.mailStore = mailStore
        self.isOccluded = isOccluded
    }

    public var body: some View {
        CollapsedStoreBridge(
            vm: vm,
            palette: palette,
            aiQuotaStore: aiQuotaStore,
            mailStore: mailStore,
            isOccluded: isOccluded
        )
    }
}

/// Bridges optional observable `AIQuotaStore` and `MailStore` instances so SwiftUI re-renders
/// resident indicators reactively without requiring non-optional stores at the M3 boundary.
private struct CollapsedStoreBridge: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette
    let aiQuotaStore: AIQuotaStore?
    let mailStore: MailStore?
    let isOccluded: Bool

    var body: some View {
        if let aiQuotaStore, let mailStore {
            BothStoresObserver(vm: vm, palette: palette, aiQuotaStore: aiQuotaStore, mailStore: mailStore, isOccluded: isOccluded)
        } else if let aiQuotaStore {
            QuotaOnlyObserver(vm: vm, palette: palette, aiQuotaStore: aiQuotaStore, isOccluded: isOccluded)
        } else if let mailStore {
            MailOnlyObserver(vm: vm, palette: palette, mailStore: mailStore, isOccluded: isOccluded)
        } else {
            CollapsedIslandContent(
                vm: vm,
                palette: palette,
                quotaSummary: nil,
                mailUnreadCount: 0,
                isOccluded: isOccluded
            )
        }
    }
}

private struct BothStoresObserver: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette
    @ObservedObject var aiQuotaStore: AIQuotaStore
    @ObservedObject var mailStore: MailStore
    let isOccluded: Bool

    var body: some View {
        CollapsedIslandContent(
            vm: vm,
            palette: palette,
            quotaSummary: aiQuotaStore.primaryResidentSummary(),
            mailUnreadCount: mailStore.unreadCount,
            isOccluded: isOccluded
        )
    }
}

private struct QuotaOnlyObserver: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette
    @ObservedObject var aiQuotaStore: AIQuotaStore
    let isOccluded: Bool

    var body: some View {
        CollapsedIslandContent(
            vm: vm,
            palette: palette,
            quotaSummary: aiQuotaStore.primaryResidentSummary(),
            mailUnreadCount: 0,
            isOccluded: isOccluded
        )
    }
}

private struct MailOnlyObserver: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette
    @ObservedObject var mailStore: MailStore
    let isOccluded: Bool

    var body: some View {
        CollapsedIslandContent(
            vm: vm,
            palette: palette,
            quotaSummary: nil,
            mailUnreadCount: mailStore.unreadCount,
            isOccluded: isOccluded
        )
    }
}

private struct CollapsedIslandContent: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette
    let quotaSummary: String?
    let mailUnreadCount: Int
    let isOccluded: Bool

    private var dockEdge: IslandDockEdge {
        vm.settings.dockEdge
    }

    private var isHardwareNotchDocked: Bool {
        dockEdge == .top && vm.hasHardwareNotch && vm.settings.form == .notch
    }

    private var effectiveMinimal: Bool {
        (vm.settings.minimalMode || isOccluded) && vm.activeToast == nil
    }

    private var wingBarHeight: CGFloat {
        if vm.settings.collapsedWingHeight > 0 {
            return CGFloat(min(40, max(28, vm.settings.collapsedWingHeight)))
        }
        return isHardwareNotchDocked ? max(32, vm.hardwareNotchHeight) : 30
    }

    private var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private var hoverActive: Bool {
        !reduceMotion && vm.isHoveringIsland && !vm.isExpanded && !effectiveMinimal
    }

    private var hoverOffset: CGSize {
        guard hoverActive else { return .zero }
        switch dockEdge {
        case .top: return CGSize(width: 0, height: 1.5)
        case .left: return CGSize(width: 1.5, height: 0)
        case .right: return CGSize(width: -1.5, height: 0)
        }
    }

    var body: some View {
        Group {
            if effectiveMinimal {
                minimalStrip
            } else if dockEdge.isSide {
                if let toast = vm.activeToast {
                    sideToastHUD(toast)
                } else {
                    sideVerticalBar
                }
            } else if let toast = vm.activeToast {
                if isHardwareNotchDocked {
                    VStack(spacing: 0) {
                        Spacer().frame(height: wingBarHeight)
                        toastHUD(toast)
                            .frame(height: 30)
                    }
                } else {
                    toastHUD(toast)
                }
            } else if vm.shouldShowCollapsedLyrics, let line = vm.currentLyricText {
                if isHardwareNotchDocked {
                    VStack(spacing: 0) {
                        notchedWingBar(showWave: false)
                        lyricsBar(line: line)
                            .frame(height: 28)
                    }
                } else {
                    lyricsBar(line: line)
                }
            } else if isHardwareNotchDocked {
                notchedWingBar(showWave: true)
            } else {
                standardBar
            }
        }
        .overlay(alignment: .bottom) {
            if !effectiveMinimal
                && !dockEdge.isSide
                && vm.activeToast == nil
                && vm.settings.showCollapsedMiniArtwork
                && vm.nowPlaying.isPlaying
                && vm.nowPlaying.duration > 0 {
                let _ = vm.animationTime
                let progress = max(0, min(1, vm.nowPlaying.estimatedPosition(at: Date()) / max(1, vm.nowPlaying.duration)))
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.10))
                        Capsule()
                            .fill(DaozaiColors.accent(for: .music).opacity(0.88))
                            .frame(width: max(6, geo.size.width * CGFloat(progress)))
                    }
                }
                .frame(height: 2)
                .padding(.horizontal, vm.settings.form == .notch ? 26 : 16)
                .padding(.bottom, 1.5)
                .allowsHitTesting(false)
            }
        }
        .scaleEffect(hoverActive ? 1.015 : 1.0)
        .offset(hoverOffset)
        .animation(reduceMotion ? nil : .spring(response: 0.20, dampingFraction: 0.78), value: hoverActive)
    }

    // MARK: - Minimal Strip (Minimal Mode or Window Occlusion)

    private var minimalStrip: some View {
        Group {
            if dockEdge.isSide {
                Capsule()
                    .fill(palette.primaryText.opacity(isOccluded ? 0.30 : 0.38))
                    .frame(width: 4.5, height: isOccluded ? 42 : 48)
            } else {
                Capsule()
                    .fill(palette.primaryText.opacity(isOccluded ? 0.30 : 0.38))
                    .frame(width: isOccluded ? 42 : 48, height: 4.5)
            }
        }
    }

    // MARK: - Side-Docked Vertical Pill (.left / .right)

    private var sideVerticalBar: some View {
        let items = sideVerticalItems()
        let layout = CollapsedWingOverflowLayout.layout(
            items: items,
            maxAvailableLength: 230,
            spacing: 6,
            overflowBadgeLength: 18
        )
        let visible = Set(layout.visibleIDs)

        return VStack(spacing: 6) {
            if visible.contains("pet") {
                DaozaiPetView(
                    engine: vm.petEngine,
                    time: vm.animationTime,
                    ink: palette.petInk
                )
                .scaleEffect(0.70)
                .frame(width: 30, height: 22)
            }

            if visible.contains("clock") {
                sideClockView
            }

            if visible.contains("pomodoro") {
                if vm.pomodoroRunning {
                    Button { vm.openPage(.focus) } label: {
                        VStack(spacing: 2) {
                            Circle()
                                .fill(vm.pomodoroIsBreak ? DaozaiColors.green : DaozaiColors.redTop)
                                .frame(width: 5, height: 5)
                            Text("\(max(1, vm.pomodoroRemainingSeconds / 60))m")
                                .font(.system(size: 9.5, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(vm.pomodoroIsBreak ? DaozaiColors.green : DaozaiColors.redTop)
                        }
                    }
                    .buttonStyle(.plain)
                } else if let qt = vm.nearestRunningQuickTimer {
                    Button { vm.openPage(.toolbox) } label: {
                        VStack(spacing: 2) {
                            Circle()
                                .fill(DaozaiColors.cyan)
                                .frame(width: 5, height: 5)
                            Text("\(max(1, qt.remainingSeconds / 60))m")
                                .font(.system(size: 9.5, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(DaozaiColors.cyan)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            if visible.contains("weather"), let w = vm.weather {
                Button { vm.openPage(.weather) } label: {
                    VStack(spacing: 1.5) {
                        Image(systemName: w.conditionKind.sfSymbol)
                            .symbolRenderingMode(.multicolor)
                            .font(.system(size: 10.5))
                        Text("\(Int(round(w.temperature)))°")
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(palette.primaryText.opacity(0.92))
                    }
                }
                .buttonStyle(.plain)
            }

            if visible.contains("wave") {
                Button { vm.openPage(.music) } label: {
                    AudioWaveBars(time: vm.animationTime, color: palette.primaryText)
                        .frame(width: 16, height: 11)
                }
                .buttonStyle(.plain)
            }

            if visible.contains("mail"), mailUnreadCount > 0 {
                Button { vm.openPage(.mail) } label: {
                    VStack(spacing: 1) {
                        Image(systemName: "envelope.fill")
                            .font(.system(size: 9.5))
                            .foregroundStyle(DaozaiColors.blue)
                        Text("\(min(99, mailUnreadCount))")
                            .font(.system(size: 8.5, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(palette.primaryText)
                    }
                }
                .buttonStyle(.plain)
            }

            if visible.contains("quota"), let summary = quotaSummary {
                Button { vm.openPage(.aiQuota) } label: {
                    VStack(spacing: 1) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 9.5))
                            .foregroundStyle(DaozaiColors.purple)
                        Text(compactQuotaText(summary))
                            .font(.system(size: 8.5, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(palette.primaryText)
                            .lineLimit(1)
                    }
                }
                .buttonStyle(.plain)
                .help(summary)
            }

            if visible.contains("perf") {
                Button { vm.openPage(.performance) } label: {
                    Text(vm.settings.residentPerfMetric.formatCollapsed(snapshot: vm.performance, compact: true))
                        .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(DaozaiColors.mint)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .buttonStyle(.plain)
            }

            if visible.contains("bt"), let bt = vm.residentBluetoothDevices.first, let pct = bt.primaryBattery {
                Button { vm.openPage(.wireless) } label: {
                    VStack(spacing: 1) {
                        Image(systemName: bt.kind.sfSymbol)
                            .font(.system(size: 9))
                        Text("\(pct)%")
                            .font(.system(size: 8.5, weight: .semibold, design: .rounded).monospacedDigit())
                    }
                    .foregroundStyle(pct <= 20 ? DaozaiColors.orange : DaozaiColors.cyan)
                }
                .buttonStyle(.plain)
            }

            if visible.contains("badges"), let firstBadge = vm.visibleUnreadBadges.first {
                Button {
                    vm.activateMessenger(firstBadge.kind)
                } label: {
                    Image(systemName: firstBadge.kind.symbolName)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(DaozaiColors.fromHex(firstBadge.kind.accentHex))
                }
                .buttonStyle(.plain)
            }

            if visible.contains("awake") {
                Button { vm.toggleKeepAwake() } label: {
                    Image(systemName: "cup.and.saucer.fill")
                        .font(.system(size: 9.5))
                        .foregroundStyle(DaozaiColors.yellow)
                }
                .buttonStyle(.plain)
            }

            if visible.contains("privacy") {
                HStack(spacing: 2.5) {
                    if vm.cameraInUse {
                        Circle().fill(DaozaiColors.green).frame(width: 5, height: 5)
                    }
                    if vm.microphoneInUse {
                        Circle().fill(DaozaiColors.orange).frame(width: 5, height: 5)
                    }
                }
            }

            if layout.overflowCount > 0 {
                overflowPill(count: layout.overflowCount)
            }
        }
        .padding(.vertical, 10)
        .frame(width: 36)
    }

    private var sideClockView: some View {
        let parts = vm.clockText.split(separator: ":", maxSplits: 1).map(String.init)
        return VStack(spacing: -1) {
            Text(parts.first ?? vm.clockText)
                .font(.system(size: 11.5, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(palette.primaryText)
            if parts.count > 1 {
                Text(parts[1])
                    .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(palette.secondaryText)
            }
        }
    }

    private func sideToastHUD(_ toast: IslandToast) -> some View {
        let accent = DaozaiColors.fromHex(toast.accentHex)
        return VStack(spacing: 5) {
            Image(systemName: toast.icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(accent)

            if let progress = toast.progress {
                GeometryReader { geo in
                    ZStack(alignment: .bottom) {
                        Capsule().fill(palette.trackBackground)
                        Capsule()
                            .fill(accent)
                            .frame(height: max(4, geo.size.height * CGFloat(max(0, min(1, progress)))))
                    }
                }
                .frame(width: 4, height: 34)
            }

            Text(toast.detail.isEmpty ? toast.title : toast.detail)
                .font(.system(size: 8.5, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(palette.primaryText)
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 4)
        .frame(width: 36)
    }

    // MARK: - MacBook Notched Top Bar

    /// MacBook notched display layout: Left wing | Hardware Notch Gap | Right wing
    private func notchedWingBar(showWave: Bool) -> some View {
        let notchH = wingBarHeight
        let notchGap = max(160, vm.hardwareNotchWidth)

        return GeometryReader { geo in
            let wingBudget = max(72, (geo.size.width - notchGap) / 2.0 - 26)
            let leftItems = leftWingItems()
            let rightItems = rightWingItems(showWave: showWave)
            let leftLayout = CollapsedWingOverflowLayout.layout(
                items: leftItems,
                maxAvailableLength: wingBudget,
                spacing: 5,
                overflowBadgeLength: 24
            )
            let rightLayout = CollapsedWingOverflowLayout.layout(
                items: rightItems,
                maxAvailableLength: wingBudget,
                spacing: 6,
                overflowBadgeLength: 24
            )
            let leftVisible = Set(leftLayout.visibleIDs)
            let rightVisible = Set(rightLayout.visibleIDs)
            let balanced = vm.settings.collapsedWingAlign == .balanced

            HStack(spacing: 0) {
                // Left Wing
                HStack(spacing: 5) {
                    Spacer(minLength: 0)
                    if leftLayout.overflowCount > 0 {
                        overflowPill(count: leftLayout.overflowCount)
                    }
                    if leftVisible.contains("pet") {
                        DaozaiPetView(
                            engine: vm.petEngine,
                            time: vm.animationTime,
                            ink: palette.petInk
                        )
                        .frame(width: 40, height: 26)
                    }
                    if leftVisible.contains("pomodoro") {
                        pomodoroChip
                    } else if leftVisible.contains("weather"), let w = vm.weather {
                        weatherChip(w)
                    }
                    if leftVisible.contains("quota"), let summary = quotaSummary {
                        aiQuotaChip(summary: summary)
                    }
                    if balanced {
                        Spacer(minLength: 0)
                    }
                }
                .padding(.leading, 18)
                .padding(.trailing, 8)
                .frame(maxWidth: .infinity)

                // Hardware Notch Center Gap (unobstructed physical camera cutout)
                Spacer()
                    .frame(width: notchGap)

                // Right Wing
                HStack(spacing: 6) {
                    if balanced {
                        Spacer(minLength: 0)
                    }
                    if rightVisible.contains("clock") {
                        Text(vm.clockText)
                            .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(palette.primaryText)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    if rightVisible.contains("lunar") {
                        Text(vm.lunarShortText)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(palette.secondaryText)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    if rightVisible.contains("perf") {
                        perfChip(compact: true)
                    }
                    if rightVisible.contains("bt"), let bt = vm.residentBluetoothDevices.first, let pct = bt.primaryBattery {
                        bluetoothChip(bt, percent: pct)
                    }
                    if rightVisible.contains("mail"), mailUnreadCount > 0 {
                        mailChip(unread: mailUnreadCount)
                    }
                    if rightVisible.contains("wave") {
                        waveChip
                    }
                    if rightVisible.contains("badge0"), vm.visibleUnreadBadges.indices.contains(0) {
                        messengerBadgeChip(vm.visibleUnreadBadges[0], compact: true)
                    }
                    if rightVisible.contains("badge1"), vm.visibleUnreadBadges.indices.contains(1) {
                        messengerBadgeChip(vm.visibleUnreadBadges[1], compact: true)
                    }
                    if rightVisible.contains("awake") {
                        keepAwakeChip
                    }
                    if rightVisible.contains("focusMode") {
                        focusModeChip
                    }
                    if rightVisible.contains("privacy") {
                        privacyDots
                    }
                    if rightLayout.overflowCount > 0 {
                        overflowPill(count: rightLayout.overflowCount)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 8)
                .padding(.trailing, 18)
                .frame(maxWidth: .infinity)
            }
            .frame(width: geo.size.width, height: notchH)
        }
        .frame(height: notchH)
    }

    // MARK: - Standard Horizontal Bar (Non-Notched Top Display / Capsule)

    private var standardBar: some View {
        let items = standardBarItems()
        let layout = CollapsedWingOverflowLayout.layout(
            items: items,
            maxAvailableLength: 424,
            spacing: 7,
            overflowBadgeLength: 24
        )
        let visible = Set(layout.visibleIDs)

        return HStack(spacing: 7) {
            if visible.contains("pet") {
                DaozaiPetView(
                    engine: vm.petEngine,
                    time: vm.animationTime,
                    ink: palette.petInk
                )
                .frame(width: 40, height: 26)
            }

            if visible.contains("clock") {
                Text(vm.clockText)
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(palette.primaryText)
            }

            if visible.contains("lunar") {
                Text(vm.lunarShortText)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(palette.secondaryText)
            }

            if visible.contains("pomodoro") {
                pomodoroChip
            }

            if visible.contains("weather"), let w = vm.weather {
                weatherChip(w)
            }

            if visible.contains("quota"), let summary = quotaSummary {
                aiQuotaChip(summary: summary)
            }

            if visible.contains("mail"), mailUnreadCount > 0 {
                mailChip(unread: mailUnreadCount)
            }

            if visible.contains("perf") {
                perfChip(compact: false)
            }

            if visible.contains("bt") {
                ForEach(vm.residentBluetoothDevices.prefix(2)) { bt in
                    if let pct = bt.primaryBattery {
                        bluetoothChip(bt, percent: pct)
                    }
                }
            }

            if visible.contains("wave") {
                waveChip
            }

            if visible.contains("badges") {
                ForEach(vm.visibleUnreadBadges.prefix(3)) { badge in
                    messengerBadgeChip(badge, compact: false)
                }
            }

            if visible.contains("awake") {
                keepAwakeChip
            }

            if visible.contains("focusMode") {
                focusModeChip
            }

            if visible.contains("privacy") {
                privacyDots
            }

            if layout.overflowCount > 0 {
                overflowPill(count: layout.overflowCount)
            }
        }
        .padding(.horizontal, vm.settings.form == .notch ? 20 : 14)
        .frame(height: wingBarHeight)
    }

    // MARK: - Lyrics & Toast HUD

    private func lyricsBar(line: String) -> some View {
        HStack(spacing: 8) {
            if let nsImage = vm.nowPlayingArtworkImage {
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 18, height: 18)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DaozaiColors.accent(for: .music))
            }

            Text(line)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(palette.primaryText)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: 275, alignment: .leading)

            AudioWaveBars(time: vm.animationTime, color: palette.primaryText.opacity(0.85))
                .frame(width: 16, height: 11)
        }
        .padding(.horizontal, vm.settings.form == .notch ? 22 : 13)
        .frame(height: 28)
        .contentShape(Rectangle())
        .onTapGesture {
            vm.openPage(.music)
        }
    }

    private func toastHUD(_ toast: IslandToast) -> some View {
        let accent = DaozaiColors.fromHex(toast.accentHex)
        return HStack(spacing: 8) {
            Image(systemName: toast.icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(accent)

            Text(toast.title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.primaryText)

            if let progress = toast.progress {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(palette.trackBackground)
                        Capsule()
                            .fill(accent)
                            .frame(width: max(4, geo.size.width * CGFloat(max(0, min(1, progress)))))
                    }
                }
                .frame(width: 82, height: 5)
            }

            Text(toast.detail)
                .font(.system(size: 11, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(palette.secondaryText)
                .lineLimit(1)

            if let actionTitle = toast.actionTitle {
                Button {
                    vm.performToastAction(toast)
                } label: {
                    Text(actionTitle)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(accent))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, vm.settings.form == .notch ? 22 : 14)
        .frame(height: 30)
    }

    // MARK: - Reusable Indicator Chips

    private var pomodoroChip: some View {
        Group {
            if vm.pomodoroRunning {
                Button { vm.openPage(.focus) } label: {
                    HStack(spacing: 3) {
                        Circle()
                            .fill(vm.pomodoroIsBreak ? DaozaiColors.green : DaozaiColors.redTop)
                            .frame(width: 5, height: 5)
                        Text(vm.pomodoroFormatted)
                            .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(vm.pomodoroIsBreak ? DaozaiColors.green : DaozaiColors.redTop)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .buttonStyle(.plain)
            } else if let qt = vm.nearestRunningQuickTimer {
                Button { vm.openPage(.toolbox) } label: {
                    HStack(spacing: 3) {
                        Circle()
                            .fill(DaozaiColors.cyan)
                            .frame(width: 5, height: 5)
                        Text(qt.formattedRemaining)
                            .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(DaozaiColors.cyan)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func weatherChip(_ w: WeatherSnapshot) -> some View {
        Button { vm.openPage(.weather) } label: {
            HStack(spacing: 3) {
                Image(systemName: w.conditionKind.sfSymbol)
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 10.5))
                Text("\(Int(round(w.temperature)))°")
                    .font(.system(size: 11.5, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(palette.primaryText.opacity(0.92))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .buttonStyle(.plain)
    }

    private func aiQuotaChip(summary: String) -> some View {
        Button { vm.openPage(.aiQuota) } label: {
            HStack(spacing: 2.5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(DaozaiColors.purple)
                Text(compactQuotaText(summary))
                    .font(.system(size: 10, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(palette.primaryText.opacity(0.92))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 4.5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(DaozaiColors.purple.opacity(0.18)))
        }
        .buttonStyle(.plain)
        .help(summary)
    }

    private func mailChip(unread: Int) -> some View {
        Button { vm.openPage(.mail) } label: {
            HStack(spacing: 2.5) {
                Image(systemName: "envelope.fill")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(DaozaiColors.blue)
                Text("\(min(99, unread))")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(palette.primaryText)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 4.5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(DaozaiColors.blue.opacity(0.20)))
        }
        .buttonStyle(.plain)
        .help(vm.t("未读邮件 \(unread) 封", "\(unread) unread message(s)"))
    }

    private func perfChip(compact: Bool) -> some View {
        Button { vm.openPage(.performance) } label: {
            Text(vm.settings.residentPerfMetric.formatCollapsed(snapshot: vm.performance, compact: compact))
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(DaozaiColors.mint)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(.plain)
    }

    private func bluetoothChip(_ bt: BluetoothDeviceInfo, percent: Int) -> some View {
        Button { vm.openPage(.wireless) } label: {
            HStack(spacing: 2.5) {
                Image(systemName: bt.kind.sfSymbol)
                    .font(.system(size: 9))
                Text("\(percent)%")
                    .font(.system(size: 10, weight: .semibold, design: .rounded).monospacedDigit())
            }
            .foregroundStyle(percent <= 20 ? DaozaiColors.orange : DaozaiColors.cyan)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(.plain)
        .help("\(bt.name) · \(percent)%")
    }

    private var waveChip: some View {
        Button { vm.openPage(.music) } label: {
            HStack(spacing: 4) {
                if vm.settings.showCollapsedMiniArtwork, let img = vm.nowPlayingArtworkImage {
                    Image(nsImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 15, height: 15)
                        .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
                        .transition(.opacity)
                }
                AudioWaveBars(time: vm.animationTime, color: palette.primaryText)
                    .frame(width: 16, height: 11)
            }
        }
        .buttonStyle(.plain)
    }

    private func messengerBadgeChip(_ badge: MessengerUnreadBadge, compact: Bool) -> some View {
        Button {
            vm.activateMessenger(badge.kind)
        } label: {
            HStack(spacing: 2) {
                Image(systemName: badge.kind.symbolName)
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(DaozaiColors.fromHex(badge.kind.accentHex))
                Text(badge.label)
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(compact ? .white : palette.primaryText)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, compact ? 4.5 : 5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(DaozaiColors.fromHex(badge.kind.accentHex).opacity(compact ? 0.26 : 0.22)))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(vm.t("打开 \(badge.kind.displayName)", "Open \(badge.kind.displayName)")) {
                vm.activateMessenger(badge.kind)
            }
            Button(vm.t("忽略当前未读（有新消息恢复）", "Snooze Current Badge")) {
                vm.snoozeMessengerBadge(badge)
            }
            Button(vm.t("今日免打扰此应用", "Mute for Today")) {
                vm.muteMessengerForToday(badge.kind)
            }
        }
    }

    private var keepAwakeChip: some View {
        Button { vm.toggleKeepAwake() } label: {
            Image(systemName: "cup.and.saucer.fill")
                .font(.system(size: 10))
                .foregroundStyle(DaozaiColors.yellow)
        }
        .buttonStyle(.plain)
        .help(vm.t("保持亮屏已开启（点击关闭）", "Keep-Awake Active (click to disable)"))
    }

    private var focusModeChip: some View {
        Image(systemName: "moon.fill")
            .font(.system(size: 9.5))
            .foregroundStyle(DaozaiColors.purple)
            .help(vm.systemFocusState.displayName ?? vm.t("专注模式已开启", "Focus Mode Active"))
    }

    private var privacyDots: some View {
        HStack(spacing: 3) {
            if vm.cameraInUse {
                Circle().fill(DaozaiColors.green).frame(width: 5.5, height: 5.5)
            }
            if vm.microphoneInUse {
                Circle().fill(DaozaiColors.orange).frame(width: 5.5, height: 5.5)
            }
        }
    }

    private func overflowPill(count: Int) -> some View {
        Text("+\(count)")
            .font(.system(size: 9, weight: .bold, design: .rounded).monospacedDigit())
            .foregroundStyle(palette.secondaryText)
            .padding(.horizontal, 4.5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(palette.buttonBackground.opacity(0.85)))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Overflow Layout Item Builders

    private func leftWingItems() -> [CollapsedWingItem] {
        var items: [CollapsedWingItem] = []
        if vm.settings.showPet {
            items.append(CollapsedWingItem(id: "pet", length: 40, priority: 90))
        }
        if vm.pomodoroRunning || vm.nearestRunningQuickTimer != nil {
            items.append(CollapsedWingItem(id: "pomodoro", length: 50, priority: 85))
        } else if vm.settings.showResidentWeather && vm.weather != nil {
            items.append(CollapsedWingItem(id: "weather", length: 46, priority: 80))
        }
        if vm.settings.showResidentAIQuota, quotaSummary != nil {
            items.append(CollapsedWingItem(id: "quota", length: 52, priority: 55))
        }
        return items
    }

    private func rightWingItems(showWave: Bool) -> [CollapsedWingItem] {
        var items: [CollapsedWingItem] = [
            CollapsedWingItem(id: "clock", length: 42, priority: 100)
        ]
        if vm.settings.showResidentLunar {
            items.append(CollapsedWingItem(id: "lunar", length: 38, priority: 30))
        }
        if vm.settings.showResidentPerformance {
            items.append(CollapsedWingItem(id: "perf", length: 38, priority: 40))
        }
        if vm.settings.showResidentBluetooth, vm.residentBluetoothDevices.first?.primaryBattery != nil {
            items.append(CollapsedWingItem(id: "bt", length: 42, priority: 50))
        }
        if vm.settings.showResidentMailBadge, mailUnreadCount > 0 {
            items.append(CollapsedWingItem(id: "mail", length: 30, priority: 85))
        }
        if showWave && vm.nowPlaying.isPlaying {
            let hasArt = vm.settings.showCollapsedMiniArtwork && vm.nowPlayingArtworkImage != nil
            items.append(CollapsedWingItem(id: "wave", length: hasArt ? 36 : 18, priority: 70))
        }
        if vm.visibleUnreadBadges.indices.contains(0) {
            items.append(CollapsedWingItem(id: "badge0", length: 30, priority: 26))
        }
        if vm.visibleUnreadBadges.indices.contains(1) {
            items.append(CollapsedWingItem(id: "badge1", length: 30, priority: 24))
        }
        if vm.keepAwakeActive {
            items.append(CollapsedWingItem(id: "awake", length: 16, priority: 20))
        }
        if vm.settings.respectSystemFocusMode && vm.systemFocusState.isActive {
            items.append(CollapsedWingItem(id: "focusMode", length: 14, priority: 68))
        }
        if vm.settings.privacyIndicatorsEnabled && (vm.cameraInUse || vm.microphoneInUse) {
            items.append(CollapsedWingItem(id: "privacy", length: 14, priority: 95))
        }
        return items
    }

    private func standardBarItems() -> [CollapsedWingItem] {
        var items: [CollapsedWingItem] = []
        if vm.settings.showPet {
            items.append(CollapsedWingItem(id: "pet", length: 40, priority: 92))
        }
        items.append(CollapsedWingItem(id: "clock", length: 44, priority: 100))
        if vm.settings.showResidentLunar {
            items.append(CollapsedWingItem(id: "lunar", length: 40, priority: 35))
        }
        if vm.pomodoroRunning || vm.nearestRunningQuickTimer != nil {
            items.append(CollapsedWingItem(id: "pomodoro", length: 50, priority: 88))
        }
        if vm.settings.showResidentWeather && vm.weather != nil {
            items.append(CollapsedWingItem(id: "weather", length: 48, priority: 82))
        }
        if vm.settings.showResidentAIQuota, quotaSummary != nil {
            items.append(CollapsedWingItem(id: "quota", length: 54, priority: 60))
        }
        if vm.settings.showResidentMailBadge, mailUnreadCount > 0 {
            items.append(CollapsedWingItem(id: "mail", length: 32, priority: 84))
        }
        if vm.settings.showResidentPerformance {
            items.append(CollapsedWingItem(id: "perf", length: 58, priority: 45))
        }
        if vm.settings.showResidentBluetooth {
            let btCount = min(2, vm.residentBluetoothDevices.filter { $0.primaryBattery != nil }.count)
            if btCount > 0 {
                items.append(CollapsedWingItem(id: "bt", length: CGFloat(btCount) * 44, priority: 50))
            }
        }
        if vm.nowPlaying.isPlaying {
            let hasArt = vm.settings.showCollapsedMiniArtwork && vm.nowPlayingArtworkImage != nil
            items.append(CollapsedWingItem(id: "wave", length: hasArt ? 36 : 18, priority: 75))
        }
        if !vm.visibleUnreadBadges.isEmpty {
            items.append(CollapsedWingItem(id: "badges", length: CGFloat(min(3, vm.visibleUnreadBadges.count)) * 32, priority: 30))
        }
        if vm.keepAwakeActive {
            items.append(CollapsedWingItem(id: "awake", length: 16, priority: 25))
        }
        if vm.settings.respectSystemFocusMode && vm.systemFocusState.isActive {
            items.append(CollapsedWingItem(id: "focusMode", length: 14, priority: 68))
        }
        if vm.settings.privacyIndicatorsEnabled && (vm.cameraInUse || vm.microphoneInUse) {
            items.append(CollapsedWingItem(id: "privacy", length: 14, priority: 95))
        }
        return items
    }

    private func sideVerticalItems() -> [CollapsedWingItem] {
        var items: [CollapsedWingItem] = []
        if vm.settings.showPet {
            items.append(CollapsedWingItem(id: "pet", length: 24, priority: 85))
        }
        items.append(CollapsedWingItem(id: "clock", length: 28, priority: 100))
        if vm.pomodoroRunning || vm.nearestRunningQuickTimer != nil {
            items.append(CollapsedWingItem(id: "pomodoro", length: 22, priority: 88))
        }
        if vm.settings.showResidentWeather && vm.weather != nil {
            items.append(CollapsedWingItem(id: "weather", length: 26, priority: 80))
        }
        if vm.nowPlaying.isPlaying {
            items.append(CollapsedWingItem(id: "wave", length: 14, priority: 75))
        }
        if vm.settings.showResidentMailBadge, mailUnreadCount > 0 {
            items.append(CollapsedWingItem(id: "mail", length: 22, priority: 82))
        }
        if vm.settings.showResidentAIQuota, quotaSummary != nil {
            items.append(CollapsedWingItem(id: "quota", length: 22, priority: 55))
        }
        if vm.settings.showResidentPerformance {
            items.append(CollapsedWingItem(id: "perf", length: 14, priority: 40))
        }
        if vm.settings.showResidentBluetooth, vm.residentBluetoothDevices.first?.primaryBattery != nil {
            items.append(CollapsedWingItem(id: "bt", length: 22, priority: 48))
        }
        if !vm.visibleUnreadBadges.isEmpty {
            items.append(CollapsedWingItem(id: "badges", length: 14, priority: 30))
        }
        if vm.keepAwakeActive {
            items.append(CollapsedWingItem(id: "awake", length: 14, priority: 25))
        }
        if vm.settings.privacyIndicatorsEnabled && (vm.cameraInUse || vm.microphoneInUse) {
            items.append(CollapsedWingItem(id: "privacy", length: 10, priority: 95))
        }
        return items
    }

    private func compactQuotaText(_ summary: String) -> String {
        let trimmed = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count <= 6 { return trimmed }
        return String(trimmed.prefix(6))
    }
}

public struct AudioWaveBars: View {
    public let time: Double
    public let color: Color

    public init(time: Double, color: Color) {
        self.time = time
        self.color = color
    }

    public var body: some View {
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        HStack(spacing: 2) {
            ForEach(0..<4, id: \.self) { i in
                Capsule()
                    .fill(color)
                    .frame(width: 2.1, height: barHeight(for: i, reduceMotion: reduceMotion))
            }
        }
    }

    private func barHeight(for index: Int, reduceMotion: Bool) -> CGFloat {
        if reduceMotion {
            let staticHeights: [CGFloat] = [4.5, 8.0, 5.5, 9.0]
            return staticHeights[index % staticHeights.count]
        }
        let di = Double(index)
        let phase = sin(time * (4.6 + di * 0.95) + di * 1.35)
        return CGFloat(3.0 + (phase * 0.5 + 0.5) * 7.5)
    }
}
