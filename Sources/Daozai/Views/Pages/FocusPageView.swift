import SwiftUI
import DaozaiCore

public struct FocusPageView: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette

    public var body: some View {
        let accent = vm.pomodoroIsBreak ? DaozaiColors.green : DaozaiColors.red

        HStack(spacing: 18) {
            // Left: Circular progress ring matching Daozai's Pomodoro ring
            ZStack {
                Circle()
                    .stroke(accent.opacity(0.24), lineWidth: 7)
                Circle()
                    .trim(from: 0, to: max(0.02, CGFloat(1.0 - vm.pomodoroProgress)))
                    .stroke(accent, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.4), value: vm.pomodoroProgress)

                Image(systemName: vm.pomodoroIsBreak ? "cup.and.saucer.fill" : "stopwatch")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(palette.primaryText)
            }
            .frame(width: 72, height: 72)
            .padding(.leading, 8)

            // Right: Hero countdown + Focus / Play-Pause / Break buttons
            VStack(spacing: 8) {
                HStack(alignment: .center, spacing: 10) {
                    Text(vm.pomodoroFormatted)
                        .font(.system(size: 31, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(palette.primaryText)

                    Button {
                        vm.resetPomodoro()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(palette.secondaryText)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(palette.buttonBackground))
                    }
                    .buttonStyle(.plain)
                    .help(vm.t("重置计时", "Reset Timer"))
                }

                Text(vm.pomodoroIsBreak
                     ? vm.t("休息时间 · 已完成 \(vm.pomodoroCompletedCount) 轮", "Break · \(vm.pomodoroCompletedCount) sessions done")
                     : vm.t("专注时间 · 已完成 \(vm.pomodoroCompletedCount) 轮", "Focus · \(vm.pomodoroCompletedCount) sessions done"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.secondaryText)

                HStack(spacing: 10) {
                    Button {
                        vm.switchPomodoroMode(isBreak: false)
                    } label: {
                        Text(vm.t("专注", "Focus"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(!vm.pomodoroIsBreak ? .white : palette.secondaryText)
                            .frame(width: 64, height: 26)
                            .background(
                                Capsule().fill(
                                    !vm.pomodoroIsBreak
                                        ? DaozaiColors.red.opacity(0.32)
                                        : palette.buttonBackground
                                )
                            )
                    }
                    .buttonStyle(.plain)

                    Button {
                        vm.togglePomodoro()
                    } label: {
                        Image(systemName: vm.pomodoroRunning ? "pause.fill" : "play.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 26)
                            .background(Capsule().fill(accent))
                    }
                    .buttonStyle(.plain)

                    Button {
                        vm.switchPomodoroMode(isBreak: true)
                    } label: {
                        Text(vm.t("休息", "Break"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(vm.pomodoroIsBreak ? .white : palette.secondaryText)
                            .frame(width: 64, height: 26)
                            .background(
                                Capsule().fill(
                                    vm.pomodoroIsBreak
                                        ? DaozaiColors.green.opacity(0.32)
                                        : palette.buttonBackground
                                )
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 6)
    }
}
