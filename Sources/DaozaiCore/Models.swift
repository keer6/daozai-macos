import Foundation
import CoreGraphics

// MARK: - Appearance & Layout

public enum IslandSkin: String, Codable, CaseIterable, Identifiable, Sendable {
    case classicBlack
    case cream
    case frostedLight
    case frostedDark
    case liquidGlass
    case floatingCloud
    case snowfall
    case gentleRain

    public var id: String { rawValue }

    public var displayName: String {
        displayName(english: false)
    }

    public func displayName(english: Bool) -> String {
        switch self {
        case .classicBlack: return english ? "Classic Black" : "经典黑"
        case .cream: return english ? "Warm Cream" : "奶油"
        case .frostedLight: return english ? "Frosted Light" : "毛玻璃·浅"
        case .frostedDark: return english ? "Frosted Dark" : "毛玻璃·深"
        case .liquidGlass: return english ? "Liquid Glass" : "液态玻璃"
        case .floatingCloud: return english ? "Floating Cloud" : "悬浮云"
        case .snowfall: return english ? "Snowfall" : "雪夜落雪"
        case .gentleRain: return english ? "Gentle Rain" : "听雨细雨"
        }
    }

    public var subtitle: String {
        subtitle(english: false)
    }

    public func subtitle(english: Bool) -> String {
        switch self {
        case .classicBlack: return english ? "Pure OLED black seamlessly blending with the notch" : "熟悉的纯黑小岛，自然融进刘海"
        case .cream: return english ? "Soft warm daylight cream finish" : "温暖柔和的奶油浅色"
        case .frostedLight: return english ? "Translucent bright frosted glass" : "透出桌面的明亮毛玻璃"
        case .frostedDark: return english ? "Refined dark frosted blur" : "融入桌面的深色磨砂质感"
        case .liquidGlass: return english ? "Native macOS Liquid Glass refraction" : "macOS 原生 Liquid Glass 折射"
        case .floatingCloud: return english ? "Album-tinted ambient glow following cursor" : "随专辑封面与光标律动的柔光"
        case .snowfall: return english ? "Midnight indigo glow with drifting snow" : "冬夜靛蓝柔光伴随轻盈飘雪"
        case .gentleRain: return english ? "Misty teal glass with slanted rain" : "青灰微光玻璃与细密斜雨"
        }
    }

    public var isLight: Bool {
        self == .cream || self == .frostedLight
    }

    public var isDynamicAtmospheric: Bool {
        self == .snowfall || self == .gentleRain
    }
}

public enum IslandForm: String, Codable, CaseIterable, Identifiable, Sendable {
    case notch
    case capsule

    public var id: String { rawValue }

    public var displayName: String {
        displayName(english: false)
    }

    public func displayName(english: Bool) -> String {
        switch self {
        case .notch: return english ? "Notch" : "刘海"
        case .capsule: return english ? "Capsule" : "胶囊"
        }
    }
}

public enum IslandDockEdge: String, Codable, CaseIterable, Identifiable, Sendable {
    case top
    case left
    case right

    public var id: String { rawValue }

    public var isSide: Bool {
        self == .left || self == .right
    }

    public var displayName: String {
        displayName(english: false)
    }

    public func displayName(english: Bool) -> String {
        switch self {
        case .top: return english ? "Top Edge" : "顶部停靠"
        case .left: return english ? "Left Edge" : "左侧停靠"
        case .right: return english ? "Right Edge" : "右侧停靠"
        }
    }
}

public enum CollapsedWingAlign: String, Codable, CaseIterable, Identifiable, Sendable {
    case inward
    case balanced

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .inward: return "向内聚拢"
        case .balanced: return "左右均衡"
        }
    }
}

public enum WeatherProviderKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case openMeteo
    case qweather

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .openMeteo: return "Open-Meteo"
        case .qweather: return "和风天气"
        }
    }
}

// MARK: - Pages

public enum IslandPage: String, Codable, CaseIterable, Identifiable, Sendable {
    case music
    case focus
    case health
    case shelf
    case todo
    case calendar
    case weather
    case timeIsland
    case performance
    case wireless
    case aiQuota
    case mail
    case workbench
    case toolbox

    public var id: String { rawValue }

    public var titlePrefix: String { titlePrefix(english: false) }
    public var titleAccent: String { titleAccent(english: false) }
    public var shortName: String { shortName(english: false) }

    public func titlePrefix(english: Bool) -> String {
        switch self {
        case .music: return english ? "Now " : "正在"
        case .focus: return english ? "Focus " : "番茄"
        case .health: return english ? "Health " : "饮水"
        case .shelf: return english ? "File " : "置物"
        case .todo: return english ? "Todo " : "待办"
        case .calendar: return english ? "Today " : "今日"
        case .weather: return english ? "Local " : "当地"
        case .timeIsland: return english ? "Time " : "时光"
        case .performance: return english ? "System " : "系统"
        case .wireless: return english ? "Wireless " : "无线"
        case .aiQuota: return english ? "AI " : "AI"
        case .mail: return english ? "Mail " : "邮箱"
        case .workbench: return english ? "Work" : "办公"
        case .toolbox: return english ? "Quick " : "效率"
        }
    }

    public func titleAccent(english: Bool) -> String {
        switch self {
        case .music: return english ? "Playing" : "播放"
        case .focus: return english ? "Timer" : "专注"
        case .health: return english ? "Care" : "提醒"
        case .shelf: return english ? "Shelf" : "空间"
        case .todo: return english ? "List" : "清单"
        case .calendar: return english ? "Agenda" : "日程"
        case .weather: return english ? "Weather" : "天气"
        case .timeIsland: return english ? "Island" : "之岛"
        case .performance: return english ? "Stats" : "性能"
        case .wireless: return english ? "Power" : "设备"
        case .aiQuota: return english ? "Quota" : "额度"
        case .mail: return english ? "Inbox" : "收件"
        case .workbench: return english ? "bench" : "工作台"
        case .toolbox: return english ? "Tools" : "工具"
        }
    }

    public func shortName(english: Bool) -> String {
        switch self {
        case .music: return english ? "Music" : "音乐"
        case .focus: return english ? "Focus" : "专注"
        case .health: return english ? "Health" : "健康"
        case .shelf: return english ? "Shelf" : "置物架"
        case .todo: return english ? "Todo" : "待办"
        case .calendar: return english ? "Calendar" : "日程"
        case .weather: return english ? "Weather" : "天气"
        case .timeIsland: return english ? "Time" : "时光岛"
        case .performance: return english ? "Stats" : "性能"
        case .wireless: return english ? "Bluetooth" : "蓝牙"
        case .aiQuota: return english ? "AI Quota" : "额度"
        case .mail: return english ? "Mail" : "邮箱"
        case .workbench: return english ? "Workbench" : "工作台"
        case .toolbox: return english ? "Tools" : "工具"
        }
    }

    public var symbolName: String {
        switch self {
        case .music: return "music.note"
        case .focus: return "timer"
        case .health: return "drop.fill"
        case .shelf: return "tray.and.arrow.down.fill"
        case .todo: return "checklist"
        case .calendar: return "calendar"
        case .weather: return "cloud.sun.fill"
        case .timeIsland: return "sun.and.horizon.fill"
        case .performance: return "gauge.with.dots.needle.67percent"
        case .wireless: return "airpodspro"
        case .aiQuota: return "sparkles"
        case .mail: return "envelope.fill"
        case .workbench: return "command.square.fill"
        case .toolbox: return "wrench.and.screwdriver.fill"
        }
    }

    /// Uniform fixed expanded dimensions (logical points) so flipping between all 14 pages has zero width/height jump.
    public static let unifiedExpandedSize = CGSize(width: 464, height: 232)

    /// Per-page adaptive expanded dimensions (used when the user opts out of uniform fixed sizing).
    public var expandedSize: CGSize {
        switch self {
        case .weather, .calendar, .timeIsland, .aiQuota, .mail, .workbench, .toolbox:
            return CGSize(width: 464, height: 232)
        case .performance:
            return CGSize(width: 464, height: 224)
        case .music:
            return CGSize(width: 452, height: 184)
        case .shelf:
            return CGSize(width: 452, height: 184)
        case .todo:
            return CGSize(width: 452, height: 184)
        case .focus, .health, .wireless:
            return CGSize(width: 446, height: 172)
        }
    }
}

