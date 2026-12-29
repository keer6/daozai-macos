import SwiftUI
import DaozaiCore

/// Unified "Time Island" timeline merging hourly weather, today's calendar events, and active todos
/// along an interactive scrubbable 12-hour sky timeline.
public struct TimeIslandPageView: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette

    @State private var selectedOffset: Int = 0
    @State private var windowStartOffset: Int = 0
    @State private var isRoaming: Bool = false
    @State private var roamTask: Task<Void, Never>? = nil

    private static let shortTimeFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    private var slots: [TimeSlot] {
        let now = Date()
        let cal = Calendar.current
        let currentHour = cal.component(.hour, from: now)
        let hourly = vm.weather?.hourly ?? []

        return (0..<16).map { offset in
            let targetDate = cal.date(byAdding: .hour, value: offset, to: now) ?? now
            let hr = cal.component(.hour, from: targetDate)
            let label = offset == 0 ? vm.t("现在", "Now") : String(format: "%02d:00", hr)
            let forecast: WeatherHourForecast? = hourly.indices.contains(offset)
                ? hourly[offset]
                : hourly.first(where: { $0.hour == hr })
            let hasEvent = todayEvents.contains { ev in
                guard !ev.isAllDay else { return false }
                let evHour = cal.component(.hour, from: ev.startDate)
                let evEndHour = cal.component(.hour, from: ev.endDate)
                return hr >= evHour && hr <= max(evHour, evEndHour)
            }
            return TimeSlot(
                offset: offset,
                hour: hr,
                label: label,
                temp: forecast?.temperature ?? (offset == 0 ? vm.weather?.temperature : nil),
                wmoCode: forecast?.wmoCode ?? (vm.weather?.wmoCode ?? 1),
                isDay: forecast?.isDay ?? (6...18).contains(hr),
                rainProbability: forecast?.rainProbability ?? 0,
                hasEvent: hasEvent,
                isCurrentHour: hr == currentHour && offset == 0
            )
        }
    }

    private var todayEvents: [CalendarEventItem] {
        let cal = Calendar.current
        let now = Date()
        return vm.calendarEvents
            .filter { cal.isDate($0.startDate, inSameDayAs: now) }
            .sorted { $0.startDate < $1.startDate }
    }

    private var activeTodos: [TodoItem] {
        vm.todos.filter { !$0.completed }
    }

    public var body: some View {
        let allSlots = slots
        let currentSlot = allSlots.indices.contains(selectedOffset) ? allSlots[selectedOffset] : allSlots[0]
        let visibleSlice = Array(allSlots.dropFirst(windowStartOffset).prefix(8))

        VStack(spacing: 6) {
            // Top: 8-hour Sky & Weather Timeline (non-scrolling HStack so horizontal trackpad swipe stays dedicated to page flipping)
            HStack(spacing: 4) {
                ForEach(visibleSlice) { slot in
                    let selected = slot.offset == selectedOffset
                    Button {
                        stopRoaming()
                        withAnimation(.easeInOut(duration: 0.16)) {
                            selectedOffset = slot.offset
                        }
                    } label: {
                        VStack(spacing: 2) {
                            Text(slot.label)
                                .font(.system(size: 8.5, weight: selected ? .bold : .medium, design: .rounded))
                                .foregroundStyle(selected ? .white : palette.secondaryText)
                                .lineLimit(1)

                            Image(systemName: WeatherConditionKind.from(wmoCode: slot.wmoCode, isDay: slot.isDay).sfSymbol)
                                .symbolRenderingMode(.multicolor)
                                .font(.system(size: 11))
                                .frame(height: 13)

                            Text(slot.temp.map { "\(Int(round($0)))°" } ?? "--")
                                .font(.system(size: 9.5, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(selected ? .white : palette.primaryText)

                            Circle()
                                .fill(slot.hasEvent ? (selected ? .white : DaozaiColors.blue) : Color.clear)
                                .frame(width: 3.5, height: 3.5)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(selected ? skyAccent(hour: slot.hour).opacity(0.90) : palette.cardBackground.opacity(0.82))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(selected ? Color.white.opacity(0.35) : Color.clear, lineWidth: 0.8)
                        )
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    stopRoaming()
                    withAnimation(.easeInOut(duration: 0.18)) {
                        windowStartOffset = windowStartOffset == 0 ? 8 : 0
                        if selectedOffset < windowStartOffset || selectedOffset >= windowStartOffset + 8 {
                            selectedOffset = windowStartOffset
                        }
                    }
                } label: {
                    Image(systemName: windowStartOffset == 0 ? "chevron.right" : "chevron.left")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(palette.secondaryText)
                        .frame(width: 16, height: 48)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(palette.cardBackground.opacity(0.7)))
                }
                .buttonStyle(.plain)
                .help(windowStartOffset == 0 ? vm.t("查看后 8 小时", "Next 8 hours") : vm.t("回到前 8 小时", "Previous 8 hours"))
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 3)
            .frame(height: 54)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(skyGradient(hour: currentSlot.hour))
            )

            // Bottom: Left moment weather + Right merged agenda & todos
            HStack(spacing: 7) {
                momentSummaryCard(slot: currentSlot)
                    .frame(width: 142)

                mergedAgendaCard(slot: currentSlot)
                    .frame(maxWidth: .infinity)
            }
            .frame(maxHeight: .infinity)
        }
        .padding(.horizontal, 4)
        .onDisappear {
            stopRoaming()
        }
    }

    private func toggleRoaming() {
        if isRoaming {
            stopRoaming()
            return
        }
        isRoaming = true
        roamTask?.cancel()
        roamTask = Task { @MainActor in
            while !Task.isCancelled && isRoaming {
                try? await Task.sleep(for: .milliseconds(850))
                guard !Task.isCancelled && isRoaming else { break }
                withAnimation(.easeInOut(duration: 0.25)) {
                    let next = (selectedOffset + 1) % 16
                    selectedOffset = next
                    windowStartOffset = next >= 8 ? 8 : 0
                }
            }
        }
    }

    private func stopRoaming() {
        isRoaming = false
        roamTask?.cancel()
        roamTask = nil
    }

    private func momentSummaryCard(slot: TimeSlot) -> some View {
        let now = Date()
        let cal = Calendar.current
        let minsElapsed = cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)
        let dayRatio = max(0, min(1, Double(minsElapsed) / 1440.0))

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Text(slot.offset == 0 ? vm.t("此刻", "Now") : slot.label)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(palette.primaryText)
                if slot.offset > 0 {
                    Text("+\(slot.offset)h")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(skyAccent(hour: slot.hour))
                }
                Spacer(minLength: 0)
                Button {
                    toggleRoaming()
                } label: {
                    HStack(spacing: 2.5) {
                        Image(systemName: isRoaming ? "pause.fill" : "play.fill")
                            .font(.system(size: 7.5, weight: .bold))
                        Text(isRoaming ? vm.t("停止", "Stop") : vm.t("漫游", "Roam"))
                            .font(.system(size: 8.5, weight: .semibold))
                    }
                    .foregroundStyle(isRoaming ? .white : skyAccent(hour: slot.hour))
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(isRoaming ? skyAccent(hour: slot.hour) : skyAccent(hour: slot.hour).opacity(0.16)))
                }
                .buttonStyle(.plain)
                .help(vm.t("自动漫游预览全天晴雨昼夜变化", "Auto-preview sky & weather timeline"))

                if selectedOffset != 0 && !isRoaming {
                    Button(vm.t("回现在", "Now")) {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            windowStartOffset = 0
                            selectedOffset = 0
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(DaozaiColors.blue)
                }
            }

            HStack(spacing: 7) {
                Image(systemName: WeatherConditionKind.from(wmoCode: slot.wmoCode, isDay: slot.isDay).sfSymbol)
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 22))
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text(slot.temp.map { "\(Int(round($0)))°" } ?? "--°")
                        .font(.system(size: 18, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(palette.primaryText)
                    HStack(spacing: 4) {
                        Text(WeatherConditionKind.describe(wmoCode: slot.wmoCode))
                            .font(.system(size: 9.5))
                            .foregroundStyle(palette.secondaryText)
                            .lineLimit(1)
                        if slot.rainProbability >= 20 {
                            Text("\(slot.rainProbability)%雨")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(DaozaiColors.blue)
                        }
                    }
                }
            }

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 2.5) {
                HStack {
                    Text(vm.t("今日进度", "Day Progress"))
                        .font(.system(size: 8.5))
                        .foregroundStyle(palette.dimText)
                    Spacer()
                    Text("\(Int(round(dayRatio * 100)))%")
                        .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(palette.secondaryText)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.trackBackground)
                        Capsule()
                            .fill(skyAccent(hour: slot.hour))
                            .frame(width: max(4, geo.size.width * CGFloat(dayRatio)))
                    }
                }
                .frame(height: 4)
            }
        }
        .padding(8)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))
    }

    private func mergedAgendaCard(slot: TimeSlot) -> some View {
        let cal = Calendar.current
        let events = todayEvents
        let todos = activeTodos

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(vm.t("今日日程与待办", "Today's Agenda & Tasks"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.secondaryText)
                Spacer()
                Button(vm.t("日程", "Calendar")) { vm.selectPage(.calendar) }
                    .buttonStyle(.plain)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(DaozaiColors.blue)
                Button(vm.t("待办", "Tasks")) { vm.selectPage(.todo) }
                    .buttonStyle(.plain)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(DaozaiColors.green)
            }

            if events.isEmpty && todos.isEmpty {
                VStack(spacing: 3) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 15))
                        .foregroundStyle(DaozaiColors.yellow)
                    Text(vm.t("今天安排从容，专注当下", "Clear schedule today — stay focused"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.secondaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 4) {
                    ForEach(events.prefix(2)) { ev in
                        let evHour = cal.component(.hour, from: ev.startDate)
                        let highlighted = !ev.isAllDay && evHour == slot.hour
                        HStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(DaozaiColors.fromHex(ev.colorHex))
                                .frame(width: 3, height: 14)
                            Text(ev.isAllDay ? vm.t("全天", "All Day") : shortTime(ev.startDate))
                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(highlighted ? DaozaiColors.blue : palette.secondaryText)
                            Text(ev.title)
                                .font(.system(size: 10.5, weight: highlighted ? .semibold : .regular))
                                .foregroundStyle(palette.primaryText)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            if let url = ev.meetingURL {
                                Button(vm.t("入会", "Join")) {
                                    vm.openMeetingURL(url)
                                }
                                .buttonStyle(.plain)
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(DaozaiColors.green))
                                .help(vm.t("一键打开 \(ev.meetingProvider ?? "会议")", "Join \(ev.meetingProvider ?? "Meeting")"))
                            }
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(highlighted ? DaozaiColors.blue.opacity(0.18) : palette.buttonBackground.opacity(0.55))
                        )
                    }

                    ForEach(todos.prefix(max(1, 3 - min(2, events.count)))) { todo in
                        Button {
                            vm.toggleTodo(todo)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "circle")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(DaozaiColors.green)
                                Text(todo.title)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(palette.primaryText)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                                if let badge = todo.repeatBadge {
                                    Text(badge)
                                        .font(.system(size: 8.5))
                                        .foregroundStyle(palette.dimText)
                                }
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(palette.buttonBackground.opacity(0.42))
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(8)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))
    }

    private func skyAccent(hour: Int) -> Color {
        switch hour {
        case 5...7: return Color(red: 245/255, green: 146/255, blue: 92/255)
        case 8...16: return DaozaiColors.blue
        case 17...19: return DaozaiColors.orange
        default: return DaozaiColors.purple
        }
    }

    private func skyGradient(hour: Int) -> LinearGradient {
        let opacity = palette.isLight ? 0.16 : 0.22
        switch hour {
        case 5...7:
            return LinearGradient(colors: [Color.orange.opacity(opacity), DaozaiColors.purple.opacity(opacity * 0.7)], startPoint: .leading, endPoint: .trailing)
        case 8...16:
            return LinearGradient(colors: [DaozaiColors.blue.opacity(opacity), DaozaiColors.cyan.opacity(opacity * 0.7)], startPoint: .leading, endPoint: .trailing)
        case 17...19:
            return LinearGradient(colors: [DaozaiColors.orange.opacity(opacity), Color.pink.opacity(opacity * 0.7)], startPoint: .leading, endPoint: .trailing)
        default:
            return LinearGradient(colors: [DaozaiColors.purple.opacity(opacity), Color.indigo.opacity(opacity * 0.8)], startPoint: .leading, endPoint: .trailing)
        }
    }

    private func shortTime(_ date: Date) -> String {
        Self.shortTimeFmt.string(from: date)
    }
}

private struct TimeSlot: Identifiable {
    var id: Int { offset }
    let offset: Int
    let hour: Int
    let label: String
    let temp: Double?
    let wmoCode: Int
    let isDay: Bool
    let rainProbability: Int
    let hasEvent: Bool
    let isCurrentHour: Bool
}
