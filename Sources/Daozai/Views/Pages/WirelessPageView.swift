import SwiftUI
import DaozaiCore

public struct WirelessPageView: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette

    public var body: some View {
        VStack(spacing: 4) {
            if vm.bluetoothDevices.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "airpodspro")
                        .font(.system(size: 22))
                        .foregroundStyle(palette.dimText)
                    Text(vm.bluetoothScanning ? vm.t("正在扫描已连接的无线设备…", "Scanning Bluetooth devices…") : vm.t("暂未发现已连接的蓝牙或无线外设", "No connected Bluetooth peripherals"))
                        .font(.system(size: 11))
                        .foregroundStyle(palette.secondaryText)
                    Button(vm.t("重新扫描", "Rescan")) { vm.refreshBluetooth() }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(DaozaiColors.link))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 16) {
                        ForEach(vm.bluetoothDevices) { device in
                            deviceGauge(device)
                        }
                    }
                    .padding(.horizontal, 10)
                    .frame(minWidth: 340)
                }
                .frame(maxHeight: .infinity)
            }
        }
        .overlay(alignment: .topTrailing) {
            if !vm.bluetoothDevices.isEmpty {
                Button { vm.refreshBluetooth() } label: {
                    Image(systemName: vm.bluetoothScanning ? "hourglass" : "arrow.clockwise")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.secondaryText)
                }
                .buttonStyle(.plain)
                .padding(.trailing, 4)
                .help("刷新蓝牙电量")
            }
        }
    }

    private func deviceGauge(_ device: BluetoothDeviceInfo) -> some View {
        let bat = device.primaryBattery
        let ringColor = batteryColor(bat)
        let ratio = bat.map { CGFloat(max(0, min(100, $0))) / 100.0 } ?? 1.0

        return VStack(spacing: 5) {
            ZStack {
                Circle()
                    .stroke(palette.trackBackground, lineWidth: 4.5)
                Circle()
                    .trim(from: 0, to: ratio)
                    .stroke(ringColor, style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))

                Image(systemName: device.kind.sfSymbol)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(palette.primaryText)
            }
            .frame(width: 50, height: 50)

            if let left = device.leftBattery, let right = device.rightBattery {
                Text("L \(left)% · R \(right)%")
                    .font(.system(size: 10.5, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(ringColor)
            } else if let bat {
                Text("\(bat)%")
                    .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(ringColor)
            } else {
                Text(vm.t("已连接", "Connected"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DaozaiColors.link)
            }

            if let caseBat = device.caseBattery {
                Text(vm.t("充电盒 \(caseBat)%", "Case \(caseBat)%"))
                    .font(.system(size: 9, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(palette.dimText)
            } else if device.isBatteryCached {
                Text(vm.t("上次读取", "Cached"))
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundStyle(palette.dimText)
            }

            Text(device.name)
                .font(.system(size: 10))
                .foregroundStyle(palette.secondaryText)
                .lineLimit(1)
                .frame(maxWidth: 84)
        }
    }

    private func batteryColor(_ percent: Int?) -> Color {
        guard let percent else { return DaozaiColors.link }
        if percent >= 40 { return DaozaiColors.green }
        if percent >= 20 { return DaozaiColors.yellow }
        if percent >= 10 { return DaozaiColors.orange }
        return DaozaiColors.red
    }
}