public enum GlobalHotkeyOption: String, Codable, CaseIterable, Identifiable, Sendable {
    case optionSpace
    case controlSpace
    case commandShiftD
    case disabled

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .optionSpace: return "⌥ Space"
        case .controlSpace: return "⌃ Space"
        case .commandShiftD: return "⌘⇧ D"
        case .disabled: return "关闭"
        }
    }
}

// MARK: - Settings

public struct AppSettings: Codable, Equatable, Sendable {
    public var skin: IslandSkin = .classicBlack
    public var form: IslandForm = .notch
    /// "" = primary screen, "__follow_mouse__" = follow cursor screen, otherwise screen.localizedName
    public var displayName: String = ""
    public var scale: Double = 1.0
    public var horizontalOffset: Double = 0.0
    public var minimalMode: Bool = false
    public var uniformExpandedSize: Bool = true
    public var use24HourClock: Bool = true
    public var showPet: Bool = true
    public var showIslandLyrics: Bool = true
    public var showResidentWeather: Bool = true
    public var showResidentPerformance: Bool = false
    public var showResidentLunar: Bool = false
    public var showResidentBluetooth: Bool = false
    public var excludeFromCapture: Bool = false
    public var clipboardEnabled: Bool = true
    public var hoverToExpand: Bool = true
    public var hoverExpandDelay: Double = 0.10
    public var dockUnreadEnabled: Bool = true
    public var privacyIndicatorsEnabled: Bool = true
    public var globalHotkeyEnabled: Bool = true
    public var globalHotkey: GlobalHotkeyOption = .optionSpace
    public var notchPureBlackWhenCollapsed: Bool = true
    public var autoHideInFullscreen: Bool = true
    public var autoCheckUpdates: Bool = true
    public var brightnessHUDEnabled: Bool = true
    public var inputSourceHUDEnabled: Bool = true
    public var bluetoothConnectToast: Bool = true
    public var bluetoothLowBatteryAlert: Bool = true
    public var upcomingEventAlertMinutes: Int = 5

    // Docking & Layout (v0.6.0)
    public var dockEdge: IslandDockEdge = .top
    public var collapsedWingAlign: CollapsedWingAlign = .inward
    /// 0 = auto, or 28...40 pt
    public var collapsedWingHeight: Double = 0
    public var oledPixelShiftEnabled: Bool = false

    // Occlusion & Gestures (v0.6.0)
    public var autoAvoidOccludingApps: Bool = false
    public var avoidBrowsers: Bool = true
    public var avoidAppBundleIDs: [String] = []
    public var trackpadSwipeEnabled: Bool = true
    public var keepOpenOnShelfDrop: Bool = false

    // Weather Provider (v0.6.0)
    public var weatherProvider: WeatherProviderKind = .openMeteo
    public var qweatherHost: String = ""
    public var qweatherKeySlot: String = ""

    // AI Quota (v0.6.0)
    public var showResidentAIQuota: Bool = false
    public var aiQuotaRefreshMinutes: Int = 5

    // IMAP Mail (v0.6.0)
    public var showResidentMailBadge: Bool = true
    public var mailPollSeconds: Int = 120
    public var mailAutoCopyCode: Bool = false
    public var mailNotifyNewCode: Bool = true
    public var mailHideExpiredCodes: Bool = true

    // Productivity & Interaction (v0.7.0)
    public var clickThroughEnabled: Bool = false
    public var hoverPageDotsToSwitch: Bool = false
    public var autoQuietDuringMeetings: Bool = true
    public var aiQuotaDecimalPlaces: Int = 2
    public var externalToastDuration: Double = 4.0

    // v1.0.0: Language, Onboarding, Resident Perf Metric, World Clock & ICS Subscriptions
    public var language: AppLanguage = .system
    public var hasCompletedOnboarding: Bool = false
    public var residentPerfMetric: ResidentPerfMetric = .cpu
    public var worldClockCities: [WorldClockCity] = WorldClockCity.defaultCities
    public var icsSubscriptions: [ICSSubscription] = []

    // v1.1.0: Mini Artwork & Progress, Focus Mode Sync, Shortcuts, Todo Reminders & Action Hotkeys
    public var showCollapsedMiniArtwork: Bool = true
    public var respectSystemFocusMode: Bool = true
    public var sortTodosByReminder: Bool = false
    public var secondaryHotkeysEnabled: Bool = false
    public var pinnedShortcuts: [String] = []

    public var pageOrder: [IslandPage] = IslandPage.allCases
    public var enabledPages: [IslandPage] = IslandPage.allCases
    public var hasMigratedTimeIsland: Bool = true
    public var hasMigratedV06Pages: Bool = true
    public var hasMigratedV10Pages: Bool = true

    // Focus
    public var focusMinutes: Int = 25
    public var breakMinutes: Int = 5

    // Health (Water & Stand)
    public var waterGoalML: Int = 2000
    public var waterCupML: Int = 250
    public var waterReminderMinutes: Int = 60
    public var waterReminderEnabled: Bool = true
    public var standReminderMinutes: Int = 45
    public var standReminderEnabled: Bool = false

    // Weather
    public var weatherCity: String = ""
    public var savedWeatherCities: [String] = []

