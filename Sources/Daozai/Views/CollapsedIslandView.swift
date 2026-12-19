import SwiftUI
import DaozaiCore

/// Collapsed Daozai island bar: seamlessly wraps around a MacBook hardware notch with left/right wings,
/// or renders as a compact horizontal pill on external displays / capsule mode.
public struct CollapsedIslandView: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette

    private var isHardwareNotchDocked: Bool {
        vm.hasHardwareNotch && vm.settings.form == .notch
    }

    public var body: some View {
        if vm.settings.minimalMode && vm.activeToast == nil {
            minimalStrip
        } else if let toast = vm.activeToast {
            if isHardwareNotchDocked {
                VStack(spacing: 0) {
                    Spacer().frame(height: max(32, vm.hardwareNotchHeight))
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

    private var minimalStrip: some View {
        Capsule()
            .fill(palette.primaryText.opacity(0.38))
            .frame(width: 48, height: 4.5)
    }

    /// MacBook notched display layout: Left wing (Pet + Weather/Pomodoro) | Hardware Notch Gap | Right wing (Clock + Wave/Perf)
    private func notchedWingBar(showWave: Bool) -> some View {
        let notchH = max(32, vm.hardwareNotchHeight)
        return HStack(spacing: 0) {
            // Left Wing
            HStack(spacing: 5) {
                Spacer(minLength: 0)
                if vm.settings.showPet {
                    DaozaiPetView(
                        engine: vm.petEngine,
                        time: vm.animationTime,
                        ink: palette.petInk
                    )
                    .frame(width: 40, height: 26)
                }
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
                } else if vm.settings.showResidentWeather, let w = vm.weather {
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
            }
            .padding(.leading, 18)
            .padding(.trailing, 8)
            .frame(maxWidth: .infinity)

            // Hardware Notch Center Gap (unobstructed physical camera cutout)
            Spacer()
                .frame(width: max(160, vm.hardwareNotchWidth))

            // Right Wing
            HStack(spacing: 6) {
                Text(vm.clockText)
                    .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(palette.primaryText)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                if vm.settings.showResidentLunar {
                    Text(vm.lunarShortText)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(palette.secondaryText)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }

                if vm.settings.showResidentPerformance {
                    Button { vm.openPage(.performance) } label: {
                        Text("\(Int(round(vm.performance.cpuUsage)))%")
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(DaozaiColors.mint)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.plain)
                }

                if vm.settings.showResidentBluetooth, let bt = vm.residentBluetoothDevices.first, let pct = bt.primaryBattery {
                    Button { vm.openPage(.wireless) } label: {
                        HStack(spacing: 2.5) {
                            Image(systemName: bt.kind.sfSymbol)
                                .font(.system(size: 9))
                            Text("\(pct)%")
                                .font(.system(size: 10, weight: .semibold, design: .rounded).monospacedDigit())
                        }
                        .foregroundStyle(pct <= 20 ? DaozaiColors.orange : DaozaiColors.cyan)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.plain)
                    .help("\(bt.name) · \(pct)%")
                }

                if showWave && vm.nowPlaying.isPlaying {
                    Button { vm.openPage(.music) } label: {
                        AudioWaveBars(time: vm.animationTime, color: palette.primaryText)
                            .frame(width: 16, height: 11)
                    }
                    .buttonStyle(.plain)
                }

                if !vm.unreadBadges.isEmpty {
                    ForEach(vm.unreadBadges.prefix(2)) { badge in
                        Button {
                            vm.activateMessenger(badge.kind)
                        } label: {
                            HStack(spacing: 2) {
                                Image(systemName: badge.kind.symbolName)
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(DaozaiColors.fromHex(badge.kind.accentHex))
                                Text(badge.label)
                                    .font(.system(size: 9, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(DaozaiColors.fromHex(badge.kind.accentHex).opacity(0.26)))
                        }
                        .buttonStyle(.plain)
                    }
                }

                if vm.keepAwakeActive {
                    Button { vm.toggleKeepAwake() } label: {
                        Image(systemName: "cup.and.saucer.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(DaozaiColors.yellow)
                    }
                    .buttonStyle(.plain)
                    .help("保持亮屏已开启（点击关闭）")
                }

                if vm.settings.privacyIndicatorsEnabled && (vm.cameraInUse || vm.microphoneInUse) {
                    HStack(spacing: 3) {
                        if vm.cameraInUse {
                            Circle().fill(DaozaiColors.green).frame(width: 5.5, height: 5.5)
                        }
                        if vm.microphoneInUse {
                            Circle().fill(DaozaiColors.orange).frame(width: 5.5, height: 5.5)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 8)
            .padding(.trailing, 18)
            .frame(maxWidth: .infinity)
        }
        .frame(height: notchH)
    }

    private var standardBar: some View {
        HStack(spacing: 7) {
            if vm.settings.showPet {
                DaozaiPetView(
                    engine: vm.petEngine,
                    time: vm.animationTime,
                    ink: palette.petInk
                )
                .frame(width: 40, height: 26)
            }

            Text(vm.clockText)
                .font(.system(size: 13.5, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(palette.primaryText)

            if vm.settings.showResidentLunar {
                Text(vm.lunarShortText)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(palette.secondaryText)
            }

            if vm.pomodoroRunning {
                Button { vm.openPage(.focus) } label: {
                    HStack(spacing: 3) {
                        Circle()
                            .fill(vm.pomodoroIsBreak ? DaozaiColors.green : DaozaiColors.redTop)
                            .frame(width: 5.5, height: 5.5)
                        Text(vm.pomodoroFormatted)
                            .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(vm.pomodoroIsBreak ? DaozaiColors.green : DaozaiColors.redTop)
                    }
                }
                .buttonStyle(.plain)
            }

            if vm.settings.showResidentWeather, let w = vm.weather {
                Button { vm.openPage(.weather) } label: {
                    HStack(spacing: 3) {
                        Image(systemName: w.conditionKind.sfSymbol)
                            .symbolRenderingMode(.multicolor)
                            .font(.system(size: 11))
                        Text("\(Int(round(w.temperature)))°")
                            .font(.system(size: 12, weight: .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(palette.primaryText.opacity(0.92))
                    }
                }
                .buttonStyle(.plain)
            }

            if vm.settings.showResidentPerformance {
                Button { vm.openPage(.performance) } label: {
                    Text("CPU \(Int(round(vm.performance.cpuUsage)))%")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(DaozaiColors.mint)
                }
                .buttonStyle(.plain)
            }

            if vm.settings.showResidentBluetooth {
                ForEach(vm.residentBluetoothDevices.prefix(2)) { bt in
                    if let pct = bt.primaryBattery {
                        Button { vm.openPage(.wireless) } label: {
                            HStack(spacing: 2.5) {
                                Image(systemName: bt.kind.sfSymbol)
                                    .font(.system(size: 9.5))
                                Text("\(pct)%")
                                    .font(.system(size: 10, weight: .semibold, design: .rounded).monospacedDigit())
                            }
                            .foregroundStyle(pct <= 20 ? DaozaiColors.orange : DaozaiColors.cyan)
                        }
                        .buttonStyle(.plain)
                        .help("\(bt.name) · \(pct)%")
                    }
                }
            }

            if vm.nowPlaying.isPlaying {
                Button { vm.openPage(.music) } label: {
                    AudioWaveBars(time: vm.animationTime, color: palette.primaryText)
                        .frame(width: 16, height: 11)
                }
                .buttonStyle(.plain)
            }

            if !vm.unreadBadges.isEmpty {
                ForEach(vm.unreadBadges.prefix(3)) { badge in
                    Button {
                        vm.activateMessenger(badge.kind)
                    } label: {
                        HStack(spacing: 2.5) {
                            Image(systemName: badge.kind.symbolName)
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(DaozaiColors.fromHex(badge.kind.accentHex))
                            Text(badge.label)
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundStyle(palette.primaryText)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(DaozaiColors.fromHex(badge.kind.accentHex).opacity(0.22)))
                    }
                    .buttonStyle(.plain)
                }
            }

            if vm.keepAwakeActive {
                Button { vm.toggleKeepAwake() } label: {
                    Image(systemName: "cup.and.saucer.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(DaozaiColors.yellow)
                }
                .buttonStyle(.plain)
                .help("保持亮屏已开启（点击关闭）")
            }

            if vm.settings.privacyIndicatorsEnabled && (vm.cameraInUse || vm.microphoneInUse) {
                HStack(spacing: 3) {
                    if vm.cameraInUse {
                        Circle().fill(DaozaiColors.green).frame(width: 5.5, height: 5.5)
                    }
                    if vm.microphoneInUse {
                        Circle().fill(DaozaiColors.orange).frame(width: 5.5, height: 5.5)
                    }
                }
            }
        }
        .padding(.horizontal, vm.settings.form == .notch ? 20 : 14)
        .frame(height: 30)
    }

    private func lyricsBar(line: String) -> some View {
        HStack(spacing: 8) {
            if let data = vm.nowPlaying.artworkData, let nsImage = NSImage(data: data) {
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
        }
        .padding(.horizontal, vm.settings.form == .notch ? 22 : 14)
        .frame(height: 30)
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
        HStack(spacing: 2) {
            ForEach(0..<4, id: \.self) { i in
                Capsule()
                    .fill(color)
                    .frame(width: 2.1, height: barHeight(for: i))
            }
        }
    }

    private func barHeight(for index: Int) -> CGFloat {
        let di = Double(index)
        let phase = sin(time * (4.6 + di * 0.95) + di * 1.35)
        return CGFloat(3.0 + (phase * 0.5 + 0.5) * 7.5)
    }
}
