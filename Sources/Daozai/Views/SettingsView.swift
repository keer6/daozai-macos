import SwiftUI
import AppKit
import UniformTypeIdentifiers
import DaozaiCore

public struct SettingsView: View {
    @ObservedObject var vm: DaozaiViewModel
    @State private var selectedTab: SettingsTab = .appearance
    @State private var searchQuery: String = ""
    @State private var highlightedSearchItem: SettingsSearchItem? = nil
    @State private var cityDraft: String = ""
    @State private var loginItemEnabled: Bool = LoginItemService.isEnabled
    @State private var draggingPage: IslandPage? = nil
    @State private var candidateApps: [WindowOcclusionService.RunningAppCandidate] = []

    // QWeather drafts
    @State private var qweatherHostDraft: String = ""
    @State private var qweatherKeyDraft: String = ""
    @State private var qweatherStatusText: String? = nil
    @State private var qweatherStatusIsError: Bool = false
    @State private var qweatherTesting: Bool = false
    @State private var qweatherUsage: Int = WeatherService.qweatherMonthlyUsage()

    // ICS subscription drafts & backup status
    @State private var icsNameDraft: String = ""
    @State private var icsURLDraft: String = ""
    @State private var icsStatusText: String? = nil
    @State private var backupStatusText: String? = nil

    public enum SettingsTab: String, CaseIterable, Identifiable {
        case appearance = "停靠与外观"
        case pages = "页面与常驻"
        case aiQuota = "AI 额度"
        case mail = "邮箱与验证码"
        case daily = "专注与健康"
        case weatherMusic = "天气与歌词"
        case diagnostics = "权限与体检"
        case about = "关于岛仔"

        public var id: String { rawValue }

        public func localizedTitle(english: Bool) -> String {
            guard english else { return rawValue }
            switch self {
            case .appearance: return "Appearance"
            case .pages: return "Modules & Bar"
            case .aiQuota: return "AI Quota"
            case .mail: return "Mail & OTP"
            case .daily: return "Focus & Calendar"
            case .weatherMusic: return "Weather & Lyrics"
            case .diagnostics: return "Permissions"
            case .about: return "About & Updates"
            }
        }

        public var icon: String {
            switch self {
            case .appearance: return "paintbrush.fill"
            case .pages: return "square.grid.2x2.fill"
            case .aiQuota: return "sparkles"
            case .mail: return "envelope.fill"
            case .daily: return "heart.circle.fill"
            case .weatherMusic: return "cloud.sun.fill"
            case .diagnostics: return "checkmark.shield.fill"
            case .about: return "info.circle.fill"
            }
        }

        public static func fromSearchTabID(_ tabID: String) -> SettingsTab {
            switch tabID {
            case "appearance": return .appearance
            case "pages": return .pages
            case "aiQuota": return .aiQuota
            case "mail": return .mail
            case "daily": return .daily
            case "weatherMusic": return .weatherMusic
            case "diagnostics": return .diagnostics
            case "about": return .about
            default: return .appearance
            }
        }
    }

    public init(vm: DaozaiViewModel, initialTab: SettingsTab = .appearance) {
        self.vm = vm
        _selectedTab = State(initialValue: initialTab)
        _cityDraft = State(initialValue: vm.settings.weatherCity)
        _qweatherHostDraft = State(initialValue: vm.settings.qweatherHost)
    }

    public var body: some View {
        HStack(spacing: 0) {
            // Left Sidebar (searchable & scrollable for compact window sizes)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 32, height: 32)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("岛仔 · Daozai")
                            .font(.system(size: 13, weight: .bold))
                        Text("v\(UpdateService.currentVersion) · macOS")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 10)
                .padding(.bottom, 2)

                // Settings live search field
                HStack(spacing: 5) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    TextField(vm.t("搜索设置项…", "Search settings…"), text: $searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11.5))
                    if !searchQuery.isEmpty {
                        Button {
                            searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
                .padding(.horizontal, 4)

                let searchResults = SettingsSearchIndex.search(searchQuery)
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 3) {
                        if !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            if searchResults.isEmpty {
                                Text(vm.t("未找到匹配的设置项", "No matching settings"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .padding(10)
                            } else {
                                ForEach(searchResults) { item in
                                    Button {
                                        selectedTab = SettingsTab.fromSearchTabID(item.tabID)
                                        highlightedSearchItem = item
                                        searchQuery = ""
                                    } label: {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.title)
                                                .font(.system(size: 11.5, weight: .semibold))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            Text(item.subtitle)
                                                .font(.system(size: 9.5))
                                                .foregroundStyle(.secondary)
                                                .lineLimit(2)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 6)
                                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        } else {
                            ForEach(SettingsTab.allCases) { tab in
                                Button {
                                    selectedTab = tab
                                    highlightedSearchItem = nil
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: tab.icon)
                                            .font(.system(size: 12.5))
                                            .frame(width: 18)
                                        Text(tab.localizedTitle(english: vm.isEnglish))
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
                        }
                    }
                    .padding(.vertical, 2)
                }

                Divider()
                    .padding(.horizontal, 6)

                Button {
                    NSApp.terminate(nil)
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "power")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 18)
                        Text(vm.t("退出岛仔", "Quit Daozai"))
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
            .frame(width: 176)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            // Right Detail Area
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let hit = highlightedSearchItem {
                        HStack(spacing: 8) {
                            Image(systemName: "sparkle.magnifyingglass")
                                .foregroundStyle(Color.accentColor)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("已定位：\(hit.title)")
                                    .font(.system(size: 12, weight: .semibold))
                                Text(hit.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                highlightedSearchItem = nil
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.accentColor.opacity(0.12))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color.accentColor.opacity(0.35), lineWidth: 1))
                        )
                    }