    // Lyrics
    public var lyricsOffsetSeconds: Double = 0.0

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        skin = (try? c.decodeIfPresent(IslandSkin.self, forKey: .skin)) ?? d.skin
        form = (try? c.decodeIfPresent(IslandForm.self, forKey: .form)) ?? d.form
        displayName = (try? c.decodeIfPresent(String.self, forKey: .displayName)) ?? d.displayName
        scale = (try? c.decodeIfPresent(Double.self, forKey: .scale)) ?? d.scale
        horizontalOffset = (try? c.decodeIfPresent(Double.self, forKey: .horizontalOffset)) ?? d.horizontalOffset
        minimalMode = (try? c.decodeIfPresent(Bool.self, forKey: .minimalMode)) ?? d.minimalMode
        uniformExpandedSize = (try? c.decodeIfPresent(Bool.self, forKey: .uniformExpandedSize)) ?? d.uniformExpandedSize
        use24HourClock = (try? c.decodeIfPresent(Bool.self, forKey: .use24HourClock)) ?? d.use24HourClock
        showPet = (try? c.decodeIfPresent(Bool.self, forKey: .showPet)) ?? d.showPet
        showIslandLyrics = (try? c.decodeIfPresent(Bool.self, forKey: .showIslandLyrics)) ?? d.showIslandLyrics
        showResidentWeather = (try? c.decodeIfPresent(Bool.self, forKey: .showResidentWeather)) ?? d.showResidentWeather
        showResidentPerformance = (try? c.decodeIfPresent(Bool.self, forKey: .showResidentPerformance)) ?? d.showResidentPerformance
        showResidentLunar = (try? c.decodeIfPresent(Bool.self, forKey: .showResidentLunar)) ?? d.showResidentLunar
        showResidentBluetooth = (try? c.decodeIfPresent(Bool.self, forKey: .showResidentBluetooth)) ?? d.showResidentBluetooth
        excludeFromCapture = (try? c.decodeIfPresent(Bool.self, forKey: .excludeFromCapture)) ?? d.excludeFromCapture
        clipboardEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .clipboardEnabled)) ?? d.clipboardEnabled
        hoverToExpand = (try? c.decodeIfPresent(Bool.self, forKey: .hoverToExpand)) ?? d.hoverToExpand
        hoverExpandDelay = (try? c.decodeIfPresent(Double.self, forKey: .hoverExpandDelay)) ?? d.hoverExpandDelay
        dockUnreadEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .dockUnreadEnabled)) ?? d.dockUnreadEnabled
        privacyIndicatorsEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .privacyIndicatorsEnabled)) ?? d.privacyIndicatorsEnabled
        let legacyHotkeyEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .globalHotkeyEnabled)) ?? d.globalHotkeyEnabled
        globalHotkeyEnabled = legacyHotkeyEnabled
        if let explicitHotkey = try? c.decodeIfPresent(GlobalHotkeyOption.self, forKey: .globalHotkey) {
            globalHotkey = explicitHotkey
        } else {
            globalHotkey = legacyHotkeyEnabled ? .optionSpace : .disabled
        }
        notchPureBlackWhenCollapsed = (try? c.decodeIfPresent(Bool.self, forKey: .notchPureBlackWhenCollapsed)) ?? d.notchPureBlackWhenCollapsed
        autoHideInFullscreen = (try? c.decodeIfPresent(Bool.self, forKey: .autoHideInFullscreen)) ?? d.autoHideInFullscreen
        autoCheckUpdates = (try? c.decodeIfPresent(Bool.self, forKey: .autoCheckUpdates)) ?? d.autoCheckUpdates
        brightnessHUDEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .brightnessHUDEnabled)) ?? d.brightnessHUDEnabled
        inputSourceHUDEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .inputSourceHUDEnabled)) ?? d.inputSourceHUDEnabled
        bluetoothConnectToast = (try? c.decodeIfPresent(Bool.self, forKey: .bluetoothConnectToast)) ?? d.bluetoothConnectToast
        bluetoothLowBatteryAlert = (try? c.decodeIfPresent(Bool.self, forKey: .bluetoothLowBatteryAlert)) ?? d.bluetoothLowBatteryAlert
        upcomingEventAlertMinutes = (try? c.decodeIfPresent(Int.self, forKey: .upcomingEventAlertMinutes)) ?? d.upcomingEventAlertMinutes

        // v0.6.0 settings
        dockEdge = (try? c.decodeIfPresent(IslandDockEdge.self, forKey: .dockEdge)) ?? d.dockEdge
        collapsedWingAlign = (try? c.decodeIfPresent(CollapsedWingAlign.self, forKey: .collapsedWingAlign)) ?? d.collapsedWingAlign
        let rawWingHeight = (try? c.decodeIfPresent(Double.self, forKey: .collapsedWingHeight)) ?? d.collapsedWingHeight
        collapsedWingHeight = rawWingHeight <= 0 ? 0 : min(40, max(28, rawWingHeight))
        oledPixelShiftEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .oledPixelShiftEnabled)) ?? d.oledPixelShiftEnabled

        autoAvoidOccludingApps = (try? c.decodeIfPresent(Bool.self, forKey: .autoAvoidOccludingApps)) ?? d.autoAvoidOccludingApps
        avoidBrowsers = (try? c.decodeIfPresent(Bool.self, forKey: .avoidBrowsers)) ?? d.avoidBrowsers
        avoidAppBundleIDs = (try? c.decodeIfPresent([String].self, forKey: .avoidAppBundleIDs)) ?? d.avoidAppBundleIDs
        trackpadSwipeEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .trackpadSwipeEnabled)) ?? d.trackpadSwipeEnabled
        keepOpenOnShelfDrop = (try? c.decodeIfPresent(Bool.self, forKey: .keepOpenOnShelfDrop)) ?? d.keepOpenOnShelfDrop

        weatherProvider = (try? c.decodeIfPresent(WeatherProviderKind.self, forKey: .weatherProvider)) ?? d.weatherProvider
        qweatherHost = (try? c.decodeIfPresent(String.self, forKey: .qweatherHost)) ?? d.qweatherHost
        qweatherKeySlot = (try? c.decodeIfPresent(String.self, forKey: .qweatherKeySlot)) ?? d.qweatherKeySlot

        showResidentAIQuota = (try? c.decodeIfPresent(Bool.self, forKey: .showResidentAIQuota)) ?? d.showResidentAIQuota
        let rawQuotaMins = (try? c.decodeIfPresent(Int.self, forKey: .aiQuotaRefreshMinutes)) ?? d.aiQuotaRefreshMinutes
        aiQuotaRefreshMinutes = min(60, max(1, rawQuotaMins))

        showResidentMailBadge = (try? c.decodeIfPresent(Bool.self, forKey: .showResidentMailBadge)) ?? d.showResidentMailBadge
        let rawPoll = (try? c.decodeIfPresent(Int.self, forKey: .mailPollSeconds)) ?? d.mailPollSeconds
        mailPollSeconds = [60, 120, 300].contains(rawPoll) ? rawPoll : d.mailPollSeconds
        mailAutoCopyCode = (try? c.decodeIfPresent(Bool.self, forKey: .mailAutoCopyCode)) ?? d.mailAutoCopyCode
        mailNotifyNewCode = (try? c.decodeIfPresent(Bool.self, forKey: .mailNotifyNewCode)) ?? d.mailNotifyNewCode
        mailHideExpiredCodes = (try? c.decodeIfPresent(Bool.self, forKey: .mailHideExpiredCodes)) ?? d.mailHideExpiredCodes

        // v0.7.0 settings
        clickThroughEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .clickThroughEnabled)) ?? d.clickThroughEnabled
        hoverPageDotsToSwitch = (try? c.decodeIfPresent(Bool.self, forKey: .hoverPageDotsToSwitch)) ?? d.hoverPageDotsToSwitch
        autoQuietDuringMeetings = (try? c.decodeIfPresent(Bool.self, forKey: .autoQuietDuringMeetings)) ?? d.autoQuietDuringMeetings
        let rawDecimals = (try? c.decodeIfPresent(Int.self, forKey: .aiQuotaDecimalPlaces)) ?? d.aiQuotaDecimalPlaces
        aiQuotaDecimalPlaces = [0, 2, 4].contains(rawDecimals) ? rawDecimals : d.aiQuotaDecimalPlaces
        let rawToastDur = (try? c.decodeIfPresent(Double.self, forKey: .externalToastDuration)) ?? d.externalToastDuration
        externalToastDuration = [4.0, 8.0, 12.0].contains(rawToastDur) ? rawToastDur : d.externalToastDuration

        // v1.0.0 settings (existing configs upgrading from v0.x skip onboarding automatically)
        language = (try? c.decodeIfPresent(AppLanguage.self, forKey: .language)) ?? d.language
        hasCompletedOnboarding = (try? c.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding)) ?? true
        residentPerfMetric = (try? c.decodeIfPresent(ResidentPerfMetric.self, forKey: .residentPerfMetric)) ?? d.residentPerfMetric
        let decodedWorldCities = (try? c.decodeIfPresent([WorldClockCity].self, forKey: .worldClockCities)) ?? d.worldClockCities
        worldClockCities = decodedWorldCities.isEmpty ? WorldClockCity.defaultCities : decodedWorldCities
        icsSubscriptions = (try? c.decodeIfPresent([ICSSubscription].self, forKey: .icsSubscriptions)) ?? d.icsSubscriptions

        // v1.1.0 settings
        showCollapsedMiniArtwork = (try? c.decodeIfPresent(Bool.self, forKey: .showCollapsedMiniArtwork)) ?? d.showCollapsedMiniArtwork
        respectSystemFocusMode = (try? c.decodeIfPresent(Bool.self, forKey: .respectSystemFocusMode)) ?? d.respectSystemFocusMode
        sortTodosByReminder = (try? c.decodeIfPresent(Bool.self, forKey: .sortTodosByReminder)) ?? d.sortTodosByReminder
        secondaryHotkeysEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .secondaryHotkeysEnabled)) ?? d.secondaryHotkeysEnabled
        pinnedShortcuts = (try? c.decodeIfPresent([String].self, forKey: .pinnedShortcuts)) ?? d.pinnedShortcuts

        var decodedOrder = (try? c.decodeIfPresent([IslandPage].self, forKey: .pageOrder)) ?? IslandPage.allCases
        for p in IslandPage.allCases where !decodedOrder.contains(p) {
            decodedOrder.append(p)
        }
        pageOrder = decodedOrder

        var decodedEnabled = (try? c.decodeIfPresent([IslandPage].self, forKey: .enabledPages)) ?? d.enabledPages
        let migratedTimeIsland = (try? c.decodeIfPresent(Bool.self, forKey: .hasMigratedTimeIsland)) ?? false
        if !migratedTimeIsland && !decodedEnabled.contains(.timeIsland) {
            if let weatherIdx = decodedEnabled.firstIndex(of: .weather) {
                decodedEnabled.insert(.timeIsland, at: weatherIdx + 1)
            } else {
                decodedEnabled.append(.timeIsland)
            }
        }
        hasMigratedTimeIsland = true

        let migratedV06Pages = (try? c.decodeIfPresent(Bool.self, forKey: .hasMigratedV06Pages)) ?? false
        if !migratedV06Pages {
            if !decodedEnabled.contains(.aiQuota) {
                decodedEnabled.append(.aiQuota)
            }
            if !decodedEnabled.contains(.mail) {
                decodedEnabled.append(.mail)
            }
        }
        hasMigratedV06Pages = true

        let migratedV10Pages = (try? c.decodeIfPresent(Bool.self, forKey: .hasMigratedV10Pages)) ?? false
        if !migratedV10Pages {
            if !decodedEnabled.contains(.workbench) {
                decodedEnabled.append(.workbench)
            }
            if !decodedEnabled.contains(.toolbox) {
                decodedEnabled.append(.toolbox)
            }
        }
        hasMigratedV10Pages = true

        enabledPages = decodedOrder.filter { decodedEnabled.contains($0) }
        if enabledPages.isEmpty { enabledPages = [.music] }

        focusMinutes = (try? c.decodeIfPresent(Int.self, forKey: .focusMinutes)) ?? d.focusMinutes
        breakMinutes = (try? c.decodeIfPresent(Int.self, forKey: .breakMinutes)) ?? d.breakMinutes
        waterGoalML = (try? c.decodeIfPresent(Int.self, forKey: .waterGoalML)) ?? d.waterGoalML
        waterCupML = (try? c.decodeIfPresent(Int.self, forKey: .waterCupML)) ?? d.waterCupML
        waterReminderMinutes = (try? c.decodeIfPresent(Int.self, forKey: .waterReminderMinutes)) ?? d.waterReminderMinutes
        waterReminderEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .waterReminderEnabled)) ?? d.waterReminderEnabled
        standReminderMinutes = (try? c.decodeIfPresent(Int.self, forKey: .standReminderMinutes)) ?? d.standReminderMinutes
        standReminderEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .standReminderEnabled)) ?? d.standReminderEnabled
        weatherCity = (try? c.decodeIfPresent(String.self, forKey: .weatherCity)) ?? d.weatherCity
        savedWeatherCities = (try? c.decodeIfPresent([String].self, forKey: .savedWeatherCities)) ?? d.savedWeatherCities
        lyricsOffsetSeconds = (try? c.decodeIfPresent(Double.self, forKey: .lyricsOffsetSeconds)) ?? d.lyricsOffsetSeconds
    }
}

