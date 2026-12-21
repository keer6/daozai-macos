import SwiftUI
import AppKit
import UniformTypeIdentifiers
import DaozaiCore

public struct SettingsView: View {
    @ObservedObject var vm: DaozaiViewModel
    @State private var selectedTab: SettingsTab = .appearance
    @State private var cityDraft: String = ""
    @State private var loginItemEnabled: Bool = LoginItemService.isEnabled
    @State private var draggingPage: IslandPage? = nil

    public enum SettingsTab: String, CaseIterable, Identifiable {
        case appearance = "外观与位置"
        case pages = "页面与常驻"
        case daily = "专注与健康"
        case weatherMusic = "天气与歌词"
        case diagnostics = "权限与体检"
        case about = "关于岛仔"

        public var id: String { rawValue }

        public var icon: String {
            switch self {
            case .appearance: return "paintbrush.fill"
            case .pages: return "square.grid.2x2.fill"
            case .daily: return "heart.circle.fill"
            case .weatherMusic: return "cloud.sun.fill"
            case .diagnostics: return "checkmark.shield.fill"
            case .about: return "info.circle.fill"
            }
        }
    }

    public init(vm: DaozaiViewModel) {
        self.vm = vm
        _cityDraft = State(initialValue: vm.settings.weatherCity)
    }

    public var body: some View {
        HStack(spacing: 0) {
            // Left Sidebar
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 34, height: 34)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("岛仔 · Daozai")
                            .font(.system(size: 13, weight: .bold))
                        Text("macOS 原生版")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 12)

