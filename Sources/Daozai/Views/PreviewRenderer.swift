import SwiftUI
import AppKit
import DaozaiCore

/// Renders pixel-accurate 2x Retina showcase graphics directly from Daozai's real SwiftUI views
/// for README documentation (`Daozai --render-previews <outputDir>`).
@MainActor
public enum PreviewRenderer {
    public static func renderAll(to outputDir: URL) {
        try? FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

        let skinsView = SkinsShowcaseBoard()
        savePNG(skinsView, size: CGSize(width: 1240, height: 590), to: outputDir.appendingPathComponent("preview-skins.png"))

        let pagesView = PagesShowcaseBoard()
        savePNG(pagesView, size: CGSize(width: 1120, height: 964), to: outputDir.appendingPathComponent("preview-pages.png"))
    }

    private static func savePNG<V: View>(_ view: V, size: CGSize, to url: URL) {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
        renderer.scale = 2.0
        guard let cgImage = renderer.cgImage else { return }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: url, options: .atomic)
        print("Rendered preview: \(url.path) (\(cgImage.width)x\(cgImage.height))")
    }

    static func makeDemoViewModel(page: IslandPage, skin: IslandSkin, form: IslandForm = .notch) -> DaozaiViewModel {
        let vm = DaozaiViewModel(previewMode: true)
        vm.settings.skin = skin
        vm.settings.form = form
        vm.settings.showPet = true
        vm.settings.showIslandLyrics = true
        vm.settings.showResidentWeather = true
        vm.hasHardwareNotch = false
        vm.isExpanded = true
        vm.currentPage = page
        vm.clockText = "09:41"
        vm.dateHeaderText = "12月19日 周六"
        vm.batteryPercent = 86
        vm.isCharging = false
        vm.animationTime = 4.2
        vm.cloudTint = Color(red: 130/255, green: 112/255, blue: 248/255)
        vm.unreadBadges = [MessengerUnreadBadge(kind: .wechat, label: "3")]

        vm.audioOutputDevices = [
            AudioOutputDevice(id: 1, name: "AirPods Pro", isDefault: true, transportKind: .bluetooth),
            AudioOutputDevice(id: 2, name: "MacBook Pro 扬声器", isDefault: false, transportKind: .builtIn)
        ]

        // Music + synced lyrics
        vm.nowPlaying = NowPlayingTrack(
            title: "借来的体温",
            artist: "树离suliii_",
            album: "那时雨",
            sourceApp: "com.netease.163music",
            isPlaying: true,
            position: 22.0,
            duration: 169.6,
            sampledAt: Date()
        )
        vm.lyrics = ParsedLyrics(lines: [
            LyricLine(time: 10.5, text: "夜风吹过窗台把心跳放轻"),
            LyricLine(time: 14.6, text: "计算好的对白排得太整齐"),
            LyricLine(time: 18.0, text: "雨滴打不湿那悬空的静谧"),
            LyricLine(time: 21.5, text: "掌心贴着一阵失真的凉意"),
            LyricLine(time: 24.8, text: "完美安慰不过是逢场作戏"),
            LyricLine(time: 29.0, text: "不如就此转身留一点余地")
        ], isSynced: true)

        vm.weatherLoading = false
        vm.weatherError = nil
        // Weather
        vm.weather = WeatherSnapshot(
            cityName: "杭州",
            temperature: 16,
            apparentTemperature: 15,
            humidity: 58,
            windSpeedKmh: 9,
            wmoCode: 1,
            isDay: true,
            sunriseText: "06:51",
            sunsetText: "17:03",
            daily: [
                WeatherDayForecast(label: "今天", dateText: "12/19", high: 18, low: 8, wmoCode: 1, rainProbability: 10),
                WeatherDayForecast(label: "明天", dateText: "12/20", high: 20, low: 9, wmoCode: 0, rainProbability: 0),
                WeatherDayForecast(label: "周一", dateText: "12/21", high: 19, low: 10, wmoCode: 2, rainProbability: 20),
                WeatherDayForecast(label: "周二", dateText: "12/22", high: 15, low: 7, wmoCode: 61, rainProbability: 70),
                WeatherDayForecast(label: "周三", dateText: "12/23", high: 14, low: 5, wmoCode: 3, rainProbability: 15),
                WeatherDayForecast(label: "周四", dateText: "12/24", high: 17, low: 6, wmoCode: 0, rainProbability: 5),
                WeatherDayForecast(label: "周五", dateText: "12/25", high: 19, low: 8, wmoCode: 1, rainProbability: 10)
            ],
            hourly: [
                WeatherHourForecast(timeISO: "2026-12-19T12:00", hour: 12, timeLabel: "12:00", temperature: 16, wmoCode: 1, isDay: true, rainProbability: 10),
                WeatherHourForecast(timeISO: "2026-12-19T13:00", hour: 13, timeLabel: "13:00", temperature: 17, wmoCode: 0, isDay: true, rainProbability: 5),
                WeatherHourForecast(timeISO: "2026-12-19T14:00", hour: 14, timeLabel: "14:00", temperature: 18, wmoCode: 1, isDay: true, rainProbability: 10),
                WeatherHourForecast(timeISO: "2026-12-19T15:00", hour: 15, timeLabel: "15:00", temperature: 17, wmoCode: 2, isDay: true, rainProbability: 15),
                WeatherHourForecast(timeISO: "2026-12-19T16:00", hour: 16, timeLabel: "16:00", temperature: 15, wmoCode: 2, isDay: true, rainProbability: 20),
                WeatherHourForecast(timeISO: "2026-12-19T17:00", hour: 17, timeLabel: "17:00", temperature: 13, wmoCode: 1, isDay: true, rainProbability: 15),
                WeatherHourForecast(timeISO: "2026-12-19T18:00", hour: 18, timeLabel: "18:00", temperature: 11, wmoCode: 0, isDay: false, rainProbability: 10),
                WeatherHourForecast(timeISO: "2026-12-19T19:00", hour: 19, timeLabel: "19:00", temperature: 10, wmoCode: 0, isDay: false, rainProbability: 5)
            ]
        )

        // Apple Silicon Performance
        var perf = PerformanceSnapshot()
        perf.cpuUsage = 28
        perf.cpuCores = 14
        perf.perCoreUsage = [42, 38, 25, 31, 48, 22, 19, 36, 28, 16, 14, 24, 18, 12]
        perf.gpuName = "Apple M6"
        perf.gpuUsage = 34
        perf.gpuMemoryGB = 1.6
        perf.memoryUsedGB = 14.8
        perf.memoryTotalGB = 24.0
        perf.memoryPercent = 62
        perf.diskReadMBs = 42.6
        perf.diskWriteMBs = 12.4
        perf.netDownKBs = 1860
        perf.netUpKBs = 340
        perf.socTempCelsius = 41.2
        perf.systemPowerWatts = 14.5
        perf.batteryPercent = 86
        vm.performance = perf
        vm.cpuHistory = [18, 22, 26, 31, 24, 20, 29, 35, 32, 26, 22, 28, 34, 30, 27, 28]
        vm.gpuHistory = [12, 16, 22, 28, 36, 31, 25, 29, 38, 42, 35, 30, 33, 37, 32, 34]
        vm.memHistory = [58, 59, 60, 61, 60, 61, 62, 62, 61, 62, 63, 62, 61, 62, 62, 62]
        vm.diskHistory = [8, 14, 26, 44, 32, 18, 12, 22, 38, 52, 41, 29, 19, 34, 48, 55]
        vm.netDownHistory = [220, 480, 960, 1420, 1890, 1620, 1180, 920, 1340, 2100, 1950, 1640, 1480, 1720, 1910, 1860]

        // Calendar events
        let now = Date()
        let cal = Calendar.current
        let t1 = cal.date(bySettingHour: 10, minute: 30, second: 0, of: now) ?? now
        let t2 = cal.date(bySettingHour: 14, minute: 0, second: 0, of: now) ?? now
        let t3 = cal.date(bySettingHour: 16, minute: 30, second: 0, of: now) ?? now
        vm.calendarAuthorized = true
        vm.calendarEvents = [
            CalendarEventItem(
                title: "v0.7.0 交互与 OCR 评审",
                startDate: t1,
                endDate: t1.addingTimeInterval(3600),
                calendarName: "工作",
                colorHex: "#3EACF8",
                meetingURL: "https://meeting.tencent.com/dm/demo123",
                meetingProvider: "腾讯会议"
            ),
            CalendarEventItem(title: "Apple Silicon 功耗采样联调", startDate: t2, endDate: t2.addingTimeInterval(2700), calendarName: "开发", colorHex: "#A288FF"),
            CalendarEventItem(title: "下午茶 & 散步休息", startDate: t3, endDate: t3.addingTimeInterval(1800), calendarName: "生活", colorHex: "#30D158")
        ]
        vm.todos = [
            TodoItem(title: "检查 GitHub Actions 发版产物", repeatRule: .none),
            TodoItem(title: "每小时喝一口水", repeatRule: .daily)
        ]

        // Pet singing state for showcase
        vm.petEngine.step(baseState: .music, time: 4.2, dt: 0.04, targetGaze: (0, 0), visible: true)
        return vm
    }
}