// MARK: - Todo

public enum TodoRepeat: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case daily
    case weekdays
    case weekly

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .none: return "单次"
        case .daily: return "每天"
        case .weekdays: return "工作日"
        case .weekly: return "每周"
        }
    }
}

public struct TodoItem: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var completed: Bool
    public var repeatRule: TodoRepeat
    /// 1 = Sunday ... 7 = Saturday (Foundation weekday convention)
    public var repeatWeekdays: [Int]
    public var lastCompletedDayKey: String?
    public var createdAt: Date
    /// Optional daily reminder time expressed as minutes since midnight (0...1439).
    public var reminderTimeMinutes: Int?
    public var lastRemindedDayKey: String?

    public init(
        id: UUID = UUID(),
        title: String,
        completed: Bool = false,
        repeatRule: TodoRepeat = .none,
        repeatWeekdays: [Int] = [],
        lastCompletedDayKey: String? = nil,
        createdAt: Date = Date(),
        reminderTimeMinutes: Int? = nil,
        lastRemindedDayKey: String? = nil
    ) {
        self.id = id
        self.title = title
        self.completed = completed
        self.repeatRule = repeatRule
        self.repeatWeekdays = repeatWeekdays
        self.lastCompletedDayKey = lastCompletedDayKey
        self.createdAt = createdAt
        self.reminderTimeMinutes = reminderTimeMinutes.map { max(0, min(23 * 60 + 59, $0)) }
        self.lastRemindedDayKey = lastRemindedDayKey
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
        completed = (try? c.decodeIfPresent(Bool.self, forKey: .completed)) ?? false
        repeatRule = (try? c.decodeIfPresent(TodoRepeat.self, forKey: .repeatRule)) ?? .none
        repeatWeekdays = (try? c.decodeIfPresent([Int].self, forKey: .repeatWeekdays)) ?? []
        lastCompletedDayKey = try? c.decodeIfPresent(String.self, forKey: .lastCompletedDayKey)
        createdAt = (try? c.decodeIfPresent(Date.self, forKey: .createdAt)) ?? Date()
        reminderTimeMinutes = (try? c.decodeIfPresent(Int.self, forKey: .reminderTimeMinutes)).map { max(0, min(23 * 60 + 59, $0)) }
        lastRemindedDayKey = try? c.decodeIfPresent(String.self, forKey: .lastRemindedDayKey)
    }

    public var repeatBadge: String? {
        switch repeatRule {
        case .none: return nil
        case .daily: return "每天"
        case .weekdays: return "工作日"
        case .weekly:
            if repeatWeekdays.isEmpty { return "每周" }
            let names = [1: "日", 2: "一", 3: "二", 4: "三", 5: "四", 6: "五", 7: "六"]
            let joined = repeatWeekdays.sorted().compactMap { names[$0] }.joined()
            return "周" + joined
        }
    }

    /// Resets repeating todos when a new scheduled day arrives.
    public mutating func resetIfNeeded(for date: Date, calendar: Calendar = .current) {
        guard completed, repeatRule != .none else { return }
        let todayKey = Self.dayKey(for: date, calendar: calendar)
        guard lastCompletedDayKey != todayKey else { return }
        let weekday = calendar.component(.weekday, from: date)
        let shouldAppearToday: Bool
        switch repeatRule {
        case .none:
            shouldAppearToday = false
        case .daily:
            shouldAppearToday = true
        case .weekdays:
            shouldAppearToday = (2...6).contains(weekday)
        case .weekly:
            shouldAppearToday = repeatWeekdays.isEmpty || repeatWeekdays.contains(weekday)
        }
        if shouldAppearToday {
            completed = false
        }
    }

    public static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
    }
}

// MARK: - Shelf & Clipboard

public struct ShelfItem: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var path: String
    public var addedAt: Date

    public init(id: UUID = UUID(), path: String, addedAt: Date = Date()) {
        self.id = id
        self.path = path
        self.addedAt = addedAt
    }

    public var url: URL { URL(fileURLWithPath: path) }
    public var fileName: String { url.lastPathComponent }
    public var exists: Bool { FileManager.default.fileExists(atPath: path) }
}

public struct ClipboardEntry: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var text: String
    public var copiedAt: Date
    public var pinned: Bool
    public var detectedCode: String?
    public var imageFileName: String?
    public var imageWidth: Int?
    public var imageHeight: Int?

    public var isImage: Bool { imageFileName != nil }

    public init(
        id: UUID = UUID(),
        text: String,
        copiedAt: Date = Date(),
        pinned: Bool = false,
        detectedCode: String? = nil,
        imageFileName: String? = nil,
        imageWidth: Int? = nil,
        imageHeight: Int? = nil
    ) {
        self.id = id
        self.text = text
        self.copiedAt = copiedAt
        self.pinned = pinned
        self.imageFileName = imageFileName
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
        self.detectedCode = imageFileName == nil ? (detectedCode ?? OTPDetector.extractCode(from: text)) : nil
    }
}

public enum OTPDetector {
    private static let keywords = [
        "验证码", "校验码", "动态码", "登录码", "安全码", "确认码",
        "verification", "verify", "passcode", "otp", "code", "pin", "2fa"
    ]

