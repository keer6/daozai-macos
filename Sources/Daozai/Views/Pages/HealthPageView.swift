import SwiftUI
import DaozaiCore

public struct HealthPageView: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette

    public var body: some View {
        VStack(spacing: 6) {
            // Sub-mode toggle: 喝水 / 久坐
            HStack(spacing: 6) {
                subTabButton(title: vm.t("饮水", "Water"), active: vm.healthSubTab == 0, color: DaozaiColors.blue) {
                    vm.healthSubTab = 0
                }
                subTabButton(title: vm.t("久坐", "Stand"), active: vm.healthSubTab == 1, color: DaozaiColors.sitGreen) {
                    vm.healthSubTab = 1
                }
                Spacer()
                if vm.healthSubTab == 0 {
                    Toggle(vm.t("提醒", "Alert"), isOn: $vm.settings.waterReminderEnabled)
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.secondaryText)
                } else {
                    Toggle(vm.t("提醒", "Alert"), isOn: $vm.settings.standReminderEnabled)
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.secondaryText)
                }
            }

            if vm.healthSubTab == 0 {
                waterContent
            } else {
                standContent
            }
        }
        .padding(.horizontal, 6)
    }

    private var waterContent: some View {
        let goal = max(250, vm.settings.waterGoalML)
        let ratio = min(1.0, Double(vm.water.consumedML) / Double(goal))
        let pct = Int(round(ratio * 100))
        let consumedL = Double(vm.water.consumedML) / 1000.0
        let goalL = Double(goal) / 1000.0

        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(String(format: "%.2f", consumedL))
                        .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(palette.primaryText)
                    Text(String(format: "/ %.1f L", goalL))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.secondaryText)
                }

                // Linear track bar
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(DaozaiColors.blue.opacity(0.18))
                        Capsule()
                            .fill(DaozaiColors.blue)
                            .frame(width: max(4, geo.size.width * CGFloat(ratio)))
                            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: ratio)
                    }
                }
                .frame(height: 5)

                HStack(spacing: 8) {
                    Button {
                        vm.drinkWater()
                    } label: {
                        Label(vm.t("喝一口 +\(vm.settings.waterCupML)ml", "Drink +\(vm.settings.waterCupML)ml"), systemImage: "drop.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(DaozaiColors.blue))
                    }
                    .buttonStyle(.plain)

                    if !vm.water.historyML.isEmpty {
                        Button {
                            vm.undoLastWater()
                        } label: {
                            Text(vm.t("撤销", "Undo"))
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(palette.secondaryText)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(palette.buttonBackground))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Right circular progress ring
            ZStack {
                Circle()
                    .stroke(DaozaiColors.blue.opacity(0.20), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: CGFloat(ratio))
                    .stroke(DaozaiColors.blue, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.spring(response: 0.4, dampingFraction: 0.8), value: ratio)
                VStack(spacing: 1) {
                    Text("\(pct)%")
                        .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(palette.primaryText)
                    Image(systemName: "drop.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(DaozaiColors.cyan)
                }
            }
            .frame(width: 68, height: 68)
        }
    }

    private var standContent: some View {
        let targetSec = max(60, vm.settings.standReminderMinutes * 60)
        let ratio = min(1.0, Double(vm.standSecondsElapsed) / Double(targetSec))
        let mins = vm.standSecondsElapsed / 60

        return HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(vm.t("已连续静坐 \(mins) 分钟", "Seated for \(mins) min"))
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(palette.primaryText)
                Text(vm.t("每 \(vm.settings.standReminderMinutes) 分钟提醒起身活动一下", "Stand reminder every \(vm.settings.standReminderMinutes) min"))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondaryText)
                Button {
                    vm.resetStandTimer()
                } label: {
                    Label(vm.t("我已起身活动", "I Stood Up"), systemImage: "figure.walk")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5.5)
                        .background(Capsule().fill(DaozaiColors.sitGreen))
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            ZStack {
                Circle()
                    .stroke(DaozaiColors.sitGreen.opacity(0.20), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: CGFloat(ratio))
                    .stroke(DaozaiColors.sitGreen, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(Int(round(ratio * 100)))%")
                    .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(palette.primaryText)
            }
            .frame(width: 68, height: 68)
        }
    }

    private func subTabButton(title: String, active: Bool, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(active ? .white : palette.secondaryText)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(Capsule().fill(active ? color.opacity(0.85) : palette.buttonBackground))
        }
        .buttonStyle(.plain)
    }
}
