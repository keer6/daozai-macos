import SwiftUI
import DaozaiCore

public struct TodoPageView: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette

    @State private var adding = false
    @State private var draftTitle = ""
    @State private var draftRepeat: TodoRepeat = .none

    public var body: some View {
        let doneCount = vm.todos.filter(\.completed).count
        let totalCount = vm.todos.count

        HStack(spacing: 12) {
            // Left summary & add trigger (matching Daozai screenshot!)
            VStack(alignment: .leading, spacing: 6) {
                Text("\(doneCount)/\(totalCount)")
                    .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(palette.primaryText)
                Text("已完成")
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.secondaryText)

                Spacer(minLength: 4)

                if doneCount > 0 && !adding {
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            vm.clearCompletedTodos()
                        }
                    } label: {
                        Text("清已完成")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(palette.secondaryText)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(palette.buttonBackground))
                    }
                    .buttonStyle(.plain)
                    .help("一键移除全部已勾选待办")
                }

                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        adding.toggle()
                        vm.isEditingInput = adding
                        if !adding { draftTitle = "" }
                    }
                } label: {
                    Label(adding ? "取消" : "加一个", systemImage: adding ? "xmark" : "plus.circle.fill")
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
                        TextField("记一条待办，回车保存…", text: $draftTitle)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .foregroundStyle(palette.primaryText)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 7).fill(palette.buttonBackground))
                            .onSubmit {
                                commitDraft()
                            }

                        HStack(spacing: 5) {
                            ForEach([TodoRepeat.none, .daily, .weekdays, .weekly]) { rule in
                                Button {
                                    draftRepeat = rule
                                } label: {
                                    Text(rule.label)
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(draftRepeat == rule ? .white : palette.secondaryText)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(draftRepeat == rule ? DaozaiColors.blue : palette.buttonBackground))
                                }
                                .buttonStyle(.plain)
                            }
                            Spacer()
                            Button("保存") { commitDraft() }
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
                        if vm.todos.isEmpty {
                            Text("今天没有待办，点击「加一个」记录吧")
                                .font(.system(size: 11))
                                .foregroundStyle(palette.dimText)
                                .frame(maxWidth: .infinity, minHeight: 86)
                        } else {
                            VStack(spacing: 4) {
                                ForEach(vm.todos) { item in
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

                                        if let badge = item.repeatBadge {
                                            Text(badge)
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
                                        Button("上移") { vm.moveTodo(item, by: -1) }
                                        Button("下移") { vm.moveTodo(item, by: 1) }
                                        Divider()
                                        Button(item.completed ? "标为未完成" : "标为已完成") { vm.toggleTodo(item) }
                                        Button("删除", role: .destructive) { vm.removeTodo(item) }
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

    private func commitDraft() {
        guard !draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let todayWD = Calendar.current.component(.weekday, from: Date())
        vm.addTodo(
            title: draftTitle,
            repeatRule: draftRepeat,
            weekdays: draftRepeat == .weekly ? [todayWD] : []
        )
        draftTitle = ""
        draftRepeat = .none
        adding = false
        vm.isEditingInput = false
    }
}
