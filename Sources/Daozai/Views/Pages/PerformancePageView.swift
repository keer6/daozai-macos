import SwiftUI
import DaozaiCore

public struct PerformancePageView: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette

    public var body: some View {
        let p = vm.performance

        VStack(spacing: 7) {
            // Top row: 3 rich Daozai telemetry cards — CPU · GPU · Memory (matching Daozai's iconic 3-card layout!)
            HStack(spacing: 7) {
                // 1. CPU Card
                VStack(alignment: .leading, spacing: 4) {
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
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 1.5) {
                        Text("\(Int(round(p.cpuUsage)))")
                            .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(palette.primaryText)
                        Text("%")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.secondaryText)
                    }

                    MiniSparkline(values: vm.cpuHistory, maxValue: 100, color: DaozaiColors.mint)
                        .frame(height: 22)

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
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(palette.cardBackground))

                // 2. GPU Card (Apple Silicon / IOAccelerator)
                VStack(alignment: .leading, spacing: 4) {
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
                            .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(palette.primaryText)
                        Text("%")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.secondaryText)
                    }

                    MiniSparkline(values: vm.gpuHistory, maxValue: 100, color: DaozaiColors.purple)
                        .frame(height: 22)

                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(p.gpuName)
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(palette.secondaryText)
                            .lineLimit(1)
                        if let gMem = p.gpuMemoryGB {
                            Text(String(format: "显存 %.1f GB", gMem))
                                .font(.system(size: 8.5, design: .rounded))
                                .foregroundStyle(palette.dimText)
                        }
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(palette.cardBackground))

                // 3. Memory Card
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Circle().fill(DaozaiColors.yellow).frame(width: 5, height: 5)
                        Text("内存")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.secondaryText)
                        Spacer(minLength: 0)
                        Text(String(format: "%.0fG", p.memoryTotalGB))
                            .font(.system(size: 9.5, design: .rounded))
                            .foregroundStyle(palette.dimText)
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 1.5) {
                        Text("\(Int(round(p.memoryPercent)))")
                            .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(palette.primaryText)
                        Text("%")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.secondaryText)
                    }

                    MiniSparkline(values: vm.memHistory, maxValue: 100, color: DaozaiColors.yellow)
                        .frame(height: 22)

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
                        .frame(height: 4.5)
                        Text(String(format: "可用 %.1f GB", avail))
                            .font(.system(size: 8.5, design: .rounded))
                            .foregroundStyle(palette.dimText)
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(palette.cardBackground))
            }

            // Bottom row: Disk I/O + Network throughput
            HStack(spacing: 7) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2.5) {
                        HStack(spacing: 4) {
                            Circle().fill(DaozaiColors.redTop).frame(width: 5, height: 5)
                            Text("磁盘")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.secondaryText)
                        }
                        HStack(spacing: 8) {
                            Text("读 \(formatMB(p.diskReadMBs))")
                                .foregroundStyle(palette.primaryText)
                            Text("写 \(formatMB(p.diskWriteMBs))")
                                .foregroundStyle(palette.secondaryText)
                        }
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    }
                    Spacer(minLength: 0)
                    MiniSparkline(values: vm.diskHistory, maxValue: max(10, vm.diskHistory.max() ?? 10), color: DaozaiColors.redTop)
                        .frame(width: 44, height: 22)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))

                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2.5) {
                        HStack(spacing: 4) {
                            Circle().fill(DaozaiColors.blue).frame(width: 5, height: 5)
                            Text("网络")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.secondaryText)
                        }
                        HStack(spacing: 8) {
                            Text("↓ \(formatNet(p.netDownKBs))")
                                .foregroundStyle(palette.primaryText)
                            Text("↑ \(formatNet(p.netUpKBs))")
                                .foregroundStyle(palette.secondaryText)
                        }
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    }
                    Spacer(minLength: 0)
                    MiniSparkline(values: vm.netDownHistory, maxValue: max(50, vm.netDownHistory.max() ?? 50), color: DaozaiColors.blue)
                        .frame(width: 44, height: 22)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))
            }
            .frame(height: 44)
        }
        .padding(.horizontal, 4)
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
