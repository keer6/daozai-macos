import Foundation
import SwiftUI
import AppKit
import Combine
import UniformTypeIdentifiers
@preconcurrency import UserNotifications
import DaozaiCore

@MainActor
public final class DaozaiViewModel: ObservableObject {
    // MARK: - Settings & Window State
    @Published public var settings: AppSettings {
        didSet {
            if !settings.enabledPages.contains(currentPage), let first = settings.enabledPages.first {
                currentPage = first
            }
            guard !previewMode else { return }
            DaozaiStorage.save(settings, to: "settings.json")
            if settings.clipboardEnabled {
                clipboardService.start()
            } else {
                clipboardService.stop()
            }
            if settings.dockUnreadEnabled {
                dockBadgeService.start()
            } else {
                dockBadgeService.stop()
                unreadBadges = []
            }
            if oldValue.aiQuotaRefreshMinutes != settings.aiQuotaRefreshMinutes {
                scheduleAIQuotaTimer()
            }
            if oldValue.mailPollSeconds != settings.mailPollSeconds {
                scheduleMailTimer()
            }
            if oldValue.language != settings.language {
                updateClockStrings()
            }
            syncGlobalHotkey()
            onSettingsChanged?()
        }
    }

    @Published public var isExpanded: Bool = false {
        didSet { updateFrameTimerRateIfNeeded() }
    }
    @Published public var isHoveringIsland: Bool = false {
        didSet { updateFrameTimerRateIfNeeded() }
    }
    @Published public var isPinnedOpen: Bool = false
    @Published public var isFullscreenActive: Bool = false
    @Published public var isOccluded: Bool = false
    @Published public var isShelfDragTargeted: Bool = false {
        didSet { updateFrameTimerRateIfNeeded() }
    }
    @Published public var didAutoExpandForDrag: Bool = false
    @Published public var keepAwakeActive: Bool = false
    @Published public var updateStatus: UpdateCheckStatus = .idle
    @Published public var updateInstallStatus: UpdateInstallStatus = .idle
    @Published public var isEditingInput: Bool = false {
        didSet {
            onKeyFocusChanged?(isEditingInput)
        }
    }
    @Published public var currentPage: IslandPage = .music
    @Published public var hasHardwareNotch: Bool = false
    @Published public var hardwareNotchWidth: CGFloat = 0
    @Published public var hardwareNotchHeight: CGFloat = 0
    @Published public var menuBarHeight: CGFloat = 28

    /// Non-published horizontal scroll regions inside the island canvas for trackpad gesture disambiguation.
    public var activeHorizontalScrollRects: [CGRect] = []

    // MARK: - Clock & Date
    @Published public var clockText: String = "09:41"
    @Published public var dateHeaderText: String = ""
    @Published public var lunarShortText: String = ""

    // MARK: - Pet & Ambient Skin
    @Published public var petEngine: PetEngine = PetEngine()
    @Published public var animationTime: Double = 0
    @Published public var normalizedCursor: CGPoint = CGPoint(x: 0.5, y: 0.5)
    @Published public var cloudTint: Color = DaozaiColors.purple

    // MARK: - Toast HUD
    @Published public var activeToast: IslandToast? = nil {
        didSet { updateFrameTimerRateIfNeeded() }
    }
    private var toastDismissTask: Task<Void, Never>?

    // MARK: - Media & Lyrics
    @Published public var nowPlaying: NowPlayingTrack = NowPlayingTrack() {
        didSet {
            if oldValue.isPlaying != nowPlaying.isPlaying {
                updateFrameTimerRateIfNeeded()
            }
            if oldValue.artworkData != nowPlaying.artworkData {
                nowPlayingArtworkImage = nowPlaying.artworkData.flatMap { NSImage(data: $0) }
            }
        }
    }
    @Published public var nowPlayingArtworkImage: NSImage? = nil
    @Published public var lyrics: ParsedLyrics = ParsedLyrics()
    @Published public var lyricsLoading: Bool = false
    @Published public var systemVolume: Double = 0.5
    @Published public var systemMuted: Bool = false
    @Published public var audioOutputDevices: [AudioOutputDevice] = []
    private var lastFetchedLyricsKey: String = ""
    private var lastArtworkKey: String = ""

    // MARK: - Pomodoro Focus
    @Published public var pomodoroRunning: Bool = false
    @Published public var pomodoroIsBreak: Bool = false
    @Published public var pomodoroRemainingSeconds: Int = 25 * 60
    @Published public var pomodoroCompletedCount: Int = 0

    // MARK: - Health (Water & Stand)
    @Published public var water: WaterState
    @Published public var healthSubTab: Int = 0 // 0 = water, 1 = stand
    @Published public var standSecondsElapsed: Int = 0

    // MARK: - Shelf & Clipboard
    @Published public var shelfItems: [ShelfItem] = []
    @Published public var clipboardEntries: [ClipboardEntry] = []
    @Published public var shelfSubTab: Int = 0 // 0 = shelf, 1 = clipboard

    // MARK: - Todos
    @Published public var todos: [TodoItem] = []

    // MARK: - Calendar
    @Published public var calendarMonth: Date = Date()
    @Published public var selectedCalendarDay: Date = Date()
    @Published public var calendarEvents: [CalendarEventItem] = []
    @Published public var calendarAuthorized: Bool = false

    // MARK: - Weather
    @Published public var weather: WeatherSnapshot? = nil
    @Published public var weatherLoading: Bool = false
    @Published public var weatherError: String? = nil

    // MARK: - Performance & Telemetry
    @Published public var performance: PerformanceSnapshot = PerformanceSnapshot()
    @Published public var performanceDetailMode: PerformanceDetailMode = .overview
    @Published public var topProcesses: [TopProcessItem] = []
    @Published public var cpuHistory: [Double] = Array(repeating: 0, count: 32)
    @Published public var gpuHistory: [Double] = Array(repeating: 0, count: 32)
    @Published public var memHistory: [Double] = Array(repeating: 0, count: 32)
    @Published public var netDownHistory: [Double] = Array(repeating: 0, count: 32)
    @Published public var diskHistory: [Double] = Array(repeating: 0, count: 32)
    @Published public var batteryPercent: Int? = nil
    @Published public var isCharging: Bool = false

    // MARK: - Wireless / Bluetooth
    @Published public var bluetoothDevices: [BluetoothDeviceInfo] = []
    @Published public var bluetoothScanning: Bool = false

    // MARK: - Messenger Dock Unread & Privacy Indicators
    @Published public var unreadBadges: [MessengerUnreadBadge] = []
    @Published public var snoozedBadgeLabels: [MessengerKind: String] = [:]
    @Published public var todayMutedMessengers: Set<MessengerKind> = []
    @Published public var accessibilityTrusted: Bool = false
    @Published public var cameraInUse: Bool = false
    @Published public var microphoneInUse: Bool = false
    @Published public var screenLocked: Bool = false {
        didSet { updateFrameTimerRateIfNeeded() }
    }

    // MARK: - v1.0.0 Workbench & Toolbox State
    @Published public var quickNotes: [QuickNoteItem] = []
    @Published public var quickTimers: [QuickTimerItem] = []
    @Published public var pickedColors: [PickedColorRecord] = []
    @Published public var workbenchSubTab: Int = 0 // 0 = command/report, 1 = notes
    @Published public var toolboxSubTab: Int = 0   // 0 = timers, 1 = world clock, 2 = color picker, 3 = shortcuts
    @Published public var icsSyncing: Bool = false

    // MARK: - v1.1.0 Focus Mode & Apple Shortcuts State
    @Published public var systemFocusState: SystemFocusState = .inactive
    @Published public var shortcutsList: [String] = []
    @Published public var shortcutsLoading: Bool = false
    @Published public var runningShortcutName: String? = nil

    // MARK: - Feature Sub-Stores (M2)
    public let aiQuotaStore: AIQuotaStore
    public let mailStore: MailStore
    public let shelfBatchStore: ShelfBatchStore

    // MARK: - Services
    private let previewMode: Bool
    private let mediaService = MediaService()
    private let weatherService = WeatherService()
    private let calendarService = CalendarService()
    private let performanceService = PerformanceService()
    private let bluetoothService = BluetoothService()
    private let clipboardService = ClipboardService()
    private let systemMonitor = SystemEventMonitor()
    private let dockBadgeService = DockBadgeService()
    private let hotkeyService = GlobalHotkeyService()
    private let updateService = UpdateService()
    private let keepAwakeService = KeepAwakeService()
    private let shortcutsService = ShortcutsService()

    // MARK: - Callbacks
    public var onSettingsChanged: (() -> Void)?
    public var onKeyFocusChanged: ((Bool) -> Void)?
    public var onOpenSettings: (() -> Void)?
    public var onOpenOnboarding: (() -> Void)?

    public var isEnglish: Bool {
        settings.language.resolvedIsEnglish
    }

    public func t(_ zh: String, _ en: String) -> String {
        isEnglish ? en : zh
    }

    public var visibleUnreadBadges: [MessengerUnreadBadge] {
        unreadBadges.filter { badge in
            if todayMutedMessengers.contains(badge.kind) { return false }
            if let snoozed = snoozedBadgeLabels[badge.kind], snoozed == badge.label { return false }
            return true
        }
    }

    public var nearestRunningQuickTimer: QuickTimerItem? {
        quickTimers.filter { $0.isRunning && $0.remainingSeconds > 0 }.min(by: { $0.remainingSeconds < $1.remainingSeconds })
    }

    // MARK: - Internal Timers & Gaze
    private var frameTimer: Timer?
    private var currentFrameInterval: TimeInterval = 0
    private var secondTimer: Timer?
    private var mediaTimer: Timer?
    private var weatherTimer: Timer?
    private var bluetoothTimer: Timer?
    private var aiQuotaTimer: Timer?
    private var mailTimer: Timer?
    private var lastFrameDate: Date = Date()
    private var targetGaze: (Double, Double) = (0, 0)
    private var lastWaterReminderAt: Date = Date()
    private var lastStandReminderAt: Date = Date()
    private var lastEventCheckAt: Date = .distantPast
    private var lastPetThermalCheckAt: Date = .distantPast
    private var cachedThermalHotUsage: Double = 0
    private var alertedCalendarEventIDs: Set<String> = []
    private var bluetoothBatteryCache = BluetoothBatteryCache()
    private var lowBatteryAlertedIDs: Set<String> = []
    private var lastDayKey: String = TodoItem.dayKey(for: Date())
    private var lastSleepAt: Date? = nil
    private var topProcessSampling: Bool = false
    private var lastHandledFreshCodeSignature: String = ""
    private var cancellables: Set<AnyCancellable> = []
    private var workspaceObservers: [NSObjectProtocol] = []

