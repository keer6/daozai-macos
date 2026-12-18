import SwiftUI
import DaozaiCore

public struct WeatherPageView: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette

    public var body: some View {
        if let weather = vm.weather {
            weatherBody(weather)
        } else {
            VStack(spacing: 8) {
                if vm.weatherLoading {
                    ProgressView().controlSize(.small)
                    Text("正在获取 Open-Meteo 天气…")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.secondaryText)
                } else {
                    Image(systemName: "cloud.sun")
                        .font(.system(size: 24))
                        .foregroundStyle(palette.dimText)
                    Text(vm.weatherError ?? "暂未获取天气")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.secondaryText)
                    Button("刷新天气") { vm.refreshWeather() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(DaozaiColors.blue))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func weatherBody(_ w: WeatherSnapshot) -> some View {
        let todayHi = w.daily.first.map { Int(round($0.high)) } ?? Int(round(w.temperature))
        let todayLo = w.daily.first.map { Int(round($0.low)) } ?? Int(round(w.temperature))

        return VStack(spacing: 7) {
            // Top half: Hero temperature on left + 2x2 metric cards on right (matching Daozai screenshot!)
            HStack(spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: w.conditionKind.sfSymbol)
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: 36))
                        .frame(width: 44)

                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(Int(round(w.temperature)))°")
                            .font(.system(size: 32, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(palette.primaryText)
                        HStack(spacing: 5) {
                            Text(w.conditionText)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(palette.primaryText)
                            Text("\(todayHi)° / \(todayLo)°")
                                .font(.system(size: 10.5, design: .rounded))
                                .foregroundStyle(palette.secondaryText)
                        }
                        HStack(spacing: 4) {
                            Image(systemName: "mappin.and.ellipse")
                                .font(.system(size: 9))
                            Text(w.cityName)
                                .font(.system(size: 10.5))
                                .lineLimit(1)
                            Button { vm.refreshWeather() } label: {
                                Image(systemName: vm.weatherLoading ? "hourglass" : "arrow.clockwise")
                                    .font(.system(size: 9))
                            }
                            .buttonStyle(.plain)
                            .help("刷新天气")
                        }
                        .foregroundStyle(w.isStale ? DaozaiColors.orange : palette.secondaryText)
                    }
                }
                .frame(width: 170, alignment: .leading)

                // 2x2 Detail Pills
                VStack(spacing: 5) {
                    HStack(spacing: 5) {
                        metricCard(icon: "thermometer.medium", iconColor: DaozaiColors.orange, title: "体感", value: "\(Int(round(w.apparentTemperature)))°")
                        metricCard(icon: "drop.fill", iconColor: DaozaiColors.blue, title: "湿度", value: "\(w.humidity)%")
                    }
                    HStack(spacing: 5) {
                        metricCard(icon: "wind", iconColor: DaozaiColors.cyan, title: "风速", value: "\(Int(round(w.windSpeedKmh))) km/h")
                        sunCard(sunrise: w.sunriseText, sunset: w.sunsetText)
                    }
                }
                .frame(maxWidth: .infinity)
            }

            Divider().overlay(palette.strokeBorder)

            // Bottom 7-day forecast strip with high/low dual temperature curve
            if !w.daily.isEmpty {
                ZStack(alignment: .bottom) {
                    HStack(spacing: 2) {
                        ForEach(Array(w.daily.prefix(7).enumerated()), id: \.offset) { idx, day in
                            VStack(spacing: 2.5) {
                                Text(day.label)
                                    .font(.system(size: 10, weight: idx == 0 ? .bold : .medium))
                                    .foregroundStyle(idx == 0 ? palette.primaryText : palette.secondaryText)
                                Text(day.dateText)
                                    .font(.system(size: 8.5, design: .rounded))
                                    .foregroundStyle(palette.dimText)
                                Image(systemName: WeatherConditionKind.from(wmoCode: day.wmoCode, isDay: true).sfSymbol)
                                    .symbolRenderingMode(.multicolor)
                                    .font(.system(size: 12))
                                    .frame(height: 15)
                                Text("\(Int(round(day.high)))°")
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(palette.primaryText)
                                Spacer().frame(height: 20) // room for sparkline
                                Text("\(Int(round(day.low)))°")
                                    .font(.system(size: 9.5, design: .rounded))
                                    .foregroundStyle(palette.secondaryText)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(idx == 0 ? palette.cardBackground : Color.clear)
                            )
                        }
                    }

                    // Dual high/low sparkline overlay
                    TemperatureSparkline(days: Array(w.daily.prefix(7)))
                        .frame(height: 20)
                        .padding(.horizontal, 22)
                        .padding(.bottom, 16)
                        .allowsHitTesting(false)
                }
            }
        }
        .padding(.horizontal, 4)
    }

    private func metricCard(icon: String, iconColor: Color, title: String, value: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundStyle(iconColor)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 9.5))
                    .foregroundStyle(palette.secondaryText)
                Text(value)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(palette.primaryText)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5.5)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(palette.cardBackground))
    }

    private func sunCard(sunrise: String, sunset: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "sunrise.fill")
                .font(.system(size: 13))
                .foregroundStyle(DaozaiColors.yellow)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text("日出 \(sunrise)")
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(palette.secondaryText)
                Text("日落 \(sunset)")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.primaryText)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5.5)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(DaozaiColors.yellow.opacity(palette.isLight ? 0.14 : 0.10))
        )
    }
}

private struct TemperatureSparkline: View {
    let days: [WeatherDayForecast]

    var body: some View {
        Canvas { ctx, size in
            guard days.count >= 2 else { return }
            let highs = days.map(\.high)
            let lows = days.map(\.low)
            let maxT = (highs.max() ?? 30)
            let minT = (lows.min() ?? 0)
            let span = max(4.0, maxT - minT)

            func point(index: Int, value: Double) -> CGPoint {
                let x = size.width * CGFloat(index) / CGFloat(days.count - 1)
                let norm = (value - minT) / span
                let y = size.height * (1.0 - CGFloat(norm))
                return CGPoint(x: x, y: max(2, min(size.height - 2, y)))
            }

            drawCurve(ctx: &ctx, points: highs.enumerated().map { point(index: $0.offset, value: $0.element) }, color: DaozaiColors.yellow)
            drawCurve(ctx: &ctx, points: lows.enumerated().map { point(index: $0.offset, value: $0.element) }, color: DaozaiColors.blue)
        }
    }

    private func drawCurve(ctx: inout GraphicsContext, points: [CGPoint], color: Color) {
        guard points.count >= 2 else { return }
        var p = Path()
        p.move(to: points[0])
        for pt in points.dropFirst() {
            p.addLine(to: pt)
        }
        ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        for pt in points {
            ctx.fill(Path(ellipseIn: CGRect(x: pt.x - 2.2, y: pt.y - 2.2, width: 4.4, height: 4.4)), with: .color(color))
        }
    }
}