                    switch selectedTab {
                    case .appearance:
                        appearanceSection
                    case .pages:
                        pagesSection
                    case .aiQuota:
                        AIQuotaSettingsSection(vm: vm, store: vm.aiQuotaStore)
                    case .mail:
                        MailSettingsSection(vm: vm, store: vm.mailStore)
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
        .frame(minWidth: 680, minHeight: 500)
        .onAppear {
            candidateApps = WindowOcclusionService.runningCandidateApps()
            qweatherUsage = WeatherService.qweatherMonthlyUsage()
        }
    }

    // MARK: - Appearance

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(vm.t("外观与形态", "Appearance & Behavior"))
                .font(.title3.bold())

            VStack(alignment: .leading, spacing: 8) {
                Text(vm.t("皮肤", "Skins"))
                    .font(.headline)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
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
                Text(vm.t("界面语言", "Interface Language"))
                Spacer()
                Picker("", selection: $vm.settings.language) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.displayName(english: vm.isEnglish)).tag(lang)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 240)
            }

            HStack {
                Text(vm.t("小岛形态", "Island Shape"))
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
                Text(vm.t("停靠边缘", "Dock Edge"))
                Spacer()
                Picker("", selection: $vm.settings.dockEdge) {
                    ForEach(IslandDockEdge.allCases) { edge in
                        Text(edge.displayName).tag(edge)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 260)
            }

            HStack {
                Text(vm.t("显示屏幕", "Display"))
                Spacer()
                Picker("", selection: $vm.settings.displayName) {
                    Text(vm.t("跟随主屏幕", "Primary Display")).tag("")
                    Text(vm.t("跟随鼠标所在屏幕", "Follow Mouse Screen")).tag("__follow_mouse__")
                    ForEach(NSScreen.screens, id: \.localizedName) { screen in
                        Text(screen.localizedName).tag(screen.localizedName)
                    }
                }
                .frame(width: 220)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(vm.t("岛体大小", "Island Scale"))
                    Spacer()
                    Text("\(Int(round(vm.settings.scale * 100)))%")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Slider(value: $vm.settings.scale, in: 0.8...1.4, step: 0.05)
            }

            if vm.settings.dockEdge == .top {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(vm.t("水平位置偏移", "Horizontal Offset"))
                        Spacer()
                        Text("\(Int(round(vm.settings.horizontalOffset))) pt")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        if abs(vm.settings.horizontalOffset) > 1 {
                            Button(vm.t("居中", "Center")) { vm.settings.horizontalOffset = 0 }
                                .controlSize(.mini)
                        }
                    }
                    Slider(value: $vm.settings.horizontalOffset, in: -400...400, step: 10)
                }
            } else {
                Text(vm.t("左右侧边停靠时将自动垂直居中于屏幕工作区，水平偏移不适用。", "Side-docked islands center vertically automatically."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            GroupBox("刘海翼位、避让与手势交互") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("收起翼位对齐")
                        Spacer()
                        Picker("", selection: $vm.settings.collapsedWingAlign) {
                            ForEach(CollapsedWingAlign.allCases) { align in
                                Text(align.displayName).tag(align)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 190)
                    }

                    HStack {
                        Toggle("自定义收起翼位高度", isOn: Binding(
                            get: { vm.settings.collapsedWingHeight > 0 },
                            set: { custom in
                                vm.settings.collapsedWingHeight = custom ? 34 : 0
                            }
                        ))
                        Spacer()
                        if vm.settings.collapsedWingHeight > 0 {
                            Text("\(Int(round(vm.settings.collapsedWingHeight))) pt")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        } else {
                            Text("自动")
                                .foregroundStyle(.secondary)
                        }
                    }
                    if vm.settings.collapsedWingHeight > 0 {
                        Slider(value: $vm.settings.collapsedWingHeight, in: 28...40, step: 1)
                    }

                    Divider()

                    Toggle("窗口遮挡自动避让（被前景窗口遮挡时缩为极简条）", isOn: $vm.settings.autoAvoidOccludingApps)
                    if vm.settings.autoAvoidOccludingApps {
                        Toggle("避让主流浏览器（Safari / Chrome / Arc / Edge / Firefox 等）", isOn: $vm.settings.avoidBrowsers)

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("额外避让应用（当前运行中）")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button("刷新列表") {
                                    candidateApps = WindowOcclusionService.runningCandidateApps()
                                }
                                .controlSize(.mini)
                            }

                            if candidateApps.isEmpty {
                                Text("未检测到可避让的普通窗口应用")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 6)], alignment: .leading, spacing: 6) {
                                    ForEach(candidateApps) { app in
                                        let isSelected = vm.settings.avoidAppBundleIDs.contains {
                                            $0.caseInsensitiveCompare(app.bundleID) == .orderedSame
                                        }
                                        Toggle(isOn: Binding(
                                            get: { isSelected },
                                            set: { checked in
                                                if checked {
                                                    if !isSelected {
                                                        vm.settings.avoidAppBundleIDs.append(app.bundleID)
                                                    }
                                                } else {
                                                    vm.settings.avoidAppBundleIDs.removeAll {
                                                        $0.caseInsensitiveCompare(app.bundleID) == .orderedSame
                                                    }
                                                }
                                            }
                                        )) {
                                            HStack(spacing: 4) {
                                                Text(app.name)
                                                    .font(.system(size: 11))
                                                    .lineLimit(1)
                                                if app.isBrowser {
                                                    Text("浏览器")
                                                        .font(.system(size: 9))
                                                        .foregroundStyle(.secondary)
                                                }
                                            }
                                        }
                                        .toggleStyle(.checkbox)
                                    }
                                }
                            }
                        }
                        .padding(.leading, 8)
                    }

                    Divider()

                    Toggle(vm.t("OLED 防烧屏像素偏移（收起静止时每 45 秒微移 ±3 pt）", "OLED burn-in pixel shift (±3 pt every 45s while collapsed)"), isOn: $vm.settings.oledPixelShiftEnabled)
                    Toggle(vm.t("触控板双指滑动手势（横滑翻页 / 竖滑展开收起）", "Two-finger trackpad gestures (swipe to flip/expand)"), isOn: $vm.settings.trackpadSwipeEnabled)
                    Toggle(vm.t("拖入置物架后保持展开（自动钉住面板）", "Keep island pinned open after dropping files onto Shelf"), isOn: $vm.settings.keepOpenOnShelfDrop)
                    Toggle(vm.t("悬停底部页面圆点自动切页（无需点击）", "Hover bottom page dots to switch modules"), isOn: $vm.settings.hoverPageDotsToSwitch)
                    Toggle(vm.t("鼠标穿透模式（收起态不拦截鼠标点击与悬停，可用快捷键呼出）", "Mouse pass-through while collapsed (toggle via shortcut)"), isOn: $vm.settings.clickThroughEnabled)
                }
                .padding(6)
            }

            Toggle(vm.t("展开卡片固定统一尺寸（464 × 232，切页零跳动）", "Uniform expanded card size (464 × 232, zero jump)"), isOn: $vm.settings.uniformExpandedSize)
            Toggle(vm.t("极简收起模式（仅显示细小药丸条）", "Minimal collapsed strip mode"), isOn: $vm.settings.minimalMode)
            Toggle(vm.t("MacBook 刘海收起时保持纯黑融合", "Pure black hardware notch blend while collapsed"), isOn: $vm.settings.notchPureBlackWhenCollapsed)
            Toggle(vm.t("全屏视频 / 游戏时自动隐藏小岛（顶边轻触仍可呼出）", "Auto-hide in full-screen apps (top-edge hover reveals)"), isOn: $vm.settings.autoHideInFullscreen)
            Toggle(vm.t("鼠标悬停到顶栏小岛时自动展开（关闭则改为点击展开）", "Hover to expand (disable for click-only)"), isOn: $vm.settings.hoverToExpand)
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
                Text("消息 / 验证码提醒停留时长")
                Spacer()
                Picker("", selection: $vm.settings.externalToastDuration) {
                    Text("4 秒").tag(4.0)
                    Text("8 秒").tag(8.0)
                    Text("12 秒").tag(12.0)
                }
                .pickerStyle(.segmented)
                .frame(width: 210)
            }
            HStack {
                Text(vm.t("全局呼出快捷键", "Global Toggle Shortcut"))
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
            Toggle(vm.t("启用独立动作全局快捷键（⌃⌥M 极简条 · ⌃⌥P 鼠标穿透 · ⌃⌥C 取色 · ⌃⌥W 工作台）",
                        "Secondary action shortcuts (⌃⌥M Minimal · ⌃⌥P Pass-Through · ⌃⌥C Color · ⌃⌥W Workbench)"),
                   isOn: $vm.settings.secondaryHotkeysEnabled)
            Text(vm.t("展开后支持键盘 ← / → 翻页、数字键 1–9 直达模块、音乐页 Space 播放/暂停、Esc 收起。",
                      "While expanded: ← / → to flip pages, 1–9 to jump, Space to play/pause music, Esc to collapse."))
                .font(.caption)
                .foregroundStyle(.secondary)
            Toggle(vm.t("在截图和录屏中隐藏岛仔", "Hide Daozai in screenshots & recordings"), isOn: $vm.settings.excludeFromCapture)
            Toggle(vm.t("开机自动启动（SMAppService）", "Launch at login (SMAppService)"), isOn: Binding(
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
        case .snowfall:
            ZStack {
                LinearGradient(colors: [Color(red: 14/255, green: 24/255, blue: 48/255), Color(red: 28/255, green: 46/255, blue: 78/255)], startPoint: .top, endPoint: .bottom)
                Image(systemName: "snowflake")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
            }
        case .gentleRain:
            ZStack {
                LinearGradient(colors: [Color(red: 12/255, green: 28/255, blue: 36/255), Color(red: 24/255, green: 52/255, blue: 62/255)], startPoint: .top, endPoint: .bottom)
                Image(systemName: "cloud.drizzle.fill")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(DaozaiColors.cyan.opacity(0.9))
            }
        }
    }

    // MARK: - Pages & Resident Bar

    private var pagesSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(vm.t("页面与常驻栏", "Modules & Collapsed Bar"))
                .font(.title3.bold())

            GroupBox(vm.t("收起状态常驻与系统 HUD", "Collapsed Bar & System HUD")) {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle(vm.t("显示岛仔宠物伙伴", "Show Daozai pet companion"), isOn: $vm.settings.showPet)
                    Toggle(vm.t("24 小时制时钟", "24-hour clock"), isOn: $vm.settings.use24HourClock)
                    Toggle(vm.t("常驻显示农历日期", "Show Chinese lunar date"), isOn: $vm.settings.showResidentLunar)
                    Toggle(vm.t("常驻显示当前天气", "Show live weather temperature"), isOn: $vm.settings.showResidentWeather)
                    Toggle(vm.t("常驻显示 AI 额度摘要", "Show pinned AI quota badge"), isOn: $vm.settings.showResidentAIQuota)
                    Toggle(vm.t("常驻显示未读邮件角标", "Show unread mail badge"), isOn: $vm.settings.showResidentMailBadge)
                    Toggle(vm.t("常驻显示系统性能指标", "Show live performance metric"), isOn: $vm.settings.showResidentPerformance)
                    if vm.settings.showResidentPerformance {
                        HStack {
                            Text(vm.t("收起栏性能指标类型", "Collapsed Metric"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Picker("", selection: $vm.settings.residentPerfMetric) {
                                ForEach(ResidentPerfMetric.allCases) { m in
                                    Text(m.displayName(english: vm.isEnglish)).tag(m)
                                }
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 280)
                        }
                        .padding(.leading, 14)
                    }
                    Toggle(vm.t("常驻显示蓝牙外设电量（收起态）", "Show Bluetooth peripheral battery"), isOn: $vm.settings.showResidentBluetooth)
                    Toggle(vm.t("听歌收起时显示迷你封面与底部播放进度细线", "Show mini album artwork & 2pt playback progress bar while collapsed"), isOn: $vm.settings.showCollapsedMiniArtwork)
                    Toggle(vm.t("播放音乐时显示岛上单行歌词", "Show live single-line lyrics while playing"), isOn: $vm.settings.showIslandLyrics)
                    Divider()
                    Toggle(vm.t("摄像头 / 麦克风占用指示灯", "Camera & microphone privacy indicators"), isOn: $vm.settings.privacyIndicatorsEnabled)
                    Toggle(vm.t("切换中 / 英文输入法时显示岛上 HUD 轻提示", "Input source switch HUD"), isOn: $vm.settings.inputSourceHUDEnabled)
                    Toggle(vm.t("调节屏幕亮度时显示岛上 HUD 进度条", "Screen brightness HUD"), isOn: $vm.settings.brightnessHUDEnabled)
                    Toggle(vm.t("蓝牙外设 / 耳机连接时弹出灵动提示", "Bluetooth connect toast"), isOn: $vm.settings.bluetoothConnectToast)
                    Toggle(vm.t("蓝牙外设低电量（≤20%）弹窗提醒充电", "Low Bluetooth battery alert (≤20%)"), isOn: $vm.settings.bluetoothLowBatteryAlert)
                    Toggle(vm.t("会议免打扰（开会或摄像头/麦克风活跃时静音消息与喝水弹窗）", "Meeting Quiet Mode (mute non-critical toasts during calls)"), isOn: $vm.settings.autoQuietDuringMeetings)
                    Toggle(vm.t("联动 macOS 专注模式 / 勿扰（开启专注时自动静音非关键弹窗并显示月牙标）", "Respect macOS Focus Mode / Do Not Disturb (zero permission)"), isOn: $vm.settings.respectSystemFocusMode)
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

                            Text(page.titlePrefix(english: vm.isEnglish) + page.titleAccent(english: vm.isEnglish))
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

            GroupBox("ICS 日历订阅（飞书 / 钉钉 / Google / 节假日 .ics）") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        TextField("名称（如 飞书日程）", text: $icsNameDraft)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 130)
                        TextField("https:// 或 webcal:// 订阅链接", text: $icsURLDraft)
                            .textFieldStyle(.roundedBorder)
                        Button("添加") {
                            if vm.addICSSubscription(name: icsNameDraft, urlString: icsURLDraft) {
                                icsNameDraft = ""
                                icsURLDraft = ""
                                icsStatusText = "已添加并开始同步订阅日历"
                            } else {
                                icsStatusText = "请输入有效的 HTTPS 或 webcal:// 链接"
                            }
                        }
                        .controlSize(.small)
                        .disabled(icsURLDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    if let icsStatusText {
                        Text(icsStatusText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if !vm.settings.icsSubscriptions.isEmpty {
                        Divider()
                        ForEach(vm.settings.icsSubscriptions) { sub in
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(DaozaiColors.fromHex(sub.colorHex))
                                    .frame(width: 7, height: 7)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(sub.name)
                                        .font(.system(size: 12, weight: .semibold))
                                    Text(sub.urlString)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Toggle("", isOn: Binding(
                                    get: { sub.enabled },
                                    set: { _ in vm.toggleICSSubscription(id: sub.id) }
                                ))
                                .labelsHidden()
                                Button(role: .destructive) {
                                    vm.removeICSSubscription(id: sub.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .foregroundStyle(DaozaiColors.redTop)
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                        HStack {
                            Button(vm.icsSyncing ? "同步中…" : "立即刷新全部订阅") {
                                vm.refreshICSSubscriptions()
                            }
                            .controlSize(.small)
                            .disabled(vm.icsSyncing)
                            Spacer()
                        }
                    }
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

            GroupBox("天气数据源与城市") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("天气数据源")
                        Spacer()
                        Picker("", selection: $vm.settings.weatherProvider) {
                            ForEach(WeatherProviderKind.allCases) { kind in
                                Text(kind.displayName).tag(kind)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 220)
                    }

                    if vm.settings.weatherProvider == .qweather {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("和风天气 QWeather 专属配置（Key 安全存储在系统钥匙串）")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            HStack {
                                Text("专属 Host")
                                    .frame(width: 72, alignment: .leading)
                                TextField("例如 abcdef.qweatherapi.com", text: $qweatherHostDraft)
                                    .textFieldStyle(.roundedBorder)
                                    .onSubmit { saveQWeatherHost() }
                                Button("保存域名") { saveQWeatherHost() }
                                    .controlSize(.small)
                            }

                            HStack {
                                Text("API Key")
                                    .frame(width: 72, alignment: .leading)
                                SecureField(vm.settings.qweatherKeySlot.isEmpty ? "输入和风天气 Key" : "已安全保存在钥匙串（留空则沿用）", text: $qweatherKeyDraft)
                                    .textFieldStyle(.roundedBorder)
                                Button("保存 Key") { saveQWeatherKey() }
                                    .controlSize(.small)
                                    .disabled(qweatherKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            }

                            HStack(spacing: 10) {
                                Button {
                                    testQWeather()
                                } label: {
                                    HStack(spacing: 4) {
                                        if qweatherTesting {
                                            ProgressView().controlSize(.mini)
                                        }
                                        Text("测试和风连接")
                                    }
                                }
                                .disabled(qweatherTesting)

                                Text("本月已用：\(qweatherUsage) / \(QWeatherBudgetTracker.monthlyLimit)")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(qweatherUsage >= QWeatherBudgetTracker.monthlyLimit ? DaozaiColors.red : .secondary)

                                Spacer()
                            }

                            if let status = qweatherStatusText {
                                Text(status)
                                    .font(.caption)
                                    .foregroundStyle(qweatherStatusIsError ? DaozaiColors.orange : DaozaiColors.green)
                            }
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .controlBackgroundColor)))
                    }

                    Divider()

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
                            if info.zipDownloadURL != nil && info.checksumsURL != nil {
                                Button("一键校验更新") {
                                    vm.installAvailableUpdate(info)
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                            if let dmg = info.dmgDownloadURL, let url = URL(string: dmg) {
                                Button("下载 DMG") { NSWorkspace.shared.open(url) }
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

                    switch vm.updateInstallStatus {
                    case .idle:
                        EmptyView()
                    case .downloading(let msg):
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text(msg).font(.caption).foregroundStyle(.secondary)
                        }
                    case .verifying:
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text("正在校验 SHA-256 完整性摘要…").font(.caption).foregroundStyle(DaozaiColors.blue)
                        }
                    case .installing:
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text("校验通过，正在备份旧版并重启至新版本…").font(.caption).foregroundStyle(DaozaiColors.green)
                        }
                    case .failed(let msg):
                        Text(msg)
                            .font(.caption)
                            .foregroundStyle(DaozaiColors.orange)
                    }
                }
                .padding(6)
            }

            GroupBox(vm.t("daozai:// URL Scheme 自动化接口", "daozai:// URL Scheme Automation")) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(vm.t("支持通过终端、Raycast、Alfred 或 Apple 快捷指令向小岛推送通知、切页、开计时器与执行命令：",
                              "Trigger island toasts, open modules, start timers, or run Workbench commands from CLI, Raycast, Alfred, or Shortcuts:"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("daozai://toast?title=Build+Done&detail=0+warnings&icon=checkmark.circle.fill&color=30D158\ndaozai://page/workbench  ·  daozai://timer?m=10&label=Tea  ·  daozai://cmd?q=focus+25")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                        .padding(7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .controlBackgroundColor)))

                    HStack(spacing: 8) {
                        Button(vm.t("复制终端测试命令", "Copy CLI Test Command")) {
                            let sample = #"open "daozai://toast?title=Build%20Succeeded&detail=All%20tests%20passed&icon=checkmark.circle.fill&color=30D158""#
                            let pb = NSPasteboard.general
                            pb.clearContents()
                            pb.setString(sample, forType: .string)
                            vm.showToast(IslandToast(icon: "terminal.fill", title: vm.t("已复制命令", "Copied Command"), detail: "daozai://toast", accentHex: "#30D158"))
                        }
                        .controlSize(.small)

                        Button(vm.t("立即试发一条通知", "Fire Sample Toast")) {
                            if let url = URL(string: "daozai://toast?title=Daozai%20URL%20Scheme&detail=Ready%20for%20automation&icon=bolt.fill&color=30D158") {
                                vm.handleIncomingURL(url)
                            }
                        }
                        .controlSize(.small)
                    }
                }
                .padding(6)
            }

            GroupBox(vm.t("配置备份与引导", "Config Backup & Onboarding")) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Button(vm.t("导出配置备份…", "Export Backup…")) {
                            backupStatusText = vm.exportBackupToFile()
                        }
                        Button(vm.t("导入配置恢复…", "Import Backup…")) {
                            backupStatusText = vm.importBackupFromFile()
                        }
                        Button(vm.t("重新打开新手引导", "Open Welcome Guide")) {
                            vm.openOnboarding()
                        }
                    }
                    if let backupStatusText {
                        Text(backupStatusText)
                            .font(.caption)
                            .foregroundStyle(DaozaiColors.green)
                    }
                    Text(vm.t("导出文件包含外观设置、模块排序、待办、随手便签、ICS 订阅与本机日程；所有钥匙串密钥与邮件正文绝不导出。",
                              "Backup includes settings, module order, todos, notes, ICS feeds, and local events. Keychain secrets are never exported."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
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

    private func saveQWeatherHost() {
        switch QWeatherHostValidator.normalizeHost(qweatherHostDraft) {
        case .success(let normalized):
            qweatherHostDraft = normalized
            vm.settings.qweatherHost = normalized
            qweatherStatusText = "已保存专属域名：\(normalized)"
            qweatherStatusIsError = false
            vm.refreshWeather()
        case .failure(let err):
            qweatherStatusText = err.localizedDescription
            qweatherStatusIsError = true
        }
    }

    private func saveQWeatherKey() {
        do {
            let slot = try WeatherService.saveQWeatherAPIKey(qweatherKeyDraft, existingSlot: vm.settings.qweatherKeySlot)
            vm.settings.qweatherKeySlot = slot
            qweatherKeyDraft = ""
            qweatherStatusText = "和风 API Key 已安全存入钥匙串"
            qweatherStatusIsError = false
            if !qweatherHostDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                saveQWeatherHost()
            }
        } catch {
            qweatherStatusText = error.localizedDescription
            qweatherStatusIsError = true
        }
    }

    private func testQWeather() {
        let hostRaw = qweatherHostDraft.isEmpty ? vm.settings.qweatherHost : qweatherHostDraft
        let keyFromDraft = qweatherKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveKey: String
        if !keyFromDraft.isEmpty {
            effectiveKey = keyFromDraft
        } else if !vm.settings.qweatherKeySlot.isEmpty,
                  let saved = KeychainSecretVault.shared.load(service: KeychainService.qweather, account: vm.settings.qweatherKeySlot) {
            effectiveKey = saved
        } else {
            qweatherStatusText = "请先填写和风天气 API Key"
            qweatherStatusIsError = true
            return
        }

        qweatherTesting = true
        qweatherStatusText = nil
        Task {
            let result = await WeatherService().testQWeatherConnection(host: hostRaw, apiKey: effectiveKey)
            qweatherTesting = false
            qweatherUsage = WeatherService.qweatherMonthlyUsage()
            switch result {
            case .success(let msg):
                qweatherStatusText = msg
                qweatherStatusIsError = false
            case .failure(let err):
                qweatherStatusText = err.localizedDescription
                qweatherStatusIsError = true
            }
        }
    }
}

// MARK: - AI Quota Settings Section

private struct AIQuotaSettingsSection: View {
    @ObservedObject var vm: DaozaiViewModel
    @ObservedObject var store: AIQuotaStore

    @State private var selectedProvider: AIQuotaProvider = .deepseek
    @State private var aliasDraft: String = ""
    @State private var regionDraft: String = "cn"
    @State private var relayURLDraft: String = ""
    @State private var autoDetectRelay: Bool = true
    @State private var userIDDraft: String = ""
    @State private var apiKeyDraft: String = ""
    @State private var isSubmitting: Bool = false
    @State private var statusMessage: String? = nil
    @State private var statusIsError: Bool = false

    private var apiKeyProviders: [AIQuotaProvider] {
        AIQuotaProvider.allCases.filter(\.isAPIKeyProvider)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("AI 额度监控")
                .font(.title3.bold())

            GroupBox("显示与刷新") {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("在收起状态常驻显示主账号额度摘要", isOn: $vm.settings.showResidentAIQuota)

                    HStack {
                        Text("自动刷新间隔")
                        Spacer()
                        Picker("", selection: $vm.settings.aiQuotaRefreshMinutes) {
                            Text("1 分钟").tag(1)
                            Text("3 分钟").tag(3)
                            Text("5 分钟").tag(5)
                            Text("10 分钟").tag(10)
                            Text("15 分钟").tag(15)
                            Text("30 分钟").tag(30)
                            Text("60 分钟").tag(60)
                        }
                        .frame(width: 140)
                    }

                    HStack {
                        Text("余额显示小数位")
                        Spacer()
                        Picker("", selection: $vm.settings.aiQuotaDecimalPlaces) {
                            Text("整数 (0 位)").tag(0)
                            Text("标准 (2 位)").tag(2)
                            Text("精细 (4 位)").tag(4)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 240)
                    }
                }
                .padding(6)
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Button("扫描本机 CLI") {
                            let added = store.discoverLocalCLIs()
                            statusMessage = added > 0
                                ? "已发现并添加 \(added) 个本机 CLI 账号"
                                : "未发现新的本机 CLI 登录凭据（支持 Codex / Kimi / Kiro / Claude Code）"
                            statusIsError = false
                        }
                        Button("全部刷新") {
                            store.refreshAll()
                        }
                        .disabled(store.isRefreshing || store.accounts.isEmpty)

                        if store.isRefreshing {
                            ProgressView().controlSize(.small)
                        }
                        Spacer()
                    }

                    Text("Claude Code 采用纯本地只读模式读取 ~/.claude/daozai-usage.json（不发起网络请求）。")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if store.accounts.isEmpty {
                        Text("暂无已配置账号，可点击上方「扫描本机 CLI」或在下方添加 API Key / 中转站。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 6)
                    } else {
                        Divider()
                        ForEach(Array(store.accounts.enumerated()), id: \.element.id) { idx, account in
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(account.alias)
                                            .font(.system(size: 12.5, weight: .semibold))
                                        Text(account.provider.displayName)
                                            .font(.system(size: 10, weight: .medium))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1.5)
                                            .background(Capsule().fill(Color.secondary.opacity(0.14)))
                                        if account.pinned {
                                            Text("常驻")
                                                .font(.system(size: 9.5, weight: .bold))
                                                .foregroundStyle(DaozaiColors.yellow)
                                        }
                                    }
                                    Text(accountSubtitle(account))
                                        .font(.caption)
                                        .foregroundStyle(store.errors[account.id] != nil ? DaozaiColors.orange : .secondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                HStack(spacing: 2) {
                                    Button {
                                        store.moveAccount(id: account.id, by: -1)
                                    } label: {
                                        Image(systemName: "chevron.up")
                                            .font(.system(size: 9.5, weight: .bold))
                                            .frame(width: 18, height: 18)
                                    }
                                    .buttonStyle(.borderless)
                                    .disabled(idx == 0)

                                    Button {
                                        store.moveAccount(id: account.id, by: 1)
                                    } label: {
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 9.5, weight: .bold))
                                            .frame(width: 18, height: 18)
                                    }
                                    .buttonStyle(.borderless)
                                    .disabled(idx == store.accounts.count - 1)
                                }

                                Button {
                                    store.togglePinned(id: account.id)
                                } label: {
                                    Image(systemName: account.pinned ? "pin.fill" : "pin")
                                        .foregroundStyle(account.pinned ? DaozaiColors.yellow : .secondary)
                                }
                                .buttonStyle(.borderless)
                                .help("固定到收起状态摘要")

                                Button {
                                    store.refresh(accountID: account.id)
                                } label: {
                                    Image(systemName: "arrow.clockwise")
                                }
                                .buttonStyle(.borderless)
                                .help("刷新")

                                Toggle("", isOn: Binding(
                                    get: { account.enabled },
                                    set: { _ in store.toggleEnabled(id: account.id) }
                                ))
                                .labelsHidden()

                                Button(role: .destructive) {
                                    store.removeAccount(id: account.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .foregroundStyle(DaozaiColors.redTop)
                                }
                                .buttonStyle(.borderless)
                                .help("移除账号")
                            }
                            .padding(.vertical, 3)
                        }
                    }
                }
                .padding(6)
            } label: {
                Text("已配置账号（\(store.accounts.count)）")
            }

            GroupBox("添加 API Key / 中转站账号（密钥仅存系统钥匙串）") {
                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Text("服务类型")
                            .frame(width: 72, alignment: .leading)
                        Picker("", selection: $selectedProvider) {
                            ForEach(apiKeyProviders) { provider in
                                Text(provider.displayName).tag(provider)
                            }
                        }
                        .frame(width: 200)
                        Spacer()
                    }

                    HStack {
                        Text("备注别名")
                            .frame(width: 72, alignment: .leading)
                        TextField("可选（留空自动命名）", text: $aliasDraft)
                            .textFieldStyle(.roundedBorder)
                    }

                    if selectedProvider.supportsRegion {
                        HStack {
                            Text("服务区域")
                                .frame(width: 72, alignment: .leading)
                            Picker("", selection: $regionDraft) {
                                Text("中国区 (cn)").tag("cn")
                                Text("国际区 (global)").tag("global")
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 220)
                            Spacer()
                        }
                    }

                    if selectedProvider.isRelayProvider {
                        HStack {
                            Text("站点地址")
                                .frame(width: 72, alignment: .leading)
                            TextField("https://example.com（仅支持 HTTPS）", text: $relayURLDraft)
                                .textFieldStyle(.roundedBorder)
                        }

                        Toggle("自动探测中转协议类型（最多 5 次 / 15 秒）", isOn: $autoDetectRelay)

                        if selectedProvider == .newApi && !autoDetectRelay {
                            HStack {
                                Text("用户 ID")
                                    .frame(width: 72, alignment: .leading)
                                TextField("可选：NewAPI User-Token 模式数字 ID", text: $userIDDraft)
                                    .textFieldStyle(.roundedBorder)
                            }
                        }
                    }

                    HStack {
                        Text("API Key")
                            .frame(width: 72, alignment: .leading)
                        SecureField("输入密钥或 Access Token", text: $apiKeyDraft)
                            .textFieldStyle(.roundedBorder)
                    }

                    HStack(spacing: 10) {
                        Button {
                            submitAccount()
                        } label: {
                            HStack(spacing: 5) {
                                if isSubmitting {
                                    ProgressView().controlSize(.mini)
                                }
                                Text("验证并添加")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isSubmitting || apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        if let statusMessage {
                            Text(statusMessage)
                                .font(.caption)
                                .foregroundStyle(statusIsError ? DaozaiColors.orange : DaozaiColors.green)
                                .lineLimit(2)
                        }
                    }
                }
                .padding(6)
            }
        }
    }

    private func accountSubtitle(_ account: AIQuotaAccount) -> String {
        if let err = store.errors[account.id] {
            return err
        }
        if let snap = store.snapshots[account.id], let summary = snap.compactSummary() {
            return "\(account.source) · \(summary)"
        }
        return account.source
    }

    private func submitAccount() {
        let sourceValue: String
        if selectedProvider.supportsRegion {
            sourceValue = regionDraft
        } else if selectedProvider.isRelayProvider {
            sourceValue = relayURLDraft
        } else {
            sourceValue = ""
        }

        let useProbe = selectedProvider.isRelayProvider && autoDetectRelay
        let uid = (selectedProvider == .newApi && !autoDetectRelay) ? userIDDraft : nil

        isSubmitting = true
        statusMessage = nil

        Task {
            let result = await store.connectAndAddAPIKeyAccount(
                provider: selectedProvider,
                alias: aliasDraft,
                source: sourceValue,
                apiKey: apiKeyDraft,
                userID: uid,
                autoDetectRelay: useProbe
            )
            isSubmitting = false
            switch result {
            case .success(let added):
                aliasDraft = ""
                apiKeyDraft = ""
                userIDDraft = ""
                if selectedProvider.isRelayProvider {
                    relayURLDraft = ""
                }
                statusMessage = "已成功连接并添加「\(added.alias)」"
                statusIsError = false
            case .failure(let err):
                statusMessage = err.message
                statusIsError = true
            }
        }
    }
}