    private static let clock24Formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()
    private static let clock12Formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "h:mm"
        return f
    }()

    public init(previewMode: Bool = false) {
        self.previewMode = previewMode
        self.aiQuotaStore = AIQuotaStore(previewMode: previewMode)
        self.mailStore = MailStore(previewMode: previewMode)
        self.shelfBatchStore = ShelfBatchStore()

        if previewMode {
            let defaults = AppSettings()
            self.settings = defaults
            self.currentPage = defaults.enabledPages.first ?? .music
            self.pomodoroRemainingSeconds = defaults.focusMinutes * 60
            self.water = WaterState()
            self.shelfItems = []
            self.todos = [
                TodoItem(title: "体验岛仔 macOS 原生灵动岛", repeatRule: .none),
                TodoItem(title: "每小时喝一口水", repeatRule: .daily)
            ]
            updateClockStrings()
            return
        }

        let loadedSettings = DaozaiStorage.load(AppSettings.self, from: "settings.json") ?? AppSettings()
        self.settings = loadedSettings
        self.currentPage = loadedSettings.enabledPages.first ?? .music
        self.pomodoroRemainingSeconds = loadedSettings.focusMinutes * 60

        var loadedWater = DaozaiStorage.load(WaterState.self, from: "water.json") ?? WaterState()
        loadedWater.resetIfNewDay()
        self.water = loadedWater

        self.shelfItems = DaozaiStorage.load([ShelfItem].self, from: "shelf.json") ?? []
        var loadedTodos = DaozaiStorage.load([TodoItem].self, from: "todos.json") ?? [
            TodoItem(title: "体验岛仔 macOS 原生灵动岛", repeatRule: .none),
            TodoItem(title: "每小时喝一口水", repeatRule: .daily)
        ]
        let now = Date()
        for idx in loadedTodos.indices {
            loadedTodos[idx].resetIfNeeded(for: now)
        }
        self.todos = loadedTodos
        self.quickNotes = DaozaiStorage.load([QuickNoteItem].self, from: "notes.json") ?? []
        self.pickedColors = DaozaiStorage.load([PickedColorRecord].self, from: "colors.json") ?? []

        self.weather = weatherService.loadCached()
        self.clipboardEntries = clipboardService.entries
        self.calendarAuthorized = calendarService.authorizationGranted
        self.systemVolume = systemMonitor.volume
        self.systemMuted = systemMonitor.isMuted
        self.batteryPercent = systemMonitor.batteryPercent
        self.isCharging = systemMonitor.isCharging

        updateClockStrings()
        refreshCalendarEvents()
        bindServices()
        observeSystemSleepWake()
        startTimers()
        requestInitialData()
    }

    private func observeSystemSleepWake() {
        let nc = NSWorkspace.shared.notificationCenter
        let sleepObs = nc.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.lastSleepAt = Date()
            }
        }
        let wakeObs = nc.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let now = Date()
                if let slept = self.lastSleepAt, now.timeIntervalSince(slept) >= 15 * 60 {
                    self.standSecondsElapsed = 0
                    self.lastStandReminderAt = now
                }
                self.lastSleepAt = nil
                self.handleMidnightRolloverIfNeeded(now: now)
                self.refreshCalendarEvents()
                self.refreshWeather()
                self.refreshBluetooth()
                self.updateFrameTimerRateIfNeeded()
            }
        }
        workspaceObservers = [sleepObs, wakeObs]
    }

    // MARK: - Computed Layout Metrics

    public var currentVisualSize: CGSize {
        let dockEdge = settings.dockEdge
        let notchActive = (dockEdge == .top) && hasHardwareNotch && settings.form == .notch
        let wingH: CGFloat = settings.collapsedWingHeight > 0
            ? CGFloat(min(40, max(28, settings.collapsedWingHeight)))
            : (notchActive ? max(32, hardwareNotchHeight) : 30)

        if isExpanded {
            let base = settings.uniformExpandedSize ? IslandPage.unifiedExpandedSize : currentPage.expandedSize
            if dockEdge.isSide {
                let flarePad: CGFloat = settings.form == .notch ? 24 : 0
                let extraH: CGFloat = settings.form == .notch ? 28 : 0
                return CGSize(width: base.width + flarePad, height: base.height + extraH)
            }
            let notchFlarePad: CGFloat = settings.form == .notch ? 36 : 0
            let extraH: CGFloat = notchActive ? max(0, max(32, hardwareNotchHeight) - 22) : 0
            return CGSize(width: base.width + notchFlarePad, height: base.height + extraH)
        }

        if (settings.minimalMode || isOccluded) && activeToast == nil {
            if dockEdge.isSide {
                return CGSize(width: 14, height: isOccluded ? 56 : 64)
            }
            if notchActive {
                return CGSize(width: hardwareNotchWidth + 24, height: wingH)
            }
            return CGSize(width: settings.form == .notch ? 92 : 68, height: 14)
        }

        if dockEdge.isSide {
            if activeToast != nil {
                return CGSize(width: 36, height: 96)
            }
            return CGSize(width: 36, height: sideCollapsedHeight())
        }

        if let toast = activeToast {
            let actionExtra: CGFloat = toast.actionTitle != nil ? 58 : 0
            if notchActive {
                return CGSize(width: max(hardwareNotchWidth + 110, 310) + actionExtra, height: wingH + 30)
            }
            return CGSize(width: (settings.form == .notch ? 290 : 262) + actionExtra, height: 32)
        }

        if shouldShowCollapsedLyrics {
            if notchActive {
                let wingW = notchedCollapsedWidth(includeWaveInWing: false)
                return CGSize(width: max(wingW, 404), height: wingH + 30)
            }
            return CGSize(width: settings.form == .notch ? 344 : 312, height: 30)
        }

        if notchActive {
            return CGSize(width: notchedCollapsedWidth(includeWaveInWing: true), height: wingH)
        }

        // Non-notched display or capsule mode
        var width: CGFloat = 148
        if settings.showPet { width += 42 }
        if settings.showResidentLunar { width += 44 }
        if pomodoroRunning || nearestRunningQuickTimer != nil { width += 52 }
        if settings.showResidentWeather && weather != nil { width += 50 }
        if settings.showResidentAIQuota && aiQuotaStore.primaryResidentSummary() != nil { width += 56 }
        if settings.showResidentMailBadge && mailStore.unreadCount > 0 { width += 34 }
        if settings.showResidentPerformance { width += 62 }
        if settings.showResidentBluetooth { width += CGFloat(min(2, residentBluetoothDevices.count)) * 46 }
        if !visibleUnreadBadges.isEmpty { width += CGFloat(min(3, visibleUnreadBadges.count)) * 28 }
        if nowPlaying.isPlaying { width += (settings.showCollapsedMiniArtwork && nowPlayingArtworkImage != nil) ? 40 : 24 }
        if settings.respectSystemFocusMode && systemFocusState.isActive { width += 16 }
        if settings.privacyIndicatorsEnabled && (cameraInUse || microphoneInUse) { width += 14 }
        if keepAwakeActive { width += 18 }
        if settings.form == .notch { width += 18 }
        return CGSize(width: min(460, max(136, width)), height: settings.collapsedWingHeight > 0 ? wingH : 30)
    }

    private func sideCollapsedHeight() -> CGFloat {
        var lengths: [CGFloat] = [28] // clock
        if settings.showPet { lengths.append(24) }
        if pomodoroRunning || nearestRunningQuickTimer != nil { lengths.append(22) }
        if settings.showResidentWeather && weather != nil { lengths.append(26) }
        if nowPlaying.isPlaying { lengths.append(14) }
        if settings.showResidentMailBadge && mailStore.unreadCount > 0 { lengths.append(22) }
        if settings.showResidentAIQuota && aiQuotaStore.primaryResidentSummary() != nil { lengths.append(22) }
        if settings.showResidentPerformance { lengths.append(14) }
        if settings.showResidentBluetooth && residentBluetoothDevices.first?.primaryBattery != nil { lengths.append(22) }
        if !visibleUnreadBadges.isEmpty { lengths.append(14) }
        if keepAwakeActive { lengths.append(14) }
        if settings.privacyIndicatorsEnabled && (cameraInUse || microphoneInUse) { lengths.append(10) }

        let itemSum = lengths.reduce(0, +)
        let gaps = CGFloat(max(0, lengths.count - 1)) * 6
        return min(256, max(64, itemSum + gaps + 20))
    }

    private func notchedCollapsedWidth(includeWaveInWing: Bool) -> CGFloat {
        // Generous wing width so neither "17:44" nor "14°" ever wraps or clips
        var leftWing: CGFloat = 26
        if settings.showPet { leftWing += 44 }
        if pomodoroRunning || nearestRunningQuickTimer != nil { leftWing += 52 }
        else if settings.showResidentWeather && weather != nil { leftWing += 52 }
        if settings.showResidentAIQuota && aiQuotaStore.primaryResidentSummary() != nil { leftWing += 56 }

        var rightWing: CGFloat = 52 // "17:44" tabular single-line
        if settings.showResidentLunar { rightWing += 42 }
        if settings.showResidentPerformance { rightWing += 46 }
        if settings.showResidentBluetooth && !residentBluetoothDevices.isEmpty { rightWing += 46 }
        if settings.showResidentMailBadge && mailStore.unreadCount > 0 { rightWing += 34 }
        if includeWaveInWing && nowPlaying.isPlaying { rightWing += (settings.showCollapsedMiniArtwork && nowPlayingArtworkImage != nil) ? 40 : 26 }
        if !visibleUnreadBadges.isEmpty { rightWing += CGFloat(min(2, visibleUnreadBadges.count)) * 34 }
        if keepAwakeActive { rightWing += 18 }
        if settings.respectSystemFocusMode && systemFocusState.isActive { rightWing += 16 }
        if settings.privacyIndicatorsEnabled && (cameraInUse || microphoneInUse) { rightWing += 16 }
        rightWing += 24

        let symmetricWing = max(leftWing, rightWing, 84)
        return hardwareNotchWidth + symmetricWing * 2 + 28
    }

    public var shouldShowCollapsedLyrics: Bool {
        !isExpanded
            && settings.showIslandLyrics
            && nowPlaying.isPlaying
            && nowPlaying.hasTrack
    }

    public var currentLyricIndex: Int? {
        // Touch animationTime so SwiftUI recomputes live lyric line smoothly every frame
        let _ = animationTime
        guard nowPlaying.hasTrack, !lyrics.lines.isEmpty else { return nil }
        let pos = nowPlaying.estimatedPosition(at: Date())
        return lyrics.activeIndex(at: pos, offset: settings.lyricsOffsetSeconds)
    }

    public var currentLyricText: String? {
        if let idx = currentLyricIndex, lyrics.lines.indices.contains(idx) {
            return lyrics.lines[idx].text
        }
        if nowPlaying.hasTrack {
            return nowPlaying.artist.isEmpty
                ? "♪ \(nowPlaying.title)"
                : "♪ \(nowPlaying.title) - \(nowPlaying.artist)"
        }
        return nil
    }

    public var pomodoroTotalSeconds: Int {
        max(60, (pomodoroIsBreak ? settings.breakMinutes : settings.focusMinutes) * 60)
    }

    public var pomodoroProgress: Double {
        let total = Double(pomodoroTotalSeconds)
        return max(0, min(1, 1.0 - Double(pomodoroRemainingSeconds) / total))
    }

    public var pomodoroFormatted: String {
        let mins = pomodoroRemainingSeconds / 60
        let secs = pomodoroRemainingSeconds % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    public var enabledPages: [IslandPage] {
        let ordered = settings.pageOrder.filter { settings.enabledPages.contains($0) }
        return ordered.isEmpty ? [.music] : ordered
    }

    public var residentBluetoothDevices: [BluetoothDeviceInfo] {
        bluetoothDevices.filter { $0.connected && $0.primaryBattery != nil }
    }

    // MARK: - Page Ordering & Visibility

    public func togglePageEnabled(_ page: IslandPage, enabled: Bool) {
        if enabled {
            if !settings.enabledPages.contains(page) {
                var next = settings.enabledPages
                next.append(page)
                settings.enabledPages = settings.pageOrder.filter { next.contains($0) }
            }
        } else if settings.enabledPages.count > 1 {
            settings.enabledPages.removeAll { $0 == page }
        }
    }

    public func movePage(_ page: IslandPage, toIndex targetIndex: Int) {
        var order = settings.pageOrder
        for p in IslandPage.allCases where !order.contains(p) {
            order.append(p)
        }
        guard let fromIdx = order.firstIndex(of: page) else { return }
        let clamped = max(0, min(order.count - 1, targetIndex))
        guard fromIdx != clamped else { return }
        let item = order.remove(at: fromIdx)
        order.insert(item, at: clamped)
        settings.pageOrder = order
        settings.enabledPages = order.filter { settings.enabledPages.contains($0) }
    }

    public func movePage(_ page: IslandPage, by delta: Int) {
        guard let idx = settings.pageOrder.firstIndex(of: page) else { return }
        movePage(page, toIndex: idx + delta)
    }

    public func resetPageOrder() {
        settings.pageOrder = IslandPage.allCases
        settings.enabledPages = IslandPage.allCases.filter { settings.enabledPages.contains($0) }
    }

    // MARK: - Island Navigation & Expand/Collapse

    public func expand() {
        guard !isExpanded else { return }
        withAnimation(.spring(response: 0.22, dampingFraction: 0.80)) {
            isExpanded = true
        }
    }

    public func collapse() {
        guard isExpanded else { return }
        isEditingInput = false
        withAnimation(.spring(response: 0.18, dampingFraction: 0.92)) {
            isExpanded = false
        }
    }

    public func toggleExpand() {
        if isExpanded {
            isPinnedOpen = false
            collapse()
        } else {
            expand()
        }
    }

    public func selectPage(_ page: IslandPage) {
        guard enabledPages.contains(page) else { return }
        if page != .performance && performanceDetailMode != .overview {
            performanceDetailMode = .overview
        }
        if page == .music {
            refreshAudioOutputs()
        }
        withAnimation(.spring(response: 0.30, dampingFraction: 0.80)) {
            currentPage = page
        }
    }

    public func openPage(_ page: IslandPage) {
        if enabledPages.contains(page) {
            selectPage(page)
        }
        expand()
    }

    public func openSettings() {
        onOpenSettings?()
    }

    public func copyVerificationCode(_ code: String) {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(trimmed, forType: .string)
        showToast(IslandToast(
            icon: "key.fill",
            title: "已复制验证码",
            detail: trimmed,
            accentHex: "#30D158",
            duration: 2.2
        ))
    }

    public func expandForFileDrag() {
        if !isExpanded {
            didAutoExpandForDrag = true
            openPage(.shelf)
            shelfSubTab = 0
        } else if currentPage != .shelf {
            selectPage(.shelf)
            shelfSubTab = 0
        }
    }

    public func collapseIfAutoExpandedForDrag() {
        guard didAutoExpandForDrag else { return }
        didAutoExpandForDrag = false
        if !isPinnedOpen && !settings.keepOpenOnShelfDrop {
            collapse()
        }
    }

    public func nextPage() {
        let pages = enabledPages
        guard let idx = pages.firstIndex(of: currentPage), pages.count > 1 else { return }
        selectPage(pages[(idx + 1) % pages.count])
    }

    public func previousPage() {
        let pages = enabledPages
        guard let idx = pages.firstIndex(of: currentPage), pages.count > 1 else { return }
        selectPage(pages[(idx - 1 + pages.count) % pages.count])
    }

    public func updatePointer(localPoint: CGPoint, canvasWidth: CGFloat) {
        let size = currentVisualSize
        let dockEdge = settings.dockEdge
        let canvasHeight = IslandWindowController.canvasSize(for: dockEdge).height
        let centerX: CGFloat
        let centerY: CGFloat
        switch dockEdge {
        case .top:
            centerX = canvasWidth / 2.0
            centerY = max(16.0, size.height / 2.0)
        case .left:
            centerX = size.width / 2.0
            centerY = canvasHeight / 2.0
        case .right:
            centerX = canvasWidth - size.width / 2.0
            centerY = canvasHeight / 2.0
        }
        let dx = Double(localPoint.x - centerX)
        let dy = Double(localPoint.y - centerY)
        targetGaze = PetEngine.pointerGaze(dx: dx, dy: dy)

        let nx = (localPoint.x - (centerX - size.width / 2)) / max(1, size.width)
        let ny = (localPoint.y - (centerY - size.height / 2)) / max(1, size.height)
        if nx >= -0.2 && nx <= 1.2 && ny >= -0.2 && ny <= 1.2 {
            normalizedCursor = CGPoint(x: max(0, min(1, nx)), y: max(0, min(1, ny)))
        }
    }

    // MARK: - Toast HUD & Meeting Quiet Mode

    /// Returns the currently active scheduled calendar event that includes a video meeting link.
    public var activeMeetingEvent: CalendarEventItem? {
        let now = Date()
        return calendarEvents.first { ev in
            !ev.isAllDay
                && ev.meetingURL != nil
                && ev.startDate <= now
                && ev.endDate > now
        }
    }

    /// True when meeting quiet mode OR macOS Focus/DND mode should suppress non-critical alerts.
    public var isInMeetingQuietMode: Bool {
        if settings.respectSystemFocusMode && systemFocusState.isActive {
            return true
        }
        guard settings.autoQuietDuringMeetings else { return false }
        return activeMeetingEvent != nil || cameraInUse || microphoneInUse
    }

    public var aiTextAssistEndpoint: AITextAssistEndpoint? {
        AITextAssistPlanner.resolveEndpoint(from: aiQuotaStore.accounts)
    }

    public var displayedTodos: [TodoItem] {
        TodoReminderHelper.sorted(todos, byReminder: settings.sortTodosByReminder)
    }

    public func openMeetingURL(_ urlString: String) {
        guard let url = URL(string: urlString),
              url.scheme?.lowercased() == "https"
        else { return }
        NSWorkspace.shared.open(url)
    }

    public func performToastAction(_ toast: IslandToast) {
        if let urlStr = toast.actionURL {
            openMeetingURL(urlStr)
            dismissToast()
        } else if let copyText = toast.actionCopyText {
            copyVerificationCode(copyText)
        }
    }

    public func dismissToast() {
        toastDismissTask?.cancel()
        withAnimation(.spring(response: 0.22, dampingFraction: 0.90)) {
            activeToast = nil
        }
    }

    public func showToast(_ toast: IslandToast) {
        toastDismissTask?.cancel()
        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
            activeToast = toast
        }
        toastDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(toast.duration))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(.spring(response: 0.26, dampingFraction: 0.90)) {
                    if self?.activeToast?.id == toast.id {
                        self?.activeToast = nil
                    }
                }
            }
        }
    }

    public func toggleClickThrough() {
        settings.clickThroughEnabled.toggle()
        if settings.clickThroughEnabled && isExpanded {
            isPinnedOpen = false
            collapse()
        }
        showToast(IslandToast(
            icon: settings.clickThroughEnabled ? "cursorarrow.click.badge.clock" : "cursorarrow.rays",
            title: settings.clickThroughEnabled ? "鼠标穿透已开启" : "鼠标穿透已关闭",
            detail: settings.clickThroughEnabled ? "可用快捷键或菜单栏恢复交互" : "已恢复正常悬停与点击",
            accentHex: settings.clickThroughEnabled ? "#FFC43D" : "#3EACF8",
            duration: 2.6
        ))
    }

    // MARK: - Media Actions

    public func mediaTogglePlayPause() {
        mediaService.togglePlayPause(sourceApp: nowPlaying.sourceApp)
        nowPlaying.isPlaying.toggle()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.pollMedia()
        }
    }

    public func mediaNext() {
        mediaService.nextTrack(sourceApp: nowPlaying.sourceApp)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            self?.pollMedia()
        }
    }

    public func mediaPrevious() {
        mediaService.previousTrack(sourceApp: nowPlaying.sourceApp)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            self?.pollMedia()
        }
    }

    public func mediaSeek(to seconds: Double) {
        nowPlaying.position = seconds
        nowPlaying.sampledAt = Date()
        mediaService.seek(sourceApp: nowPlaying.sourceApp, to: seconds)
    }

    public func activateMediaPlayer() {
        MediaService.activatePlayer(sourceApp: nowPlaying.sourceApp)
    }

    public func adjustLyricsOffset(by delta: Double) {
        let next = max(-5.0, min(5.0, ((settings.lyricsOffsetSeconds + delta) * 10).rounded() / 10))
        settings.lyricsOffsetSeconds = next
    }

    public func resetLyricsOffset() {
        settings.lyricsOffsetSeconds = 0.0
    }

    public func refreshAudioOutputs() {
        audioOutputDevices = AudioOutputService.listOutputDevices()
    }

    public func selectAudioOutput(_ device: AudioOutputDevice) {
        guard AudioOutputService.setDefaultOutputDevice(id: device.id) else { return }
        refreshAudioOutputs()
        let (vol, muted) = SystemEventMonitor.readSystemVolume()
        systemVolume = vol
        systemMuted = muted
        showToast(IslandToast(
            icon: device.transportKind.symbolName,
            title: "音频输出已切换",
            detail: device.name,
            accentHex: "#3EACF8",
            duration: 2.2
        ))
    }

    // MARK: - Keep-Awake (Caffeinate) & Performance Drill-Down

    public func toggleKeepAwake() {
        keepAwakeActive = keepAwakeService.toggle()
        onSettingsChanged?()
        showToast(IslandToast(
            icon: keepAwakeActive ? "cup.and.saucer.fill" : "moon.zzz.fill",
            title: keepAwakeActive ? "保持亮屏已开启" : "已恢复自动休眠",
            detail: keepAwakeActive ? "屏幕不会自动息屏" : "防休眠已关闭",
            accentHex: keepAwakeActive ? "#FFC43D" : "#8E8E99",
            duration: 2.2
        ))
    }

    public func releaseKeepAwake() {
        keepAwakeActive = keepAwakeService.setEnabled(false)
    }

    public func openPerformanceDrillDown(_ mode: PerformanceDetailMode) {
        performanceDetailMode = mode
        if mode != .overview {
            refreshTopProcesses()
        }
    }

    public func refreshTopProcesses() {
        guard performanceDetailMode != .overview, !topProcessSampling else { return }
        let sortByCPU = (performanceDetailMode == .topCPU)
        topProcessSampling = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let sampled = PerformanceService.sampleTopProcesses(sortByCPU: sortByCPU, limit: 5)
            Task { @MainActor in
                guard let self else { return }
                self.topProcesses = sampled
                self.topProcessSampling = false
            }
        }
    }

    public func setVolume(_ value: Double) {
        systemVolume = value
        systemMuted = false
        SystemEventMonitor.setSystemVolume(value)
    }

    public func toggleMute() {
        SystemEventMonitor.toggleMute()
        let (v, m) = SystemEventMonitor.readSystemVolume()
        systemVolume = v
        systemMuted = m
    }

    // MARK: - Pomodoro Actions

    public func togglePomodoro() {
        pomodoroRunning.toggle()
        if pomodoroRunning && pomodoroRemainingSeconds <= 0 {
            pomodoroRemainingSeconds = pomodoroTotalSeconds
        }
    }

    public func resetPomodoro() {
        pomodoroRunning = false
        pomodoroRemainingSeconds = pomodoroTotalSeconds
    }

    public func switchPomodoroMode(isBreak: Bool) {
        pomodoroIsBreak = isBreak
        pomodoroRunning = false
        pomodoroRemainingSeconds = pomodoroTotalSeconds
    }

    // MARK: - Health Actions

    public func drinkWater() {
        water.drink(ml: settings.waterCupML)
        DaozaiStorage.save(water, to: "water.json")
        lastWaterReminderAt = Date()
        petEngine.react(.satisfied, duration: 2.6)
        let pct = Int(round(Double(water.consumedML) / Double(max(1, settings.waterGoalML)) * 100))
        showToast(IslandToast(
            icon: "drop.fill",
            title: "已饮水 +\(settings.waterCupML) ml",
            detail: "今日进度 \(pct)%",
            accentHex: "#3EACF8"
        ))
    }

    public func undoLastWater() {
        water.undoLast()
        DaozaiStorage.save(water, to: "water.json")
    }

    public func resetStandTimer() {
        standSecondsElapsed = 0
        lastStandReminderAt = Date()
        petEngine.react(.happy, duration: 2.4)
        showToast(IslandToast(
            icon: "figure.walk",
            title: "活动一下",
            detail: "久坐计时已重置",
            accentHex: "#46C87D"
        ))
    }

    // MARK: - Shelf & Clipboard Actions

    public func addShelfFiles(_ urls: [URL]) {
        didAutoExpandForDrag = false
        var added = 0
        for url in urls {
            let path = url.path
            guard !shelfItems.contains(where: { $0.path == path }) else { continue }
            shelfItems.insert(ShelfItem(path: path), at: 0)
            added += 1
        }
        if added > 0 {
            DaozaiStorage.save(shelfItems, to: "shelf.json")
            petEngine.react(.happy, duration: 2.0)
            if settings.keepOpenOnShelfDrop {
                isPinnedOpen = true
            }
        }
    }

    public func pickShelfFiles() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "放入置物架"
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK {
            addShelfFiles(panel.urls)
        }
    }

    public func openShelfItem(_ item: ShelfItem) {
        NSWorkspace.shared.open(item.url)
    }

    public func revealShelfItem(_ item: ShelfItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    public func removeShelfItem(_ item: ShelfItem) {
        shelfItems.removeAll { $0.id == item.id }
        DaozaiStorage.save(shelfItems, to: "shelf.json")
    }

    public func removeShelfItems(ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        shelfItems.removeAll { ids.contains($0.id) }
        DaozaiStorage.save(shelfItems, to: "shelf.json")
    }

    public func moveShelfItem(_ item: ShelfItem, by delta: Int) {
        guard let fromIdx = shelfItems.firstIndex(where: { $0.id == item.id }) else { return }
        let targetIdx = max(0, min(shelfItems.count - 1, fromIdx + delta))
        guard fromIdx != targetIdx else { return }
        let moved = shelfItems.remove(at: fromIdx)
        shelfItems.insert(moved, at: targetIdx)
        DaozaiStorage.save(shelfItems, to: "shelf.json")
    }

    public func clearShelf() {
        shelfItems.removeAll()
        DaozaiStorage.save(shelfItems, to: "shelf.json")
    }

    public func airdropShelfItems(_ items: [ShelfItem]) {
        let urls = items.filter(\.exists).map(\.url)
        guard !urls.isEmpty else {
            showToast(IslandToast(icon: "exclamationmark.triangle", title: "文件不存在", detail: "请重新拖入文件", accentHex: "#FF8A3D", duration: 2.0))
            return
        }
        guard let service = NSSharingService(named: .sendViaAirDrop) else {
            showToast(IslandToast(icon: "wifi.slash", title: "隔空投送不可用", detail: "请确认已开启 Wi-Fi 与蓝牙", accentHex: "#FF8A3D", duration: 2.4))
            return
        }
        NSApp.activate(ignoringOtherApps: true)
        service.perform(withItems: urls)
    }

    public func copyClipboardEntry(_ entry: ClipboardEntry) {
        clipboardService.copyEntryToPasteboard(entry)
        showToast(IslandToast(
            icon: entry.isImage ? "photo.on.rectangle.angled" : "doc.on.clipboard.fill",
            title: entry.isImage ? "已复制图片" : "已重新复制",
            detail: String(entry.text.prefix(18)),
            accentHex: "#A288FF",
            duration: 1.8
        ))
    }

    public func togglePinClipboard(_ entry: ClipboardEntry) {
        clipboardService.togglePin(entry.id)
    }

    public func removeClipboardEntry(_ entry: ClipboardEntry) {
        clipboardService.remove(entry.id)
    }

    public func clearUnpinnedClipboard() {
        clipboardService.clearUnpinned()
    }

    // MARK: - Todo Actions

    public func addTodo(title: String, repeatRule: TodoRepeat, weekdays: [Int] = [], reminderTimeMinutes: Int? = nil) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        todos.insert(
            TodoItem(
                title: trimmed,
                repeatRule: repeatRule,
                repeatWeekdays: weekdays,
                reminderTimeMinutes: reminderTimeMinutes
            ),
            at: 0
        )
        DaozaiStorage.save(todos, to: "todos.json")
    }

    public func toggleTodo(_ item: TodoItem) {
        guard let idx = todos.firstIndex(where: { $0.id == item.id }) else { return }
        todos[idx].completed.toggle()
        if todos[idx].completed {
            todos[idx].lastCompletedDayKey = TodoItem.dayKey(for: Date())
            petEngine.react(.happy, duration: 2.2)
        }
        DaozaiStorage.save(todos, to: "todos.json")
    }

    public func removeTodo(_ item: TodoItem) {
        todos.removeAll { $0.id == item.id }
        DaozaiStorage.save(todos, to: "todos.json")
    }

    public func moveTodo(_ item: TodoItem, by delta: Int) {
        guard let fromIdx = todos.firstIndex(where: { $0.id == item.id }) else { return }
        let targetIdx = max(0, min(todos.count - 1, fromIdx + delta))
        guard fromIdx != targetIdx else { return }
        let moved = todos.remove(at: fromIdx)
        todos.insert(moved, at: targetIdx)
        DaozaiStorage.save(todos, to: "todos.json")
    }

    public func clearCompletedTodos() {
        let before = todos.count
        todos.removeAll(where: \.completed)
        if todos.count != before {
            DaozaiStorage.save(todos, to: "todos.json")
        }
    }

    @discardableResult
    public func addTodosFromExtractedLines(_ lines: [String]) -> Int {
        var added = 0
        for line in lines.reversed() {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  !todos.contains(where: { $0.title.caseInsensitiveCompare(trimmed) == .orderedSame && !$0.completed })
            else { continue }
            todos.insert(TodoItem(title: trimmed, repeatRule: .none), at: 0)
            added += 1
        }
        if added > 0 {
            DaozaiStorage.save(todos, to: "todos.json")
            petEngine.react(.happy, duration: 2.0)
            showToast(IslandToast(
                icon: "checklist",
                title: "已添加 \(added) 条待办",
                detail: "可在待办清单页查看",
                accentHex: "#30D158",
                duration: 2.4
            ))
        }
        return added
    }

    // MARK: - Calendar Actions

    public func requestCalendarPermission() {
        Task {
            let granted = await calendarService.requestSystemCalendarAccess()
            self.calendarAuthorized = granted
            self.refreshCalendarEvents()
        }
    }

    public func refreshCalendarEvents() {
        calendarEvents = calendarService.events(inMonth: calendarMonth)
    }

    public func addLocalCalendarEvent(title: String, startDate: Date, isAllDay: Bool = false) {
        calendarService.addLocalEvent(title: title, startDate: startDate, isAllDay: isAllDay)
        refreshCalendarEvents()
        petEngine.react(.happy, duration: 2.0)
    }

    public func deleteLocalCalendarEvent(_ item: CalendarEventItem) {
        calendarService.deleteLocalEvent(eventItemID: item.id)
        refreshCalendarEvents()
    }

    public func shiftCalendarMonth(by delta: Int) {
        if let next = Calendar.current.date(byAdding: .month, value: delta, to: calendarMonth) {
            calendarMonth = next
            refreshCalendarEvents()
        }
    }

    // MARK: - Weather Actions

    public func selectWeatherCity(_ query: String) {
        settings.weatherCity = query.trimmingCharacters(in: .whitespacesAndNewlines)
        refreshWeather()
    }

    public func addAndSelectWeatherCity(_ city: String) {
        let trimmed = city.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var list = settings.savedWeatherCities
        list.removeAll { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        list.insert(trimmed, at: 0)
        if list.count > 5 { list = Array(list.prefix(5)) }
        settings.savedWeatherCities = list
        settings.weatherCity = trimmed
        refreshWeather()
    }

    public func removeSavedWeatherCity(_ city: String) {
        settings.savedWeatherCities.removeAll { $0.caseInsensitiveCompare(city) == .orderedSame }
        if settings.weatherCity.caseInsensitiveCompare(city) == .orderedSame {
            settings.weatherCity = ""
            refreshWeather()
        }
    }

    public func refreshWeather() {
        guard !previewMode, !screenLocked, !weatherLoading else { return }
        weatherLoading = true
        weatherError = nil
        let query = settings.weatherCity
        let provider = settings.weatherProvider
        let qweatherHost = settings.qweatherHost
        let qweatherKeySlot = settings.qweatherKeySlot
        Task {
            let result = await weatherService.fetchWeather(
                cityQuery: query,
                provider: provider,
                qweatherHost: qweatherHost,
                qweatherKeySlot: qweatherKeySlot
            )
            self.weatherLoading = false
            switch result {
            case .success(let snap):
                self.weather = snap
                self.weatherError = nil
            case .failure(let err):
                self.weatherError = err.localizedDescription
            }
        }
    }

    // MARK: - Bluetooth Actions

    public func refreshBluetooth() {
        guard !previewMode, !screenLocked, !bluetoothScanning else { return }
        bluetoothScanning = true
        bluetoothService.scanDevices { [weak self] scanned in
            Task { @MainActor in
                guard let self else { return }
                let now = Date()
                let (devices, toastCandidates) = self.bluetoothBatteryCache.merge(scanned: scanned, now: now)

                if self.settings.bluetoothConnectToast && !self.screenLocked,
                   let first = toastCandidates.first {
                    let detail: String
                    if let pct = first.primaryBattery {
                        detail = "已连接 · 电量 \(pct)%"
                    } else {
                        detail = "蓝牙已连接"
                    }
                    self.showToast(IslandToast(
                        icon: first.kind.sfSymbol,
                        title: first.name,
                        detail: detail,
                        progress: first.primaryBattery.map { Double($0) / 100.0 },
                        accentHex: "#30D158",
                        duration: 3.2
                    ))
                }
                if self.settings.bluetoothLowBatteryAlert && !self.screenLocked {
                    for dev in devices {
                        guard let pct = dev.primaryBattery else { continue }
                        if pct > 25 {
                            self.lowBatteryAlertedIDs.remove(dev.id)
                        } else if pct <= 20 && !self.lowBatteryAlertedIDs.contains(dev.id) {
                            self.lowBatteryAlertedIDs.insert(dev.id)
                            self.showToast(IslandToast(
                                icon: dev.kind.sfSymbol,
                                title: "\(dev.name) 电量偏低",
                                detail: "剩余 \(pct)% · 请及时充电",
                                progress: Double(pct) / 100.0,
                                accentHex: "#FF8A3D",
                                duration: self.settings.externalToastDuration
                            ))
                            self.sendLocalNotification(title: "\(dev.name) 电量偏低", body: "剩余电量仅 \(pct)%，请及时充电。")
                            break
                        }
                    }
                }
                self.bluetoothDevices = devices
                self.bluetoothScanning = false
            }
        }
    }

    // MARK: - Messenger Dock Badges & Hotkey Actions

    public func requestAccessibilityPermission() {
        dockBadgeService.requestAccessibilityPermission()
        accessibilityTrusted = dockBadgeService.checkAccessibilityStatus()
    }

    public func activateMessenger(_ kind: MessengerKind) {
        dockBadgeService.activateMessenger(kind)
    }

    public func snoozeMessengerBadge(_ badge: MessengerUnreadBadge) {
        snoozedBadgeLabels[badge.kind] = badge.label
        showToast(IslandToast(
            icon: "bell.slash",
            title: t("已忽略 \(badge.kind.displayName) 当前未读", "Snoozed \(badge.kind.displayName)"),
            detail: t("有新消息时自动恢复提示", "Will reappear on new messages"),
            accentHex: "#8E8E99",
            duration: 2.0
        ))
    }

    public func muteMessengerForToday(_ kind: MessengerKind) {
        todayMutedMessengers.insert(kind)
        showToast(IslandToast(
            icon: "moon.fill",
            title: t("\(kind.displayName) 今日免打扰", "Muted \(kind.displayName) today"),
            detail: t("次日零点自动恢复", "Resets at midnight"),
            accentHex: "#A288FF",
            duration: 2.2
        ))
    }

    // MARK: - Workbench Actions (Natural Commands, Daily Report & Quick Notes)

    @discardableResult
    public func executeNaturalCommand(_ raw: String) -> Bool {
        guard let action = NaturalCommandParser.parse(raw) else { return false }
        switch action {
        case .addTodo(let title, let rule):
            let todayWD = Calendar.current.component(.weekday, from: Date())
            addTodo(title: title, repeatRule: rule, weekdays: rule == .weekly ? [todayWD] : [])
            showToast(IslandToast(
                icon: "checkmark.circle.fill",
                title: t("已记入待办", "Todo Added"),
                detail: title,
                accentHex: "#30D158",
                duration: 2.2
            ))
        case .addCalendarEvent(let title, let startDate):
            addLocalCalendarEvent(title: title, startDate: startDate)
            let tf = Self.clock24Formatter.string(from: startDate)
            showToast(IslandToast(
                icon: "calendar.badge.plus",
                title: t("已新建日程 \(tf)", "Event Created \(tf)"),
                detail: title,
                accentHex: "#3EACF8",
                duration: 2.4
            ))
        case .startTimer(let minutes, let label):
            addAndStartQuickTimer(minutes: minutes, label: label)
        case .switchSkin(let skin):
            settings.skin = skin
            showToast(IslandToast(
                icon: "paintbrush.fill",
                title: t("已切换皮肤", "Skin Updated"),
                detail: skin.displayName(english: isEnglish),
                accentHex: "#A288FF",
                duration: 2.0
            ))
        case .toggleKeepAwake:
            toggleKeepAwake()
        case .toggleClickThrough:
            toggleClickThrough()
        case .generateDailyReport:
            _ = generateAndCopyDailyReport()
        case .openSettings:
            openSettings()
        }
        return true
    }

    public func buildDailyReportMarkdown() -> String {
        DailyReportGenerator.generateMarkdown(
            date: Date(),
            todos: todos,
            todayEvents: calendarEvents,
            pomodoroCount: pomodoroCompletedCount,
            waterML: water.consumedML,
            waterGoalML: settings.waterGoalML,
            english: isEnglish
        )
    }

    @discardableResult
    public func generateAndCopyDailyReport() -> String {
        let md = buildDailyReportMarkdown()
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(md, forType: .string)
        petEngine.react(.happy, duration: 2.2)
        showToast(IslandToast(
            icon: "doc.text.fill",
            title: t("已生成并复制今日日报", "Daily Report Copied"),
            detail: t("Markdown 格式已存入剪贴板", "Markdown copied to clipboard"),
            accentHex: "#FFC43D",
            duration: 2.4
        ))
        return md
    }

    public func addQuickNote(_ content: String) {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        quickNotes.insert(QuickNoteItem(content: trimmed), at: 0)
        sortAndSaveQuickNotes()
    }

    public func togglePinQuickNote(_ note: QuickNoteItem) {
        guard let idx = quickNotes.firstIndex(where: { $0.id == note.id }) else { return }
        quickNotes[idx].pinned.toggle()
        sortAndSaveQuickNotes()
    }

    public func removeQuickNote(_ note: QuickNoteItem) {
        quickNotes.removeAll { $0.id == note.id }
        DaozaiStorage.save(quickNotes, to: "notes.json")
    }

    public func copyQuickNote(_ note: QuickNoteItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(note.content, forType: .string)
        showToast(IslandToast(
            icon: "doc.on.clipboard.fill",
            title: t("已复制便签", "Note Copied"),
            detail: String(note.content.prefix(20)),
            accentHex: "#FFC43D",
            duration: 1.8
        ))
    }

    private func sortAndSaveQuickNotes() {
        quickNotes.sort { lhs, rhs in
            if lhs.pinned != rhs.pinned { return lhs.pinned }
            return lhs.updatedAt > rhs.updatedAt
        }
        DaozaiStorage.save(quickNotes, to: "notes.json")
    }

    // MARK: - Toolbox Actions (Quick Timers, World Clock & Native Screen Color Sampler)

    public func addAndStartQuickTimer(minutes: Int, label: String? = nil) {
        let clamped = max(1, min(240, minutes))
        let resolvedLabel = (label?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
            ?? t("\(clamped) 分钟倒计时", "\(clamped)m Timer")
        let timer = QuickTimerItem(label: resolvedLabel, totalSeconds: clamped * 60, isRunning: true)
        quickTimers.insert(timer, at: 0)
        if quickTimers.count > 6 {
            quickTimers = Array(quickTimers.prefix(6))
        }
        showToast(IslandToast(
            icon: "timer",
            title: t("倒计时已开始", "Timer Started"),
            detail: "\(resolvedLabel) (\(clamped)m)",
            accentHex: "#66DBFF",
            duration: 2.0
        ))
    }

    public func toggleQuickTimer(_ timer: QuickTimerItem) {
        guard let idx = quickTimers.firstIndex(where: { $0.id == timer.id }) else { return }
        if quickTimers[idx].remainingSeconds <= 0 {
            quickTimers[idx].remainingSeconds = quickTimers[idx].totalSeconds
        }
        quickTimers[idx].isRunning.toggle()
    }

    public func resetQuickTimer(_ timer: QuickTimerItem) {
        guard let idx = quickTimers.firstIndex(where: { $0.id == timer.id }) else { return }
        quickTimers[idx].isRunning = false
        quickTimers[idx].remainingSeconds = quickTimers[idx].totalSeconds
    }

    public func removeQuickTimer(_ timer: QuickTimerItem) {
        quickTimers.removeAll { $0.id == timer.id }
    }

    public func toggleWorldClockCity(_ city: WorldClockCity) {
        if settings.worldClockCities.contains(where: { $0.timeZoneIdentifier == city.timeZoneIdentifier }) {
            if settings.worldClockCities.count > 1 {
                settings.worldClockCities.removeAll { $0.timeZoneIdentifier == city.timeZoneIdentifier }
            }
        } else {
            if settings.worldClockCities.count >= 6 {
                settings.worldClockCities.removeLast()
            }
            settings.worldClockCities.append(city)
        }
    }

    /// Launches macOS built-in `NSColorSampler` eye-dropper (zero screen-recording permission required).
    public func pickScreenColor() {
        let sampler = NSColorSampler()
        sampler.show { [weak self] selected in
            guard let selected, let rgb = selected.usingColorSpace(.sRGB) else { return }
            let record = PickedColorRecord(
                red: Double(rgb.redComponent),
                green: Double(rgb.greenComponent),
                blue: Double(rgb.blueComponent)
            )
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.pickedColors.removeAll { $0.hex == record.hex }
                self.pickedColors.insert(record, at: 0)
                if self.pickedColors.count > 8 {
                    self.pickedColors = Array(self.pickedColors.prefix(8))
                }
                DaozaiStorage.save(self.pickedColors, to: "colors.json")
                self.copyColorText(record.hex, label: "HEX")
            }
        }
    }

    public func copyColorText(_ text: String, label: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        showToast(IslandToast(
            icon: "eyedropper.halffull",
            title: t("已复制颜色 (\(label))", "Copied Color (\(label))"),
            detail: text,
            accentHex: text.hasPrefix("#") ? text : "#66DBFF",
            duration: 2.0
        ))
    }

    // MARK: - ICS Calendar Subscriptions

    public func refreshICSSubscriptions() {
        guard !previewMode, !icsSyncing else { return }
        let subs = settings.icsSubscriptions
        guard subs.contains(where: \.enabled) else { return }
        icsSyncing = true
        Task {
            await calendarService.refreshICSSubscriptions(subs)
            self.icsSyncing = false
            self.refreshCalendarEvents()
        }
    }

    @discardableResult
    public func addICSSubscription(name: String, urlString: String, colorHex: String = "#A288FF") -> Bool {
        guard let normalized = ICSParser.validateSubscriptionURL(urlString) else { return false }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = trimmedName.isEmpty ? (normalized.host ?? "ICS 日历") : trimmedName
        settings.icsSubscriptions.append(ICSSubscription(name: title, urlString: normalized.absoluteString, colorHex: colorHex))
        refreshICSSubscriptions()
        return true
    }

    public func removeICSSubscription(id: UUID) {
        settings.icsSubscriptions.removeAll { $0.id == id }
        Task {
            await calendarService.refreshICSSubscriptions(settings.icsSubscriptions)
            self.refreshCalendarEvents()
        }
    }

    public func toggleICSSubscription(id: UUID) {
        guard let idx = settings.icsSubscriptions.firstIndex(where: { $0.id == id }) else { return }
        settings.icsSubscriptions[idx].enabled.toggle()
        Task {
            await calendarService.refreshICSSubscriptions(settings.icsSubscriptions)
            self.refreshCalendarEvents()
        }
    }

    // MARK: - Verified In-App Update & Config Backup Export/Import

    public func installAvailableUpdate(_ info: ReleaseInfo) {
        if case .downloading = updateInstallStatus { return }
        if case .verifying = updateInstallStatus { return }
        if case .installing = updateInstallStatus { return }
        updateInstallStatus = .downloading(t("正在准备下载…", "Preparing download…"))
        Task { [weak self] in
            guard let self else { return }
            await self.updateService.downloadAndInstall(info) { [weak self] status in
                Task { @MainActor in
                    self?.updateInstallStatus = status
                }
            }
        }
    }

    public func exportBackupToFile() -> String? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "daozai-backup-\(TodoItem.dayKey(for: Date())).json"
        panel.prompt = t("导出配置备份", "Export Backup")
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return nil }

        let envelope = DaozaiBackupEnvelope(
            settings: settings,
            todos: todos,
            quickNotes: quickNotes,
            localCalendarEvents: calendarService.localEvents
        ).sanitizedForExport()

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        do {
            let data = try encoder.encode(envelope)
            try data.write(to: url, options: .atomic)
            showToast(IslandToast(
                icon: "square.and.arrow.up.fill",
                title: t("配置备份已导出", "Backup Exported"),
                detail: url.lastPathComponent,
                accentHex: "#30D158",
                duration: 2.4
            ))
            return t("已导出到 \(url.lastPathComponent)（不含钥匙串密钥）", "Exported to \(url.lastPathComponent) (Keychain secrets excluded)")
        } catch {
            return t("导出失败：\(error.localizedDescription)", "Export failed: \(error.localizedDescription)")
        }
    }

    public func importBackupFromFile() -> String? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = t("恢复配置备份", "Import Backup")
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return nil }

        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            var restored = try decoder.decode(DaozaiBackupEnvelope.self, from: data)
            // Preserve local machine's Keychain QWeather slot so restoring doesn't wipe local credentials
            restored.settings.qweatherKeySlot = settings.qweatherKeySlot
            restored.settings.hasCompletedOnboarding = true
            settings = restored.settings
            todos = restored.todos
            quickNotes = restored.quickNotes
            DaozaiStorage.save(todos, to: "todos.json")
            DaozaiStorage.save(quickNotes, to: "notes.json")
            for ev in restored.localCalendarEvents where !calendarService.localEvents.contains(where: { $0.id == ev.id }) {
                let durMins = max(15, Int(ev.endDate.timeIntervalSince(ev.startDate) / 60.0))
                calendarService.addLocalEvent(title: ev.title, startDate: ev.startDate, durationMinutes: durMins, isAllDay: ev.isAllDay)
            }
            refreshCalendarEvents()
            refreshICSSubscriptions()
            showToast(IslandToast(
                icon: "checkmark.circle.fill",
                title: t("配置已恢复", "Backup Restored"),
                detail: url.lastPathComponent,
                accentHex: "#30D158",
                duration: 2.6
            ))
            return t("已从 \(url.lastPathComponent) 恢复配置、待办与便签", "Restored settings, todos & notes from \(url.lastPathComponent)")
        } catch {
            return t("恢复失败：无效的备份文件（\(error.localizedDescription)）", "Import failed: \(error.localizedDescription)")
        }
    }

    public func openOnboarding() {
        onOpenOnboarding?()
    }

    // MARK: - daozai:// URL Scheme & Apple Shortcuts

    public func handleIncomingURL(_ url: URL) {
        guard let route = DaozaiURLRouter.parse(url) else { return }
        switch route {
        case .toast(let toast):
            showToast(toast)
        case .openPage(let page):
            openPage(page)
        case .startTimer(let minutes, let label):
            addAndStartQuickTimer(minutes: minutes, label: label)
        case .runCommand(let cmd):
            _ = executeNaturalCommand(cmd)
        case .toggleExpand:
            toggleExpand()
        case .expand:
            expand()
        case .collapse:
            isPinnedOpen = false
            collapse()
        case .toggleMinimal:
            toggleMinimalMode()
        case .toggleClickThrough:
            toggleClickThrough()
        case .toggleKeepAwake:
            toggleKeepAwake()
        case .pickColor:
            pickScreenColor()
        case .openSettings:
            openSettings()
        }
    }

    public func toggleMinimalMode() {
        settings.minimalMode.toggle()
        if settings.minimalMode && isExpanded {
            isPinnedOpen = false
            collapse()
        }
        showToast(IslandToast(
            icon: settings.minimalMode ? "minus.circle.fill" : "macwindow",
            title: settings.minimalMode ? t("已切换极简细线", "Minimal Strip On") : t("已恢复标准小岛", "Standard Island Restored"),
            detail: settings.minimalMode ? t("鼠标轻触或快捷键可展开", "Hover edge or press hotkey") : "",
            accentHex: "#3EACF8",
            duration: 2.0
        ))
    }

    public func refreshShortcuts() {
        guard !previewMode, !shortcutsLoading else { return }
        shortcutsLoading = true
        Task {
            let names = await shortcutsService.listShortcuts()
            await MainActor.run {
                self.shortcutsList = names
                self.shortcutsLoading = false
            }
        }
    }

    public func runShortcut(_ name: String) {
        guard runningShortcutName == nil else { return }
        runningShortcutName = name
        showToast(IslandToast(
            icon: "bolt.circle.fill",
            title: t("正在运行快捷指令", "Running Shortcut"),
            detail: name,
            accentHex: "#A288FF",
            duration: 2.0
        ))
        Task {
            let ok = await shortcutsService.runShortcut(named: name)
            await MainActor.run {
                self.runningShortcutName = nil
                self.showToast(IslandToast(
                    icon: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
                    title: ok ? t("快捷指令已完成", "Shortcut Completed") : t("快捷指令执行失败", "Shortcut Failed"),
                    detail: name,
                    accentHex: ok ? "#30D158" : "#FF8A3D",
                    duration: 2.4
                ))
            }
        }
    }

    public func togglePinnedShortcut(_ name: String) {
        if let idx = settings.pinnedShortcuts.firstIndex(of: name) {
            settings.pinnedShortcuts.remove(at: idx)
        } else {
            settings.pinnedShortcuts.insert(name, at: 0)
        }
    }

    public func checkForUpdates(userInitiated: Bool) {
        if case .checking = updateStatus { return }
        updateStatus = .checking
        Task {
            let status = await updateService.checkLatestRelease()
            self.updateStatus = status
            switch status {
            case .available(let info):
                self.showToast(IslandToast(
                    icon: "arrow.down.circle.fill",
                    title: "发现新版本 \(info.tagName)",
                    detail: "在设置 → 关于查看更新",
                    accentHex: "#30D158",
                    duration: 4.0
                ))
            case .upToDate(let latest):
                if userInitiated {
                    self.showToast(IslandToast(
                        icon: "checkmark.circle.fill",
                        title: "已是最新版本",
                        detail: latest,
                        accentHex: "#3EACF8",
                        duration: 2.2
                    ))
                }
            case .failed:
                if userInitiated {
                    self.showToast(IslandToast(
                        icon: "exclamationmark.triangle.fill",
                        title: "检查更新失败",
                        detail: "请检查网络连接",
                        accentHex: "#FF8A3D",
                        duration: 2.6
                    ))
                }
            default:
                break
            }
        }
    }

    private func syncGlobalHotkey() {
        let effective: GlobalHotkeyOption = settings.globalHotkeyEnabled ? settings.globalHotkey : .disabled
        hotkeyService.register(
            effective,
            enableSecondary: settings.secondaryHotkeysEnabled,
            handler: { [weak self] in
                self?.toggleExpand()
            },
            secondaryHandler: { [weak self] action in
                guard let self else { return }
                switch action {
                case .toggleMinimal:
                    self.toggleMinimalMode()
                case .toggleClickThrough:
                    self.toggleClickThrough()
                case .pickColor:
                    self.pickScreenColor()
                case .openWorkbench:
                    self.workbenchSubTab = 0
                    self.openPage(.workbench)
                }
            }
        )
    }

    // MARK: - Internal Wiring & Loops

    private func bindServices() {
        clipboardService.onEntriesChanged = { [weak self] items in
            self?.clipboardEntries = items
        }
        clipboardService.onVerificationCodeDetected = { [weak self] code in
            guard let self else { return }
            self.showToast(IslandToast(
                icon: "key.fill",
                title: "已识别验证码",
                detail: code,
                accentHex: "#30D158",
                duration: self.settings.externalToastDuration,
                actionTitle: "复制",
                actionCopyText: code
            ))
        }
        if settings.clipboardEnabled {
            clipboardService.start()
        }

        systemMonitor.onVolumeChanged = { [weak self] vol, muted in
            guard let self else { return }
            self.systemVolume = vol
            self.systemMuted = muted
            let pct = Int(round(vol * 100))
            self.showToast(IslandToast(
                icon: muted ? "speaker.slash.fill" : (pct > 50 ? "speaker.wave.3.fill" : "speaker.wave.1.fill"),
                title: muted ? "已静音" : "系统音量",
                detail: muted ? "静音" : "\(pct)%",
                progress: muted ? 0 : vol,
                accentHex: "#3EACF8",
                duration: 1.8
            ))
        }
        systemMonitor.onBrightnessChanged = { [weak self] level in
            guard let self, self.settings.brightnessHUDEnabled else { return }
            let pct = Int(round(level * 100))
            self.showToast(IslandToast(
                icon: pct >= 50 ? "sun.max.fill" : "sun.min.fill",
                title: "屏幕亮度",
                detail: "\(pct)%",
                progress: level,
                accentHex: "#FFC43D",
                duration: 1.8
            ))
        }
        systemMonitor.onInputSourceChanged = { [weak self] info in
            guard let self, self.settings.inputSourceHUDEnabled, !self.screenLocked else { return }
            self.showToast(IslandToast(
                icon: "keyboard.fill",
                title: info.shortBadge,
                detail: info.displayName,
                accentHex: info.accentHex,
                duration: 1.4
            ))
        }
        systemMonitor.onCapsLockChanged = { [weak self] on in
            self?.showToast(IslandToast(
                icon: on ? "capslock.fill" : "capslock",
                title: "大写锁定",
                detail: on ? "已开启" : "已关闭",
                accentHex: on ? "#FFC43D" : "#8E8E99",
                duration: 1.8
            ))
        }
        systemMonitor.onNetworkChanged = { [weak self] connected, kind in
            self?.showToast(IslandToast(
                icon: connected ? "wifi" : "wifi.slash",
                title: connected ? "\(kind) 已连接" : "网络已断开",
                detail: connected ? "在线" : "请检查网络",
                accentHex: connected ? "#30D158" : "#FD685C",
                duration: 2.5
            ))
        }
        systemMonitor.onBatteryChanged = { [weak self] pct, charging, changed in
            guard let self else { return }
            self.batteryPercent = pct
            self.isCharging = charging
            if changed, let pct {
                self.showToast(IslandToast(
                    icon: charging ? "bolt.fill" : "battery.50",
                    title: charging ? "开始充电" : "使用电池",
                    detail: "\(pct)%",
                    accentHex: charging ? "#30D158" : "#FFC43D",
                    duration: 2.2
                ))
            }
        }
        systemMonitor.onScreenLockChanged = { [weak self] locked in
            self?.screenLocked = locked
            if locked {
                self?.collapse()
            }
        }
        systemMonitor.start()

        accessibilityTrusted = dockBadgeService.checkAccessibilityStatus()
        dockBadgeService.onBadgesChanged = { [weak self] current, increased in
            guard let self else { return }
            // Automatically clear snooze when badge label changed (new unread arrived or cleared)
            let currentMap = Dictionary(uniqueKeysWithValues: current.map { ($0.kind, $0.label) })
            for (kind, snoozedLabel) in self.snoozedBadgeLabels {
                if currentMap[kind] != snoozedLabel {
                    self.snoozedBadgeLabels.removeValue(forKey: kind)
                }
            }
            self.unreadBadges = current
            self.accessibilityTrusted = self.dockBadgeService.accessibilityTrusted
            let notifyCandidate = increased.first { !self.todayMutedMessengers.contains($0.kind) }
            if let newest = notifyCandidate, !self.screenLocked, !self.isInMeetingQuietMode {
                self.petEngine.react(.happy, duration: 2.0)
                self.showToast(IslandToast(
                    icon: newest.kind.symbolName,
                    title: "\(newest.kind.displayName)新消息",
                    detail: "\(newest.label) 条未读",
                    accentHex: newest.kind.accentHex,
                    duration: self.settings.externalToastDuration
                ))
            }
        }
        if settings.dockUnreadEnabled {
            dockBadgeService.start()
        }
        syncGlobalHotkey()

        aiQuotaStore.$snapshots
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        aiQuotaStore.$accounts
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        aiQuotaStore.$selectedAccountID
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        mailStore.$unreadCount
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        mailStore.$activeFreshCode
            .receive(on: RunLoop.main)
            .sink { [weak self] fresh in
                guard let self, let fresh, !self.previewMode else { return }
                let sig = "\(fresh.account)|\(fresh.code)|\(fresh.subject)"
                guard sig != self.lastHandledFreshCodeSignature else { return }
                self.lastHandledFreshCodeSignature = sig
                self.handleFreshVerificationCode(fresh)
            }
            .store(in: &cancellables)
    }

    private func handleFreshVerificationCode(_ fresh: (code: String, account: String, subject: String)) {
        if settings.mailAutoCopyCode {
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setString(fresh.code, forType: .string)
        }
        showToast(IslandToast(
            icon: "key.fill",
            title: settings.mailAutoCopyCode ? "已自动复制验证码" : "收到邮件验证码",
            detail: "\(fresh.code) · \(fresh.account)",
            accentHex: "#3EACF8",
            duration: max(4.5, settings.externalToastDuration),
            actionTitle: settings.mailAutoCopyCode ? nil : "复制",
            actionCopyText: settings.mailAutoCopyCode ? nil : fresh.code
        ))
        if settings.mailNotifyNewCode {
            sendLocalNotification(
                title: "收到验证码 \(fresh.code)",
                body: "\(fresh.account) · \(fresh.subject)"
            )
        }
    }

    private func updateFrameTimerRateIfNeeded() {
        guard !previewMode else { return }
        let needsFastFrame = !screenLocked && (
            isExpanded
            || isHoveringIsland
            || nowPlaying.isPlaying
            || activeToast != nil
            || petEngine.reactionState != nil
            || isShelfDragTargeted
        )
        let desiredInterval: TimeInterval = needsFastFrame ? (1.0 / 24.0) : 1.0
        if frameTimer == nil || abs(currentFrameInterval - desiredInterval) > 0.01 {
            frameTimer?.invalidate()
            currentFrameInterval = desiredInterval
            frameTimer = Timer.scheduledTimer(withTimeInterval: desiredInterval, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    self?.stepAnimation()
                }
            }
        }
    }

    private func scheduleAIQuotaTimer() {
        aiQuotaTimer?.invalidate()
        guard !previewMode else { return }
        let minutes = max(1, min(60, settings.aiQuotaRefreshMinutes))
        aiQuotaTimer = Timer.scheduledTimer(withTimeInterval: TimeInterval(minutes * 60), repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.screenLocked else { return }
                self.aiQuotaStore.refreshAll()
            }
        }
    }

    private func scheduleMailTimer() {
        mailTimer?.invalidate()
        guard !previewMode else { return }
        let seconds = [60, 120, 300].contains(settings.mailPollSeconds) ? settings.mailPollSeconds : 120
        mailTimer = Timer.scheduledTimer(withTimeInterval: TimeInterval(seconds), repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.screenLocked else { return }
                self.mailStore.syncAll()
            }
        }
    }

    private func startTimers() {
        updateFrameTimerRateIfNeeded()

        // 1s clock, pomodoro, performance, health reminder tick
        secondTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.stepSecond()
            }
        }

        // 2s media poller
        mediaTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollMedia()
            }
        }

        // 15min weather refresh
        weatherTimer = Timer.scheduledTimer(withTimeInterval: 900.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshWeather()
            }
        }

        // 25s bluetooth battery refresh
        bluetoothTimer = Timer.scheduledTimer(withTimeInterval: 25.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshBluetooth()
            }
        }

        scheduleAIQuotaTimer()
        scheduleMailTimer()
    }

    private func requestInitialData() {
        guard !previewMode else { return }
        pollMedia()
        refreshAudioOutputs()
        refreshWeather()
        refreshBluetooth()
        refreshICSSubscriptions()
        if !aiQuotaStore.accounts.isEmpty {
            aiQuotaStore.refreshAll()
        }
        if !mailStore.accounts.isEmpty {
            mailStore.syncAll()
        }
        if settings.autoCheckUpdates {
            DispatchQueue.main.asyncAfter(deadline: .now() + 10.0) { [weak self] in
                self?.checkForUpdates(userInitiated: false)
            }
        }
    }

    private func stepAnimation() {
        guard !previewMode, !screenLocked else { return }
        let now = Date()
        let dt = min(0.1, max(0.001, now.timeIntervalSince(lastFrameDate)))
        lastFrameDate = now
        animationTime += dt

        let idle = SystemEventMonitor.systemIdleSeconds()
        let hour = Calendar.current.component(.hour, from: now)
        let lowBattery = (batteryPercent ?? 100) <= 15 && !isCharging
        petEngine.updateEnvironment(lowBattery: lowBattery, cpuUsage: cachedThermalHotUsage, hour: hour)

        let baseState: PetState
        if nowPlaying.isPlaying {
            baseState = .music
        } else if pomodoroRunning && !pomodoroIsBreak {
            baseState = .focused
        } else if lowBattery || !systemMonitor.networkConnected {
            baseState = .worried
        } else if idle > 240 {
            baseState = .sleeping
        } else if idle > 90 {
            baseState = .dozing
        } else if isHoveringIsland && !isExpanded {
            baseState = .curious
        } else {
            baseState = .awake
        }

        petEngine.step(
            baseState: baseState,
            time: animationTime,
            dt: dt,
            targetGaze: targetGaze,
            visible: !isExpanded && settings.showPet
        )
        updateFrameTimerRateIfNeeded()
    }

    private func handleMidnightRolloverIfNeeded(now: Date) {
        let todayKey = TodoItem.dayKey(for: now)
        guard todayKey != lastDayKey else { return }
        lastDayKey = todayKey

        let prevWaterDay = water.dayKey
        water.resetIfNewDay(now: now)
        if water.dayKey != prevWaterDay {
            DaozaiStorage.save(water, to: "water.json")
        }

        var todosChanged = false
        for idx in todos.indices {
            let before = todos[idx].completed
            todos[idx].resetIfNeeded(for: now)
            if todos[idx].completed != before {
                todosChanged = true
            }
        }
        if todosChanged {
            DaozaiStorage.save(todos, to: "todos.json")
        }

        alertedCalendarEventIDs.removeAll()
        todayMutedMessengers.removeAll()
        selectedCalendarDay = now
        calendarMonth = now
        refreshCalendarEvents()
        refreshICSSubscriptions()
    }

    private func stepSecond() {
        updateClockStrings()

        // Daily rollover checks (persists reset water/todos & refreshes calendar on midnight crossing)
        let now = Date()
        handleMidnightRolloverIfNeeded(now: now)

        // Pomodoro countdown
        if pomodoroRunning {
            if pomodoroRemainingSeconds > 0 {
                pomodoroRemainingSeconds -= 1
            } else {
                pomodoroRunning = false
                if !pomodoroIsBreak {
                    pomodoroCompletedCount += 1
                    petEngine.react(.happy, duration: 3.2)
                    sendLocalNotification(title: "番茄专注完成", body: "太棒了！起来休息 \(settings.breakMinutes) 分钟吧。")
                    showToast(IslandToast(icon: "checkmark.circle.fill", title: "专注完成", detail: "休息一下吧", accentHex: "#30D158", duration: 4.0))
                    pomodoroIsBreak = true
                } else {
                    sendLocalNotification(title: "休息结束", body: "准备好开启下一轮专注了吗？")
                    showToast(IslandToast(icon: "timer", title: "休息结束", detail: "准备下一轮专注", accentHex: "#FD685C", duration: 3.5))
                    pomodoroIsBreak = false
                }
                pomodoroRemainingSeconds = pomodoroTotalSeconds
                NSSound(named: "Glass")?.play()
            }
        }

        // Quick countdown timers tick
        for idx in quickTimers.indices where quickTimers[idx].isRunning {
            if quickTimers[idx].remainingSeconds > 0 {
                quickTimers[idx].remainingSeconds -= 1
            } else {
                quickTimers[idx].isRunning = false
                let finishedLabel = quickTimers[idx].label
                petEngine.react(.happy, duration: 2.8)
                NSSound(named: "Glass")?.play()
                showToast(IslandToast(
                    icon: "bell.badge.fill",
                    title: t("倒计时结束", "Timer Done"),
                    detail: finishedLabel,
                    accentHex: "#66DBFF",
                    duration: max(4.5, settings.externalToastDuration)
                ))
                sendLocalNotification(title: t("岛仔倒计时结束", "Daozai Timer Done"), body: finishedLabel)
            }
        }

        guard !screenLocked else { return }

        // Water & Stand reminders (respects meeting quiet mode)
        if settings.waterReminderEnabled,
           now.timeIntervalSince(lastWaterReminderAt) >= Double(max(15, settings.waterReminderMinutes) * 60),
           water.consumedML < settings.waterGoalML {
            lastWaterReminderAt = now
            if !isInMeetingQuietMode {
                showToast(IslandToast(icon: "drop.fill", title: "该喝水啦", detail: "目标 \(settings.waterGoalML) ml", accentHex: "#3EACF8", duration: settings.externalToastDuration))
                NSSound(named: "Tink")?.play()
                sendLocalNotification(title: "岛仔饮水提醒", body: "记得喝一口水，保持状态！")
            }
        }

        standSecondsElapsed += 1
        if settings.standReminderEnabled,
           now.timeIntervalSince(lastStandReminderAt) >= Double(max(15, settings.standReminderMinutes) * 60) {
            lastStandReminderAt = now
            if !isInMeetingQuietMode {
                showToast(IslandToast(icon: "figure.stand", title: "该起来活动了", detail: "已经坐了 \(settings.standReminderMinutes) 分钟", accentHex: "#46C87D", duration: settings.externalToastDuration))
                NSSound(named: "Tink")?.play()
                sendLocalNotification(title: "岛仔久坐提醒", body: "站起来伸个懒腰，远眺一下吧！")
            }
        }

        // Privacy hardware indicators (Camera / Microphone) every 2s
        if (settings.privacyIndicatorsEnabled || settings.autoQuietDuringMeetings) && (Int(now.timeIntervalSince1970) % 2 == 0) {
            let privacy = MediaPrivacyMonitor.sample()
            if privacy.cameraInUse != cameraInUse { cameraInUse = privacy.cameraInUse }
            if privacy.microphoneInUse != microphoneInUse { microphoneInUse = privacy.microphoneInUse }
        }

        // System Focus Mode / Do Not Disturb check every 10s
        if settings.respectSystemFocusMode && (Int(now.timeIntervalSince1970) % 10 == 0) {
            let focus = FocusModeService.currentState()
            if focus != systemFocusState {
                systemFocusState = focus
            }
        } else if !settings.respectSystemFocusMode && systemFocusState.isActive {
            systemFocusState = .inactive
        }

        // Scheduled Todo reminder check every 15s
        if Int(now.timeIntervalSince1970) % 15 == 0 {
            let todayKey = TodoItem.dayKey(for: now)
            var mutated = false
            for idx in todos.indices {
                if TodoReminderHelper.shouldFireReminder(for: todos[idx], at: now) {
                    todos[idx].lastRemindedDayKey = todayKey
                    mutated = true
                    let title = todos[idx].title
                    let timeStr = todos[idx].reminderTimeMinutes.map(TodoReminderHelper.formatMinutes) ?? ""
                    showToast(IslandToast(
                        icon: "bell.badge.fill",
                        title: t("待办提醒 \(timeStr)", "Todo Reminder \(timeStr)"),
                        detail: title,
                        accentHex: "#30D158",
                        duration: max(5.0, settings.externalToastDuration)
                    ))
                    NSSound(named: "Pop")?.play()
                    sendLocalNotification(title: t("岛仔待办提醒", "Daozai Todo Reminder"), body: title)
                    break
                }
            }
            if mutated {
                DaozaiStorage.save(todos, to: "todos.json")
            }
        }

        // Upcoming calendar event alert check (every 30s) — with one-click Join button when meeting URL is detected!
        if settings.upcomingEventAlertMinutes > 0, now.timeIntervalSince(lastEventCheckAt) >= 30 {
            lastEventCheckAt = now
            let windowSec = Double(settings.upcomingEventAlertMinutes * 60)
            for ev in calendarEvents where !ev.isAllDay && !alertedCalendarEventIDs.contains(ev.id) {
                let remaining = ev.startDate.timeIntervalSince(now)
                if remaining >= 20 && remaining <= windowSec + 30 {
                    alertedCalendarEventIDs.insert(ev.id)
                    let mins = max(1, Int(ceil(remaining / 60.0)))
                    showToast(IslandToast(
                        icon: ev.meetingURL != nil ? "video.fill" : "calendar.badge.clock",
                        title: "\(mins) 分钟后日程",
                        detail: ev.title,
                        accentHex: "#3EACF8",
                        duration: max(6.0, settings.externalToastDuration),
                        actionTitle: ev.meetingURL != nil ? "一键入会" : nil,
                        actionURL: ev.meetingURL
                    ))
                    NSSound(named: "Pop")?.play()
                    sendLocalNotification(title: "日程即将开始（\(mins) 分钟后）", body: ev.title)
                    break
                }
            }
        }

        // Telemetry sampling: skip heavy IOAccelerator / AppleSmartBattery / HIDThermalSampler when collapsed and !showResidentPerformance
        let perfVisible = isExpanded && currentPage == .performance
        let shouldSampleHeavyPerf = perfVisible || settings.showResidentPerformance
        if shouldSampleHeavyPerf {
            if perfVisible || (Int(now.timeIntervalSince1970) % 2 == 0) {
                let snap = performanceService.sample()
                performance = snap
                cachedThermalHotUsage = (snap.socTempCelsius ?? 0) >= 78.0 ? 90.0 : snap.cpuUsage
                cpuHistory = Array(cpuHistory.dropFirst()) + [snap.cpuUsage]
                gpuHistory = Array(gpuHistory.dropFirst()) + [snap.gpuUsage ?? 0]
                memHistory = Array(memHistory.dropFirst()) + [snap.memoryPercent]
                netDownHistory = Array(netDownHistory.dropFirst()) + [snap.netDownKBs]
                diskHistory = Array(diskHistory.dropFirst()) + [snap.diskReadMBs + snap.diskWriteMBs]
            }
        } else if now.timeIntervalSince(lastPetThermalCheckAt) >= 5.0 {
            // Lightweight 5s OS thermal check without waking IOKit GPU/battery/HID samplers
            lastPetThermalCheckAt = now
            switch ProcessInfo.processInfo.thermalState {
            case .serious, .critical:
                cachedThermalHotUsage = 90.0
            case .fair:
                cachedThermalHotUsage = 50.0
            default:
                cachedThermalHotUsage = 10.0
            }
        }

        if perfVisible && performanceDetailMode != .overview && (Int(now.timeIntervalSince1970) % 2 == 0) {
            refreshTopProcesses()
        }
    }

    private func pollMedia() {
        guard !previewMode, !screenLocked else { return }
        mediaService.pollNowPlaying { [weak self] track in
            Task { @MainActor in
                guard let self else { return }
                // Preserve previous artwork smoothly if a transient media-control poll omits artworkData for the same track
                var resolved = track
                if resolved.hasTrack && resolved.artworkData == nil && resolved.trackKey == self.nowPlaying.trackKey {
                    resolved.artworkData = self.nowPlaying.artworkData
                }
                self.nowPlaying = resolved
                if !resolved.hasTrack {
                    if !self.lastFetchedLyricsKey.isEmpty {
                        self.lastFetchedLyricsKey = ""
                        self.lyrics = ParsedLyrics()
                        self.lyricsLoading = false
                    }
                    return
                }
                if resolved.trackKey != self.lastFetchedLyricsKey {
                    self.lastFetchedLyricsKey = resolved.trackKey
                    self.lyrics = ParsedLyrics()
                    self.lyricsLoading = true
                    Task {
                        let fetched = await self.mediaService.fetchLyrics(for: resolved)
                        if self.lastFetchedLyricsKey == resolved.trackKey {
                            self.lyrics = fetched
                            self.lyricsLoading = false
                        }
                    }
                }
                if resolved.trackKey != self.lastArtworkKey, let art = resolved.artworkData {
                    self.lastArtworkKey = resolved.trackKey
                    if let tint = MediaService.dominantColor(from: art) {
                        withAnimation(.easeInOut(duration: 0.8)) {
                            self.cloudTint = tint
                        }
                    }
                }
            }
        }
    }

    private func updateClockStrings() {
        let now = Date()
        clockText = (settings.use24HourClock ? Self.clock24Formatter : Self.clock12Formatter).string(from: now)

        let cal = Calendar.current
        let month = cal.component(.month, from: now)
        let day = cal.component(.day, from: now)
        let wd = cal.component(.weekday, from: now)
        if isEnglish {
            let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
            let weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
            let mStr = months[max(0, min(11, month - 1))]
            let wStr = weekdays[max(0, min(6, wd - 1))]
            dateHeaderText = "\(mStr) \(day) \(wStr)"
        } else {
            let weekdaySymbols = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
            dateHeaderText = "\(month)月\(day)日 \(weekdaySymbols[max(0, min(6, wd - 1))])"
        }
        lunarShortText = LunarCalendar.info(for: now).shortLabel
    }

    private func sendLocalNotification(title: String, body: String) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
            center.add(request)
        }
    }
}