    /// Extracts a 4-8 digit verification code when text is purely a short code or contains OTP keywords.
    public static func extractCode(from text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 240 else { return nil }

        // Pure 4..8 digit string
        if trimmed.count >= 4, trimmed.count <= 8, trimmed.allSatisfy(\.isNumber) {
            return trimmed
        }

        let lower = trimmed.lowercased()
        guard keywords.contains(where: { lower.contains($0) }) else { return nil }

        let pattern = #"(?<![0-9A-Za-z])([0-9]{4,8})(?![0-9A-Za-z])"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        let matches = regex.matches(in: trimmed, range: range)
        for match in matches {
            if let r = Range(match.range(at: 1), in: trimmed) {
                let candidate = String(trimmed[r])
                // Avoid matching common years like 2025/2026
                if candidate.count == 4, let year = Int(candidate), (1990...2099).contains(year) {
                    continue
                }
                return candidate
            }
        }
        return nil
    }
}

// MARK: - Health / Water

public struct WaterState: Codable, Equatable, Sendable {
    public var dayKey: String
    public var consumedML: Int
    public var historyML: [Int]
    public var lastDrinkAt: Date?

    public init(dayKey: String = TodoItem.dayKey(for: Date()), consumedML: Int = 0, historyML: [Int] = [], lastDrinkAt: Date? = nil) {
        self.dayKey = dayKey
        self.consumedML = consumedML
        self.historyML = historyML
        self.lastDrinkAt = lastDrinkAt
    }

    public mutating func resetIfNewDay(now: Date = Date()) {
        let today = TodoItem.dayKey(for: now)
        if dayKey != today {
            dayKey = today
            consumedML = 0
            historyML = []
            lastDrinkAt = nil
        }
    }

    public mutating func drink(ml: Int, now: Date = Date()) {
        resetIfNewDay(now: now)
        consumedML += ml
        historyML.append(ml)
        lastDrinkAt = now
    }

    public mutating func undoLast() {
        guard let last = historyML.popLast() else { return }
        consumedML = max(0, consumedML - last)
    }
}

// MARK: - Calendar

public struct CalendarEventItem: Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var startDate: Date
    public var endDate: Date
    public var isAllDay: Bool
    public var calendarName: String
    public var colorHex: String
    public var isLocal: Bool
    public var meetingURL: String?
    public var meetingProvider: String?

    public init(
        id: String = UUID().uuidString,
        title: String,
        startDate: Date,
        endDate: Date,
        isAllDay: Bool = false,
        calendarName: String = "岛仔日程",
        colorHex: String = "#3EACF8",
        isLocal: Bool = false,
        meetingURL: String? = nil,
        meetingProvider: String? = nil
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.isAllDay = isAllDay
        self.calendarName = calendarName
        self.colorHex = colorHex
        self.isLocal = isLocal
        self.meetingURL = meetingURL
        self.meetingProvider = meetingProvider
    }
}

public struct LocalCalendarEvent: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var startDate: Date
    public var endDate: Date
    public var isAllDay: Bool

    public init(id: UUID = UUID(), title: String, startDate: Date, endDate: Date, isAllDay: Bool = false) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.isAllDay = isAllDay
    }

    public func toEventItem() -> CalendarEventItem {
        CalendarEventItem(
            id: "local-\(id.uuidString)",
            title: title,
            startDate: startDate,
            endDate: endDate,
            isAllDay: isAllDay,
            calendarName: "本机日程",
            colorHex: "#30D158",
            isLocal: true
        )
    }
}

// MARK: - Weather

public enum WeatherConditionKind: String, Codable, Sendable {
    case clearDay, clearNight, partlyDay, partlyNight, cloudy, fog, drizzle, rain, shower, snow, thunder

    public var sfSymbol: String {
        switch self {
        case .clearDay: return "sun.max.fill"
        case .clearNight: return "moon.stars.fill"
        case .partlyDay: return "cloud.sun.fill"
        case .partlyNight: return "cloud.moon.fill"
        case .cloudy: return "cloud.fill"
        case .fog: return "cloud.fog.fill"
        case .drizzle: return "cloud.drizzle.fill"
        case .rain: return "cloud.rain.fill"
        case .shower: return "cloud.heavyrain.fill"
        case .snow: return "cloud.snow.fill"
        case .thunder: return "cloud.bolt.rain.fill"
        }
    }

    public static func from(wmoCode: Int, isDay: Bool) -> WeatherConditionKind {
        switch wmoCode {
        case 0: return isDay ? .clearDay : .clearNight
        case 1, 2: return isDay ? .partlyDay : .partlyNight
        case 3: return .cloudy
        case 45, 48: return .fog
        case 51, 53, 55, 56, 57: return .drizzle
        case 61, 63, 65, 66, 67: return .rain
        case 71, 73, 75, 77, 85, 86: return .snow
        case 80, 81, 82: return .shower
        case 95, 96, 97, 99: return .thunder
        default: return .cloudy
        }
    }

    public static func describe(wmoCode: Int) -> String {
        switch wmoCode {
        case 0: return "晴"
        case 1: return "晴间多云"
        case 2: return "多云"
        case 3: return "阴"
        case 45, 48: return "雾"
        case 51, 53: return "毛毛雨"
        case 55: return "强毛毛雨"
        case 56, 57, 66, 67: return "冻雨"
        case 61: return "小雨"
        case 63: return "中雨"
        case 65: return "大雨"
        case 71: return "小雪"
        case 73: return "中雪"
        case 75: return "大雪"
        case 77: return "米雪"
        case 80: return "阵雨"
        case 81: return "强阵雨"
        case 82: return "暴雨"
        case 85: return "阵雪"
        case 86: return "强阵雪"
        case 95: return "雷阵雨"
        case 96, 97, 99: return "雷暴"
        default: return "多云"
        }
    }
}

public struct WeatherDayForecast: Codable, Identifiable, Equatable, Sendable {
    public var id: String { dateText }
    public var label: String
    public var dateText: String
    public var high: Double
    public var low: Double
    public var wmoCode: Int
    public var rainProbability: Int

    public init(label: String, dateText: String, high: Double, low: Double, wmoCode: Int, rainProbability: Int) {
        self.label = label
        self.dateText = dateText
        self.high = high
        self.low = low
        self.wmoCode = wmoCode
        self.rainProbability = rainProbability
    }
}

public struct WeatherHourForecast: Codable, Identifiable, Equatable, Sendable {
    public var id: String { timeISO }
    public var timeISO: String
    public var hour: Int
    public var timeLabel: String
    public var temperature: Double
    public var wmoCode: Int
    public var isDay: Bool
    public var rainProbability: Int

    public init(
        timeISO: String,
        hour: Int,
        timeLabel: String,
        temperature: Double,
        wmoCode: Int,
        isDay: Bool,
        rainProbability: Int
    ) {
        self.timeISO = timeISO
        self.hour = hour
        self.timeLabel = timeLabel
        self.temperature = temperature
        self.wmoCode = wmoCode
        self.isDay = isDay
        self.rainProbability = rainProbability
    }

    public var conditionKind: WeatherConditionKind {
        WeatherConditionKind.from(wmoCode: wmoCode, isDay: isDay)
    }
}

public struct WeatherSnapshot: Codable, Equatable, Sendable {
    public var cityName: String
    public var temperature: Double
    public var apparentTemperature: Double
    public var humidity: Int
    public var windSpeedKmh: Double
    public var wmoCode: Int
    public var isDay: Bool
    public var sunriseText: String
    public var sunsetText: String
    public var daily: [WeatherDayForecast]
    public var hourly: [WeatherHourForecast]
    public var updatedAt: Date
    public var isStale: Bool

