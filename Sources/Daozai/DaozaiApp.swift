import AppKit
import SwiftUI
import DaozaiCore

@main
@MainActor
public final class DaozaiAppDelegate: NSObject, NSApplicationDelegate {
    /// Strongly retain the delegate because `NSApplication.delegate` is weak (critical in Release builds!).
    private static var retainedDelegate: DaozaiAppDelegate?

    private var viewModel: DaozaiViewModel!
    private var islandController: IslandWindowController!
    private var statusItem: NSStatusItem!
    private var settingsWindow: NSWindow?

    public static func main() {
        let args = CommandLine.arguments
        if let idx = args.firstIndex(of: "--render-previews"), args.indices.contains(idx + 1) {
            let app = NSApplication.shared
            app.setActivationPolicy(.prohibited)
            let outDir = URL(fileURLWithPath: args[idx + 1], isDirectory: true)
            PreviewRenderer.renderAll(to: outDir)
            exit(0)
        }

        let app = NSApplication.shared
        let delegate = DaozaiAppDelegate()
        retainedDelegate = delegate
        app.delegate = delegate
        app.run()
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        // Accessory app: lives cleanly in the top island + Menu Bar with no Dock icon clutter.
        NSApp.setActivationPolicy(.accessory)

        viewModel = DaozaiViewModel()
        islandController = IslandWindowController(viewModel: viewModel)

        islandController.onOcclusionChanged = { [weak self] occluded in
            self?.viewModel.isOccluded = occluded
        }
        islandController.onDragTargetChanged = { [weak self] targeted in
            self?.viewModel.isShelfDragTargeted = targeted
        }
        islandController.onDragAutoExpandToShelf = { [weak self] in
            self?.viewModel.expandForFileDrag()
        }
        islandController.onDragExitCollapse = { [weak self] in
            self?.viewModel.collapseIfAutoExpandedForDrag()
        }
        islandController.horizontalScrollRectsProvider = { [weak self] in
            self?.viewModel.activeHorizontalScrollRects ?? []
        }

        viewModel.onSettingsChanged = { [weak self] in
            self?.islandController.repositionOnScreen()
            self?.islandController.syncCaptureExclusion()
            self?.rebuildStatusMenu()
        }
        viewModel.onKeyFocusChanged = { [weak self] allowed in
            self?.islandController.setKeyFocusAllowed(allowed)
        }
        viewModel.onOpenSettings = { [weak self] in
            self?.openSettingsWindow()
        }

        setupMainMenu()
        setupMenuBarItem()
        islandController.show()

        // Greet user immediately on launch so the island is unmistakably visible
        viewModel.showToast(IslandToast(
            icon: "sparkles",
            title: "岛仔已就绪",
            detail: "悬停顶部展开",
            accentHex: "#3EACF8",
            duration: 2.6
        ))
    }

