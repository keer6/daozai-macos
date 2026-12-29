import Foundation

// MARK: - Calendar 5/6-Week Month Grid Calculator

public enum CalendarGridCalculator {
    /// Generates Monday-first calendar cells covering the entire target month without ever truncating 6-week months.
    /// Always returns a multiple of 7 (typically 35 or 42 dates).
    public static func monthGridDates(for month: Date, calendar: Calendar = .current) -> [Date] {
        var cal = calendar
        cal.firstWeekday = 2 // Monday first
        guard let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: month)),
              let dayRange = cal.range(of: .day, in: .month, for: monthStart)
        else { return [] }

        let weekday = cal.component(.weekday, from: monthStart)
        let offsetToMonday = (weekday + 5) % 7
        let totalNeeded = offsetToMonday + dayRange.count
        let totalCells = totalNeeded > 35 ? 42 : 35

        guard let gridStart = cal.date(byAdding: .day, value: -offsetToMonday, to: monthStart) else { return [] }
        return (0..<totalCells).compactMap { cal.date(byAdding: .day, value: $0, to: gridStart) }
    }
}

// MARK: - Meeting Link Extractor

public struct MeetingLinkInfo: Equatable, Sendable {
    public let urlString: String
    public let providerName: String

    public init(urlString: String, providerName: String) {
        self.urlString = urlString
        self.providerName = providerName
    }
}

public enum MeetingLinkExtractor {
    private struct Rule {
        let hostSuffixes: [String]
        let providerName: String
    }

    private static let rules: [Rule] = [
        Rule(hostSuffixes: ["meeting.tencent.com", "voovmeeting.com"], providerName: "腾讯会议"),
        Rule(hostSuffixes: ["vc.feishu.cn", "meetings.feishu.cn", "vc.larksuite.com", "meetings.larksuite.com"], providerName: "飞书会议"),
        Rule(hostSuffixes: ["meeting.dingtalk.com", "n.dingtalk.com"], providerName: "钉钉会议"),
        Rule(hostSuffixes: ["zoom.us", "zoom.com.cn"], providerName: "Zoom"),
        Rule(hostSuffixes: ["meet.google.com"], providerName: "Google Meet"),
        Rule(hostSuffixes: ["teams.microsoft.com", "teams.live.com"], providerName: "Teams"),
        Rule(hostSuffixes: ["webex.com"], providerName: "Webex"),
        Rule(hostSuffixes: ["facetime.apple.com"], providerName: "FaceTime"),
        Rule(hostSuffixes: ["meet.jit.si"], providerName: "Jitsi")
    ]

    /// Extracts the first recognized HTTPS video-meeting link from calendar event URL, location, or notes.
    /// Rejects non-HTTPS schemes (`javascript:`, `file:`, etc.) and links with credentials.
    public static func extract(url: String? = nil, location: String? = nil, notes: String? = nil) -> MeetingLinkInfo? {
        let sources = [url, location, notes].compactMap { $0 }.filter { !$0.isEmpty }
        for source in sources {
            if let match = firstMeetingLink(in: source) {
                return match
            }
        }
        return nil
    }

    private static func firstMeetingLink(in text: String) -> MeetingLinkInfo? {
        let pattern = #"https://[^\s<>\"'()\[\]{}，。；！？、]+"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        for match in regex.matches(in: text, range: range) {
            guard let swiftRange = Range(match.range, in: text) else { continue }
            var raw = String(text[swiftRange])
            while let last = raw.last, [".", ",", ";", ":", "!", "?", ")", "]"].contains(last) {
                raw.removeLast()
            }
            guard let comps = URLComponents(string: raw),
                  comps.scheme?.lowercased() == "https",
                  comps.user == nil,
                  comps.password == nil,
                  let host = comps.host?.lowercased(),
                  !host.isEmpty
            else { continue }

            for rule in rules {
                if rule.hostSuffixes.contains(where: { host == $0 || host.hasSuffix(".\($0)") }) {
                    return MeetingLinkInfo(urlString: raw, providerName: rule.providerName)
                }
            }
        }
        return nil
    }
}

// MARK: - OCR & PDF Text Extraction Helper