// MARK: - IMAP Mail & OTP Settings Section

private struct MailSettingsSection: View {
    @ObservedObject var vm: DaozaiViewModel
    @ObservedObject var store: MailStore

    @State private var selectedProvider: MailProvider = .qq
    @State private var emailDraft: String = ""
    @State private var passwordDraft: String = ""
    @State private var customHostDraft: String = ""
    @State private var customPortDraft: Int = 993
    @State private var customUsernameDraft: String = ""
    @State private var isTesting: Bool = false
    @State private var statusMessage: String? = nil
    @State private var statusIsError: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("邮箱与验证码识别")
                .font(.title3.bold())

            GroupBox("同步与验证码策略") {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("在收起状态常驻显示未读邮件角标", isOn: $vm.settings.showResidentMailBadge)

                    HStack {
                        Text("后台轮询间隔")
                        Spacer()
                        Picker("", selection: $vm.settings.mailPollSeconds) {
                            Text("60 秒").tag(60)
                            Text("120 秒").tag(120)
                            Text("300 秒").tag(300)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 210)
                    }

                    Toggle("识别到新验证码时自动复制到剪贴板", isOn: $vm.settings.mailAutoCopyCode)
                    Toggle("识别到新验证码时发送系统通知", isOn: $vm.settings.mailNotifyNewCode)
                    Toggle("自动隐藏 15 分钟前的过期验证码", isOn: $vm.settings.mailHideExpiredCodes)
                }
                .padding(6)
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Button("立即同步全部") {
                            store.syncAll()
                        }
                        .disabled(store.isSyncing || store.accounts.isEmpty)

