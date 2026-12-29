import SwiftUI
import DaozaiCore

/// 13th module: Workbench featuring a natural-language quick command bar,
/// one-click Markdown Daily Report synthesizer, and persistent Quick Notes.
public struct WorkbenchPageView: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette

    @State private var commandDraft: String = ""
    @State private var noteDraft: String = ""
    @State private var showReportPreview: Bool = false
    @State private var reportMarkdown: String = ""
    @FocusState private var commandFocused: Bool
    @FocusState private var noteFocused: Bool

    public var body: some View {
        let en = vm.isEnglish
        ZStack {
            VStack(spacing: 6) {
                // Sub-tabs: Command & Report | Quick Notes
                HStack(spacing: 6) {
                    subTabPill(title: en ? "Command & Report" : "指令与日报", active: vm.workbenchSubTab == 0) {
                        vm.workbenchSubTab = 0
                    }
                    subTabPill(title: en ? "Notes (\(vm.quickNotes.count))" : "随手便签 (\(vm.quickNotes.count))", active: vm.workbenchSubTab == 1) {
                        vm.workbenchSubTab = 1
                    }
                    Spacer()

                    if vm.workbenchSubTab == 0 {
                        Button {
                            reportMarkdown = vm.generateAndCopyDailyReport()
                            showReportPreview = true
                        } label: {
                            Label(en ? "Daily Report" : "一键日报", systemImage: "doc.text.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.black.opacity(0.85))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(DaozaiColors.yellow))
                        }
                        .buttonStyle(.plain)
                        .help(en ? "Generate & copy Markdown daily report" : "汇总今日待办、日程与专注记录生成 Markdown 日报")
                    }
                }

                if vm.workbenchSubTab == 0 {
                    commandAndReportBody(en: en)
                } else {
                    quickNotesBody(en: en)
                }
            }
            .opacity(showReportPreview ? 0.12 : 1.0)
            .allowsHitTesting(!showReportPreview)

            if showReportPreview {
                reportPreviewOverlay(en: en)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .padding(.horizontal, 4)
        .animation(.easeInOut(duration: 0.16), value: showReportPreview)
        .onChange(of: commandFocused) { _, focused in
            vm.isEditingInput = focused || noteFocused
        }
        .onChange(of: noteFocused) { _, focused in
            vm.isEditingInput = focused || commandFocused
        }
        .onDisappear {
            commandFocused = false
            noteFocused = false
            vm.isEditingInput = false
        }
    }

    // MARK: - Command Bar & Live Daily Overview

    private func commandAndReportBody(en: Bool) -> some View {
        let parsed = NaturalCommandParser.parse(commandDraft)
        let doneCount = vm.todos.filter(\.completed).count
        let todayCount = vm.calendarEvents.filter { Calendar.current.isDateInToday($0.startDate) }.count

        return VStack(spacing: 6) {
            // Natural language input bar
            HStack(spacing: 6) {
                Image(systemName: "command")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(DaozaiColors.yellow)

                TextField(
                    en ? "Try: \"tomorrow 15:00 sync\", \"timer 5m tea\", \"skin snowfall\"…"
                       : "输入一句话：如「明天 15:00 评审」「倒计时 5m 泡茶」「切皮肤 落雪」…",
                    text: $commandDraft
                )
                .textFieldStyle(.plain)
                .font(.system(size: 11))
                .foregroundStyle(palette.primaryText)
                .focused($commandFocused)
                .onSubmit { runCommand() }

                if !commandDraft.isEmpty {
                    Button {
                        runCommand()
                    } label: {
                        Image(systemName: "return")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.black.opacity(0.85))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(DaozaiColors.yellow))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(palette.buttonBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(commandFocused ? DaozaiColors.yellow.opacity(0.6) : palette.strokeBorder, lineWidth: 1)
                    )
            )
            .onTapGesture {
                commandFocused = true
                vm.isEditingInput = true
            }

            // Live intent badge or quick command suggestions
            if let parsed {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 9.5))
                        .foregroundStyle(DaozaiColors.yellow)
                    Text(intentLabel(parsed, en: en))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.primaryText)
                        .lineLimit(1)
                    Spacer()
                    Text(en ? "Press Return" : "按回车执行")
                        .font(.system(size: 9))
                        .foregroundStyle(palette.dimText)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 7).fill(DaozaiColors.yellow.opacity(palette.isLight ? 0.16 : 0.14)))
            } else {
                HStack(spacing: 5) {
                    quickChip(en ? "3m Tea" : "倒计时 3m 泡茶", icon: "timer") {
                        vm.addAndStartQuickTimer(minutes: 3, label: en ? "Tea Timer" : "泡茶倒计时")
                    }
                    quickChip(en ? "Keep Awake" : "防休眠", icon: "cup.and.saucer.fill") {
                        vm.toggleKeepAwake()
                    }
                    quickChip(en ? "Color Pick" : "屏幕取色", icon: "eyedropper.halffull") {
                        vm.pickScreenColor()
                    }
                    quickChip(en ? "Pass-Through" : "鼠标穿透", icon: "cursorarrow.click.badge.clock") {
                        vm.toggleClickThrough()
                    }
                    Spacer(minLength: 0)
                }
            }

            // Today's 4 live productivity counters (click any card to jump to module)
            HStack(spacing: 6) {
                statTile(
                    icon: "checkmark.circle.fill",
                    color: DaozaiColors.green,
                    value: "\(doneCount)/\(vm.todos.count)",
                    label: en ? "Todos" : "待办完成"
                ) { vm.selectPage(.todo) }

                statTile(
                    icon: "calendar",
                    color: DaozaiColors.blue,
                    value: "\(todayCount)",
                    label: en ? "Today Events" : "今日日程"
                ) { vm.selectPage(.calendar) }

                statTile(
                    icon: "flame.fill",
                    color: DaozaiColors.redTop,
                    value: "\(vm.pomodoroCompletedCount)",
                    label: en ? "Pomodoros" : "完成番茄"
                ) { vm.selectPage(.focus) }

                statTile(
                    icon: "drop.fill",
                    color: DaozaiColors.cyan,
                    value: "\(vm.water.consumedML)ml",
                    label: en ? "Hydration" : "今日饮水"
                ) { vm.selectPage(.health) }
            }
            .frame(maxHeight: .infinity)
        }
    }

    // MARK: - Quick Notes Tab

    private func quickNotesBody(en: Bool) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                TextField(en ? "Jot down a quick note, press Return…" : "随手记一条灵感、代码片段或要点，回车保存…", text: $noteDraft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.primaryText)
                    .focused($noteFocused)
                    .onSubmit { saveNote() }

                Button(en ? "Save" : "记录") { saveNote() }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.black.opacity(0.85))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(DaozaiColors.yellow))
                    .disabled(noteDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.buttonBackground))
            .onTapGesture {
                noteFocused = true
                vm.isEditingInput = true
            }

            if vm.quickNotes.isEmpty {
                VStack(spacing: 4) {
                    Image(systemName: "note.text")
                        .font(.system(size: 18))
                        .foregroundStyle(palette.dimText)
                    Text(en ? "No quick notes yet" : "还没有随手便签，在上方输入回车即可保存")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.secondaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 4) {
                        ForEach(vm.quickNotes) { note in
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(note.pinned ? DaozaiColors.yellow : palette.dimText.opacity(0.5))
                                    .frame(width: 5, height: 5)
                                Text(note.content)
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.primaryText)
                                    .lineLimit(2)
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                Button { vm.copyQuickNote(note) } label: {
                                    Image(systemName: "doc.on.doc")
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(palette.secondaryText)
                                }
                                .buttonStyle(.plain)
                                .help(en ? "Copy note" : "复制便签")

                                Button { vm.togglePinQuickNote(note) } label: {
                                    Image(systemName: note.pinned ? "pin.fill" : "pin")
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(note.pinned ? DaozaiColors.yellow : palette.dimText)
                                }
                                .buttonStyle(.plain)

                                Button { vm.removeQuickNote(note) } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(palette.dimText)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.cardBackground))
                            .contentShape(Rectangle())
                            .onTapGesture { vm.copyQuickNote(note) }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func reportPreviewOverlay(en: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "doc.text.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(DaozaiColors.yellow)
                Text(en ? "Markdown Daily Report (Copied)" : "今日 Markdown 日报（已复制到剪贴板）")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                Spacer()
                Button {
                    showReportPreview = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(palette.secondaryText)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(palette.buttonBackground))
                }
                .buttonStyle(.plain)
            }

            ScrollView(.vertical, showsIndicators: true) {
                Text(reportMarkdown)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(palette.primaryText)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(7)
            .background(RoundedRectangle(cornerRadius: 8).fill(palette.buttonBackground.opacity(0.6)))
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(palette.cardBackground.opacity(0.97))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(palette.strokeBorder, lineWidth: 1))
        )
    }

    // MARK: - Helpers

    private func runCommand() {
        let raw = commandDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return }
        if vm.executeNaturalCommand(raw) {
            commandDraft = ""
            commandFocused = false
            vm.isEditingInput = false
        }
    }

    private func saveNote() {
        let trimmed = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        vm.addQuickNote(trimmed)
        noteDraft = ""
        noteFocused = false
        vm.isEditingInput = false
    }

    private func subTabPill(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(active ? .black.opacity(0.85) : palette.secondaryText)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(Capsule().fill(active ? DaozaiColors.yellow : palette.buttonBackground))
        }
        .buttonStyle(.plain)
    }

    private func quickChip(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3.5) {
                Image(systemName: icon)
                    .font(.system(size: 9, weight: .semibold))
                Text(title)
                    .font(.system(size: 9.5, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(palette.primaryText)
            .padding(.horizontal, 7)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(palette.buttonBackground))
        }
        .buttonStyle(.plain)
    }

    private func statTile(icon: String, color: Color, value: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 11.5))
                    .foregroundStyle(color)
                Spacer(minLength: 0)
                Text(value)
                    .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(palette.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(label)
                    .font(.system(size: 9))
                    .foregroundStyle(palette.secondaryText)
                    .lineLimit(1)
            }
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))
        }
        .buttonStyle(.plain)
    }

    private func intentLabel(_ action: QuickCommandAction, en: Bool) -> String {
        switch action {
        case .addTodo(let title, let rule):
            let suffix = rule == .none ? "" : " (\(rule.label))"
            return en ? "Add Todo\(suffix): \(title)" : "新建待办\(suffix)：\(title)"
        case .addCalendarEvent(let title, let start):
            let fmt = DateFormatter()
            fmt.dateFormat = "M/d HH:mm"
            return en ? "Create Event \(fmt.string(from: start)): \(title)" : "新建日程 \(fmt.string(from: start))：\(title)"
        case .startTimer(let mins, let label):
            return en ? "Start \(mins)m Timer: \(label)" : "开启 \(mins) 分钟倒计时：\(label)"
        case .switchSkin(let skin):
            return en ? "Switch Skin → \(skin.displayName(english: true))" : "切换皮肤 → \(skin.displayName)"
        case .toggleKeepAwake:
            return en ? "Toggle Keep-Awake (Caffeinate)" : "切换保持亮屏（防休眠）"
        case .toggleClickThrough:
            return en ? "Toggle Mouse Pass-Through" : "切换鼠标穿透模式"
        case .generateDailyReport:
            return en ? "Generate & Copy Markdown Daily Report" : "生成并复制今日 Markdown 日报"
        case .openSettings:
            return en ? "Open Daozai Settings" : "打开岛仔设置"
        }
    }
}