public enum TextExtractionHelper {
    /// Normalizes raw OCR or PDF text by collapsing excessive blank lines and trimming trailing whitespace.
    public static func cleanText(_ raw: String, maxCharacters: Int = 16_000) -> String {
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        var out: [String] = []
        var blankRun = 0
        for rawLine in normalized.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                blankRun += 1
                if blankRun <= 1 && !out.isEmpty {
                    out.append("")
                }
            } else {
                blankRun = 0
                out.append(trimmed)
            }
        }
        while out.last == "" { out.removeLast() }
        let joined = out.joined(separator: "\n")
        if joined.count > maxCharacters {
            return String(joined.prefix(maxCharacters)) + "…"
        }
        return joined
    }

    /// Extracts concise, deduplicated todo-item candidates from OCR / PDF text.
    public static func extractTodoCandidates(from raw: String, limit: Int = 5) -> [String] {
        let cleaned = cleanText(raw, maxCharacters: 4_000)
        guard !cleaned.isEmpty else { return [] }

        var results: [String] = []
        var seen = Set<String>()

        for rawLine in cleaned.split(whereSeparator: \.isNewline) {
            var line = String(rawLine).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }

            // Strip common checkbox / bullet / numbering prefixes
            line = stripLeadingMarker(line)
            guard line.count >= 2 else { continue }
            // Skip pure timestamps, URLs, or single-number page footers
            if line.allSatisfy({ $0.isNumber || $0 == ":" || $0 == "/" || $0 == "-" || $0 == "." }) {
                continue
            }
            if line.lowercased().hasPrefix("http://") || line.lowercased().hasPrefix("https://") {
                continue
            }

            let clipped = line.count > 64 ? String(line.prefix(64)) + "…" : line
            let key = clipped.lowercased()
            if seen.insert(key).inserted {
                results.append(clipped)
                if results.count >= limit { break }
            }
        }
        return results
    }

    private static func stripLeadingMarker(_ input: String) -> String {
        let patterns = [
            #"^[\-\*•▪◦☐☑✅⬜□○●·]\s*"#,
            #"^\[\s?[xX✓]?\s?\]\s*"#,
            #"^\d{1,2}[\.、\)]\s*"#,
            #"^(?:TODO|待办|事项)\s*[:：]\s*"#
        ]
        var text = input
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(text.startIndex..<text.endIndex, in: text)
                let replaced = regex.stringByReplacingMatches(in: text, range: range, withTemplate: "")
                if replaced != text {
                    text = replaced.trimmingCharacters(in: .whitespaces)
                }
            }
        }
        return text
    }
}

// MARK: - Bluetooth Battery Cache & Reconnect Debouncer

public struct BluetoothBatteryCache: Sendable {
    public struct Entry: Equatable, Sendable {
        public var batteryPercent: Int?
        public var leftBattery: Int?
        public var rightBattery: Int?
        public var caseBattery: Int?
        public var updatedAt: Date
    }

    public static let maxCacheAgeSeconds: TimeInterval = 15 * 60
    public static let reconnectCooldownSeconds: TimeInterval = 60

    private var lastBatteries: [String: Entry] = [:]
    private var lastToastAtByID: [String: Date] = [:]
    private var lastKnownConnectedIDs: Set<String> = []
    private var warmedUp: Bool = false

    public init() {}

    /// Merges fresh Bluetooth scan results with cached battery levels (for transient nil reads on connected devices)
    /// and returns devices that qualify for a debounced connect toast.
    public mutating func merge(
        scanned: [BluetoothDeviceInfo],
        now: Date = Date()
    ) -> (devices: [BluetoothDeviceInfo], toastCandidates: [BluetoothDeviceInfo]) {
        var merged: [BluetoothDeviceInfo] = []
        var toastCandidates: [BluetoothDeviceInfo] = []

        for var dev in scanned {
            let key = dev.id.lowercased()
            let hasFreshBattery = dev.primaryBattery != nil || dev.caseBattery != nil
            if hasFreshBattery {
                dev.batteryUpdatedAt = now
                dev.isBatteryCached = false
                lastBatteries[key] = Entry(
                    batteryPercent: dev.batteryPercent,
                    leftBattery: dev.leftBattery,
                    rightBattery: dev.rightBattery,
                    caseBattery: dev.caseBattery,
                    updatedAt: now
                )
            } else if let cached = lastBatteries[key],
                      now.timeIntervalSince(cached.updatedAt) <= Self.maxCacheAgeSeconds {
                dev.batteryPercent = cached.batteryPercent
                dev.leftBattery = cached.leftBattery
                dev.rightBattery = cached.rightBattery
                dev.caseBattery = cached.caseBattery
                dev.batteryUpdatedAt = cached.updatedAt
                dev.isBatteryCached = true
            }

            if warmedUp && !lastKnownConnectedIDs.contains(key) {
                let lastToast = lastToastAtByID[key] ?? .distantPast
                if now.timeIntervalSince(lastToast) >= Self.reconnectCooldownSeconds {
                    lastToastAtByID[key] = now
                    toastCandidates.append(dev)
                }
            }
            merged.append(dev)
        }

        lastKnownConnectedIDs = Set(merged.map { $0.id.lowercased() })
        warmedUp = true
        return (merged, toastCandidates)
    }
}

