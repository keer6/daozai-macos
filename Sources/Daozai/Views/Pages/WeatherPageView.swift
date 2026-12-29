import SwiftUI
import DaozaiCore

public struct WeatherPageView: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette

    @State private var showSolarArc = false
    @State private var showCitySwitcher = false
    @State private var newCityDraft = ""
    @State private var qweatherUsage = WeatherService.qweatherMonthlyUsage()

    public var body: some View {
        ZStack {
            Group {
                if let weather = vm.weather {
                    if showSolarArc {
                        solarArcBody(weather)
                    } else {
                        weatherBody(weather)
                    }
                } else {
                    emptyWeatherState
                }
            }
            .opacity(showCitySwitcher ? 0.14 : 1.0)
            .allowsHitTesting(!showCitySwitcher)

            if showCitySwitcher {
                citySwitcherOverlay
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(.easeInOut(duration: 0.18), value: showSolarArc)
        .animation(.easeInOut(duration: 0.18), value: showCitySwitcher)
        .onAppear {
            qweatherUsage = WeatherService.qweatherMonthlyUsage()
        }
        .onChange(of: vm.weatherLoading) { _, _ in
            qweatherUsage = WeatherService.qweatherMonthlyUsage()
        }
        .onChange(of: vm.settings.weatherProvider) { _, _ in
            qweatherUsage = WeatherService.qweatherMonthlyUsage()
        }
    }

    private var emptyWeatherState: some View {
        VStack(spacing: 8) {
            if vm.weatherLoading {
                ProgressView().controlSize(.small)
                Text(vm.t("正在获取 \(vm.settings.weatherProvider == .qweather ? "和风天气" : "Open-Meteo") 天气…",
                          "Loading \(vm.settings.weatherProvider == .qweather ? "QWeather" : "Open-Meteo")…"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.secondaryText)
            } else {
                Image(systemName: "cloud.sun")
                    .font(.system(size: 24))
                    .foregroundStyle(palette.dimText)
                Text(vm.weatherError ?? vm.t("暂未获取天气", "Weather unavailable"))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondaryText)
                    .multilineTextAlignment(.center)
                providerSourceBadge
                HStack(spacing: 8) {
                    Button(vm.t("刷新天气", "Refresh")) { vm.refreshWeather() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(DaozaiColors.blue))

                    Button(vm.t("切换城市", "City")) {
                        showCitySwitcher = true
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.buttonBackground))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var providerSourceBadge: some View {
        let isQWeather = vm.settings.weatherProvider == .qweather
        let quotaColor: Color = qweatherUsage >= QWeatherBudgetTracker.monthlyLimit
            ? DaozaiColors.red
            : (qweatherUsage >= 4000 ? DaozaiColors.orange : DaozaiColors.cyan)

        return HStack(spacing: 4) {
            Text(isQWeather ? "和风天气 QWeather" : "Open-Meteo")
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(isQWeather ? DaozaiColors.cyan : palette.dimText)
                .padding(.horizontal, 5.5)
                .padding(.vertical, 1.5)
                .background(
                    Capsule().fill(
                        isQWeather ? DaozaiColors.cyan.opacity(palette.isLight ? 0.14 : 0.16) : palette.buttonBackground.opacity(0.85)
                    )
                )

            if isQWeather {
                Text("\(qweatherUsage) / \(QWeatherBudgetTracker.monthlyLimit)")
                    .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(quotaColor)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 1.5)
                    .background(
                        Capsule().fill(quotaColor.opacity(palette.isLight ? 0.14 : 0.15))
                    )
                    .help("和风天气本月请求额度（\(qweatherUsage) / \(QWeatherBudgetTracker.monthlyLimit)）")
            }
        }
        .help(isQWeather && !vm.settings.qweatherHost.isEmpty
            ? "数据源：和风天气（\(vm.settings.qweatherHost)）"
            : "数据源：\(isQWeather ? "和风天气 QWeather" : "Open-Meteo")")
    }

    private func weatherBody(_ w: WeatherSnapshot) -> some View {
        let todayHi = w.daily.first.map { Int(round($0.high)) } ?? Int(round(w.temperature))
        let todayLo = w.daily.first.map { Int(round($0.low)) } ?? Int(round(w.temperature))

        return VStack(spacing: 5) {
            // Top half: Hero temperature on left + 2x2 metric cards on right
            HStack(spacing: 10) {
                HStack(spacing: 9) {
                    Image(systemName: w.conditionKind.sfSymbol)
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: 32))
                        .frame(width: 40)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(Int(round(w.temperature)))°")
                            .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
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
                            Button {
                                showCitySwitcher = true
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "mappin.and.ellipse")
                                        .font(.system(size: 9))
                                    Text(w.cityName)
                                        .font(.system(size: 10.5, weight: .medium))
                                        .lineLimit(1)
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 7.5, weight: .bold))
                                }
                            }
                            .buttonStyle(.plain)
                            .help(vm.t("点击快速切换或添加城市", "Switch or add city"))

                            Button { vm.refreshWeather() } label: {
                                Image(systemName: vm.weatherLoading ? "hourglass" : "arrow.clockwise")
                                    .font(.system(size: 9))
                            }
                            .buttonStyle(.plain)
                            .help(vm.t("刷新天气", "Refresh weather"))
                        }
                        .foregroundStyle(w.isStale ? DaozaiColors.orange : palette.secondaryText)

                        providerSourceBadge
                    }
                }
                .frame(width: 170, alignment: .leading)

                // 2x2 Detail Pills (Sun card clickable for Solar Arc!)
                VStack(spacing: 5) {
                    HStack(spacing: 5) {
                        metricCard(icon: "thermometer.medium", iconColor: DaozaiColors.orange, title: vm.t("体感", "Feels"), value: "\(Int(round(w.apparentTemperature)))°")
                        metricCard(icon: "drop.fill", iconColor: DaozaiColors.blue, title: vm.t("湿度", "Humidity"), value: "\(w.humidity)%")
                    }
                    HStack(spacing: 5) {
                        metricCard(icon: "wind", iconColor: DaozaiColors.cyan, title: vm.t("风速", "Wind"), value: "\(Int(round(w.windSpeedKmh))) km/h")
                        Button {
                            showSolarArc = true
                        } label: {
                            sunCard(sunrise: w.sunriseText, sunset: w.sunsetText)
                        }
                        .buttonStyle(.plain)
                        .help(vm.t("点击查看日出日落太阳弧线", "View Sunrise/Sunset Solar Arc"))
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
                            VStack(spacing: 2) {
                                Text(day.label)
                                    .font(.system(size: 9.5, weight: idx == 0 ? .bold : .medium))
                                    .foregroundStyle(idx == 0 ? palette.primaryText : palette.secondaryText)
                                Text(day.dateText)
                                    .font(.system(size: 8, design: .rounded))
                                    .foregroundStyle(palette.dimText)
                                Image(systemName: WeatherConditionKind.from(wmoCode: day.wmoCode, isDay: true).sfSymbol)
                                    .symbolRenderingMode(.multicolor)
                                    .font(.system(size: 11.5))
                                    .frame(height: 14)
                                Text("\(Int(round(day.high)))°")
                                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                                    .foregroundStyle(palette.primaryText)
                                Spacer().frame(height: 17)
                                Text("\(Int(round(day.low)))°")
                                    .font(.system(size: 9, design: .rounded))
                                    .foregroundStyle(palette.secondaryText)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 3)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(idx == 0 ? palette.cardBackground : Color.clear)
                            )
                        }
                    }

                    TemperatureSparkline(days: Array(w.daily.prefix(7)))
                        .frame(height: 17)
                        .padding(.horizontal, 22)
                        .padding(.bottom, 14)
                        .allowsHitTesting(false)
                }
            }
        }
        .padding(.horizontal, 4)
    }

    // MARK: - Solar Arc Sunrise/Sunset View

    private func solarArcBody(_ w: WeatherSnapshot) -> some View {
        let solar = SolarArcCalculator.compute(sunrise: w.sunriseText, sunset: w.sunsetText)

        return VStack(spacing: 8) {
            HStack(spacing: 6) {
                Button {
                    showSolarArc = false
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 9, weight: .bold))
                        Text(vm.t("七日预报", "7-Day"))
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(palette.primaryText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.buttonBackground))
                }
                .buttonStyle(.plain)

                HStack(spacing: 4) {
                    Image(systemName: "sun.and.horizon.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(DaozaiColors.yellow)
                    Text(vm.t("\(w.cityName) · 日出日落太阳轨迹", "\(w.cityName) · Solar Arc"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.primaryText)
                }

                Spacer()

                Text(solar.daylightDurationText)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(DaozaiColors.yellow)
            }

            SolarArcCanvas(progress: solar.progress, isDaytime: solar.isDaytime, palette: palette)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(palette.cardBackground)
                )

            HStack {
                HStack(spacing: 4) {
                    Image(systemName: "sunrise.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(DaozaiColors.yellow)
                    Text("\(vm.t("日出", "Rise")) \(w.sunriseText)")
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.primaryText)
                }
                Spacer()
                Text(solar.statusText)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(solar.isDaytime ? DaozaiColors.yellow : palette.secondaryText)
                Spacer()
                HStack(spacing: 4) {
                    Image(systemName: "sunset.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(DaozaiColors.orange)
                    Text("\(vm.t("日落", "Set")) \(w.sunsetText)")
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.primaryText)
                }
            }
            .padding(.horizontal, 6)
        }
        .padding(.horizontal, 4)
    }

    // MARK: - Multi-City Switcher Overlay

    private var citySwitcherOverlay: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Image(systemName: "mappin.and.ellipse")
                    .font(.system(size: 11))
                    .foregroundStyle(DaozaiColors.cyan)
                Text(vm.t("快速切换天气城市", "Switch Weather City"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                Spacer()
                Button {
                    vm.isEditingInput = false
                    showCitySwitcher = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(palette.secondaryText)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(palette.buttonBackground))
                }
                .buttonStyle(.plain)
            }

            // Add new city input row
            HStack(spacing: 6) {
                TextField(vm.t("输入城市名（如 北京、Tokyo）", "City name (e.g. Tokyo, London)"), text: $newCityDraft, onEditingChanged: { editing in
                    vm.isEditingInput = editing
                })
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .onSubmit {
                    submitNewCity()
                }

                Button(vm.t("添加并切换", "Add & Switch")) {
                    submitNewCity()
                }
                .buttonStyle(.plain)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(DaozaiColors.blue))
            }

            // Saved cities chips + Auto-locate chip
            ScrollView(.vertical, showsIndicators: false) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 6)], alignment: .leading, spacing: 6) {
                    cityChip(label: vm.t("自动定位", "Auto Locate"), query: "", removable: false)
                    ForEach(vm.settings.savedWeatherCities, id: \.self) { city in
                        cityChip(label: city, query: city, removable: true)
                    }
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(palette.cardBackground.opacity(0.96))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(palette.strokeBorder, lineWidth: 1))
        )
    }

    private func cityChip(label: String, query: String, removable: Bool) -> some View {
        let active = vm.settings.weatherCity.trimmingCharacters(in: .whitespacesAndNewlines) == query
        return HStack(spacing: 4) {
            Button {
                vm.isEditingInput = false
                vm.selectWeatherCity(query)
                showCitySwitcher = false
            } label: {
                HStack(spacing: 3) {
                    if query.isEmpty {
                        Image(systemName: "location.fill")
                            .font(.system(size: 8.5))
                    }
                    Text(label)
                        .font(.system(size: 10.5, weight: active ? .bold : .medium))
                        .lineLimit(1)
                }
                .foregroundStyle(active ? .white : palette.primaryText)
            }
            .buttonStyle(.plain)

            if removable {
                Button {
                    vm.removeSavedWeatherCity(query)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundStyle(active ? Color.white.opacity(0.8) : palette.dimText)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4.5)
        .background(
            Capsule().fill(active ? DaozaiColors.blue : palette.buttonBackground)
        )
    }

    private func submitNewCity() {
        let trimmed = newCityDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        newCityDraft = ""
        vm.isEditingInput = false
        vm.addAndSelectWeatherCity(trimmed)
        showCitySwitcher = false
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
        .padding(.vertical, 4.5)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(palette.cardBackground))
    }

    private func sunCard(sunrise: String, sunset: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "sunrise.fill")
                .font(.system(size: 13))
                .foregroundStyle(DaozaiColors.yellow)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(vm.t("日出", "Rise")) \(sunrise)")
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(palette.secondaryText)
                Text("\(vm.t("日落", "Set")) \(sunset)")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.primaryText)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 7.5, weight: .bold))
                .foregroundStyle(DaozaiColors.yellow.opacity(0.8))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4.5)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(DaozaiColors.yellow.opacity(palette.isLight ? 0.14 : 0.10))
        )
    }
}

