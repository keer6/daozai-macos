import SwiftUI
import UniformTypeIdentifiers
import DaozaiCore

public struct IslandRootView: View {
    @ObservedObject var viewModel: DaozaiViewModel
    @State private var hoveredDotPage: IslandPage? = nil
    @State private var dotHoverTask: Task<Void, Never>? = nil

    public init(viewModel: DaozaiViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let palette = SkinPalette(skin: viewModel.settings.skin)
        let dockEdge = viewModel.settings.dockEdge
        let visualSize = viewModel.currentVisualSize
        let canvasSize = IslandWindowController.canvasSize(for: dockEdge)
        let scale = CGFloat(max(0.8, min(1.4, viewModel.settings.scale)))
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        let notchActive = (dockEdge == .top) && viewModel.hasHardwareNotch && viewModel.settings.form == .notch
        let topPad: CGFloat = (dockEdge == .top && viewModel.settings.form == .capsule)
            ? (viewModel.hasHardwareNotch ? viewModel.hardwareNotchHeight + 6 : 6)
            : 0
        let leadingPad: CGFloat = (dockEdge == .left && viewModel.settings.form == .capsule) ? 6 : 0
        let trailingPad: CGFloat = (dockEdge == .right && viewModel.settings.form == .capsule) ? 6 : 0

        let containerAlignment: Alignment = {
            switch dockEdge {
            case .top: return .top
            case .left: return .leading
            case .right: return .trailing
            }
        }()
        let scaleAnchor: UnitPoint = {
            switch dockEdge {
            case .top: return .top
            case .left: return .leading
            case .right: return .trailing
            }
        }()

        let islandShell = ZStack {
            IslandSkinBackground(
                skin: viewModel.settings.skin,
                form: viewModel.settings.form,
                isExpanded: viewModel.isExpanded,
                isMinimal: (viewModel.settings.minimalMode || viewModel.isOccluded) && viewModel.activeToast == nil,
                dockEdge: dockEdge,
                mergeCollapsedHardwareNotch: notchActive
                    && viewModel.settings.notchPureBlackWhenCollapsed
                    && viewModel.activeToast == nil
                    && !viewModel.shouldShowCollapsedLyrics,
                cloudTint: viewModel.cloudTint,
                normalizedCursor: viewModel.normalizedCursor,
                animationTime: viewModel.animationTime
            )

            if viewModel.isExpanded {
                ZStack(alignment: .bottom) {
                    expandedShell(palette: palette)

                    if let toast = viewModel.activeToast {
                        expandedToastBanner(toast, palette: palette)
                            .padding(.horizontal, 24)
                            .padding(.bottom, 16)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: scaleAnchor)))
            } else {
                CollapsedIslandView(
                    vm: viewModel,
                    palette: palette,
                    aiQuotaStore: viewModel.aiQuotaStore,
                    mailStore: viewModel.mailStore,
                    isOccluded: viewModel.isOccluded
                )
                .onTapGesture {
                    viewModel.expand()
                }
                .transition(.opacity)
            }
        }
        .contextMenu {
            Button(viewModel.isExpanded ? viewModel.t("收起小岛", "Collapse Island") : viewModel.t("展开小岛", "Expand Island")) {
                viewModel.toggleExpand()
            }
            Button(viewModel.isPinnedOpen ? viewModel.t("取消保持展开", "Unpin Island") : viewModel.t("保持展开", "Pin Open")) {
                viewModel.isPinnedOpen.toggle()
                if viewModel.isPinnedOpen { viewModel.expand() }
            }
            Button(viewModel.keepAwakeActive ? viewModel.t("关闭保持亮屏（防休眠）", "Disable Keep-Awake") : viewModel.t("开启保持亮屏（防休眠）", "Keep Display Awake")) {
                viewModel.toggleKeepAwake()
            }
            Button(viewModel.settings.clickThroughEnabled ? viewModel.t("关闭鼠标穿透", "Disable Pass-Through") : viewModel.t("开启鼠标穿透（防误触）", "Mouse Pass-Through")) {
                viewModel.toggleClickThrough()
            }
            Divider()
            Button(viewModel.t("设置…", "Settings…")) {
                viewModel.openSettings()
            }
            Divider()
            Button(viewModel.t("退出岛仔", "Quit Daozai"), role: .destructive) {
                NSApp.terminate(nil)
            }
        }
        .frame(width: visualSize.width, height: visualSize.height)
        .padding(.top, topPad)
        .padding(.leading, leadingPad)
        .padding(.trailing, trailingPad)
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            handleFileDrop(providers)
        }

        Group {
            switch dockEdge {
            case .top:
                VStack(spacing: 0) {
                    islandShell
                    Spacer(minLength: 0)
                }
            case .left:
                HStack(spacing: 0) {
                    islandShell
                    Spacer(minLength: 0)
                }
            case .right:
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    islandShell
                }
            }
        }
        .coordinateSpace(name: "islandCanvas")
        .frame(
            width: canvasSize.width,
            height: canvasSize.height,
            alignment: containerAlignment
        )
        .scaleEffect(scale, anchor: scaleAnchor)
        .frame(
            width: canvasSize.width * scale,
            height: canvasSize.height * scale,
            alignment: containerAlignment
        )
        .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.80), value: viewModel.isExpanded)
        .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.82), value: viewModel.currentPage)
        .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.85), value: viewModel.activeToast?.id)
        .onChange(of: viewModel.isExpanded) { _, expanded in
            if !expanded {
                viewModel.activeHorizontalScrollRects = []
            }
        }
        .onChange(of: viewModel.currentPage) { _, page in
            if page != .shelf {
                viewModel.activeHorizontalScrollRects = []
            }
        }
    }

    private func expandedShell(palette: SkinPalette) -> some View {
        let dockEdge = viewModel.settings.dockEdge
        let form = viewModel.settings.form
        let notchActive = (dockEdge == .top) && viewModel.hasHardwareNotch && form == .notch
        let leadingInset: CGFloat = form == .notch ? (dockEdge == .right ? 10 : 18) : 8
        let trailingInset: CGFloat = form == .notch ? (dockEdge == .left ? 10 : 18) : 8
        let topInset: CGFloat = notchActive ? 0 : (dockEdge.isSide && form == .notch ? 16 : 8)
        let bottomInset: CGFloat = dockEdge.isSide && form == .notch ? 14 : 8
        let accent = DaozaiColors.accent(for: viewModel.currentPage)

        return VStack(spacing: 0) {
            // Top bar: flanks the physical MacBook notch on notched screens so nothing is hidden behind the camera
            HStack(spacing: 6) {
                // Left side: Page title + Battery
                HStack(spacing: 6) {
                    HStack(spacing: 1) {
                        Text(viewModel.currentPage.titlePrefix(english: viewModel.isEnglish))
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(palette.primaryText)
                        Text(viewModel.currentPage.titleAccent(english: viewModel.isEnglish))
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(accent)
                    }
                    if notchActive, let pct = viewModel.batteryPercent {
                        MiniBatteryBadge(percent: pct, charging: viewModel.isCharging, palette: palette)
                    }
                    ForEach(viewModel.visibleUnreadBadges.prefix(2)) { badge in
                        Button {
                            viewModel.activateMessenger(badge.kind)
                        } label: {
                            HStack(spacing: 2.5) {
                                Image(systemName: badge.kind.symbolName)
                                    .font(.system(size: 9, weight: .bold))
                                Text(badge.label)
                                    .font(.system(size: 9, weight: .bold, design: .rounded))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(DaozaiColors.fromHex(badge.kind.accentHex)))
                        }
                        .buttonStyle(.plain)
                        .help(viewModel.t("打开 \(badge.kind.displayName)", "Open \(badge.kind.displayName)"))
                        .contextMenu {
                            Button(viewModel.t("忽略当前未读", "Snooze Badge")) {
                                viewModel.snoozeMessengerBadge(badge)
                            }
                            Button(viewModel.t("今日免打扰此应用", "Mute for Today")) {
                                viewModel.muteMessengerForToday(badge.kind)
                            }
                        }
                    }
                }

                Spacer(minLength: notchActive ? max(168, viewModel.hardwareNotchWidth - 10) : 6)

                // Center (only when no physical notch blocks the middle)
                if !notchActive {
                    HStack(spacing: 6) {
                        if let pct = viewModel.batteryPercent {
                            MiniBatteryBadge(percent: pct, charging: viewModel.isCharging, palette: palette)
                        }
                        Text(viewModel.dateHeaderText)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(palette.secondaryText)
                        Text(viewModel.clockText)
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(palette.primaryText)
                    }
                    Spacer(minLength: 6)
                }

                // Right controls: clock (on notched display) + waveform + Pin + Settings
                HStack(spacing: 6) {
                    if notchActive {
                        Text(viewModel.clockText)
                            .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(palette.primaryText)
                    }

                    if viewModel.nowPlaying.isPlaying && viewModel.currentPage != .music {
                        Button {
                            viewModel.selectPage(.music)
                        } label: {
                            AudioWaveBars(time: viewModel.animationTime, color: palette.primaryText.opacity(0.85))
                                .frame(width: 16, height: 11)
                        }
                        .buttonStyle(.plain)
                        .help(viewModel.t("切到音乐页", "Open Music"))
                    }

                    Button {
                        viewModel.toggleKeepAwake()
                    } label: {
                        Image(systemName: viewModel.keepAwakeActive ? "cup.and.saucer.fill" : "cup.and.saucer")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(viewModel.keepAwakeActive ? DaozaiColors.yellow : palette.secondaryText)
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(viewModel.keepAwakeActive ? DaozaiColors.yellow.opacity(0.20) : palette.buttonBackground.opacity(0.6)))
                    }
                    .buttonStyle(.plain)
                    .help(viewModel.keepAwakeActive ? viewModel.t("关闭保持亮屏（防休眠）", "Disable Keep-Awake") : viewModel.t("开启保持亮屏（防休眠）", "Keep Display Awake"))

                    Button {
                        viewModel.isPinnedOpen.toggle()
                    } label: {
                        Image(systemName: viewModel.isPinnedOpen ? "pin.fill" : "pin")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(viewModel.isPinnedOpen ? DaozaiColors.blue : palette.secondaryText)
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(viewModel.isPinnedOpen ? DaozaiColors.blue.opacity(0.18) : palette.buttonBackground.opacity(0.6)))
                    }
                    .buttonStyle(.plain)
                    .help(viewModel.isPinnedOpen ? viewModel.t("取消保持展开", "Unpin Island") : viewModel.t("保持展开", "Pin Open"))

                    Button {
                        viewModel.openSettings()
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(palette.secondaryText)
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(.plain)
                    .help(viewModel.t("设置", "Settings"))
                }
            }
            .frame(height: notchActive ? max(32, viewModel.hardwareNotchHeight) : 26)
            .padding(.leading, leadingInset + 10)
            .padding(.trailing, trailingInset + 10)
            .padding(.top, topInset)
            .padding(.bottom, 5)

            // Middle content row with left/right circular navigation arrows
            HStack(spacing: 4) {
                if viewModel.enabledPages.count > 1 {
                    navArrow(systemName: "chevron.left", palette: palette) {
                        viewModel.previousPage()
                    }
                }

                Group {
                    switch viewModel.currentPage {
                    case .music:
                        MusicPageView(vm: viewModel, palette: palette)
                    case .focus:
                        FocusPageView(vm: viewModel, palette: palette)
                    case .health:
                        HealthPageView(vm: viewModel, palette: palette)
                    case .shelf:
                        ShelfPageView(
                            vm: viewModel,
                            palette: palette,
                            batchStore: viewModel.shelfBatchStore,
                            isDragTargeted: viewModel.isShelfDragTargeted
                        )
                        .background(
                            GeometryReader { geo in
                                Color.clear
                                    .onAppear {
                                        updateShelfHorizontalRect(geo: geo)
                                    }
                                    .onChange(of: viewModel.shelfItems.count) { _, _ in
                                        updateShelfHorizontalRect(geo: geo)
                                    }
                                    .onChange(of: viewModel.shelfSubTab) { _, _ in
                                        updateShelfHorizontalRect(geo: geo)
                                    }
                            }
                        )
                    case .todo:
                        TodoPageView(vm: viewModel, palette: palette)
                    case .calendar:
                        CalendarPageView(vm: viewModel, palette: palette)
                    case .weather:
                        WeatherPageView(vm: viewModel, palette: palette)
                    case .timeIsland:
                        TimeIslandPageView(vm: viewModel, palette: palette)
                    case .performance:
                        PerformancePageView(vm: viewModel, palette: palette)
                    case .wireless:
                        WirelessPageView(vm: viewModel, palette: palette)
                    case .aiQuota:
                        AIQuotaPageView(
                            store: viewModel.aiQuotaStore,
                            palette: palette,
                            decimalPlaces: viewModel.settings.aiQuotaDecimalPlaces,
                            refreshMinutes: viewModel.settings.aiQuotaRefreshMinutes,
                            isEnglish: viewModel.isEnglish,
                            onOpenSettings: { viewModel.openSettings() }
                        )
                    case .mail:
                        MailPageView(
                            store: viewModel.mailStore,
                            palette: palette,
                            isEditingInput: $viewModel.isEditingInput,
                            onCopyCode: { code in viewModel.copyVerificationCode(code) },
                            onOpenSettings: { viewModel.openSettings() },
                            hideExpiredCodes: viewModel.settings.mailHideExpiredCodes,
                            isEnglish: viewModel.isEnglish
                        )
                    case .workbench:
                        WorkbenchPageView(vm: viewModel, palette: palette)
                    case .toolbox:
                        ToolboxPageView(vm: viewModel, palette: palette)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .id(viewModel.currentPage)
                .transition(.opacity)

                if viewModel.enabledPages.count > 1 {
                    navArrow(systemName: "chevron.right", palette: palette) {
                        viewModel.nextPage()
                    }
                }
            }
            .padding(.leading, leadingInset + 4)
            .padding(.trailing, trailingInset + 4)

            // Bottom page indicator dots (clickable + optional hover-to-switch!)
            if viewModel.enabledPages.count > 1 {
                HStack(spacing: 5) {
                    ForEach(viewModel.enabledPages) { page in
                        let active = page == viewModel.currentPage
                        let hovered = hoveredDotPage == page
                        Button {
                            dotHoverTask?.cancel()
                            viewModel.selectPage(page)
                        } label: {
                            Capsule()
                                .fill(active ? palette.primaryText : (hovered ? palette.secondaryText : palette.dimText.opacity(0.45)))
                                .frame(width: active ? 14 : (hovered ? 7.5 : 4.5), height: 4.5)
                                .padding(.vertical, 3)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(page.shortName(english: viewModel.isEnglish))
                        .onHover { inside in
                            if inside {
                                hoveredDotPage = page
                                if viewModel.settings.hoverPageDotsToSwitch && page != viewModel.currentPage {
                                    dotHoverTask?.cancel()
                                    dotHoverTask = Task { @MainActor in
                                        try? await Task.sleep(for: .milliseconds(140))
                                        guard !Task.isCancelled, hoveredDotPage == page else { return }
                                        viewModel.selectPage(page)
                                    }
                                }
                            } else {
                                if hoveredDotPage == page {
                                    hoveredDotPage = nil
                                    dotHoverTask?.cancel()
                                }
                            }
                        }
                    }
                }
                .padding(.top, 2)
                .padding(.bottom, max(2, bottomInset - 3))
            } else {
                Spacer().frame(height: bottomInset)
            }
        }
    }

    private func expandedToastBanner(_ toast: IslandToast, palette: SkinPalette) -> some View {
        let accent = DaozaiColors.fromHex(toast.accentHex)
        return HStack(spacing: 7) {
            Image(systemName: toast.icon)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(accent)

            Text(toast.title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.primaryText)
                .lineLimit(1)

            if let progress = toast.progress {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.trackBackground)
                        Capsule()
                            .fill(accent)
                            .frame(width: max(4, geo.size.width * CGFloat(max(0, min(1, progress)))))
                    }
                }
                .frame(width: 64, height: 4.5)
            }

            if !toast.detail.isEmpty {
                Text(toast.detail)
                    .font(.system(size: 10.5, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(palette.secondaryText)
                    .lineLimit(1)
            }

            if let actionTitle = toast.actionTitle {
                Button {
                    viewModel.performToastAction(toast)
                } label: {
                    Text(actionTitle)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(accent))
                }
                .buttonStyle(.plain)
            }

            Button {
                viewModel.dismissToast()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(palette.dimText)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(palette.isLight ? Color.white.opacity(0.94) : Color(red: 24/255, green: 24/255, blue: 28/255).opacity(0.94))
                .overlay(Capsule().stroke(accent.opacity(0.45), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.28), radius: 10, x: 0, y: 4)
        )
    }

    private func updateShelfHorizontalRect(geo: GeometryProxy) {
        if viewModel.isExpanded && viewModel.currentPage == .shelf && viewModel.shelfSubTab == 0 && !viewModel.shelfItems.isEmpty {
            let rect = geo.frame(in: .named("islandCanvas"))
            // Exclude top toolbar (~28pt) and bottom batch bar (~34pt) so only the horizontal card strip captures horizontal scroll
            let stripRect = CGRect(
                x: rect.minX,
                y: rect.minY + 28,
                width: rect.width,
                height: max(20, rect.height - 62)
            )
            viewModel.activeHorizontalScrollRects = [stripRect]
        } else {
            viewModel.activeHorizontalScrollRects = []
        }
    }

    private func navArrow(systemName: String, palette: SkinPalette, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(palette.secondaryText)
                .frame(width: 20, height: 20)
                .background(Circle().fill(palette.buttonBackground.opacity(0.85)))
        }
        .buttonStyle(.plain)
    }

    private func handleFileDrop(_ providers: [NSItemProvider]) -> Bool {
        var matched = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                matched = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    var resolvedURL: URL?
                    if let data = item as? Data {
                        resolvedURL = URL(dataRepresentation: data, relativeTo: nil)
                    } else if let url = item as? URL {
                        resolvedURL = url
                    }
                    if let url = resolvedURL {
                        Task { @MainActor in
                            viewModel.addShelfFiles([url])
                            viewModel.selectPage(.shelf)
                            viewModel.shelfSubTab = 0
                            viewModel.expand()
                        }
                    }
                }
            }
        }
        return matched
    }
}

private struct MiniBatteryBadge: View {
    let percent: Int
    let charging: Bool
    let palette: SkinPalette

    var body: some View {
        let color: Color = charging ? DaozaiColors.green : (percent <= 20 ? DaozaiColors.redTop : palette.secondaryText)
        if charging {
            HStack(spacing: 2) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(DaozaiColors.green)
                Text("\(percent)%")
                    .font(.system(size: 8.5, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(DaozaiColors.green)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Capsule().fill(DaozaiColors.green.opacity(0.18)))
        } else {
            ZStack {
                Circle()
                    .stroke(palette.trackBackground, lineWidth: 1.8)
                Circle()
                    .trim(from: 0, to: CGFloat(max(0, min(100, percent))) / 100.0)
                    .stroke(color, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(percent)")
                    .font(.system(size: 6.5, weight: .bold, design: .rounded))
                    .foregroundStyle(palette.primaryText)
            }
            .frame(width: 17, height: 17)
        }
    }
}