                        if store.isSyncing {
                            ProgressView().controlSize(.small)
                        }
                        Spacer()
                        Text("未读：\(store.unreadCount) 封")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if store.accounts.isEmpty {
                        Text("暂无已连接邮箱，可在下方添加 IMAP 邮箱账号（邮件正文仅在内存缓存，绝不落盘）。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 6)
                    } else {
                        Divider()
                        ForEach(store.accounts) { account in
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(account.email)
                                            .font(.system(size: 12.5, weight: .semibold))
                                        Text(account.provider.displayName)
                                            .font(.system(size: 10, weight: .medium))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1.5)
                                            .background(Capsule().fill(Color.secondary.opacity(0.14)))
                                    }
                                    Text(store.statuses[account.id.uuidString] ?? "等待同步")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                Toggle("", isOn: Binding(
                                    get: { account.enabled },
                                    set: { _ in store.toggleAccountEnabled(id: account.id) }
                                ))
                                .labelsHidden()

                                Button(role: .destructive) {
                                    store.removeAccount(id: account.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .foregroundStyle(DaozaiColors.redTop)
                                }
                                .buttonStyle(.borderless)
                                .help("移除邮箱账号")
                            }
                            .padding(.vertical, 3)
                        }
                    }
                }
                .padding(6)
            } label: {
                Text("已连接邮箱（\(store.accounts.count)）")
            }

            GroupBox("添加 IMAP over TLS 邮箱账号（授权码仅存系统钥匙串）") {
                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Text("邮箱类型")
                            .frame(width: 72, alignment: .leading)
                        Picker("", selection: $selectedProvider) {
                            ForEach(MailProvider.allCases) { provider in
                                Text(provider.displayName).tag(provider)
                            }
                        }
                        .frame(width: 240)
                        Spacer()
                        if let setupURLString = selectedProvider.setupURL,
                           let setupURL = URL(string: setupURLString) {
                            Button("前往获取授权码") {
                                NSWorkspace.shared.open(setupURL)
                            }
                            .controlSize(.small)
                        }
                    }

                    if selectedProvider == .microsoft {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(DaozaiColors.orange)
                            Text(MailError.microsoftUnsupportedMessage)
                                .font(.caption)
                                .foregroundStyle(DaozaiColors.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 7).fill(DaozaiColors.orange.opacity(0.12)))
                    } else {
                        Text(selectedProvider.setupHint)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    HStack {
                        Text("邮箱地址")
                            .frame(width: 72, alignment: .leading)
                        TextField("name@example.com", text: $emailDraft)
                            .textFieldStyle(.roundedBorder)
                    }

                    if selectedProvider == .custom {
                        HStack {
                            Text("IMAP 主机")
                                .frame(width: 72, alignment: .leading)
                            TextField("imap.example.com", text: $customHostDraft)
                                .textFieldStyle(.roundedBorder)
                            Text("TLS 端口")
                            TextField("993", value: $customPortDraft, format: .number)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 72)
                        }

                        HStack {
                            Text("登录账号")
                                .frame(width: 72, alignment: .leading)
                            TextField("可选（默认与邮箱地址相同）", text: $customUsernameDraft)
                                .textFieldStyle(.roundedBorder)
                        }
                    }

                    HStack {
                        Text("授权码")
                            .frame(width: 72, alignment: .leading)
                        SecureField("IMAP 客户端授权码 / 应用专用密码", text: $passwordDraft)
                            .textFieldStyle(.roundedBorder)
                    }

                    HStack(spacing: 10) {
                        Button {
                            testIMAPConnection()
                        } label: {
                            HStack(spacing: 4) {
                                if isTesting {
                                    ProgressView().controlSize(.mini)
                                }
                                Text("测试连接")
                            }
                        }
                        .disabled(isTesting || selectedProvider == .microsoft)

                        Button("保存并同步") {
                            saveIMAPAccount()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isTesting || selectedProvider == .microsoft)

                        if let statusMessage {
                            Text(statusMessage)
                                .font(.caption)
                                .foregroundStyle(statusIsError ? DaozaiColors.orange : DaozaiColors.green)
                                .lineLimit(2)
                        }
                    }
                }
                .padding(6)
            }
        }
    }

    private func draftAccount() -> MailAccount {
        MailAccount(
            email: emailDraft.trimmingCharacters(in: .whitespacesAndNewlines),
            provider: selectedProvider,
            customHost: customHostDraft.trimmingCharacters(in: .whitespacesAndNewlines),
            customPort: customPortDraft,
            customUsername: customUsernameDraft.trimmingCharacters(in: .whitespacesAndNewlines),
            enabled: true
        )
    }

    private func testIMAPConnection() {
        let acct = draftAccount()
        isTesting = true
        statusMessage = nil
        Task {
            let result = await store.testConnection(acct, password: passwordDraft)
            isTesting = false
            switch result {
            case .success(let msg):
                statusMessage = msg
                statusIsError = false
            case .failure(let err):
                statusMessage = err.localizedDescription
                statusIsError = true
            }
        }
    }

    private func saveIMAPAccount() {
        let acct = draftAccount()
        do {
            try store.addAccount(acct, password: passwordDraft)
            emailDraft = ""
            passwordDraft = ""
            customHostDraft = ""
            customPortDraft = 993
            customUsernameDraft = ""
            statusMessage = "已保存「\(acct.email)」并开始同步"
            statusIsError = false
        } catch {
            statusMessage = error.localizedDescription
            statusIsError = true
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
