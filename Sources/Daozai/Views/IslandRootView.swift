import SwiftUI
import UniformTypeIdentifiers
import DaozaiCore

public struct IslandRootView: View {
    @ObservedObject var viewModel: DaozaiViewModel

    public init(viewModel: DaozaiViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let palette = SkinPalette(skin: viewModel.settings.skin)
        let visualSize = viewModel.currentVisualSize
        let topPad: CGFloat = viewModel.settings.form == .capsule
            ? (viewModel.hasHardwareNotch ? viewModel.hardwareNotchHeight + 6 : 6)
            : 0

        VStack(spacing: 0) {
            ZStack {
                IslandSkinBackground(
                    skin: viewModel.settings.skin,
                    form: viewModel.settings.form,
                    isExpanded: viewModel.isExpanded,
                    isMinimal: viewModel.settings.minimalMode && viewModel.activeToast == nil,
                    mergeCollapsedHardwareNotch: viewModel.hasHardwareNotch
                        && viewModel.settings.form == .notch
                        && viewModel.settings.notchPureBlackWhenCollapsed
                        && viewModel.activeToast == nil
                        && !viewModel.shouldShowCollapsedLyrics,
                    cloudTint: viewModel.cloudTint,
                    normalizedCursor: viewModel.normalizedCursor
                )

                if viewModel.isExpanded {
                    expandedShell(palette: palette)
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                } else {
                    CollapsedIslandView(vm: viewModel, palette: palette)
                        .onTapGesture {
                            viewModel.expand()
                        }
                        .transition(.opacity)
                }
            }
            .contextMenu {
                Button(viewModel.isExpanded ? "收起小岛" : "展开小岛") {
                    viewModel.toggleExpand()
                }
                Button(viewModel.isPinnedOpen ? "取消保持展开" : "保持展开") {
                    viewModel.isPinnedOpen.toggle()
                    if viewModel.isPinnedOpen { viewModel.expand() }
                }
                Button(viewModel.keepAwakeActive ? "关闭保持亮屏（防休眠）" : "开启保持亮屏（防休眠）") {
                    viewModel.toggleKeepAwake()
                }
                Divider()
                Button("设置…") {
                    viewModel.onOpenSettings?()
                }
                Divider()
                Button("退出岛仔", role: .destructive) {
                    NSApp.terminate(nil)
                }
            }
            .frame(width: visualSize.width, height: visualSize.height)
            .padding(.top, topPad)
            .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                handleFileDrop(providers)
            }

            Spacer(minLength: 0)
        }
        .frame(
            width: IslandWindowController.canvasWidth,
            height: IslandWindowController.canvasHeight,
            alignment: .top
        )
        .scaleEffect(CGFloat(max(0.8, min(1.4, viewModel.settings.scale))), anchor: .top)
        .frame(
            width: IslandWindowController.canvasWidth * CGFloat(max(0.8, min(1.4, viewModel.settings.scale))),
            height: IslandWindowController.canvasHeight * CGFloat(max(0.8, min(1.4, viewModel.settings.scale))),
            alignment: .top
        )
        .animation(.spring(response: 0.22, dampingFraction: 0.80), value: viewModel.isExpanded)
        .animation(.spring(response: 0.24, dampingFraction: 0.82), value: viewModel.currentPage)
        .animation(.spring(response: 0.22, dampingFraction: 0.85), value: viewModel.activeToast?.id)
    }

    private func expandedShell(palette: SkinPalette) -> some View {
        let sideInset: CGFloat = viewModel.settings.form == .notch ? 20 : 8
        let accent = DaozaiColors.accent(for: viewModel.currentPage)
        let notchActive = viewModel.hasHardwareNotch && viewModel.settings.form == .notch

        return VStack(spacing: 0) {
            // Top bar: flanks the physical MacBook notch on notched screens so nothing is hidden behind the camera
            HStack(spacing: 6) {
                // Left side: Page title + Battery
                HStack(spacing: 6) {
                    HStack(spacing: 1) {
                        Text(viewModel.currentPage.titlePrefix)
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(palette.primaryText)
                        Text(viewModel.currentPage.titleAccent)
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(accent)
                    }
                    if notchActive, let pct = viewModel.batteryPercent {
                        MiniBatteryBadge(percent: pct, charging: viewModel.isCharging, palette: palette)
                    }
                    ForEach(viewModel.unreadBadges.prefix(2)) { badge in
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
                        .help("打开 \(badge.kind.displayName)")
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
                        .help("切到音乐页")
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
                    .help(viewModel.keepAwakeActive ? "关闭保持亮屏（防休眠）" : "开启保持亮屏（防休眠）")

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
                    .help(viewModel.isPinnedOpen ? "取消保持展开" : "保持展开")

                    Button {
                        viewModel.onOpenSettings?()
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(palette.secondaryText)
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(.plain)
                    .help("设置")
                }
            }
            .frame(height: notchActive ? max(32, viewModel.hardwareNotchHeight) : 26)
            .padding(.horizontal, sideInset + 10)
            .padding(.top, notchActive ? 0 : 8)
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
                        ShelfPageView(vm: viewModel, palette: palette)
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
            .padding(.horizontal, sideInset + 4)

            // Bottom page indicator dots (clickable!)
            if viewModel.enabledPages.count > 1 {
                HStack(spacing: 5) {
                    ForEach(viewModel.enabledPages) { page in
                        let active = page == viewModel.currentPage
                        Button {
                            viewModel.selectPage(page)
                        } label: {
                            Capsule()
                                .fill(active ? palette.primaryText : palette.dimText.opacity(0.45))
                                .frame(width: active ? 14 : 4.5, height: 4.5)
                        }
                        .buttonStyle(.plain)
                        .help(page.shortName)
                    }
                }
                .padding(.top, 5)
                .padding(.bottom, 8)
            } else {
                Spacer().frame(height: 8)
            }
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
        ZStack {
            Circle()
                .stroke(palette.trackBackground, lineWidth: 1.8)
            Circle()
                .trim(from: 0, to: CGFloat(max(0, min(100, percent))) / 100.0)
                .stroke(color, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if charging {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(DaozaiColors.green)
            } else {
                Text("\(percent)")
                    .font(.system(size: 6.5, weight: .bold, design: .rounded))
                    .foregroundStyle(palette.primaryText)
            }
        }
        .frame(width: 17, height: 17)
    }
}