// MARK: - Settings Search Index

public struct SettingsSearchItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let tabID: String
    public let title: String
    public let subtitle: String
    public let keywords: [String]

    public init(id: String, tabID: String, title: String, subtitle: String, keywords: [String]) {
        self.id = id
        self.tabID = tabID
        self.title = title
        self.subtitle = subtitle
        self.keywords = keywords
    }
}

public enum SettingsSearchIndex {
    public static let allItems: [SettingsSearchItem] = [
        // Appearance
        SettingsSearchItem(id: "skin", tabID: "appearance", title: "皮肤主题（含落雪 / 细雨 / 液态玻璃）", subtitle: "经典黑、奶油、毛玻璃、液态玻璃、悬浮云、落雪、细雨", keywords: ["skin", "theme", "snow", "rain", "glass", "皮肤", "主题", "落雪", "细雨", "液态玻璃", "奶油", "悬浮云"]),
        SettingsSearchItem(id: "dock", tabID: "appearance", title: "停靠边缘与形态（顶部 / 左侧 / 右侧）", subtitle: "刘海 / 胶囊形态与左右侧边停靠", keywords: ["dock", "edge", "notch", "capsule", "left", "right", "top", "停靠", "刘海", "胶囊", "左侧", "右侧", "边栏"]),
        SettingsSearchItem(id: "display", tabID: "appearance", title: "显示屏幕与跟随鼠标换屏", subtitle: "固定屏幕或自动跟随鼠标切换显示器", keywords: ["display", "monitor", "screen", "mouse", "屏幕", "显示器", "多屏", "跟随鼠标"]),
        SettingsSearchItem(id: "scale", tabID: "appearance", title: "岛体缩放与水平偏移", subtitle: "80%–140% 缩放与顶部左右微调", keywords: ["scale", "size", "offset", "zoom", "大小", "缩放", "偏移", "居中"]),
        SettingsSearchItem(id: "wing", tabID: "appearance", title: "刘海两翼高度与对齐方式", subtitle: "向内聚拢 / 左右均衡，自定义 28–40pt 高度", keywords: ["wing", "height", "align", "两翼", "高度", "对齐", "刘海"]),
        SettingsSearchItem(id: "occlusion", tabID: "appearance", title: "窗口遮挡自动避让", subtitle: "被浏览器或指定应用窗口遮挡时缩为极简条", keywords: ["occlusion", "avoid", "browser", "chrome", "safari", "遮挡", "避让", "浏览器"]),
        SettingsSearchItem(id: "oled", tabID: "appearance", title: "OLED 防烧屏像素偏移", subtitle: "收起静止时每 45 秒微移 ±3 pt", keywords: ["oled", "pixel", "shift", "burn", "烧屏", "像素", "偏移"]),
        SettingsSearchItem(id: "swipe", tabID: "appearance", title: "触控板双指滑动手势", subtitle: "横滑翻页、下滑展开、顶部栏上滑收起", keywords: ["trackpad", "swipe", "gesture", "触控板", "手势", "滑动", "翻页"]),
        SettingsSearchItem(id: "shelfDrop", tabID: "appearance", title: "拖入置物架后保持展开", subtitle: "拖入文件自动钉住面板不收起", keywords: ["shelf", "drop", "pin", "keep", "置物架", "拖拽", "保持展开"]),
        SettingsSearchItem(id: "clickThrough", tabID: "appearance", title: "鼠标穿透模式", subtitle: "收起态完全不拦截鼠标点击与悬停，可用快捷键呼出", keywords: ["click", "through", "passthrough", "ignore", "鼠标穿透", "穿透", "误触"]),
        SettingsSearchItem(id: "hoverDots", tabID: "appearance", title: "悬停底部圆点自动切页", subtitle: "鼠标悬停页面指示圆点直接切换模块", keywords: ["hover", "dot", "switch", "page", "悬停切页", "圆点", "切页"]),
        SettingsSearchItem(id: "hoverDelay", tabID: "appearance", title: "悬停展开与防误触延迟", subtitle: "极速 0.05s / 灵敏 0.10s / 稳重 0.25s 或仅点击展开", keywords: ["hover", "delay", "click", "expand", "悬停", "误触", "点击展开", "延迟"]),
        SettingsSearchItem(id: "hotkey", tabID: "appearance", title: "全局呼出快捷键", subtitle: "⌥ Space / ⌃ Space / ⌘⇧ D 及键盘 1–9 切页", keywords: ["hotkey", "shortcut", "keyboard", "快捷键", "热键", "键盘"]),
        SettingsSearchItem(id: "fullscreen", tabID: "appearance", title: "全屏视频/游戏自动隐藏", subtitle: "全屏时隐身，贴边轻触可呼出", keywords: ["fullscreen", "game", "video", "hide", "全屏", "游戏", "隐藏"]),
        SettingsSearchItem(id: "capture", tabID: "appearance", title: "截图和录屏中隐藏岛仔", subtitle: "共享屏幕或录屏时自动隐身", keywords: ["screenshot", "record", "capture", "privacy", "截图", "录屏", "共享"]),
        SettingsSearchItem(id: "loginItem", tabID: "appearance", title: "开机自动启动", subtitle: "通过 macOS SMAppService 开机自启", keywords: ["launch", "login", "startup", "boot", "开机", "自启"]),

        // Pages & Resident Bar
        SettingsSearchItem(id: "resident", tabID: "pages", title: "收起状态常驻信息与宠物", subtitle: "岛仔宠物、24小时制、农历、天气、AI 额度、邮件、CPU、蓝牙", keywords: ["pet", "lunar", "resident", "clock", "bar", "宠物", "常驻", "农历", "时钟", "歌词"]),
        SettingsSearchItem(id: "hud", tabID: "pages", title: "系统 HUD 与会议免打扰", subtitle: "亮度、输入法、蓝牙连接/低电量、隐私灯与会议免打扰", keywords: ["hud", "brightness", "ime", "input", "meeting", "quiet", "dnd", "亮度", "输入法", "蓝牙", "会议", "免打扰", "隐私"]),
        SettingsSearchItem(id: "dockBadge", tabID: "pages", title: "微信 / QQ / 飞书未读角标提醒", subtitle: "读取 Dock 未读角标并一键切窗", keywords: ["wechat", "qq", "feishu", "dingtalk", "slack", "telegram", "dock", "badge", "微信", "消息", "角标", "未读"]),
        SettingsSearchItem(id: "pageOrder", tabID: "pages", title: "功能页开关与拖拽排序", subtitle: "自定义十四大模块的显示与翻页顺序", keywords: ["order", "sort", "pages", "reorder", "页面", "排序", "模块"]),

        // AI Quota
        SettingsSearchItem(id: "aiQuota", tabID: "aiQuota", title: "AI 额度监控与本机 CLI 发现", subtitle: "DeepSeek、GLM、MiniMax、OpenCode Go、中转站、Codex/Claude", keywords: ["ai", "quota", "deepseek", "glm", "minimax", "claude", "codex", "kimi", "kiro", "relay", "newapi", "额度", "余额", "中转"]),
        SettingsSearchItem(id: "aiDecimals", tabID: "aiQuota", title: "AI 余额小数位与账号排序", subtitle: "0 / 2 / 4 位小数显示与账号上下排序", keywords: ["decimal", "precision", "sort", "小数位", "精度", "排序"]),

        // Mail
        SettingsSearchItem(id: "mail", tabID: "mail", title: "IMAP 邮箱与验证码自动识别", subtitle: "QQ / 163 / 126 / 企业邮 / iCloud / Gmail / 自定义 993", keywords: ["mail", "imap", "otp", "code", "qq", "163", "gmail", "icloud", "邮箱", "验证码", "授权码"]),

        // Daily
        SettingsSearchItem(id: "focus", tabID: "daily", title: "番茄专注与休息时长", subtitle: "自定义专注分钟数与休息分钟数", keywords: ["pomodoro", "focus", "timer", "break", "番茄", "专注", "计时"]),
        SettingsSearchItem(id: "health", tabID: "daily", title: "饮水目标与久坐提醒", subtitle: "每日饮水目标、杯量与久坐活动提醒", keywords: ["water", "drink", "stand", "health", "喝水", "饮水", "久坐", "健康"]),
        SettingsSearchItem(id: "calendar", tabID: "daily", title: "日程临近提醒与剪贴板历史", subtitle: "提前 5/10/15 分钟提醒、一键入会与 30 条剪贴板记录", keywords: ["calendar", "event", "clipboard", "ocr", "日程", "会议", "剪贴板", "提醒"]),

        // Weather & Music
        SettingsSearchItem(id: "weather", tabID: "weatherMusic", title: "天气数据源（Open-Meteo / 和风天气）", subtitle: "多城市切换、专属 Host 与钥匙串 API Key", keywords: ["weather", "qweather", "city", "open-meteo", "天气", "和风", "城市"]),
        SettingsSearchItem(id: "lyrics", tabID: "weatherMusic", title: "同步歌词偏移与 media-control", subtitle: "微调 LRC 歌词时间轴与全局正在播放", keywords: ["lyrics", "lrc", "music", "media-control", "spotify", "netease", "歌词", "音乐", "网易云", "偏移"]),

        // Diagnostics & About
        SettingsSearchItem(id: "language", tabID: "appearance", title: "界面语言（简体中文 / English）", subtitle: "支持跟随系统或即时切换中英文界面", keywords: ["language", "english", "chinese", "i18n", "locale", "语言", "英文", "中文", "双语"]),
        SettingsSearchItem(id: "secondaryHotkeys", tabID: "appearance", title: "独立快捷动作热键（极简 / 穿透 / 取色 / 工作台）", subtitle: "⌃⌥M 极简细线、⌃⌥P 鼠标穿透、⌃⌥C 取色、⌃⌥W 工作台", keywords: ["hotkey", "shortcut", "minimal", "passthrough", "color", "workbench", "快捷键", "热键", "极简", "取色"]),
        SettingsSearchItem(id: "miniArtwork", tabID: "pages", title: "收起态迷你专辑封面与播放进度细线", subtitle: "听歌收起时展示缩略封面与 2pt 实时播放进度线", keywords: ["artwork", "album", "music", "progress", "mini", "迷你封面", "封面", "进度", "音乐"]),
        SettingsSearchItem(id: "systemFocus", tabID: "pages", title: "macOS 系统专注模式（勿扰）联动", subtitle: "系统开启勿扰/工作专注时自动静音非关键岛顶弹窗", keywords: ["focus", "dnd", "disturb", "quiet", "专注模式", "勿扰", "免打扰"]),
        SettingsSearchItem(id: "urlScheme", tabID: "about", title: "daozai:// URL Scheme 外部自动化接口", subtitle: "通过终端脚本、Raycast、快捷指令或 AI Hook 推送岛顶提醒", keywords: ["url", "scheme", "webhook", "raycast", "cli", "automation", "shortcuts", "协议", "自动化", "快捷指令"]),
        SettingsSearchItem(id: "perfMetric", tabID: "pages", title: "收起栏常驻性能指标（CPU / 内存 / 网速 / 功耗）", subtitle: "自由选择收起态显示 CPU%、内存%、实时网速或整机功耗", keywords: ["cpu", "memory", "network", "power", "watts", "resident", "性能", "网速", "内存", "功耗"]),
        SettingsSearchItem(id: "ics", tabID: "daily", title: "ICS 订阅日历（飞书 / 钉钉 / 节假日）", subtitle: "直接订阅 HTTPS / webcal .ics 日历链接并自动提取会议地址", keywords: ["ics", "ical", "caldav", "subscribe", "holiday", "feishu", "订阅", "日历", "节假日"]),
        SettingsSearchItem(id: "backup", tabID: "about", title: "配置备份导出与恢复", subtitle: "一键导出/导入非敏感配置、待办、便签与本机日程（不含钥匙串密钥）", keywords: ["backup", "export", "import", "migrate", "json", "备份", "导出", "导入", "迁移"]),
        SettingsSearchItem(id: "onboarding", tabID: "about", title: "重新打开新手引导向导", subtitle: "快速重选停靠位置、皮肤主题与常用模块", keywords: ["onboarding", "welcome", "guide", "wizard", "引导", "新手", "向导"]),
        SettingsSearchItem(id: "diagnostics", tabID: "diagnostics", title: "权限与运行环境体检", subtitle: "辅助功能、系统日历、media-control、开机自启、液态玻璃检测", keywords: ["permission", "accessibility", "check", "health", "权限", "体检", "辅助功能", "日历"]),
        SettingsSearchItem(id: "about", tabID: "about", title: "应用内一键更新与数据目录", subtitle: "GitHub Releases 校验下载更新与本机配置路径", keywords: ["update", "version", "about", "github", "sha256", "更新", "版本", "关于", "目录"])
    ]

    public static func search(_ rawQuery: String) -> [SettingsSearchItem] {
        let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return [] }
        let terms = query.split(whereSeparator: \.isWhitespace).map(String.init)
        return allItems.filter { item in
            let haystack = ([item.title, item.subtitle] + item.keywords).joined(separator: " ").lowercased()
            return terms.allSatisfy { haystack.contains($0) }
        }
    }
}