    public init(
        cityName: String,
        temperature: Double,
        apparentTemperature: Double,
        humidity: Int,
        windSpeedKmh: Double,
        wmoCode: Int,
        isDay: Bool,
        sunriseText: String,
        sunsetText: String,
        daily: [WeatherDayForecast],
        hourly: [WeatherHourForecast] = [],
        updatedAt: Date = Date(),
        isStale: Bool = false
    ) {
        self.cityName = cityName
        self.temperature = temperature
        self.apparentTemperature = apparentTemperature
        self.humidity = humidity
        self.windSpeedKmh = windSpeedKmh
        self.wmoCode = wmoCode
        self.isDay = isDay
        self.sunriseText = sunriseText
        self.sunsetText = sunsetText
        self.daily = daily
        self.hourly = hourly
        self.updatedAt = updatedAt
        self.isStale = isStale
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cityName = try c.decode(String.self, forKey: .cityName)
        temperature = try c.decode(Double.self, forKey: .temperature)
        apparentTemperature = try c.decode(Double.self, forKey: .apparentTemperature)
        humidity = try c.decode(Int.self, forKey: .humidity)
        windSpeedKmh = try c.decode(Double.self, forKey: .windSpeedKmh)
        wmoCode = try c.decode(Int.self, forKey: .wmoCode)
        isDay = try c.decode(Bool.self, forKey: .isDay)
        sunriseText = try c.decode(String.self, forKey: .sunriseText)
        sunsetText = try c.decode(String.self, forKey: .sunsetText)
        daily = (try? c.decodeIfPresent([WeatherDayForecast].self, forKey: .daily)) ?? []
        hourly = (try? c.decodeIfPresent([WeatherHourForecast].self, forKey: .hourly)) ?? []
        updatedAt = (try? c.decodeIfPresent(Date.self, forKey: .updatedAt)) ?? Date()
        isStale = (try? c.decodeIfPresent(Bool.self, forKey: .isStale)) ?? false
    }

    public var conditionKind: WeatherConditionKind {
        WeatherConditionKind.from(wmoCode: wmoCode, isDay: isDay)
    }

    public var conditionText: String {
        WeatherConditionKind.describe(wmoCode: wmoCode)
    }
}

public struct SolarArcState: Equatable, Sendable {
    /// Progress across daylight (0 = sunrise, 0.5 = solar noon, 1 = sunset; clamped 0..1)
    public var progress: Double
    public var isDaytime: Bool
    public var daylightDurationText: String
    public var statusText: String

    public init(progress: Double, isDaytime: Bool, daylightDurationText: String, statusText: String) {
        self.progress = progress
        self.isDaytime = isDaytime
        self.daylightDurationText = daylightDurationText
        self.statusText = statusText
    }
}

public enum SolarArcCalculator {
    public static func parseMinutes(_ hhmm: String) -> Int? {
        let parts = hhmm.split(separator: ":")
        guard parts.count >= 2, let h = Int(parts[0]), let m = Int(parts[1]),
              (0...23).contains(h), (0...59).contains(m)
        else { return nil }
        return h * 60 + m
    }

    public static func compute(sunrise: String, sunset: String, now: Date = Date(), calendar: Calendar = .current) -> SolarArcState {
        let sr = parseMinutes(sunrise) ?? (6 * 60 + 30)
        let ss = parseMinutes(sunset) ?? (18 * 60)
        let span = max(60, ss - sr)
        let nowMin = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)

        let durH = span / 60
        let durM = span % 60
        let durText = "日照 \(durH)小时\(durM)分"

        if nowMin < sr {
            let diff = sr - nowMin
            let status = diff >= 60 ? "距日出 \(diff / 60)h \(diff % 60)m" : "距日出 \(diff) 分钟"
            return SolarArcState(progress: 0, isDaytime: false, daylightDurationText: durText, statusText: status)
        } else if nowMin > ss {
            return SolarArcState(progress: 1, isDaytime: false, daylightDurationText: durText, statusText: "今日已日落")
        } else {
            let prog = Double(nowMin - sr) / Double(span)
            let left = ss - nowMin
            let status = left >= 60 ? "距日落 \(left / 60)h \(left % 60)m" : "距日落 \(left) 分钟"
            return SolarArcState(progress: max(0, min(1, prog)), isDaytime: true, daylightDurationText: durText, statusText: status)
        }
    }
}

// MARK: - Media / Now Playing

public struct NowPlayingTrack: Equatable, Sendable {
    public var title: String
    public var artist: String
    public var album: String
    public var sourceApp: String
    public var isPlaying: Bool
    public var position: Double
    public var duration: Double
    public var sampledAt: Date
    public var artworkURL: String?
    public var artworkData: Data?

    public init(
        title: String = "",
        artist: String = "",
        album: String = "",
        sourceApp: String = "",
        isPlaying: Bool = false,
        position: Double = 0,
        duration: Double = 0,
        sampledAt: Date = Date(),
        artworkURL: String? = nil,
        artworkData: Data? = nil
    ) {
        self.title = title
        self.artist = artist
        self.album = album
        self.sourceApp = sourceApp
        self.isPlaying = isPlaying
        self.position = position
        self.duration = duration
        self.sampledAt = sampledAt
        self.artworkURL = artworkURL
        self.artworkData = artworkData
    }

    public var hasTrack: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var trackKey: String {
        "\(title.lowercased())|\(artist.lowercased())"
    }

    public func estimatedPosition(at now: Date = Date()) -> Double {
        guard isPlaying else { return position }
        let elapsed = max(0, now.timeIntervalSince(sampledAt))
        let next = position + elapsed
        return duration > 0 ? min(next, duration) : next
    }
}

// MARK: - System Performance

public struct PerformanceSnapshot: Equatable, Sendable {
    public var cpuUsage: Double = 0            // 0..100
    public var cpuCores: Int = ProcessInfo.processInfo.processorCount
    public var perCoreUsage: [Double] = []
    public var gpuName: String = "Apple GPU"
    public var gpuUsage: Double? = nil         // 0..100
    public var gpuMemoryGB: Double? = nil
    public var memoryUsedGB: Double = 0
    public var memoryTotalGB: Double = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0
    public var memoryPercent: Double = 0       // 0..100
    public var diskReadMBs: Double = 0
    public var diskWriteMBs: Double = 0
    public var netDownKBs: Double = 0
    public var netUpKBs: Double = 0
    public var socTempCelsius: Double? = nil
    public var systemPowerWatts: Double? = nil
    public var batteryPercent: Int? = nil
    public var isCharging: Bool = false

    public init() {}
}

// MARK: - Semantic Version & Release Info

public struct ReleaseInfo: Equatable, Sendable {
    public var tagName: String
    public var title: String
    public var notes: String
    public var htmlURL: String
    public var dmgDownloadURL: String?
    public var zipDownloadURL: String?
    public var checksumsURL: String?

    public init(
        tagName: String,
        title: String,
        notes: String,
        htmlURL: String,
        dmgDownloadURL: String? = nil,
        zipDownloadURL: String? = nil,
        checksumsURL: String? = nil
    ) {
        self.tagName = tagName
        self.title = title
        self.notes = notes
        self.htmlURL = htmlURL
        self.dmgDownloadURL = dmgDownloadURL
        self.zipDownloadURL = zipDownloadURL
        self.checksumsURL = checksumsURL
    }
}

public enum VersionComparator {
    public static func parse(_ raw: String) -> [Int] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let stripped = trimmed.hasPrefix("v") || trimmed.hasPrefix("V") ? String(trimmed.dropFirst()) : trimmed
        let mainPart = stripped.split(separator: "-", maxSplits: 1).first.map(String.init) ?? stripped
        return mainPart.split(separator: ".").map { Int($0) ?? 0 }
    }

    public static func isNewer(_ candidate: String, than current: String) -> Bool {
        let a = parse(candidate)
        let b = parse(current)
        let count = max(a.count, b.count)
        for i in 0..<count {
            let av = i < a.count ? a[i] : 0
            let bv = i < b.count ? b[i] : 0
            if av != bv { return av > bv }
        }
        return false
    }
}

// MARK: - Wireless / Bluetooth Devices

public enum WirelessDeviceKind: String, Codable, Sendable {
    case airpods, headphones, keyboard, mouse, trackpad, gamepad, speaker, other

