import SwiftUI
import DaozaiCore

/// 14th module: Quick Toolbox bundling Multi-Countdown Timers, World Clocks,
/// and zero-permission macOS Native Screen Color Sampler (`NSColorSampler`).
public struct ToolboxPageView: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette

    @State private var showCityPicker: Bool = false

    public var body: some View {
        let en = vm.isEnglish
        ZStack {
            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    tabPill(title: en ? "Timers" : "倒计时", icon: "timer", active: vm.toolboxSubTab == 0) {
                        vm.toolboxSubTab = 0
                    }
                    tabPill(title: en ? "Clocks" : "世界钟", icon: "globe", active: vm.toolboxSubTab == 1) {
                        vm.toolboxSubTab = 1
                    }
                    tabPill(title: en ? "Color" : "取色", icon: "eyedropper.halffull", active: vm.toolboxSubTab == 2) {
                        vm.toolboxSubTab = 2
                    }
                    tabPill(title: en ? "Shortcuts" : "快捷指令", icon: "bolt.fill", active: vm.toolboxSubTab == 3) {
                        vm.toolboxSubTab = 3
                        if vm.shortcutsList.isEmpty { vm.refreshShortcuts() }
                    }
                    Spacer()

                    if vm.toolboxSubTab == 1 {
                        Button {
                            showCityPicker = true
                        } label: {
                            Label(en ? "Cities" : "城市", systemImage: "plus")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.primaryText)
                                .padding(.horizontal, 7.5)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(palette.buttonBackground))
                        }
                        .buttonStyle(.plain)
                    } else if vm.toolboxSubTab == 2 {
                        Button {
                            vm.pickScreenColor()
                        } label: {
                            Label(en ? "Pick" : "取色", systemImage: "eyedropper.halffull")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8.5)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(DaozaiColors.cyan))
                        }
                        .buttonStyle(.plain)
                    } else if vm.toolboxSubTab == 3 {
                        Button {
                            vm.refreshShortcuts()
                        } label: {
                            Image(systemName: vm.shortcutsLoading ? "hourglass" : "arrow.clockwise")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.secondaryText)
                                .frame(width: 22, height: 22)
                                .background(Circle().fill(palette.buttonBackground))
                        }
                        .buttonStyle(.plain)
                        .disabled(vm.shortcutsLoading)
                        .help(en ? "Refresh macOS Shortcuts list" : "刷新本机快捷指令列表")
                    }
                }

                switch vm.toolboxSubTab {
                case 0:
                    timersBody(en: en)
                case 1:
                    worldClockBody(en: en)
                case 2:
                    colorPickerBody(en: en)
                default:
                    shortcutsBody(en: en)
                }
            }
            .opacity(showCityPicker ? 0.12 : 1.0)
            .allowsHitTesting(!showCityPicker)

            if showCityPicker {
                cityPickerOverlay(en: en)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .padding(.horizontal, 4)
        .animation(.easeInOut(duration: 0.16), value: showCityPicker)
    }

    // MARK: - 1. Multi-Countdown Timers

    private func timersBody(en: Bool) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 5) {
                presetPill("1m", mins: 1, label: en ? "1m Quick" : "1 分钟")
                presetPill(en ? "3m Tea" : "3m 泡茶", mins: 3, label: en ? "Tea Brew" : "泡茶计时")
                presetPill("5m", mins: 5, label: en ? "5m Break" : "5 分钟")
                presetPill("10m", mins: 10, label: en ? "10m Cook" : "10 分钟")
                presetPill("15m", mins: 15, label: en ? "15m Nap" : "15 分钟小憩")
                Spacer(minLength: 0)
            }

            if vm.quickTimers.isEmpty {
                VStack(spacing: 4) {
                    Image(systemName: "timer")
                        .font(.system(size: 20))
                        .foregroundStyle(DaozaiColors.cyan)
                    Text(en ? "Tap a preset above to start a quick countdown" : "点击上方预设即刻开启倒计时（与番茄钟互不干扰）")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.secondaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 4) {
                        ForEach(vm.quickTimers) { timer in
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(timer.isRunning ? DaozaiColors.cyan : palette.dimText)
                                    .frame(width: 6, height: 6)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(timer.label)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(palette.primaryText)
                                        .lineLimit(1)
                                    GeometryReader { geo in
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(palette.trackBackground)
                                            Capsule()
                                                .fill(DaozaiColors.cyan)
                                                .frame(width: max(3, geo.size.width * CGFloat(1.0 - timer.progress)))
                                        }
                                    }
                                    .frame(height: 3.5)
                                }

                                Text(timer.formattedRemaining)
                                    .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(timer.remainingSeconds == 0 ? DaozaiColors.green : palette.primaryText)
                                    .frame(width: 52, alignment: .trailing)

                                Button { vm.toggleQuickTimer(timer) } label: {
                                    Image(systemName: timer.isRunning ? "pause.fill" : "play.fill")
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 22, height: 22)
                                        .background(Circle().fill(timer.isRunning ? DaozaiColors.orange : DaozaiColors.cyan))
                                }
                                .buttonStyle(.plain)

                                Button { vm.resetQuickTimer(timer) } label: {
                                    Image(systemName: "arrow.counterclockwise")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(palette.secondaryText)
                                        .frame(width: 20, height: 20)
                                        .background(Circle().fill(palette.buttonBackground))
                                }
                                .buttonStyle(.plain)

                                Button { vm.removeQuickTimer(timer) } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(palette.dimText)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5.5)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.cardBackground))
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func presetPill(_ title: String, mins: Int, label: String) -> some View {
        Button {
            vm.addAndStartQuickTimer(minutes: mins, label: label)
        } label: {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(palette.primaryText)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(palette.buttonBackground))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 2. Multi-Timezone World Clock

    private func worldClockBody(en: Bool) -> some View {
        // Touch clockText so the grid ticks cleanly every minute
        let _ = vm.clockText
        let now = Date()
        let cities = vm.settings.worldClockCities

        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7)], spacing: 7) {
            ForEach(cities.prefix(6)) { city in
                let reading = WorldClockFormatter.reading(
                    for: city,
                    at: now,
                    use24Hour: vm.settings.use24HourClock,
                    english: en
                )
                HStack(spacing: 8) {
                    Image(systemName: reading.isDaytime ? "sun.max.fill" : "moon.stars.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(reading.isDaytime ? DaozaiColors.yellow : DaozaiColors.purple)
                        .frame(width: 16)

                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(city.displayName(english: en))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.primaryText)
                            .lineLimit(1)
                        HStack(spacing: 4) {
                            Text(reading.dayDeltaLabel)
                            Text("·")
                            Text(reading.hourOffsetLabel)
                        }
                        .font(.system(size: 9, design: .rounded))
                        .foregroundStyle(palette.secondaryText)
                    }

                    Spacer(minLength: 2)

                    Text(reading.timeText)
                        .font(.system(size: 14.5, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(palette.primaryText)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(palette.cardBackground))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func cityPickerOverlay(en: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "globe")
                    .font(.system(size: 11))
                    .foregroundStyle(DaozaiColors.cyan)
                Text(en ? "Select World Clock Cities (max 6)" : "选择世界时钟城市（最多 6 个）")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                Spacer()
                Button {
                    showCityPicker = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(palette.secondaryText)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(palette.buttonBackground))
                }
                .buttonStyle(.plain)
            }

            ScrollView(.vertical, showsIndicators: false) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 6)], spacing: 6) {
                    ForEach(WorldClockCity.catalog) { city in
                        let selected = vm.settings.worldClockCities.contains(where: { $0.timeZoneIdentifier == city.timeZoneIdentifier })
                        Button {
                            vm.toggleWorldClockCity(city)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 10))
                                    .foregroundStyle(selected ? DaozaiColors.cyan : palette.dimText)
                                Text(city.displayName(english: en))
                                    .font(.system(size: 10.5, weight: selected ? .semibold : .regular))
                                    .foregroundStyle(palette.primaryText)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 7).fill(selected ? DaozaiColors.cyan.opacity(0.18) : palette.buttonBackground))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(palette.cardBackground.opacity(0.97))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(palette.strokeBorder, lineWidth: 1))
        )
    }

    // MARK: - 3. Native NSColorSampler Screen Color Picker

    private func colorPickerBody(en: Bool) -> some View {
        Group {
            if vm.pickedColors.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "eyedropper.halffull")
                        .font(.system(size: 20))
                        .foregroundStyle(DaozaiColors.cyan)
                    Text(en ? "Pick any pixel on screen (zero screen-recording permission)" : "点击右上角「取色」使用系统放大镜吸取任意屏幕像素（零录屏权限）")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.secondaryText)
                        .multilineTextAlignment(.center)
                    Button {
                        vm.pickScreenColor()
                    } label: {
                        Label(en ? "Start Color Sampler" : "立即屏幕取色", systemImage: "eyedropper.halffull")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(DaozaiColors.cyan))
                    }
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 4) {
                        ForEach(vm.pickedColors) { rec in
                            HStack(spacing: 8) {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color(red: rec.red, green: rec.green, blue: rec.blue))
                                    .frame(width: 24, height: 22)
                                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(palette.strokeBorder, lineWidth: 0.8))

                                Text(rec.hex)
                                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(palette.primaryText)

                                Spacer(minLength: 4)

                                copyBadge("HEX", text: rec.hex)
                                copyBadge("RGB", text: rec.rgbText)
                                copyBadge("HSL", text: rec.hslText)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.cardBackground))
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    // MARK: - 4. Apple Shortcuts Quick Runner

    private func shortcutsBody(en: Bool) -> some View {
        let pinnedSet = Set(vm.settings.pinnedShortcuts)
        let ordered = vm.shortcutsList.sorted { lhs, rhs in
            let lp = pinnedSet.contains(lhs)
            let rp = pinnedSet.contains(rhs)
            if lp != rp { return lp }
            return lhs.localizedStandardCompare(rhs) == .orderedAscending
        }

        return Group {
            if vm.shortcutsLoading && ordered.isEmpty {
                VStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text(en ? "Loading Apple Shortcuts…" : "正在读取本机「快捷指令」…")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.secondaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))
            } else if ordered.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "bolt.circle")
                        .font(.system(size: 20))
                        .foregroundStyle(DaozaiColors.purple)
                    Text(en ? "No macOS Shortcuts found" : "未发现本机快捷指令，可在系统「快捷指令」App 中创建")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.secondaryText)
                        .multilineTextAlignment(.center)
                    Button(en ? "Refresh" : "重新扫描") { vm.refreshShortcuts() }
                        .buttonStyle(.plain)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(DaozaiColors.purple))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                        ForEach(ordered.prefix(24), id: \.self) { name in
                            let pinned = pinnedSet.contains(name)
                            let running = vm.runningShortcutName == name
                            HStack(spacing: 6) {
                                Button {
                                    vm.runShortcut(name)
                                } label: {
                                    HStack(spacing: 5) {
                                        if running {
                                            ProgressView().controlSize(.mini)
                                        } else {
                                            Image(systemName: "play.circle.fill")
                                                .font(.system(size: 12))
                                                .foregroundStyle(DaozaiColors.purple)
                                        }
                                        Text(name)
                                            .font(.system(size: 10.5, weight: .medium))
                                            .foregroundStyle(palette.primaryText)
                                            .lineLimit(1)
                                        Spacer(minLength: 0)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .disabled(vm.runningShortcutName != nil)

                                Button {
                                    vm.togglePinnedShortcut(name)
                                } label: {
                                    Image(systemName: pinned ? "star.fill" : "star")
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(pinned ? DaozaiColors.yellow : palette.dimText)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.cardBackground))
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func copyBadge(_ label: String, text: String) -> some View {
        Button {
            vm.copyColorText(text, label: label)
        } label: {
            Text(label)
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundStyle(palette.primaryText)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 3)
                .background(Capsule().fill(palette.buttonBackground))
        }
        .buttonStyle(.plain)
        .help(text)
    }

    private func tabPill(title: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3.5) {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .semibold))
                Text(title)
            }
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(active ? .white : palette.secondaryText)
            .padding(.horizontal, 8.5)
            .padding(.vertical, 3)
            .background(Capsule().fill(active ? DaozaiColors.cyan.opacity(0.9) : palette.buttonBackground))
        }
        .buttonStyle(.plain)
    }
}
