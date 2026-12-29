import SwiftUI
import DaozaiCore

public enum PerformanceDetailMode: Equatable, Sendable {
    case overview
    case topCPU
    case topMemory
}

public struct PerformancePageView: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette

    public var body: some View {
        Group {
            switch vm.performanceDetailMode {
            case .overview:
                overviewContent
            case .topCPU:
                topProcessesView(sortByCPU: true)
            case .topMemory:
                topProcessesView(sortByCPU: false)
            }
        }
        .padding(.horizontal, 4)
        .animation(.easeInOut(duration: 0.18), value: vm.performanceDetailMode)
    }

    private var overviewContent: some View {
        let p = vm.performance

        return VStack(spacing: 6) {
            // Top row: 3 aligned telemetry cards — CPU (clickable) · GPU · Memory (clickable)
            HStack(spacing: 6) {
                // 1. CPU Card (click to inspect Top 5 CPU processes)
                Button {
                    vm.openPerformanceDrillDown(.topCPU)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) {
                            Circle().fill(DaozaiColors.mint).frame(width: 5, height: 5)
                            Text("CPU")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.secondaryText)
                            Spacer(minLength: 0)
                            if let temp = p.socTempCelsius {
                                Text(String(format: "%.0f°C", temp))
                                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(temp >= 78 ? DaozaiColors.orange : DaozaiColors.mint)
                            } else {
                                Text("\(p.cpuCores)核")
                                    .font(.system(size: 9.5, design: .rounded))
                                    .foregroundStyle(palette.dimText)
                            }
                            Image(systemName: "chevron.right")
                                .font(.system(size: 7.5, weight: .bold))
                                .foregroundStyle(palette.dimText.opacity(0.8))
                        }

                        HStack(alignment: .firstTextBaseline, spacing: 1.5) {
                            Text("\(Int(round(p.cpuUsage)))")
                                .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(palette.primaryText)
                            Text("%")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.secondaryText)
                        }

                        MiniSparkline(values: vm.cpuHistory, maxValue: 100, color: DaozaiColors.mint)
                            .frame(height: 22)

                        Spacer(minLength: 0)

                        Group {
                            if !p.perCoreUsage.isEmpty {
                                HStack(spacing: 1.5) {
                                    ForEach(Array(p.perCoreUsage.prefix(14).enumerated()), id: \.offset) { _, usage in
                                        GeometryReader { geo in
                                            ZStack(alignment: .bottom) {
                                                Capsule().fill(palette.trackBackground)
                                                Capsule()
                                                    .fill(DaozaiColors.mint)
                                                    .frame(height: max(2, geo.size.height * CGFloat(usage / 100.0)))
                                            }
                                        }
                                    }
                                }
                                .frame(height: 15)
                            }
                        }
                        .frame(height: 21, alignment: .bottom)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))
                }
                .buttonStyle(.plain)
                .help("点击查看 CPU 占用 Top 5 进程")

                // 2. GPU Card (Apple Silicon / IOAccelerator)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4) {
                        Circle().fill(DaozaiColors.purple).frame(width: 5, height: 5)
                        Text("GPU")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.secondaryText)
                        Spacer(minLength: 0)
                        if let watts = p.systemPowerWatts {
                            Text(String(format: "%.1fW", watts))
                                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(DaozaiColors.purple)
                        }
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 1.5) {
                        Text(p.gpuUsage.map { "\(Int(round($0)))" } ?? "--")
                            .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(palette.primaryText)
                        Text("%")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.secondaryText)
                    }

                    MiniSparkline(values: vm.gpuHistory, maxValue: 100, color: DaozaiColors.purple)
                        .frame(height: 22)

                    Spacer(minLength: 0)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(p.gpuName)
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(palette.secondaryText)
                            .lineLimit(1)
                        if let gMem = p.gpuMemoryGB {
                            Text(String(format: vm.t("显存 %.1f GB", "VRAM %.1f GB"), gMem))
                                .font(.system(size: 8.5, design: .rounded))
                                .foregroundStyle(palette.dimText)
                                .lineLimit(1)
                        }
                    }
                    .frame(height: 21, alignment: .bottomLeading)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))

                // 3. Memory Card (click to inspect Top 5 Memory processes)
                Button {
                    vm.openPerformanceDrillDown(.topMemory)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) {
                            Circle().fill(DaozaiColors.yellow).frame(width: 5, height: 5)
                            Text(vm.t("内存", "RAM"))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.secondaryText)
                            Spacer(minLength: 0)
                            Text(String(format: "%.0fG", p.memoryTotalGB))
                                .font(.system(size: 9.5, design: .rounded))
                                .foregroundStyle(palette.dimText)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 7.5, weight: .bold))
                                .foregroundStyle(palette.dimText.opacity(0.8))
                        }

                        HStack(alignment: .firstTextBaseline, spacing: 1.5) {
                            Text("\(Int(round(p.memoryPercent)))")
                                .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(palette.primaryText)
                            Text("%")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.secondaryText)
                        }

                        MiniSparkline(values: vm.memHistory, maxValue: 100, color: DaozaiColors.yellow)
                            .frame(height: 22)

                        Spacer(minLength: 0)

                        let avail = max(0, p.memoryTotalGB - p.memoryUsedGB)
                        VStack(alignment: .leading, spacing: 2.5) {
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(palette.trackBackground)
                                    Capsule()
                                        .fill(p.memoryPercent > 85 ? DaozaiColors.orange : DaozaiColors.yellow)
                                        .frame(width: max(4, geo.size.width * CGFloat(p.memoryPercent / 100.0)))
                                }
                            }
                            .frame(height: 4)
                            Text(String(format: vm.t("可用 %.1f GB", "Free %.1f GB"), avail))
                                .font(.system(size: 8.5, design: .rounded))
                                .foregroundStyle(palette.dimText)
                                .lineLimit(1)
                        }
                        .frame(height: 21, alignment: .bottomLeading)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))
                }
                .buttonStyle(.plain)
                .help("点击查看内存占用 Top 5 进程")
            }

            // Bottom row: Disk I/O + Network throughput
            HStack(spacing: 6) {
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Circle().fill(DaozaiColors.redTop).frame(width: 5, height: 5)
                            Text(vm.t("磁盘", "Disk"))
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(palette.secondaryText)
                        }
                        HStack(spacing: 6) {
                            Text("\(vm.t("读", "R")) \(formatMB(p.diskReadMBs))")
                                .foregroundStyle(palette.primaryText)
                            Text("\(vm.t("写", "W")) \(formatMB(p.diskWriteMBs))")
                                .foregroundStyle(palette.secondaryText)
                        }
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    }
                    Spacer(minLength: 0)
                    MiniSparkline(values: vm.diskHistory, maxValue: max(10, vm.diskHistory.max() ?? 10), color: DaozaiColors.redTop)
                        .frame(width: 40, height: 20)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(palette.cardBackground))

                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Circle().fill(DaozaiColors.blue).frame(width: 5, height: 5)
                            Text(vm.t("网络", "Net"))
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(palette.secondaryText)
                        }
                        HStack(spacing: 6) {
                            Text("↓ \(formatNet(p.netDownKBs))")
                                .foregroundStyle(palette.primaryText)
                            Text("↑ \(formatNet(p.netUpKBs))")
                                .foregroundStyle(palette.secondaryText)
                        }
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    }
                    Spacer(minLength: 0)
                    MiniSparkline(values: vm.netDownHistory, maxValue: max(50, vm.netDownHistory.max() ?? 50), color: DaozaiColors.blue)
                        .frame(width: 40, height: 20)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(palette.cardBackground))
            }
            .frame(height: 42)
        }
    }

    private func topProcessesView(sortByCPU: Bool) -> some View {
        let accent = sortByCPU ? DaozaiColors.mint : DaozaiColors.yellow
        let list = vm.topProcesses
        let peak = sortByCPU
            ? max(20.0, list.map(\.cpuPercent).max() ?? 100.0)
            : max(256.0, list.map(\.memoryMB).max() ?? 1024.0)

        return VStack(spacing: 6) {
            HStack(spacing: 6) {
                Button {
                    vm.performanceDetailMode = .overview
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 9, weight: .bold))
                        Text(vm.t("总览", "Back"))
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(palette.primaryText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.buttonBackground))
                }
                .buttonStyle(.plain)

                HStack(spacing: 4) {
                    Circle().fill(accent).frame(width: 6, height: 6)
                    Text(sortByCPU ? vm.t("CPU 占用 Top 5", "Top 5 CPU") : vm.t("内存占用 Top 5", "Top 5 RAM"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.primaryText)
                }

                Spacer()

                HStack(spacing: 3) {
                    modeSwitchChip(title: "CPU", active: sortByCPU, accent: DaozaiColors.mint) {
                        vm.openPerformanceDrillDown(.topCPU)
                    }
                    modeSwitchChip(title: vm.t("内存", "RAM"), active: !sortByCPU, accent: DaozaiColors.yellow) {
                        vm.openPerformanceDrillDown(.topMemory)
                    }
                }

                Button {
                    vm.refreshTopProcesses()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.secondaryText)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(palette.buttonBackground))
                }
                .buttonStyle(.plain)
                .help("刷新进程榜")
            }

            if list.isEmpty {
                VStack(spacing: 4) {
                    ProgressView().controlSize(.small)
                    Text("正在采样进程占用…")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.secondaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 4) {
                    ForEach(Array(list.prefix(5).enumerated()), id: \.element.id) { idx, proc in
                        let val = sortByCPU ? proc.cpuPercent : proc.memoryMB
                        let ratio = max(0.05, min(1.0, val / peak))
                        HStack(spacing: 7) {
                            Text("\(idx + 1)")
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                .foregroundStyle(idx == 0 ? accent : palette.dimText)
                                .frame(width: 14)

                            Text(proc.name)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(palette.primaryText)
                                .lineLimit(1)
                                .frame(width: 118, alignment: .leading)

                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(palette.trackBackground)
                                    Capsule()
                                        .fill(accent.opacity(idx == 0 ? 0.95 : 0.72))
                                        .frame(width: max(4, geo.size.width * CGFloat(ratio)))
                                }
                            }
                            .frame(height: 5)

                            Text(sortByCPU ? String(format: "%.1f%%", proc.cpuPercent) : formatProcessMem(proc.memoryMB))
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(idx == 0 ? accent : palette.primaryText)
                                .frame(width: 58, alignment: .trailing)

                            Text(sortByCPU ? formatProcessMem(proc.memoryMB) : String(format: "%.0f%%", proc.cpuPercent))
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(palette.dimText)
                                .frame(width: 46, alignment: .trailing)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(palette.cardBackground))
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
    }

    private func modeSwitchChip(title: String, active: Bool, accent: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(active ? .black.opacity(0.85) : palette.secondaryText)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(active ? accent : palette.buttonBackground))
        }
        .buttonStyle(.plain)
    }

    private func formatProcessMem(_ mb: Double) -> String {
        if mb >= 1024 {
            return String(format: "%.1f GB", mb / 1024.0)
        }
        return String(format: "%.0f MB", mb)
    }

    private func formatMB(_ val: Double) -> String {
        if val >= 100 { return String(format: "%.0fM", val) }
        return String(format: "%.1fM", val)
    }

    private func formatNet(_ kbps: Double) -> String {
        if kbps >= 1024 {
            return String(format: "%.1fM", kbps / 1024.0)
        }
        return String(format: "%.0fK", kbps)
    }
}

private struct MiniSparkline: View {
    let values: [Double]
    let maxValue: Double
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            guard values.count >= 2 else { return }
            let top = max(1, maxValue)
            var strokePath = Path()
            var fillPath = Path()

            for (idx, val) in values.enumerated() {
                let x = size.width * CGFloat(idx) / CGFloat(values.count - 1)
                let norm = max(0, min(1, val / top))
                let y = size.height * (1.0 - CGFloat(norm))
                let pt = CGPoint(x: x, y: y)
                if idx == 0 {
                    strokePath.move(to: pt)
                    fillPath.move(to: CGPoint(x: x, y: size.height))
                    fillPath.addLine(to: pt)
                } else {
                    strokePath.addLine(to: pt)
                    fillPath.addLine(to: pt)
                }
            }
            fillPath.addLine(to: CGPoint(x: size.width, y: size.height))
            fillPath.closeSubpath()

            ctx.fill(fillPath, with: .linearGradient(
                Gradient(colors: [color.opacity(0.28), color.opacity(0.02)]),
                startPoint: .zero,
                endPoint: CGPoint(x: 0, y: size.height)
            ))
            ctx.stroke(strokePath, with: .color(color), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
        }
    }
}