                ForEach(SettingsTab.allCases) { tab in
                    Button {
                        selectedTab = tab
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 12.5))
                                .frame(width: 18)
                            Text(tab.rawValue)
                                .font(.system(size: 12.5, weight: selectedTab == tab ? .semibold : .regular))
                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(selectedTab == tab ? Color.accentColor.opacity(0.16) : Color.clear)
                        )
                        .foregroundStyle(selectedTab == tab ? Color.accentColor : .primary)
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Divider()
                    .padding(.horizontal, 6)

                Button {
                    NSApp.terminate(nil)
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "power")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 18)
                        Text("退出岛仔")
                            .font(.system(size: 12.5, weight: .medium))
                        Spacer()
                        Text("⌘Q")
                            .font(.system(size: 10.5, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .foregroundStyle(DaozaiColors.redTop)
                }
                .buttonStyle(.plain)
                .padding(.bottom, 8)
            }
            .padding(.horizontal, 8)
            .frame(width: 164)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            // Right Detail Area
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch selectedTab {
                    case .appearance:
                        appearanceSection
                    case .pages:
                        pagesSection
                    case .daily:
                        dailySection
                    case .weatherMusic:
                        weatherMusicSection
                    case .diagnostics:
                        diagnosticsSection
                    case .about:
                        aboutSection
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 620, height: 460)
    }

    // MARK: - Appearance

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("外观与形态")
                .font(.title3.bold())

            VStack(alignment: .leading, spacing: 8) {
                Text("皮肤")
                    .font(.headline)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(IslandSkin.allCases) { skin in
                        let selected = vm.settings.skin == skin
                        Button {
                            vm.settings.skin = skin
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                skinPreviewSwatch(skin)
                                    .frame(height: 36)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .stroke(selected ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: selected ? 2 : 1)
                                    )
                                Text(skin.displayName)
                                    .font(.system(size: 12, weight: .semibold))
                                Text(skin.subtitle)
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Divider()

            HStack {
                Text("小岛形态")
                Spacer()
                Picker("", selection: $vm.settings.form) {
                    ForEach(IslandForm.allCases) { form in
                        Text(form.displayName).tag(form)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 160)
            }

            HStack {
                Text("显示屏幕")
                Spacer()
                Picker("", selection: $vm.settings.displayName) {
                    Text("跟随主屏幕").tag("")
                    Text("跟随鼠标所在屏幕").tag("__follow_mouse__")
                    ForEach(NSScreen.screens, id: \.localizedName) { screen in
                        Text(screen.localizedName).tag(screen.localizedName)
                    }
                }
                .frame(width: 220)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("岛体大小")
                    Spacer()
                    Text("\(Int(round(vm.settings.scale * 100)))%")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Slider(value: $vm.settings.scale, in: 0.8...1.4, step: 0.05)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("水平位置偏移")
                    Spacer()
                    Text("\(Int(round(vm.settings.horizontalOffset))) pt")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    if abs(vm.settings.horizontalOffset) > 1 {
                        Button("居中") { vm.settings.horizontalOffset = 0 }
                            .controlSize(.mini)
                    }
                }
                Slider(value: $vm.settings.horizontalOffset, in: -400...400, step: 10)
            }

            Toggle("展开卡片固定统一尺寸（464 × 232，切页零跳动）", isOn: $vm.settings.uniformExpandedSize)
            Toggle("极简收起模式（仅显示细小药丸条）", isOn: $vm.settings.minimalMode)
            Toggle("MacBook 刘海收起时保持纯黑融合", isOn: $vm.settings.notchPureBlackWhenCollapsed)
            Toggle("全屏视频 / 游戏时自动隐藏小岛（顶边轻触仍可呼出）", isOn: $vm.settings.autoHideInFullscreen)
            Toggle("鼠标悬停到顶栏小岛时自动展开", isOn: $vm.settings.hoverToExpand)
            if vm.settings.hoverToExpand {
                HStack {
                    Text("悬停防误触延迟")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Picker("", selection: $vm.settings.hoverExpandDelay) {
                        Text("极速 (0.05s)").tag(0.05)
                        Text("灵敏 (0.10s)").tag(0.10)
                        Text("稳重 (0.25s)").tag(0.25)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 260)
                }
            }
            HStack {
                Text("全局呼出快捷键")
                Spacer()
                Picker("", selection: Binding(
                    get: { vm.settings.globalHotkeyEnabled ? vm.settings.globalHotkey : .disabled },
                    set: { opt in
                        vm.settings.globalHotkey = opt
                        vm.settings.globalHotkeyEnabled = (opt != .disabled)
                    }
                )) {
                    ForEach(GlobalHotkeyOption.allCases) { opt in
                        Text(opt.displayName).tag(opt)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 260)
            }
            Text("展开后支持键盘 ← / → 翻页、Esc 收起。")
                .font(.caption)
                .foregroundStyle(.secondary)
            Toggle("在截图和录屏中隐藏岛仔", isOn: $vm.settings.excludeFromCapture)
            Toggle("开机自动启动（SMAppService）", isOn: Binding(
                get: { loginItemEnabled },
                set: { next in
                    if LoginItemService.setEnabled(next) {
                        loginItemEnabled = LoginItemService.isEnabled
                    }
                }
            ))
            Text("自启状态：\(LoginItemService.statusDescription)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func skinPreviewSwatch(_ skin: IslandSkin) -> some View {
        switch skin {
        case .classicBlack:
            Color.black
        case .cream:
            Color(red: 250/255, green: 245/255, blue: 236/255)
        case .frostedLight:
            LinearGradient(colors: [.white.opacity(0.9), Color(white: 0.85)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .frostedDark:
            LinearGradient(colors: [Color(white: 0.16), Color(white: 0.28)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .liquidGlass:
            LinearGradient(colors: [Color.white.opacity(0.45), DaozaiColors.blue.opacity(0.35), Color.black.opacity(0.65)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .floatingCloud:
            LinearGradient(colors: [DaozaiColors.purple.opacity(0.85), DaozaiColors.cyan.opacity(0.65), .black], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    // MARK: - Pages & Resident Bar

    private var pagesSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("页面与常驻栏")
                .font(.title3.bold())

            GroupBox("收起状态常驻与系统 HUD") {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("显示岛仔宠物伙伴", isOn: $vm.settings.showPet)
                    Toggle("24 小时制时钟", isOn: $vm.settings.use24HourClock)
                    Toggle("常驻显示农历日期", isOn: $vm.settings.showResidentLunar)
                    Toggle("常驻显示当前天气", isOn: $vm.settings.showResidentWeather)
                    Toggle("常驻显示 CPU 占用", isOn: $vm.settings.showResidentPerformance)
                    Toggle("常驻显示蓝牙外设电量（收起态）", isOn: $vm.settings.showResidentBluetooth)
                    Toggle("播放音乐时显示岛上单行歌词", isOn: $vm.settings.showIslandLyrics)
                    Divider()
                    Toggle("摄像头 / 麦克风占用指示灯", isOn: $vm.settings.privacyIndicatorsEnabled)
                    Toggle("切换中 / 英文输入法时显示岛上 HUD 轻提示", isOn: $vm.settings.inputSourceHUDEnabled)
                    Toggle("调节屏幕亮度时显示岛上 HUD 进度条", isOn: $vm.settings.brightnessHUDEnabled)
                    Toggle("蓝牙外设 / 耳机连接时弹出灵动提示", isOn: $vm.settings.bluetoothConnectToast)
                    Toggle("蓝牙外设低电量（≤20%）弹窗提醒充电", isOn: $vm.settings.bluetoothLowBatteryAlert)
                }
                .padding(6)
            }

            GroupBox("消息提醒（微信 / QQ / 飞书 / 钉钉 / Telegram / Discord）") {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("读取程序坞（Dock）未读角标并一键切窗", isOn: $vm.settings.dockUnreadEnabled)
                    HStack {
                        Image(systemName: vm.accessibilityTrusted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(vm.accessibilityTrusted ? DaozaiColors.green : DaozaiColors.orange)
                        Text(vm.accessibilityTrusted ? "已获得辅助功能权限，可实时读取 Dock 角标未读数" : "需要授予「辅助功能」权限以读取 Dock 未读角标（不读取聊天正文）")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if !vm.accessibilityTrusted {
                            Button("前往授权") {
                                vm.requestAccessibilityPermission()
                            }
                            .controlSize(.small)
                            Button("系统设置") {
                                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                                    NSWorkspace.shared.open(url)
                                }
                            }
                            .controlSize(.small)
                        }
                    }
                }
                .padding(6)
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("按住行拖动或点击 ↑ / ↓ 调整翻页顺序")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("恢复默认顺序") {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                vm.resetPageOrder()
                            }
                        }
                        .controlSize(.mini)
                    }
                    Divider()

                    let ordered = vm.settings.pageOrder
                    ForEach(Array(ordered.enumerated()), id: \.element.id) { idx, page in
                        let enabled = vm.settings.enabledPages.contains(page)
                        HStack(spacing: 8) {
                            Image(systemName: "line.3.horizontal")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                                .frame(width: 14)

                            Image(systemName: page.symbolName)
                                .foregroundStyle(DaozaiColors.accent(for: page))
                                .frame(width: 18)

                            Text(page.titlePrefix + page.titleAccent)
                                .font(.system(size: 12.5, weight: enabled ? .medium : .regular))
                                .foregroundStyle(enabled ? .primary : .secondary)

                            Spacer()

                            HStack(spacing: 2) {
                                Button {
                                    withAnimation(.easeInOut(duration: 0.16)) {
                                        vm.movePage(page, by: -1)
                                    }
                                } label: {
                                    Image(systemName: "chevron.up")
                                        .font(.system(size: 9.5, weight: .bold))
                                        .frame(width: 20, height: 18)
                                }
                                .buttonStyle(.borderless)
                                .disabled(idx == 0)

                                Button {
                                    withAnimation(.easeInOut(duration: 0.16)) {
                                        vm.movePage(page, by: 1)
                                    }
                                } label: {
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 9.5, weight: .bold))
                                        .frame(width: 20, height: 18)
                                }
                                .buttonStyle(.borderless)
                                .disabled(idx == ordered.count - 1)
                            }

                            Toggle("", isOn: Binding(
                                get: { enabled },
                                set: { on in vm.togglePageEnabled(page, enabled: on) }
                            ))
                            .labelsHidden()
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3.5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(draggingPage == page ? Color.accentColor.opacity(0.14) : Color.clear)
                        )
                        .onDrag {
                            draggingPage = page
                            return NSItemProvider(object: page.rawValue as NSString)
                        }
                        .onDrop(of: [.plainText], delegate: PageReorderDropDelegate(
                            targetPage: page,
                            draggingPage: $draggingPage,
                            vm: vm
                        ))
                    }
                }
                .padding(6)
            } label: {
                Text("启用的功能页面与排序")
            }
        }
    }

    // MARK: - Daily & Health

    private var dailySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("专注、健康与剪贴板")
                .font(.title3.bold())

            GroupBox("番茄专注") {
                VStack(spacing: 8) {
                    Stepper("专注时长：\(vm.settings.focusMinutes) 分钟", value: $vm.settings.focusMinutes, in: 5...90, step: 5)
                    Stepper("休息时长：\(vm.settings.breakMinutes) 分钟", value: $vm.settings.breakMinutes, in: 1...30, step: 1)
                }
                .padding(6)
            }

            GroupBox("饮水与久坐") {
                VStack(spacing: 8) {
                    Stepper("每日饮水目标：\(vm.settings.waterGoalML) ml", value: $vm.settings.waterGoalML, in: 500...5000, step: 250)
                    Stepper("单次喝一口：\(vm.settings.waterCupML) ml", value: $vm.settings.waterCupML, in: 50...600, step: 50)
                    Toggle("开启定时饮水提醒", isOn: $vm.settings.waterReminderEnabled)
                    Stepper("饮水提醒间隔：\(vm.settings.waterReminderMinutes) 分钟", value: $vm.settings.waterReminderMinutes, in: 15...180, step: 15)
                    Divider()
                    Toggle("开启久坐活动提醒", isOn: $vm.settings.standReminderEnabled)
                    Stepper("久坐提醒间隔：\(vm.settings.standReminderMinutes) 分钟", value: $vm.settings.standReminderMinutes, in: 15...120, step: 15)
                }
                .padding(6)
            }

            GroupBox("日程提醒与剪贴板历史") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("日程临近提前提醒")
                        Spacer()
                        Picker("", selection: $vm.settings.upcomingEventAlertMinutes) {
                            Text("关闭").tag(0)
                            Text("提前 5 分钟").tag(5)
                            Text("提前 10 分钟").tag(10)
                            Text("提前 15 分钟").tag(15)
                        }
                        .frame(width: 150)
                    }
                    Divider()
                    Toggle("记录最近 30 条文字与图片剪贴板（自动跳过密码管理器）", isOn: $vm.settings.clipboardEnabled)
                    Text("支持截图缩略图预览与一键复贴；检测到 4–8 位验证码时在小岛顶部弹窗提示。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(6)
            }
        }
    }

    // MARK: - Weather & Lyrics

    private var weatherMusicSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("天气与歌词")
                .font(.title3.bold())

            GroupBox("当地天气（Open-Meteo）") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        TextField("输入城市名（中英文均可，留空则自动定位）", text: $cityDraft)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { applyCity() }
                        Button("添加并切换") { applyCity() }
                        Button("自动定位") {
                            cityDraft = ""
                            vm.selectWeatherCity("")
                        }
                    }
                    if !vm.settings.savedWeatherCities.isEmpty {
                        HStack(spacing: 6) {
                            Text("常用城市：")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            ForEach(vm.settings.savedWeatherCities, id: \.self) { city in
                                HStack(spacing: 3) {
                                    Button(city) {
                                        cityDraft = city
                                        vm.selectWeatherCity(city)
                                    }
                                    .buttonStyle(.plain)
                                    .font(.caption.weight(vm.settings.weatherCity == city ? .bold : .regular))
                                    Button {
                                        vm.removeSavedWeatherCity(city)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 8, weight: .bold))
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(Capsule().fill(vm.settings.weatherCity == city ? Color.accentColor.opacity(0.22) : Color.secondary.opacity(0.12)))
                            }
                        }
                    }
                    if let w = vm.weather {
                        Text("当前已加载：\(w.cityName) · \(w.conditionText) \(Int(round(w.temperature)))°（在岛上点击城市名也可快速切换，点日出/日落卡看太阳弧线）")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(6)
            }

            GroupBox("同步歌词时间偏移") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("偏移量（正值提前显示，负值延后显示）")
                        Spacer()
                        Text(String(format: "%+.1f 秒", vm.settings.lyricsOffsetSeconds))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $vm.settings.lyricsOffsetSeconds, in: -5.0...5.0, step: 0.2)
                    Text("歌词数据优先查询 LRCLIB 与网易云公开接口，匹配成功后自动缓存在本机。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Divider()
                    let hasMC = MediaService.mediaControlBinaryPath() != nil
                    HStack(spacing: 6) {
                        Image(systemName: hasMC ? "checkmark.circle.fill" : "info.circle")
                            .foregroundStyle(hasMC ? DaozaiColors.green : DaozaiColors.blue)
                        Text(hasMC
                             ? "已检测到 media-control：支持浏览器、网易云、QQ 音乐等全局「正在播放」"
                             : "默认原生联动 Apple Music 与 Spotify；如需支持浏览器/网易云/QQ 音乐全局读取，可运行 brew install media-control")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(6)
            }
        }
    }

    // MARK: - Permissions & Environment Health Checklist

    private var diagnosticsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("权限与运行环境体检")
                .font(.title3.bold())
            Text("按需开启以下能力，无需的功能保持关闭即可，不强制任何敏感权限。")
                .font(.caption)
                .foregroundStyle(.secondary)

            checkRow(
                ok: vm.accessibilityTrusted,
                title: "辅助功能（微信 / QQ / 飞书 / 钉钉角标）",
                detail: vm.accessibilityTrusted ? "已授权，可实时读取程序坞未读角标并点击直达" : "未授权：开启后可在小岛提示未读角标（不读聊天正文）"
            ) {
                HStack(spacing: 6) {
                    Button("前往授权") { vm.requestAccessibilityPermission() }
                        .controlSize(.small)
                    Button("系统设置") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .controlSize(.small)
                }
            }

            checkRow(
                ok: vm.calendarAuthorized,
                title: "系统日历（EventKit）",
                detail: vm.calendarAuthorized ? "已连接 macOS 系统日历（iCloud / Google / 飞书等）" : "未授权：仅显示岛仔本机日程"
            ) {
                if !vm.calendarAuthorized {
                    Button("授权日历") { vm.requestCalendarPermission() }
                        .controlSize(.small)
                }
            }

            let hasMediaControl = MediaService.mediaControlBinaryPath() != nil
            checkRow(
                ok: hasMediaControl,
                title: "全局音乐与网易云 / QQ 音乐桥接（media-control）",
                detail: hasMediaControl
                    ? "已检测到 media-control，支持网易云、QQ 音乐及浏览器同步歌词"
                    : "未安装：当前原生支持 Apple Music / Spotify；安装 brew install media-control 可解锁全部播放器"
            ) {
                if !hasMediaControl {
                    Button("复制安装命令") {
                        let pb = NSPasteboard.general
                        pb.clearContents()
                        pb.setString("brew install media-control", forType: .string)
                        vm.showToast(IslandToast(icon: "doc.on.clipboard.fill", title: "已复制命令", detail: "brew install media-control", accentHex: "#3EACF8"))
                    }
                    .controlSize(.small)
                }
            }

            checkRow(
                ok: loginItemEnabled,
                title: "开机自动启动（SMAppService）",
                detail: LoginItemService.statusDescription
            ) {
                Button(loginItemEnabled ? "关闭自启" : "开启自启") {
                    if LoginItemService.setEnabled(!loginItemEnabled) {
                        loginItemEnabled = LoginItemService.isEnabled
                    }
                }
                .controlSize(.small)
            }

            checkRow(
                ok: NativeLiquidGlassView.isAvailableAtRuntime,
                title: "原生 Liquid Glass（macOS 26+ NSGlassEffectView）",
                detail: NativeLiquidGlassView.isAvailableAtRuntime
                    ? "当前系统支持原生液态玻璃折射材质"
                    : "当前 macOS 版本将自动使用 NSVisualEffectView 磨砂毛玻璃"
            ) {
                EmptyView()
            }
        }
    }

    private func checkRow<Action: View>(
        ok: Bool,
        title: String,
        detail: String,
        @ViewBuilder action: () -> Action
    ) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.system(size: 16))
                .foregroundStyle(ok ? DaozaiColors.green : DaozaiColors.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            action()
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
    }

    // MARK: - About & In-App Updates

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("岛仔 · Daozai for macOS")
                .font(.title2.bold())
            Text("版本 v\(UpdateService.currentVersion) · 原生 Swift + SwiftUI + AppKit 复刻版")
                .foregroundStyle(.secondary)

            GroupBox("软件更新（GitHub Releases）") {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("启动时自动检查新版本", isOn: $vm.settings.autoCheckUpdates)

                    HStack(spacing: 10) {
                        Button("检查更新") {
                            vm.checkForUpdates(userInitiated: true)
                        }
                        .disabled(vm.updateStatus == .checking)

                        switch vm.updateStatus {
                        case .idle:
                            Text("当前版本 v\(UpdateService.currentVersion)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        case .checking:
                            ProgressView().controlSize(.small)
                            Text("正在查询 GitHub Releases…")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        case .upToDate(let latest):
                            Label("已是最新版本（\(latest)）", systemImage: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(DaozaiColors.green)
                        case .available(let info):
                            Label("发现新版本 \(info.tagName)", systemImage: "sparkles")
                                .font(.caption.bold())
                                .foregroundStyle(DaozaiColors.green)
                            Spacer()
                            if let dmg = info.dmgDownloadURL, let url = URL(string: dmg) {
                                Button("下载新版 DMG") { NSWorkspace.shared.open(url) }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                            }
                            if let url = URL(string: info.htmlURL) {
                                Button("更新说明") { NSWorkspace.shared.open(url) }
                                    .controlSize(.small)
                            }
                        case .failed(let msg):
                            Text(msg)
                                .font(.caption)
                                .foregroundStyle(DaozaiColors.orange)
                        }
                    }
                }
                .padding(6)
            }

            Text("灵感与设计致敬开源项目 Renly1994/xiaotang-daozai（MIT License）。针对 macOS 重新打造原生透明浮窗、刘海贴合、系统液态玻璃、EventKit 日历、CoreAudio 音量、IOKit 性能（含 Apple Silicon GPU / 温度 / 功耗）与蓝牙电量等体验。")
                .font(.system(size: 12))
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Button("打开数据目录") {
                    NSWorkspace.shared.open(DaozaiStorage.baseDirectory)
                }
                Button("访问 GitHub 仓库") {
                    if let url = URL(string: "https://github.com/\(UpdateService.repoSlug)") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
            .padding(.top, 2)

            Text("数据保存路径：\(DaozaiStorage.baseDirectory.path)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func applyCity() {
        let trimmed = cityDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            vm.selectWeatherCity("")
        } else {
            vm.addAndSelectWeatherCity(trimmed)
        }
    }
}

private struct PageReorderDropDelegate: DropDelegate {
    let targetPage: IslandPage
    @Binding var draggingPage: IslandPage?
    let vm: DaozaiViewModel

    func dropEntered(info: DropInfo) {
        guard let draggingPage, draggingPage != targetPage,
              let targetIdx = vm.settings.pageOrder.firstIndex(of: targetPage)
        else { return }
        withAnimation(.easeInOut(duration: 0.16)) {
            vm.movePage(draggingPage, toIndex: targetIdx)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingPage = nil
        return true
    }
}