private struct SolarArcCanvas: View {
    let progress: Double
    let isDaytime: Bool
    let palette: SkinPalette

    var body: some View {
        Canvas { ctx, size in
            let padX: CGFloat = 20
            let horizonY = size.height * 0.80
            let arcHeight = size.height * 0.64
            let width = max(10, size.width - padX * 2)

            // Horizon line
            var horizon = Path()
            horizon.move(to: CGPoint(x: 6, y: horizonY))
            horizon.addLine(to: CGPoint(x: size.width - 6, y: horizonY))
            ctx.stroke(horizon, with: .color(palette.strokeBorder), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

            // Full solar trajectory arc (sine wave 0..pi)
            var fullArc = Path()
            let steps = 48
            for i in 0...steps {
                let t = Double(i) / Double(steps)
                let x = padX + width * CGFloat(t)
                let y = horizonY - arcHeight * CGFloat(sin(t * .pi))
                if i == 0 { fullArc.move(to: CGPoint(x: x, y: y)) }
                else { fullArc.addLine(to: CGPoint(x: x, y: y)) }
            }
            ctx.stroke(fullArc, with: .color(palette.trackBackground), style: StrokeStyle(lineWidth: 2, lineCap: .round))

            // Elapsed golden path + soft area fill
            let clamped = max(0, min(1, progress))
            if clamped > 0.005 {
                var elapsedArc = Path()
                var fillPath = Path()
                let subSteps = max(2, Int(Double(steps) * clamped))
                for i in 0...subSteps {
                    let t = clamped * (Double(i) / Double(subSteps))
                    let x = padX + width * CGFloat(t)
                    let y = horizonY - arcHeight * CGFloat(sin(t * .pi))
                    if i == 0 {
                        elapsedArc.move(to: CGPoint(x: x, y: y))
                        fillPath.move(to: CGPoint(x: x, y: horizonY))
                        fillPath.addLine(to: CGPoint(x: x, y: y))
                    } else {
                        elapsedArc.addLine(to: CGPoint(x: x, y: y))
                        fillPath.addLine(to: CGPoint(x: x, y: y))
                    }
                }
                let endX = padX + width * CGFloat(clamped)
                fillPath.addLine(to: CGPoint(x: endX, y: horizonY))
                fillPath.closeSubpath()

                ctx.fill(fillPath, with: .linearGradient(
                    Gradient(colors: [DaozaiColors.yellow.opacity(0.28), DaozaiColors.orange.opacity(0.03)]),
                    startPoint: CGPoint(x: size.width / 2, y: horizonY - arcHeight),
                    endPoint: CGPoint(x: size.width / 2, y: horizonY)
                ))
                ctx.stroke(elapsedArc, with: .linearGradient(
                    Gradient(colors: [DaozaiColors.yellow, DaozaiColors.orange]),
                    startPoint: CGPoint(x: padX, y: horizonY),
                    endPoint: CGPoint(x: padX + width, y: horizonY)
                ), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }

            // Sunrise & Sunset endpoint dots
            let srPt = CGPoint(x: padX, y: horizonY)
            let ssPt = CGPoint(x: padX + width, y: horizonY)
            ctx.fill(Path(ellipseIn: CGRect(x: srPt.x - 3, y: srPt.y - 3, width: 6, height: 6)), with: .color(DaozaiColors.yellow))
            ctx.fill(Path(ellipseIn: CGRect(x: ssPt.x - 3, y: ssPt.y - 3, width: 6, height: 6)), with: .color(DaozaiColors.orange))

            // Glowing Sun dot at current position
            let sunX = padX + width * CGFloat(clamped)
            let sunY = horizonY - arcHeight * CGFloat(sin(clamped * .pi))
            let glowR: CGFloat = isDaytime ? 15 : 9
            let glowColor = isDaytime ? DaozaiColors.yellow : DaozaiColors.purple
            ctx.fill(
                Path(ellipseIn: CGRect(x: sunX - glowR, y: sunY - glowR, width: glowR * 2, height: glowR * 2)),
                with: .radialGradient(
                    Gradient(colors: [glowColor.opacity(0.55), glowColor.opacity(0.0)]),
                    center: CGPoint(x: sunX, y: sunY),
                    startRadius: 0,
                    endRadius: glowR
                )
            )
            let coreR: CGFloat = isDaytime ? 5.5 : 4
            ctx.fill(
                Path(ellipseIn: CGRect(x: sunX - coreR, y: sunY - coreR, width: coreR * 2, height: coreR * 2)),
                with: .color(isDaytime ? DaozaiColors.yellow : DaozaiColors.purple)
            )
        }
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
