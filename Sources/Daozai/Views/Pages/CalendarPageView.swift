import SwiftUI
import DaozaiCore

public struct CalendarPageView: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette

    @State private var addingEvent = false
    @State private var draftTitle = ""
    @State private var draftHour = 14
    @State private var draftMinute = 0

    private let cal: Calendar = {
        var c = Calendar.current
        c.firstWeekday = 2 // Monday first (matching Daozai screenshot)
        return c
    }()

    private static let monthTitleFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy年M月"
        return f
    }()
    private static let monthTitleEnFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMM yyyy"
        return f
    }()
    private static let dayTitleFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "M月d日"
        return f
    }()
    private static let dayTitleEnFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMM d"
        return f
    }()
    private static let timeFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    public var body: some View {
        HStack(spacing: 12) {
            // Left: Month calendar + Lunar date
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Button { vm.shiftCalendarMonth(by: -1) } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(palette.secondaryText)
                    }
                    .buttonStyle(.plain)

                    Text(monthTitle(vm.calendarMonth))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.primaryText)

                    Button { vm.shiftCalendarMonth(by: 1) } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(palette.secondaryText)
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    if !cal.isDateInToday(vm.selectedCalendarDay) || !cal.isDate(vm.calendarMonth, equalTo: Date(), toGranularity: .month) {
                        Button(vm.t("今", "Now")) {
                            let today = Date()
                            vm.calendarMonth = today
                            vm.selectedCalendarDay = today
                            vm.refreshCalendarEvents()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(DaozaiColors.blue)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(DaozaiColors.blue.opacity(0.16)))
                        .help(vm.t("回到今天", "Jump to Today"))
                    }

                    if !vm.isEnglish {
                        Text(LunarCalendar.info(for: vm.selectedCalendarDay).fullLabel)
                            .font(.system(size: 9.5))
                            .foregroundStyle(DaozaiColors.blue)
                    }
                }

                // Weekday header
                let weekdays = vm.isEnglish ? ["M", "T", "W", "T", "F", "S", "S"] : ["一", "二", "三", "四", "五", "六", "日"]
                HStack(spacing: 0) {
                    ForEach(Array(weekdays.enumerated()), id: \.offset) { _, wd in
                        Text(wd)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(palette.dimText)
                            .frame(maxWidth: .infinity)
                    }
                }

                // Month grid (dynamically 5 or 6 rows so 30/31 are never truncated)
                let cells = CalendarGridCalculator.monthGridDates(for: vm.calendarMonth, calendar: cal)
                let isSixRows = cells.count > 35
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 7), spacing: isSixRows ? 1.5 : 3) {
                    ForEach(cells, id: \.self) { date in
                        let inMonth = cal.isDate(date, equalTo: vm.calendarMonth, toGranularity: .month)
                        let isSelected = cal.isDate(date, inSameDayAs: vm.selectedCalendarDay)
                        let isToday = cal.isDateInToday(date)
                        let hasEvent = vm.calendarEvents.contains { cal.isDate($0.startDate, inSameDayAs: date) }

                        Button {
                            vm.selectedCalendarDay = date
                        } label: {
                            VStack(spacing: isSixRows ? 0.5 : 1) {
                                Text("\(cal.component(.day, from: date))")
                                    .font(.system(size: isSixRows ? 9.5 : 10, weight: isToday || isSelected ? .bold : .regular, design: .rounded))
                                    .foregroundStyle(
                                        isSelected ? .white : (inMonth ? (isToday ? DaozaiColors.blue : palette.primaryText) : palette.dimText.opacity(0.45))
                                    )
                                    .frame(width: 19, height: isSixRows ? 15 : 17)
                                    .background(
                                        Circle().fill(isSelected ? DaozaiColors.blue : Color.clear)
                                    )
                                Circle()
                                    .fill(hasEvent ? (isSelected ? .white : DaozaiColors.blue) : Color.clear)
                                    .frame(width: 3, height: 3)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(width: 168)

            // Right: Selected Day Timeline
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(dayTitle(vm.selectedCalendarDay))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.primaryText)
                    Spacer()
                    if !vm.calendarAuthorized {
                        Button(vm.t("连接系统日历", "Connect Calendar")) {
                            vm.requestCalendarPermission()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(DaozaiColors.blue)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(DaozaiColors.blue.opacity(0.16)))
                    }
                    Button {
                        addingEvent.toggle()
                        vm.isEditingInput = addingEvent
                    } label: {
                        Text(addingEvent ? vm.t("取消", "Cancel") : vm.t("+ 新增", "+ Add"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(addingEvent ? palette.secondaryText : .white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(addingEvent ? palette.buttonBackground : DaozaiColors.blue))
                    }
                    .buttonStyle(.plain)
                }

                if addingEvent {
                    addEventForm
                } else {
                    dayTimelineList
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.horizontal, 4)
        .onDisappear {
            if addingEvent {
                addingEvent = false
                vm.isEditingInput = false
            }
        }
    }

    private var addEventForm: some View {
        VStack(alignment: .leading, spacing: 7) {
            TextField(vm.t("日程标题，回车保存…", "Event title, Enter to save…"), text: $draftTitle)
                .textFieldStyle(.plain)
                .font(.system(size: 11.5))
                .foregroundStyle(palette.primaryText)
                .padding(.horizontal, 8)
                .padding(.vertical, 5.5)
                .background(RoundedRectangle(cornerRadius: 7).fill(palette.buttonBackground))
                .onSubmit { commitEvent() }

            HStack(spacing: 6) {
                Text(vm.t("时间", "Time"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.secondaryText)
                Stepper(value: $draftHour, in: 0...23) {
                    Text(String(format: "%02d:%02d", draftHour, draftMinute))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.primaryText)
                }
                .controlSize(.mini)
                Spacer()
                Button(vm.t("保存", "Save")) { commitEvent() }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(DaozaiColors.green))
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))
    }

    private var dayTimelineList: some View {
        let dayEvents = vm.calendarEvents.filter { cal.isDate($0.startDate, inSameDayAs: vm.selectedCalendarDay) }

        return Group {
            if dayEvents.isEmpty {
                VStack(spacing: 4) {
                    Image(systemName: "calendar.badge.checkmark")
                        .font(.system(size: 18))
                        .foregroundStyle(palette.dimText)
                    Text(vm.t("当日暂无日程安排", "No events scheduled"))
                        .font(.system(size: 11))
                        .foregroundStyle(palette.secondaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 5) {
                        ForEach(dayEvents) { event in
                            HStack(spacing: 7) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(DaozaiColors.fromHex(event.colorHex))
                                    .frame(width: 3, height: 24)

                                VStack(alignment: .leading, spacing: 1.5) {
                                    Text(event.title)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(palette.primaryText)
                                        .lineLimit(1)
                                    HStack(spacing: 5) {
                                        Text(event.isAllDay ? vm.t("全天", "All Day") : "\(timeText(event.startDate)) - \(timeText(event.endDate))")
                                            .font(.system(size: 9.5, design: .monospaced))
                                            .foregroundStyle(palette.secondaryText)
                                        if let countdown = countdownBadge(for: event) {
                                            Text(countdown)
                                                .font(.system(size: 9, weight: .semibold))
                                                .foregroundStyle(DaozaiColors.blue)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1)
                                                .background(Capsule().fill(DaozaiColors.blue.opacity(0.16)))
                                        }
                                    }
                                }
                                Spacer(minLength: 0)

                                if let meetingURL = event.meetingURL {
                                    Button {
                                        vm.openMeetingURL(meetingURL)
                                    } label: {
                                        HStack(spacing: 2.5) {
                                            Image(systemName: "video.fill")
                                                .font(.system(size: 8.5, weight: .bold))
                                            Text(vm.t("入会", "Join"))
                                                .font(.system(size: 9, weight: .semibold))
                                        }
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2.5)
                                        .background(Capsule().fill(DaozaiColors.green))
                                    }
                                    .buttonStyle(.plain)
                                    .help(vm.t("打开 \(event.meetingProvider ?? "线上会议")", "Join \(event.meetingProvider ?? "Meeting")"))
                                }

                                if event.isLocal {
                                    Button {
                                        vm.deleteLocalCalendarEvent(event)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 9, weight: .bold))
                                            .foregroundStyle(palette.dimText)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.cardBackground))
                        }
                    }
                }
            }
        }
    }

    private func commitEvent() {
        guard !draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        var comps = cal.dateComponents([.year, .month, .day], from: vm.selectedCalendarDay)
        comps.hour = draftHour
        comps.minute = draftMinute
        let start = cal.date(from: comps) ?? vm.selectedCalendarDay
        vm.addLocalCalendarEvent(title: draftTitle, startDate: start)
        draftTitle = ""
        addingEvent = false
        vm.isEditingInput = false
    }

    private func monthTitle(_ date: Date) -> String {
        (vm.isEnglish ? Self.monthTitleEnFmt : Self.monthTitleFmt).string(from: date)
    }

    private func dayTitle(_ date: Date) -> String {
        let prefix = cal.isDateInToday(date) ? vm.t("今天 · ", "Today · ") : ""
        return prefix + (vm.isEnglish ? Self.dayTitleEnFmt : Self.dayTitleFmt).string(from: date)
    }

    private func timeText(_ date: Date) -> String {
        Self.timeFmt.string(from: date)
    }

    private func countdownBadge(for event: CalendarEventItem) -> String? {
        guard !event.isAllDay else { return nil }
        let mins = Int(event.startDate.timeIntervalSinceNow / 60.0)
        if mins > 0 && mins <= 120 {
            return vm.isEnglish ? "in \(mins)m" : "\(mins) 分钟后"
        }
        return nil
    }
}
