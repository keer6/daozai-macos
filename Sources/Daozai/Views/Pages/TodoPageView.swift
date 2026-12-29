import SwiftUI
import DaozaiCore

public struct TodoPageView: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette

    @State private var adding = false
    @State private var draftTitle = ""
    @State private var draftRepeat: TodoRepeat = .none
    @State private var draftEnableReminder = false
    @State private var draftReminderHour = 10
    @State private var draftReminderMinute = 0

    public var body: some View {
        let en = vm.isEnglish
        let list = vm.displayedTodos
        let doneCount = vm.todos.filter(\.completed).count
        let totalCount = vm.todos.count

        HStack(spacing: 12) {
            // Left summary & controls
            VStack(alignment: .leading, spacing: 5) {
                Text("\(doneCount)/\(totalCount)")
                    .font(.system(size: 25, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(palette.primaryText)
                Text(en ? "Completed" : "已完成")
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.secondaryText)

                Spacer(minLength: 2)

                if !adding && vm.todos.count > 1 {
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            vm.settings.sortTodosByReminder.toggle()
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.up.arrow.down")
                                .font(.system(size: 8.5, weight: .bold))
                            Text(vm.settings.sortTodosByReminder ? (en ? "By Time" : "按提醒") : (en ? "Manual" : "默认序"))
                                .font(.system(size: 9.5, weight: .medium))
                        }
                        .foregroundStyle(vm.settings.sortTodosByReminder ? DaozaiColors.blue : palette.secondaryText)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(vm.settings.sortTodosByReminder ? DaozaiColors.blue.opacity(0.18) : palette.buttonBackground))
                    }
                    .buttonStyle(.plain)
                    .help(en ? "Toggle sorting by reminder time" : "切换按提醒时间置顶排序")
                }

                if doneCount > 0 && !adding {
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            vm.clearCompletedTodos()
                        }
                    } label: {
                        Text(en ? "Clear Done" : "清已完成")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(palette.secondaryText)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(palette.buttonBackground))
                    }
                    .buttonStyle(.plain)
                    .help(en ? "Remove all completed items" : "一键移除全部已勾选待办")
                }

                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        adding.toggle()
                        vm.isEditingInput = adding
                        if !adding {
                            draftTitle = ""
                            draftEnableReminder = false
                        }
                    }
                } label: {
                    Label(adding ? (en ? "Cancel" : "取消") : (en ? "Add" : "加一个"), systemImage: adding ? "xmark" : "plus.circle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(adding ? palette.secondaryText : .white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(adding ? palette.buttonBackground : DaozaiColors.green))
                }
                .buttonStyle(.plain)
            }
            .frame(width: 96, alignment: .leading)

            // Right card: add form or scrollable checklist
            VStack(spacing: 6) {
                if adding {
                    VStack(alignment: .leading, spacing: 6) {
                        TextField(en ? "New todo, press Return…" : "记一条待办，回车保存…", text: $draftTitle)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .foregroundStyle(palette.primaryText)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5.5)
                            .background(RoundedRectangle(cornerRadius: 7).fill(palette.buttonBackground))
                            .onSubmit {
                                commitDraft()
                            }

                        HStack(spacing: 5) {
                            ForEach([TodoRepeat.none, .daily, .weekdays, .weekly]) { rule in
                                Button {
                                    draftRepeat = rule
                                } label: {
                                    Text(repeatLabel(rule, en: en))
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundStyle(draftRepeat == rule ? .white : palette.secondaryText)
                                        .padding(.horizontal, 6.5)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(draftRepeat == rule ? DaozaiColors.blue : palette.buttonBackground))
                                }
                                .buttonStyle(.plain)
                            }
                            Spacer()
                        }

                        HStack(spacing: 6) {
                            Button {
                                draftEnableReminder.toggle()
                            } label: {
                                HStack(spacing: 3.5) {
                                    Image(systemName: draftEnableReminder ? "bell.fill" : "bell")
                                        .font(.system(size: 9.5))
                                    Text(draftEnableReminder ? String(format: "%02d:%02d", draftReminderHour, draftReminderMinute) : (en ? "Set Alert" : "定时提醒"))
                                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                }
                                .foregroundStyle(draftEnableReminder ? .white : palette.secondaryText)
                                .padding(.horizontal, 7.5)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(draftEnableReminder ? DaozaiColors.orange : palette.buttonBackground))
                            }
                            .buttonStyle(.plain)

                            if draftEnableReminder {
                                Stepper("", value: $draftReminderHour, in: 0...23)
                                    .labelsHidden()
                                    .controlSize(.mini)
                                Text(en ? "h" : "时")
                                    .font(.system(size: 9))
                                    .foregroundStyle(palette.dimText)
                                Stepper("", value: $draftReminderMinute, in: 0...55, step: 5)
                                    .labelsHidden()
                                    .controlSize(.mini)
                                Text(en ? "m" : "分")
                                    .font(.system(size: 9))
                                    .foregroundStyle(palette.dimText)
                            }

                            Spacer()

                            Button(en ? "Save" : "保存") { commitDraft() }
                                .buttonStyle(.plain)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(DaozaiColors.green))
                        }
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(palette.cardBackground))
                    Spacer(minLength: 0)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        if list.isEmpty {
                            Text(en ? "No todos yet — tap Add to create one" : "今天没有待办，点击「加一个」记录吧")
                                .font(.system(size: 11))
                                .foregroundStyle(palette.dimText)
                                .frame(maxWidth: .infinity, minHeight: 86)
                        } else {
                            VStack(spacing: 4) {
                                ForEach(list) { item in
                                    HStack(spacing: 7) {
                                        Button {
                                            vm.toggleTodo(item)
                                        } label: {
                                            Image(systemName: item.completed ? "checkmark.circle.fill" : "circle")
                                                .font(.system(size: 13.5))
                                                .foregroundStyle(item.completed ? DaozaiColors.green : palette.dimText)
                                        }
                                        .buttonStyle(.plain)

                                        Text(item.title)
                                            .font(.system(size: 11.5))
                                            .strikethrough(item.completed, color: palette.dimText)
                                            .foregroundStyle(item.completed ? palette.dimText : palette.primaryText)
                                            .lineLimit(1)

                                        if let mins = item.reminderTimeMinutes {
                                            HStack(spacing: 2) {
                                                Image(systemName: "bell.fill")
                                                    .font(.system(size: 7.5))
                                                Text(TodoReminderHelper.formatMinutes(mins))
                                                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                            }
                                            .foregroundStyle(item.completed ? palette.dimText : DaozaiColors.orange)
                                            .padding(.horizontal, 4.5)
                                            .padding(.vertical, 1)
                                            .background(Capsule().fill(DaozaiColors.orange.opacity(item.completed ? 0.08 : 0.16)))
                                        }

                                        if let badge = item.repeatBadge {
                                            Text(en ? repeatLabel(item.repeatRule, en: true) : badge)
                                                .font(.system(size: 9.5, weight: .medium))
                                                .foregroundStyle(DaozaiColors.blue)
                                        }

                                        Spacer(minLength: 4)

                                        Button {
                                            vm.removeTodo(item)
                                        } label: {
                                            Image(systemName: "xmark")
                                                .font(.system(size: 9, weight: .bold))
                                                .foregroundStyle(palette.dimText)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .contextMenu {
                                        if !vm.settings.sortTodosByReminder {
                                            Button(en ? "Move Up" : "上移") { vm.moveTodo(item, by: -1) }
                                            Button(en ? "Move Down" : "下移") { vm.moveTodo(item, by: 1) }
                                            Divider()
                                        }
                                        Button(item.completed ? (en ? "Mark Undone" : "标为未完成") : (en ? "Mark Done" : "标为已完成")) { vm.toggleTodo(item) }
                                        Button(en ? "Delete" : "删除", role: .destructive) { vm.removeTodo(item) }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(palette.cardBackground))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 4)
        .onDisappear {
            if adding {
                adding = false
                vm.isEditingInput = false
            }
        }
    }

    private func repeatLabel(_ rule: TodoRepeat, en: Bool) -> String {
        guard en else { return rule.label }
        switch rule {
        case .none: return "Once"
        case .daily: return "Daily"
        case .weekdays: return "Weekdays"
        case .weekly: return "Weekly"
        }
    }

    private func commitDraft() {
        guard !draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let todayWD = Calendar.current.component(.weekday, from: Date())
        let reminderMins = draftEnableReminder ? (draftReminderHour * 60 + draftReminderMinute) : nil
        vm.addTodo(
            title: draftTitle,
            repeatRule: draftRepeat,
            weekdays: draftRepeat == .weekly ? [todayWD] : [],
            reminderTimeMinutes: reminderMins
        )
        draftTitle = ""
        draftRepeat = .none
        draftEnableReminder = false
        adding = false
        vm.isEditingInput = false
    }
}