    public var sfSymbol: String {
        switch self {
        case .airpods: return "airpodspro"
        case .headphones: return "headphones"
        case .keyboard: return "keyboard.fill"
        case .mouse: return "computermouse.fill"
        case .trackpad: return "rectangle.and.hand.point.up.left.filled"
        case .gamepad: return "gamecontroller.fill"
        case .speaker: return "hifispeaker.fill"
        case .other: return "dot.radiowaves.left.and.right"
        }
    }

    public static func infer(from name: String) -> WirelessDeviceKind {
        let lower = name.lowercased()
        if lower.contains("airpods") || lower.contains("buds") || lower.contains("freebuds") {
            return .airpods
        }
        if lower.contains("headphone") || lower.contains("wh-") || lower.contains("beats") || lower.contains("耳机") || lower.contains("shokz") || lower.contains("open") {
            return .headphones
        }
        if lower.contains("trackpad") || lower.contains("触控板") {
            return .trackpad
        }
        if lower.contains("keyboard") || lower.contains("keychron") || lower.contains("hhkb") || lower.contains("键盘") {
            return .keyboard
        }
        if lower.contains("mouse") || lower.contains("mx master") || lower.contains("mx anywhere") || lower.contains("viper") || lower.contains("鼠标") {
            return .mouse
        }
        if lower.contains("xbox") || lower.contains("dualsense") || lower.contains("dualshock") || lower.contains("controller") || lower.contains("joy-con") || lower.contains("手柄") {
            return .gamepad
        }
        if lower.contains("speaker") || lower.contains("homepod") || lower.contains("soundlink") || lower.contains("音箱") {
            return .speaker
        }
        return .other
    }
}

public struct BluetoothDeviceInfo: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var kind: WirelessDeviceKind
    public var connected: Bool
    public var batteryPercent: Int?
    public var leftBattery: Int?
    public var rightBattery: Int?
    public var caseBattery: Int?
    public var sourceLabel: String
    public var batteryUpdatedAt: Date?
    public var isBatteryCached: Bool

    public init(
        id: String,
        name: String,
        kind: WirelessDeviceKind? = nil,
        connected: Bool = true,
        batteryPercent: Int? = nil,
        leftBattery: Int? = nil,
        rightBattery: Int? = nil,
        caseBattery: Int? = nil,
        sourceLabel: String = "蓝牙",
        batteryUpdatedAt: Date? = nil,
        isBatteryCached: Bool = false
    ) {
        self.id = id
        self.name = name
        self.kind = kind ?? WirelessDeviceKind.infer(from: name)
        self.connected = connected
        self.batteryPercent = batteryPercent
        self.leftBattery = leftBattery
        self.rightBattery = rightBattery
        self.caseBattery = caseBattery
        self.sourceLabel = sourceLabel
        self.batteryUpdatedAt = batteryUpdatedAt
        self.isBatteryCached = isBatteryCached
    }

    public var primaryBattery: Int? {
        if let batteryPercent { return batteryPercent }
        let earbuds = [leftBattery, rightBattery].compactMap { $0 }
        return earbuds.min()
    }
}

// MARK: - Messenger Dock Badge Unread

public enum MessengerKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case wechat
    case qq
    case wecom
    case feishu
    case dingtalk
    case telegram
    case discord
    case slack

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .wechat: return "微信"
        case .qq: return "QQ"
        case .wecom: return "企业微信"
        case .feishu: return "飞书"
        case .dingtalk: return "钉钉"
        case .telegram: return "Telegram"
        case .discord: return "Discord"
        case .slack: return "Slack"
        }
    }

    public var symbolName: String {
        switch self {
        case .wechat, .wecom: return "message.fill"
        case .qq: return "bubble.left.and.bubble.right.fill"
        case .feishu, .dingtalk: return "paperplane.fill"
        case .telegram: return "paperplane.circle.fill"
        case .discord: return "headphones.circle.fill"
        case .slack: return "number.square.fill"
        }
    }

    public var accentHex: String {
        switch self {
        case .wechat: return "#07C160"
        case .qq: return "#12B7F5"
        case .wecom: return "#2B7CE9"
        case .feishu: return "#3370FF"
        case .dingtalk: return "#0089FF"
        case .telegram: return "#2AABEE"
        case .discord: return "#5865F2"
        case .slack: return "#E01E5A"
        }
    }

    public var bundleIdentifiers: [String] {
        switch self {
        case .wechat: return ["com.tencent.xinWeChat"]
        case .qq: return ["com.tencent.qq"]
        case .wecom: return ["com.tencent.WeWorkMac"]
        case .feishu: return ["com.electron.lark", "com.bytedance.feishu", "com.larksuite.larkApp"]
        case .dingtalk: return ["com.alibaba.DingTalkMac"]
        case .telegram: return ["ru.keepcoder.Telegram", "org.telegram.desktop"]
        case .discord: return ["com.hnc.Discord"]
        case .slack: return ["com.tinyspeck.slackmacgap"]
        }
    }

    public static func match(title: String, bundleURL: String? = nil) -> MessengerKind? {
        let lowerTitle = title.lowercased()
        let lowerURL = (bundleURL ?? "").lowercased()
        if lowerTitle == "微信" || lowerTitle == "wechat" || lowerURL.contains("wechat.app") { return .wechat }
        if lowerTitle == "qq" || lowerURL.contains("/qq.app") { return .qq }
        if lowerTitle.contains("企业微信") || lowerTitle.contains("wecom") || lowerURL.contains("wework") { return .wecom }
        if lowerTitle.contains("飞书") || lowerTitle == "lark" || lowerURL.contains("lark") || lowerURL.contains("feishu") { return .feishu }
        if lowerTitle.contains("钉钉") || lowerTitle == "dingtalk" || lowerURL.contains("dingtalk") { return .dingtalk }
        if lowerTitle.contains("telegram") || lowerURL.contains("telegram") { return .telegram }
        if lowerTitle.contains("discord") || lowerURL.contains("discord") { return .discord }
        if lowerTitle.contains("slack") || lowerURL.contains("slack") { return .slack }
        return nil
    }
}

public struct MessengerUnreadBadge: Identifiable, Equatable, Sendable {
    public var id: String { kind.rawValue }
    public var kind: MessengerKind
    public var label: String
    public var count: Int?

    public init(kind: MessengerKind, label: String) {
        self.kind = kind
        self.label = label
        let digits = label.filter(\.isNumber)
        self.count = Int(digits)
    }
}

// MARK: - Transient System HUD Toast

public struct IslandToast: Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var icon: String
    public var title: String
    public var detail: String
    public var progress: Double?   // 0..1 for volume/brightness bar
    public var accentHex: String
    public var duration: TimeInterval
    public var actionTitle: String?
    public var actionURL: String?
    public var actionCopyText: String?

    public init(
        icon: String,
        title: String,
        detail: String,
        progress: Double? = nil,
        accentHex: String = "#3EACF8",
        duration: TimeInterval = 2.4,
        actionTitle: String? = nil,
        actionURL: String? = nil,
        actionCopyText: String? = nil
    ) {
        self.icon = icon
        self.title = title
        self.detail = detail
        self.progress = progress
        self.accentHex = accentHex
        self.duration = duration
        self.actionTitle = actionTitle
        self.actionURL = actionURL
        self.actionCopyText = actionCopyText
    }
}

// MARK: - Top Processes & Audio Output Devices

public struct TopProcessItem: Identifiable, Equatable, Sendable {
    public var id: Int32 { pid }
    public var pid: Int32
    public var name: String
    public var cpuPercent: Double
    public var memoryMB: Double

    public init(pid: Int32, name: String, cpuPercent: Double, memoryMB: Double) {
        self.pid = pid
        self.name = name
        self.cpuPercent = cpuPercent
        self.memoryMB = memoryMB
    }
}