    /// Re-opening Daozai.app from Finder or Spotlight expands the island immediately instead of doing nothing.
    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        islandController?.show()
        viewModel?.expand()
        return true
    }

    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    public func applicationWillTerminate(_ notification: Notification) {
        viewModel?.releaseKeepAwake()
    }

    // MARK: - Main Menu (⌘Q / ⌘W / ⌘C / ⌘V / ⌘A in Settings & Input Fields)

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // Application menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        let settingsItem = NSMenuItem(title: "设置…", action: #selector(openSettingsWindow), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())
        let quitItem = NSMenuItem(title: "退出岛仔", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        appMenu.addItem(quitItem)
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // Edit menu (enables ⌘C / ⌘V / ⌘X / ⌘A / ⌘Z inside TextFields)
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "复制", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // Window menu (enables ⌘W to close Settings window)
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }

    // MARK: - Menu Bar Icon & Quick Actions

    private func setupMenuBarItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = Self.makeMenuBarIcon()
            button.toolTip = "岛仔 · Daozai"
        }
        rebuildStatusMenu()
    }

    /// Crisp monochrome template icon matching Daozai's signature capsule-with-eyes silhouette.
    private static func makeMenuBarIcon() -> NSImage {
        let size = NSSize(width: 20, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            let pillRect = NSRect(x: 1.0, y: 3.8, width: 18.0, height: 10.4)
            let pill = NSBezierPath(roundedRect: pillRect, xRadius: 5.2, yRadius: 5.2)

            // Even-odd fill cuts out the two expressive capsule eyes cleanly for template rendering
            let combined = NSBezierPath()
            combined.append(pill)
            let leftEye = NSBezierPath(roundedRect: NSRect(x: 6.4, y: 6.6, width: 2.3, height: 4.8), xRadius: 1.15, yRadius: 1.15)
            let rightEye = NSBezierPath(roundedRect: NSRect(x: 11.3, y: 6.6, width: 2.3, height: 4.8), xRadius: 1.15, yRadius: 1.15)
            combined.append(leftEye)
            combined.append(rightEye)
            combined.windingRule = .evenOdd
            combined.fill()
            return true
        }
        image.isTemplate = true
        return image
    }

    private func rebuildStatusMenu() {
        guard statusItem != nil, viewModel != nil else { return }
        let menu = NSMenu()

        let toggleItem = NSMenuItem(title: "展开 / 收起小岛", action: #selector(toggleIsland), keyEquivalent: "d")
        toggleItem.target = self
        menu.addItem(toggleItem)

        let pinItem = NSMenuItem(title: "保持展开", action: #selector(togglePin), keyEquivalent: "p")
        pinItem.target = self
        pinItem.state = viewModel.isPinnedOpen ? .on : .off
        menu.addItem(pinItem)

        let fullscreenItem = NSMenuItem(title: "全屏视频/游戏自动隐藏", action: #selector(toggleFullscreenHide), keyEquivalent: "")
        fullscreenItem.target = self
        fullscreenItem.state = viewModel.settings.autoHideInFullscreen ? .on : .off
        menu.addItem(fullscreenItem)

        let awakeItem = NSMenuItem(title: "保持亮屏（防休眠）", action: #selector(toggleKeepAwake), keyEquivalent: "")
        awakeItem.target = self
        awakeItem.state = viewModel.keepAwakeActive ? .on : .off
        menu.addItem(awakeItem)

        let passThroughItem = NSMenuItem(title: "鼠标穿透模式（防误触）", action: #selector(toggleClickThrough), keyEquivalent: "")
        passThroughItem.target = self
        passThroughItem.state = viewModel.settings.clickThroughEnabled ? .on : .off
        menu.addItem(passThroughItem)

        menu.addItem(.separator())

        // Display selector submenu
        let displayMenu = NSMenu()
        let primaryItem = NSMenuItem(title: "跟随主屏幕", action: #selector(selectDisplay(_:)), keyEquivalent: "")
        primaryItem.target = self
        primaryItem.representedObject = ""
        primaryItem.state = viewModel.settings.displayName.isEmpty ? .on : .off
        displayMenu.addItem(primaryItem)

        let followMouseItem = NSMenuItem(title: "跟随鼠标所在屏幕", action: #selector(selectDisplay(_:)), keyEquivalent: "")
        followMouseItem.target = self
        followMouseItem.representedObject = "__follow_mouse__"
        followMouseItem.state = viewModel.settings.displayName == "__follow_mouse__" ? .on : .off
        displayMenu.addItem(followMouseItem)

        displayMenu.addItem(.separator())
        for screen in NSScreen.screens {
            let item = NSMenuItem(title: screen.localizedName, action: #selector(selectDisplay(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = screen.localizedName
            item.state = viewModel.settings.displayName == screen.localizedName ? .on : .off
            displayMenu.addItem(item)
        }
        let displayRoot = NSMenuItem(title: "显示屏幕", action: nil, keyEquivalent: "")
        displayRoot.submenu = displayMenu
        menu.addItem(displayRoot)

        // Skin submenu
        let skinMenu = NSMenu()
        for skin in IslandSkin.allCases {
            let item = NSMenuItem(title: skin.displayName, action: #selector(selectSkin(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = skin.rawValue
            item.state = viewModel.settings.skin == skin ? .on : .off
            skinMenu.addItem(item)
        }
        let skinRoot = NSMenuItem(title: "切换皮肤", action: nil, keyEquivalent: "")
        skinRoot.submenu = skinMenu
        menu.addItem(skinRoot)

        // Form submenu
        let formMenu = NSMenu()
        for form in IslandForm.allCases {
            let item = NSMenuItem(title: form.displayName, action: #selector(selectForm(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = form.rawValue
            item.state = viewModel.settings.form == form ? .on : .off
            formMenu.addItem(item)
        }
        let formRoot = NSMenuItem(title: "切换形态", action: nil, keyEquivalent: "")
        formRoot.submenu = formMenu
        menu.addItem(formRoot)

        // Dock edge submenu
        let dockMenu = NSMenu()
        for edge in IslandDockEdge.allCases {
            let item = NSMenuItem(title: edge.displayName, action: #selector(selectDockEdge(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = edge.rawValue
            item.state = viewModel.settings.dockEdge == edge ? .on : .off
            dockMenu.addItem(item)
        }
        let dockRoot = NSMenuItem(title: "停靠位置", action: nil, keyEquivalent: "")
        dockRoot.submenu = dockMenu
        menu.addItem(dockRoot)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "设置…", action: #selector(openSettingsWindow), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let updateItem = NSMenuItem(title: "检查更新…", action: #selector(checkForUpdates), keyEquivalent: "")
        updateItem.target = self
        menu.addItem(updateItem)

        let quitItem = NSMenuItem(title: "退出岛仔", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    @objc private func toggleIsland() {
        viewModel.toggleExpand()
    }

    @objc private func togglePin() {
        viewModel.isPinnedOpen.toggle()
        if viewModel.isPinnedOpen {
            viewModel.expand()
        }
        rebuildStatusMenu()
    }

    @objc private func toggleFullscreenHide() {
        viewModel.settings.autoHideInFullscreen.toggle()
    }

    @objc private func toggleKeepAwake() {
        viewModel.toggleKeepAwake()
    }

    @objc private func toggleClickThrough() {
        viewModel.toggleClickThrough()
    }

    @objc private func checkForUpdates() {
        viewModel.checkForUpdates(userInitiated: true)
        openSettingsWindow()
    }

    @objc private func selectDisplay(_ sender: NSMenuItem) {
        if let name = sender.representedObject as? String {
            viewModel.settings.displayName = name
        }
    }

    @objc private func selectSkin(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let skin = IslandSkin(rawValue: raw) {
            viewModel.settings.skin = skin
        }
    }

    @objc private func selectForm(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let form = IslandForm(rawValue: raw) {
            viewModel.settings.form = form
        }
    }

    @objc private func selectDockEdge(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let edge = IslandDockEdge(rawValue: raw) {
            viewModel.settings.dockEdge = edge
        }
    }

    @objc public func openSettingsWindow() {
        if settingsWindow == nil {
            let contentView = SettingsView(vm: viewModel)
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 720, height: 560),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            window.title = "岛仔设置"
            window.minSize = NSSize(width: 680, height: 500)
            window.center()
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: contentView)
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
