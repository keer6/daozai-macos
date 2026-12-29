import Foundation
import EventKit
import AppKit
import DaozaiCore

/// Native macOS Calendar service combining EventKit (iCloud / Exchange / Google / System Calendars) + local Daozai events.
@MainActor
public final class CalendarService {
    private let store = EKEventStore()
    private let localFile = "local-calendar.json"

    public private(set) var authorizationGranted: Bool = false
    public private(set) var localEvents: [LocalCalendarEvent] = []
    public private(set) var subscribedEvents: [CalendarEventItem] = []

    public init() {
        localEvents = DaozaiStorage.load([LocalCalendarEvent].self, from: localFile) ?? []
        let status = EKEventStore.authorizationStatus(for: .event)
        authorizationGranted = (status == .fullAccess)
    }

    /// Asynchronously fetches enabled HTTPS `.ics` calendar subscriptions (capped at 2 MiB per feed).
    public func refreshICSSubscriptions(_ subscriptions: [ICSSubscription]) async {
        let enabled = subscriptions.filter(\.enabled)
        guard !enabled.isEmpty else {
            subscribedEvents = []
            return
        }
        var collected: [CalendarEventItem] = []
        for sub in enabled {
            guard let url = ICSParser.validateSubscriptionURL(sub.urlString) else { continue }
            var req = URLRequest(url: url, timeoutInterval: 10)
            req.setValue("DaozaiMac/1.0", forHTTPHeaderField: "User-Agent")
            guard let (data, resp) = try? await URLSession.shared.data(for: req),
                  let http = resp as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  data.count <= 2 * 1024 * 1024,
                  let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
            else { continue }

            let parsed = ICSParser.parse(text, calendarName: sub.name, colorHex: sub.colorHex)
            collected.append(contentsOf: parsed)
        }
        subscribedEvents = collected
    }

    public func requestSystemCalendarAccess() async -> Bool {
        let status = EKEventStore.authorizationStatus(for: .event)
        if status == .fullAccess {
            authorizationGranted = true
            return true
        }
        do {
            let granted = try await store.requestFullAccessToEvents()
            authorizationGranted = granted
            return granted
        } catch {
            authorizationGranted = false
            return false
        }
    }

    public func events(inMonth monthDate: Date) -> [CalendarEventItem] {
        let cal = Calendar.current
        guard let monthInterval = cal.dateInterval(of: .month, for: monthDate) else { return [] }
        let start = cal.date(byAdding: .day, value: -7, to: monthInterval.start) ?? monthInterval.start
        let end = cal.date(byAdding: .day, value: 7, to: monthInterval.end) ?? monthInterval.end

        var combined: [CalendarEventItem] = localEvents
            .filter { $0.endDate >= start && $0.startDate <= end }
            .map { $0.toEventItem() }

        combined.append(contentsOf: subscribedEvents.filter { $0.endDate >= start && $0.startDate <= end })

        if authorizationGranted {
            let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
            let ekEvents = store.events(matching: predicate)
            for ev in ekEvents {
                let hex = ev.calendar?.color.flatMap(Self.hexString) ?? "#3EACF8"
                let meeting = MeetingLinkExtractor.extract(
                    url: ev.url?.absoluteString,
                    location: ev.location,
                    notes: ev.notes
                )
                combined.append(CalendarEventItem(
                    id: ev.eventIdentifier ?? UUID().uuidString,
                    title: ev.title ?? "无标题日程",
                    startDate: ev.startDate,
                    endDate: ev.endDate,
                    isAllDay: ev.isAllDay,
                    calendarName: ev.calendar?.title ?? "日历",
                    colorHex: hex,
                    isLocal: false,
                    meetingURL: meeting?.urlString,
                    meetingProvider: meeting?.providerName
                ))
            }
        }

        return combined.sorted { lhs, rhs in
            if lhs.isAllDay != rhs.isAllDay { return lhs.isAllDay }
            return lhs.startDate < rhs.startDate
        }
    }

    public func addLocalEvent(title: String, startDate: Date, durationMinutes: Int = 60, isAllDay: Bool = false) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let end = Calendar.current.date(byAdding: .minute, value: max(15, durationMinutes), to: startDate) ?? startDate
        localEvents.append(LocalCalendarEvent(title: trimmed, startDate: startDate, endDate: end, isAllDay: isAllDay))
        DaozaiStorage.save(localEvents, to: localFile)
    }

    public func deleteLocalEvent(eventItemID: String) {
        let rawUUID = eventItemID.replacingOccurrences(of: "local-", with: "")
        localEvents.removeAll { $0.id.uuidString == rawUUID }
        DaozaiStorage.save(localEvents, to: localFile)
    }

    private static func hexString(from color: NSColor) -> String? {
        guard let rgb = color.usingColorSpace(.deviceRGB) else { return nil }
        return String(
            format: "#%02X%02X%02X",
            Int(round(rgb.redComponent * 255)),
            Int(round(rgb.greenComponent * 255)),
            Int(round(rgb.blueComponent * 255))
        )
    }
}