public enum ProcessOutputParser {
    /// Parses `ps -axo pid=,pcpu=,rss=,comm=` output, merging helper names cleanly and returning top N processes.
    public static func parsePSOutput(_ output: String, sortByCPU: Bool, limit: Int = 5) -> [TopProcessItem] {
        var items: [TopProcessItem] = []
        for rawLine in output.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            let parts = trimmed.split(maxSplits: 3, omittingEmptySubsequences: true, whereSeparator: \.isWhitespace)
            guard parts.count >= 4,
                  let pid = Int32(parts[0]),
                  let cpu = Double(parts[1]),
                  let rssKB = Double(parts[2])
            else { continue }
            let rawComm = String(parts[3]).trimmingCharacters(in: .whitespaces)
            let name = friendlyProcessName(from: rawComm)
            guard !name.isEmpty, name != "ps", name != "kernel_task" || !sortByCPU || cpu > 1 else { continue }
            items.append(TopProcessItem(pid: pid, name: name, cpuPercent: cpu, memoryMB: rssKB / 1024.0))
        }
        items.sort { lhs, rhs in
            if sortByCPU {
                if lhs.cpuPercent != rhs.cpuPercent { return lhs.cpuPercent > rhs.cpuPercent }
                return lhs.memoryMB > rhs.memoryMB
            } else {
                if lhs.memoryMB != rhs.memoryMB { return lhs.memoryMB > rhs.memoryMB }
                return lhs.cpuPercent > rhs.cpuPercent
            }
        }
        return Array(items.prefix(max(1, limit)))
    }

    public static func friendlyProcessName(from commandPath: String) -> String {
        // Extract .app bundle display name if inside Contents/MacOS/
        if let appRange = commandPath.range(of: ".app/") {
            let prefix = commandPath[..<appRange.lowerBound]
            if let slash = prefix.lastIndex(of: "/") {
                let appName = String(prefix[prefix.index(after: slash)...])
                if !appName.isEmpty { return appName }
            }
        }
        return URL(fileURLWithPath: commandPath).lastPathComponent
    }
}

public enum AudioTransportKind: String, Equatable, Sendable {
    case builtIn
    case bluetooth
    case usb
    case hdmi
    case airPlay
    case other

    public var symbolName: String {
        switch self {
        case .builtIn: return "macbook.and.iphone"
        case .bluetooth: return "airpodspro"
        case .usb: return "headphones"
        case .hdmi: return "display"
        case .airPlay: return "airplayaudio"
        case .other: return "hifispeaker.fill"
        }
    }
}

public struct AudioOutputDevice: Identifiable, Equatable, Sendable {
    public var id: UInt32
    public var name: String
    public var isDefault: Bool
    public var transportKind: AudioTransportKind

    public init(id: UInt32, name: String, isDefault: Bool, transportKind: AudioTransportKind = .other) {
        self.id = id
        self.name = name
        self.isDefault = isDefault
        self.transportKind = transportKind
    }
}

// MARK: - Input Source (Keyboard Language) Classifier

public struct InputSourceInfo: Equatable, Sendable {
    public var sourceID: String
    public var shortBadge: String
    public var displayName: String
    public var accentHex: String

    public init(sourceID: String, shortBadge: String, displayName: String, accentHex: String) {
        self.sourceID = sourceID
        self.shortBadge = shortBadge
        self.displayName = displayName
        self.accentHex = accentHex
    }
}

public enum InputSourceClassifier {
    public static func classify(sourceID: String, localizedName: String) -> InputSourceInfo {
        let idLow = sourceID.lowercased()
        let nameLow = localizedName.lowercased()

        if idLow.contains("pinyin") || idLow.contains("scim") || idLow.contains("squirrel")
            || idLow.contains("sogou") || idLow.contains("wetype") || idLow.contains("baidu")
            || idLow.contains("rime") || idLow.contains("shuangpin") || idLow.contains("wubi")
            || nameLow.contains("拼音") || nameLow.contains("五笔") || nameLow.contains("中文")
            || nameLow.contains("搜狗") || nameLow.contains("微信输入") || nameLow.contains("鼠须管") {
            let label = localizedName.isEmpty ? "中文输入" : localizedName
            return InputSourceInfo(sourceID: sourceID, shortBadge: "拼", displayName: label, accentHex: "#FD685C")
        }

        if idLow.contains("tcim") || idLow.contains("zhuyin") || idLow.contains("cangjie") || nameLow.contains("注音") || nameLow.contains("倉頡") {
            let label = localizedName.isEmpty ? "繁體中文" : localizedName
            return InputSourceInfo(sourceID: sourceID, shortBadge: "繁", displayName: label, accentHex: "#FD685C")
        }

        if idLow.contains("kotoeri") || idLow.contains("japanese") || nameLow.contains("日本語") || nameLow.contains("ひらがな") {
            let label = localizedName.isEmpty ? "日本語" : localizedName
            return InputSourceInfo(sourceID: sourceID, shortBadge: "あ", displayName: label, accentHex: "#A288FF")
        }

        if idLow.contains("korean") || idLow.contains("hangul") || nameLow.contains("한국어") {
            let label = localizedName.isEmpty ? "한국어" : localizedName
            return InputSourceInfo(sourceID: sourceID, shortBadge: "한", displayName: label, accentHex: "#30D158")
        }

        if idLow.contains("abc") || idLow.contains(".us") || idLow.contains("british") || nameLow == "abc" || nameLow == "u.s." {
            return InputSourceInfo(sourceID: sourceID, shortBadge: "ABC", displayName: localizedName.isEmpty ? "英文输入" : localizedName, accentHex: "#3EACF8")
        }

        let short = String(localizedName.prefix(3)).isEmpty ? "KB" : String(localizedName.prefix(3))
        return InputSourceInfo(sourceID: sourceID, shortBadge: short, displayName: localizedName.isEmpty ? sourceID : localizedName, accentHex: "#3EACF8")
    }
}

// MARK: - Precise Island Hit-Test Geometry

public enum IslandHitGeometry {
    /// Interactive rect for enabling clicks/scrolls inside the island panel.
    /// Collapsed state has ZERO bottom/side overhang so clicks on browser tabs below never get swallowed.
    public static func interactiveRect(
        canvasWidth: CGFloat,
        activeSize: CGSize,
        topOffset: CGFloat,
        isExpanded: Bool
    ) -> CGRect {
        let centerX = canvasWidth / 2.0
        if isExpanded {
            let padX: CGFloat = 10
            let padBottom: CGFloat = 10
            return CGRect(
                x: centerX - activeSize.width / 2 - padX,
                y: max(0, topOffset - 2),
                width: activeSize.width + padX * 2,
                height: activeSize.height + padBottom + 2
            )
        } else {
            return CGRect(
                x: centerX - activeSize.width / 2,
                y: max(0, topOffset),
                width: activeSize.width,
                height: activeSize.height
            )
        }
    }

    /// Strict hover-to-expand zone while collapsed:
    /// - Zero overhang below the visible top bar (never reaches down into browser tabs/toolbars).
    /// - Slightly inset horizontally so grazing the outer notch flare shoulders doesn't false-trigger.
    /// - When a transient toast is active, returns `.null` so popups never swallow a stationary mouse.
    /// - On notched MacBooks with lyrics hanging below the notch, restricts hover-expand to the top
    ///   menu-bar/notch height (`notchHeight`) while clicking the lyrics strip still opens Music directly.
    public static func collapsedHoverExpandRect(
        canvasWidth: CGFloat,
        activeSize: CGSize,
        topOffset: CGFloat,
        hasHardwareNotch: Bool,
        hardwareNotchHeight: CGFloat,
        isNotchForm: Bool,
        hasActiveToast: Bool
    ) -> CGRect {
        guard !hasActiveToast else { return .null }
        let centerX = canvasWidth / 2.0
        let insetX: CGFloat = 4
        let width = max(44, activeSize.width - insetX * 2)
        let maxHoverHeight: CGFloat
        if hasHardwareNotch && isNotchForm {
            maxHoverHeight = min(activeSize.height, max(30, hardwareNotchHeight))
        } else {
            maxHoverHeight = min(activeSize.height, 30)
        }
        return CGRect(
            x: centerX - width / 2,
            y: max(0, topOffset),
            width: width,
            height: maxHoverHeight
        )
    }
}