private struct SkinsShowcaseBoard: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 242/255, green: 244/255, blue: 252/255),
                    Color(red: 232/255, green: 236/255, blue: 249/255)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .lastTextBaseline) {
                    Text("岛仔 · Daozai for macOS")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Color(red: 24/255, green: 24/255, blue: 32/255))
                    Text("八款原生与动态皮肤 × 刘海 / 胶囊形态")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Color(red: 100/255, green: 102/255, blue: 120/255))
                    Spacer()
                    Text("Swift + SwiftUI + AppKit")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(red: 95/255, green: 92/255, blue: 224/255))
                }

                LazyVGrid(columns: [
                    GridItem(.flexible(), spacing: 14),
                    GridItem(.flexible(), spacing: 14),
                    GridItem(.flexible(), spacing: 14),
                    GridItem(.flexible(), spacing: 14)
                ], spacing: 14) {
                    ForEach(IslandSkin.allCases) { skin in
                        skinCard(skin)
                    }
                }
            }
            .padding(28)
        }
    }

    private func skinCard(_ skin: IslandSkin) -> some View {
        let form: IslandForm = (skin == .liquidGlass || skin == .floatingCloud) ? .capsule : .notch
        let vm = PreviewRenderer.makeDemoViewModel(page: .focus, skin: skin, form: form)
        let palette = SkinPalette(skin: skin)

        return VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .top) {
                // Wallpaper strip so frosted / glass / cloud skins pop naturally
                LinearGradient(
                    colors: [
                        Color(red: 251/255, green: 189/255, blue: 167/255),
                        Color(red: 190/255, green: 158/255, blue: 236/255),
                        Color(red: 118/255, green: 156/255, blue: 238/255)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .overlay(
                    HStack(spacing: 42) {
                        ForEach(0..<6, id: \.self) { _ in
                            Rectangle().fill(Color.black.opacity(0.10)).frame(width: 4)
                        }
                    }
                )

                // Render scaled authentic expanded focus card (explicit post-scale layout frame so LazyVGrid never overflows)
                ZStack {
                    staticSkinSurface(skin: skin, form: form)
                    VStack(spacing: 0) {
                        HStack {
                            HStack(spacing: 1) {
                                Text("番茄").font(.system(size: 13, weight: .bold)).foregroundStyle(palette.primaryText)
                                Text("专注").font(.system(size: 13, weight: .bold)).foregroundStyle(DaozaiColors.redTop)
                            }
                            Spacer()
                            Text("12月19日  09:41")
                                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                                .foregroundStyle(palette.secondaryText)
                            Spacer()
                            Image(systemName: "gearshape").font(.system(size: 11)).foregroundStyle(palette.secondaryText)
                        }
                        .padding(.horizontal, form == .notch ? 26 : 16)
                        .padding(.top, 9)
                        .padding(.bottom, 4)

                        FocusPageView(vm: vm, palette: palette)
                            .padding(.horizontal, form == .notch ? 18 : 8)
                            .padding(.bottom, 10)
                    }
                }
                .frame(width: 444, height: 156)
                .scaleEffect(0.60, anchor: .top)
                .frame(width: 266, height: 96, alignment: .top)
                .padding(.top, form == .capsule ? 12 : 0)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 138)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.black.opacity(0.08), lineWidth: 1))

            HStack {
                Text(skin.displayName)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color(red: 28/255, green: 28/255, blue: 36/255))
                Text(form.displayName)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color(red: 95/255, green: 92/255, blue: 224/255))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color(red: 95/255, green: 92/255, blue: 224/255).opacity(0.12)))
                Spacer()
            }
            Text(skin.subtitle)
                .font(.system(size: 11.5))
                .foregroundStyle(Color(red: 110/255, green: 112/255, blue: 128/255))
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private func staticSkinSurface(skin: IslandSkin, form: IslandForm) -> some View {
        let shape = AnyIslandShape(form: form, isExpanded: true, isMinimal: false)
        let palette = SkinPalette(skin: skin)
        ZStack {
            switch skin {
            case .classicBlack:
                Color.black
            case .cream:
                LinearGradient(colors: [Color(red: 252/255, green: 248/255, blue: 241/255), Color(red: 246/255, green: 240/255, blue: 229/255)], startPoint: .top, endPoint: .bottom)
            case .frostedLight:
                LinearGradient(colors: [Color.white.opacity(0.82), Color.white.opacity(0.64)], startPoint: .top, endPoint: .bottom)
            case .frostedDark:
                LinearGradient(colors: [Color.black.opacity(0.72), Color(red: 24/255, green: 24/255, blue: 32/255).opacity(0.62)], startPoint: .top, endPoint: .bottom)
            case .liquidGlass:
                ZStack {
                    LinearGradient(colors: [Color.white.opacity(0.32), Color.black.opacity(0.46)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    RadialGradient(colors: [Color.white.opacity(0.28), Color.clear], center: .topLeading, startRadius: 5, endRadius: 210)
                }
            case .floatingCloud:
                ZStack {
                    Color.black.opacity(0.64)
                    RadialGradient(colors: [Color(red: 146/255, green: 118/255, blue: 252/255).opacity(0.55), Color.clear], center: UnitPoint(x: 0.3, y: 0.4), startRadius: 10, endRadius: 220)
                    RadialGradient(colors: [DaozaiColors.cyan.opacity(0.30), Color.clear], center: .topTrailing, startRadius: 10, endRadius: 180)
                }
            case .snowfall:
                ZStack {
                    LinearGradient(
                        colors: [Color(red: 12/255, green: 20/255, blue: 38/255), Color(red: 20/255, green: 34/255, blue: 58/255)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    Canvas { ctx, size in
                        let alphaX = 0.7548776662466927
                        let alphaY = 0.5698402909980532
                        for i in 1...34 {
                            let x = CGFloat((Double(i) * alphaX).truncatingRemainder(dividingBy: 1.0)) * size.width
                            let y = CGFloat((Double(i) * alphaY).truncatingRemainder(dividingBy: 1.0)) * size.height
                            let r = CGFloat(1.1 + Double(i % 3) * 0.85)
                            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.24 + Double(i % 3) * 0.18)))
                        }
                    }
                }
            case .gentleRain:
                ZStack {
                    LinearGradient(
                        colors: [Color(red: 11/255, green: 24/255, blue: 31/255), Color(red: 18/255, green: 38/255, blue: 46/255)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    Canvas { ctx, size in
                        for i in 0..<30 {
                            let x = CGFloat((Double(i) * 0.7548776662).truncatingRemainder(dividingBy: 1.0)) * size.width
                            let y = CGFloat((Double(i) * 0.5698402909).truncatingRemainder(dividingBy: 1.0)) * size.height
                            let len = CGFloat(9 + (i % 3) * 5)
                            var p = Path()
                            p.move(to: CGPoint(x: x, y: y))
                            p.addLine(to: CGPoint(x: x - len * 0.18, y: y + len))
                            ctx.stroke(p, with: .color(Color(red: 168/255, green: 230/255, blue: 244/255).opacity(0.22 + Double(i % 3) * 0.12)), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))
                        }
                    }
                }
            }
        }
        .clipShape(shape)
        .overlay(shape.stroke(palette.strokeBorder, lineWidth: 1.2))
        .shadow(color: .black.opacity(0.26), radius: 14, x: 0, y: 8)
    }
}

private struct PagesShowcaseBoard: View {
    private static let decemberPreviewDays: [Int] = [
        30, 1, 2, 3, 4, 5, 6,
        7, 8, 9, 10, 11, 12, 13,
        14, 15, 16, 17, 18, 19, 20,
        21, 22, 23, 24, 25, 26, 27,
        28, 29, 30, 31, 1, 2, 3
    ]

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 18/255, green: 19/255, blue: 28/255),
                    Color(red: 28/255, green: 30/255, blue: 46/255)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .lastTextBaseline) {
                    Text("十二大原生效率模块 · 统一等高卡片 × AI 额度 × IMAP 邮箱 × Apple Silicon")
                        .font(.system(size: 19.5, weight: .bold))
                        .foregroundStyle(.white)
                    Spacer()
                    Text("v0.7.0")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(DaozaiColors.cyan)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(DaozaiColors.cyan.opacity(0.16)))
                }

                // Row 1..3: All 6 hero cards rendered at the exact same unified height (240pt)
                HStack(alignment: .top, spacing: 20) {
                    pageTile(title: "音乐控制 · 歌词偏移 · 音频输出切换", page: .music, height: 240)
                    pageTile(title: "Apple Silicon 性能（点击 CPU / 内存看 Top 5 进程）", page: .performance, height: 240)
                }

                HStack(alignment: .top, spacing: 20) {
                    pageTile(title: "当地天气 · 太阳弧线 · 和风天气双源", page: .weather, height: 240)
                    pageTile(title: "时光之岛（12 小时天气 × 日程 × 待办融合轴）", page: .timeIsland, height: 240)
                }

                HStack(alignment: .top, spacing: 20) {
                    aiQuotaPreviewTile(height: 240)
                    mailPreviewTile(height: 240)
                }
            }
            .padding(28)
        }
    }

    private func pageTile(title: String, page: IslandPage, height: CGFloat) -> some View {
        let vm = PreviewRenderer.makeDemoViewModel(page: page, skin: .classicBlack, form: .notch)
        let palette = SkinPalette(skin: .classicBlack)
        let shape = AnyIslandShape(form: .notch, isExpanded: true, isMinimal: false)

        return VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.86))

            ZStack {
                Color.black
                    .clipShape(shape)
                    .overlay(shape.stroke(Color.white.opacity(0.10), lineWidth: 1))
                    .shadow(color: .black.opacity(0.5), radius: 16, x: 0, y: 8)

                VStack(spacing: 0) {
                    HStack {
                        HStack(spacing: 1) {
                            Text(page.titlePrefix).font(.system(size: 13.5, weight: .bold)).foregroundStyle(.white)
                            Text(page.titleAccent).font(.system(size: 13.5, weight: .bold)).foregroundStyle(DaozaiColors.accent(for: page))
                        }
                        Spacer()
                        Text("12月19日 周六  09:41")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(palette.secondaryText)
                        Spacer()
                        Image(systemName: "gearshape").font(.system(size: 11.5)).foregroundStyle(palette.secondaryText)
                    }
                    .padding(.horizontal, 26)
                    .padding(.top, 10)
                    .padding(.bottom, 6)

                    Group {
                        switch page {
                        case .music: MusicPageView(vm: vm, palette: palette)
                        case .performance: PerformancePageView(vm: vm, palette: palette)
                        case .weather: WeatherPageView(vm: vm, palette: palette)
                        case .timeIsland: TimeIslandPageView(vm: vm, palette: palette)
                        case .calendar: CalendarPageView(vm: vm, palette: palette)
                        default: EmptyView()
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                }
            }
            .frame(width: 520, height: height)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Static non-scrolling AI Quota preview so ImageRenderer displays gauges & switcher crisply.
    private func aiQuotaPreviewTile(height: CGFloat) -> some View {
        let palette = SkinPalette(skin: .classicBlack)
        let shape = AnyIslandShape(form: .notch, isExpanded: true, isMinimal: false)

        return VStack(alignment: .leading, spacing: 8) {
            Text("AI 额度监控（DeepSeek / GLM / MiniMax / 中转站 / 本机 CLI）")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.86))

            ZStack {
                Color.black
                    .clipShape(shape)
                    .overlay(shape.stroke(Color.white.opacity(0.10), lineWidth: 1))
                    .shadow(color: .black.opacity(0.5), radius: 16, x: 0, y: 8)

                VStack(spacing: 8) {
                    HStack {
                        HStack(spacing: 1) {
                            Text("AI").font(.system(size: 13.5, weight: .bold)).foregroundStyle(.white)
                            Text("额度").font(.system(size: 13.5, weight: .bold)).foregroundStyle(DaozaiColors.purple)
                        }
                        Spacer()
                        Text("12月25日 周五  10:30")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(palette.secondaryText)
                        Spacer()
                        Image(systemName: "gearshape").font(.system(size: 11.5)).foregroundStyle(palette.secondaryText)
                    }
                    .padding(.horizontal, 26)
                    .padding(.top, 10)

                    VStack(spacing: 8) {
                        HStack(spacing: 6) {
                            previewAccountChip("GLM Coding", icon: "sparkles", selected: true, pinned: true, color: DaozaiColors.purple)
                            previewAccountChip("DeepSeek", icon: "creditcard.fill", selected: false, pinned: false, color: DaozaiColors.blue)
                            previewAccountChip("Codex CLI", icon: "terminal.fill", selected: false, pinned: false, color: DaozaiColors.mint)
                            Spacer()
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.secondaryText)
                                .frame(width: 22, height: 22)
                                .background(Circle().fill(palette.buttonBackground))
                        }

                        HStack(spacing: 10) {
                            VStack(spacing: 6) {
                                ZStack {
                                    Circle().stroke(palette.trackBackground, lineWidth: 5)
                                    Circle()
                                        .trim(from: 0, to: 0.78)
                                        .stroke(DaozaiColors.purple, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                                        .rotationEffect(.degrees(-90))
                                    VStack(spacing: 0) {
                                        Text("78%")
                                            .font(.system(size: 16, weight: .bold, design: .rounded))
                                            .foregroundStyle(.white)
                                        Text("剩余")
                                            .font(.system(size: 8.5))
                                            .foregroundStyle(palette.secondaryText)
                                    }
                                }
                                .frame(width: 64, height: 64)
                                Text("5 小时窗口")
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundStyle(palette.secondaryText)
                            }
                            .frame(width: 118, height: 112)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))

                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("智谱 GLM Coding Plan")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(.white)
                                    Spacer()
                                    Text("2h 14m 重置")
                                        .font(.system(size: 9.5, design: .rounded))
                                        .foregroundStyle(DaozaiColors.cyan)
                                }

                                previewQuotaBar(label: "Token 窗口", valueText: "剩余 78%", progress: 0.78, color: DaozaiColors.purple, palette: palette)
                                previewQuotaBar(label: "工具调用配额", valueText: "1,840 / 2,000", progress: 0.92, color: DaozaiColors.mint, palette: palette)
                                previewQuotaBar(label: "DeepSeek 余额", valueText: "¥ 64.20", progress: 0.64, color: DaozaiColors.blue, palette: palette)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, minHeight: 112, maxHeight: 112, alignment: .topLeading)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.bottom, 12)
                }
            }
            .frame(width: 520, height: height)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func previewAccountChip(_ label: String, icon: String, selected: Bool, pinned: Bool, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(selected ? .white : color)
            Text(label)
                .font(.system(size: 10, weight: selected ? .semibold : .medium))
                .foregroundStyle(selected ? .white : Color.white.opacity(0.8))
            if pinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 7.5))
                    .foregroundStyle(Color.white.opacity(0.9))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(Capsule().fill(selected ? DaozaiColors.purple.opacity(0.9) : Color.white.opacity(0.10)))
    }

    private func previewQuotaBar(label: String, valueText: String, progress: CGFloat, color: Color, palette: SkinPalette) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(label).font(.system(size: 9.5)).foregroundStyle(palette.secondaryText)
                Spacer()
                Text(valueText).font(.system(size: 9.5, weight: .semibold, design: .rounded)).foregroundStyle(.white)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.trackBackground)
                    Capsule().fill(color).frame(width: max(4, geo.size.width * progress))
                }
            }
            .frame(height: 4.5)
        }
    }

    /// Static non-scrolling IMAP Mail & OTP preview for crisp ImageRenderer output.
    private func mailPreviewTile(height: CGFloat) -> some View {
        let palette = SkinPalette(skin: .classicBlack)
        let shape = AnyIslandShape(form: .notch, isExpanded: true, isMinimal: false)

        return VStack(alignment: .leading, spacing: 8) {
            Text("IMAP 邮箱 & 多语言验证码秒复制（原生 Network TLS）")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.86))

            ZStack {
                Color.black
                    .clipShape(shape)
                    .overlay(shape.stroke(Color.white.opacity(0.10), lineWidth: 1))
                    .shadow(color: .black.opacity(0.5), radius: 16, x: 0, y: 8)

                VStack(spacing: 8) {
                    HStack {
                        HStack(spacing: 1) {
                            Text("邮件").font(.system(size: 13.5, weight: .bold)).foregroundStyle(.white)
                            Text("收件").font(.system(size: 13.5, weight: .bold)).foregroundStyle(DaozaiColors.blue)
                        }
                        Spacer()
                        Text("12月25日 周五  10:30")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(palette.secondaryText)
                        Spacer()
                        Image(systemName: "gearshape").font(.system(size: 11.5)).foregroundStyle(palette.secondaryText)
                    }
                    .padding(.horizontal, 26)
                    .padding(.top, 10)

                    VStack(spacing: 6) {
                        HStack(spacing: 6) {
                            HStack(spacing: 5) {
                                Image(systemName: "magnifyingglass").font(.system(size: 9.5)).foregroundStyle(palette.dimText)
                                Text("搜索发件人、主题或验证码…").font(.system(size: 10)).foregroundStyle(palette.dimText)
                                Spacer()
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(palette.cardBackground))

                            Text("仅验证码")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(DaozaiColors.green.opacity(0.85)))
                        }

                        previewMailRow(
                            sender: "GitHub",
                            subject: "[GitHub] Sudo verification code",
                            time: "刚刚",
                            code: "482916",
                            unread: true,
                            palette: palette
                        )
                        previewMailRow(
                            sender: "Apple",
                            subject: "您的 Apple 账户登录验证码",
                            time: "3分钟前",
                            code: "903417",
                            unread: true,
                            palette: palette
                        )
                        previewMailRow(
                            sender: "iCloud 日历",
                            subject: "邀请：v0.7.0 发布复盘与多端验收",
                            time: "09:40",
                            code: nil,
                            unread: false,
                            palette: palette
                        )
                    }
                    .padding(.horizontal, 22)
                    .padding(.bottom, 12)
                }
            }
            .frame(width: 520, height: height)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func previewMailRow(sender: String, subject: String, time: String, code: String?, unread: Bool, palette: SkinPalette) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(unread ? DaozaiColors.blue : Color.clear)
                .frame(width: 6, height: 6)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(sender)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(time)
                        .font(.system(size: 9, design: .rounded))
                        .foregroundStyle(palette.dimText)
                }
                Text(subject)
                    .font(.system(size: 10))
                    .foregroundStyle(palette.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if let code {
                HStack(spacing: 4) {
                    Text(code)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                    Image(systemName: "doc.on.doc.fill")
                        .font(.system(size: 8.5))
                        .foregroundStyle(Color.white.opacity(0.85))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(DaozaiColors.green.opacity(0.88)))
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.cardBackground))
    }

    /// Static non-scrolling Calendar preview so SwiftUI ImageRenderer renders the event timeline rows crisply.
    private func calendarPreviewTile(height: CGFloat) -> some View {
        let vm = PreviewRenderer.makeDemoViewModel(page: .calendar, skin: .classicBlack, form: .notch)
        let palette = SkinPalette(skin: .classicBlack)
        let shape = AnyIslandShape(form: .notch, isExpanded: true, isMinimal: false)

        return VStack(alignment: .leading, spacing: 8) {
            Text("EventKit 日程 & 农历月历")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.86))

            ZStack {
                Color.black
                    .clipShape(shape)
                    .overlay(shape.stroke(Color.white.opacity(0.10), lineWidth: 1))
                    .shadow(color: .black.opacity(0.5), radius: 16, x: 0, y: 8)

                VStack(spacing: 0) {
                    HStack {
                        HStack(spacing: 1) {
                            Text("今日").font(.system(size: 13.5, weight: .bold)).foregroundStyle(.white)
                            Text("日程").font(.system(size: 13.5, weight: .bold)).foregroundStyle(DaozaiColors.blue)
                        }
                        Spacer()
                        Text("12月19日 周六  09:41")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(palette.secondaryText)
                        Spacer()
                        Image(systemName: "gearshape").font(.system(size: 11.5)).foregroundStyle(palette.secondaryText)
                    }
                    .padding(.horizontal, 26)
                    .padding(.top, 10)
                    .padding(.bottom, 6)

                    HStack(alignment: .top, spacing: 14) {
                        // Clean month calendar grid with Lunar label
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("2026年12月")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                Spacer()
                                Text("冬月十一")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(DaozaiColors.blue)
                            }
                            HStack(spacing: 0) {
                                ForEach(["一", "二", "三", "四", "五", "六", "日"], id: \.self) { wd in
                                    Text(wd)
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundStyle(palette.dimText)
                                        .frame(maxWidth: .infinity)
                                }
                            }
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 7), spacing: 5) {
                                ForEach(0..<Self.decemberPreviewDays.count, id: \.self) { idx in
                                    let d = Self.decemberPreviewDays[idx]
                                    let inMonth = idx >= 1 && idx <= 31
                                    let isToday = idx == 19
                                    Text("\(d)")
                                        .font(.system(size: 10, weight: isToday ? .bold : .regular, design: .rounded))
                                        .foregroundStyle(isToday ? .white : (inMonth ? .white : palette.dimText.opacity(0.45)))
                                        .frame(width: 19, height: 18)
                                        .background(Circle().fill(isToday ? DaozaiColors.blue : Color.clear))
                                }
                            }
                        }
                        .frame(width: 170)

                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                Text("今天 · 12月19日")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                Spacer()
                                Text("+ 新增")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2.5)
                                    .background(Capsule().fill(DaozaiColors.blue))
                            }
                            ForEach(vm.calendarEvents) { ev in
                                HStack(spacing: 8) {
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(DaozaiColors.fromHex(ev.colorHex))
                                        .frame(width: 3, height: 28)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(ev.title)
                                            .font(.system(size: 11.5, weight: .medium))
                                            .foregroundStyle(.white)
                                        Text(ev.calendarName)
                                            .font(.system(size: 9.5))
                                            .foregroundStyle(palette.secondaryText)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.cardBackground))
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                    .padding(.horizontal, 22)
                    .padding(.bottom, 12)
                }
            }
            .frame(width: 520, height: height)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
