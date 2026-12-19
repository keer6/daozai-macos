import SwiftUI
import AppKit
import DaozaiCore

public struct ShelfPageView: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette

    public var body: some View {
        VStack(spacing: 6) {
            // Sub-tab switch: 置物架 | 剪贴板
            HStack(spacing: 6) {
                tabPill(title: "置物架", count: vm.shelfItems.count, active: vm.shelfSubTab == 0) {
                    vm.shelfSubTab = 0
                }
                tabPill(title: "剪贴板", count: vm.clipboardEntries.count, active: vm.shelfSubTab == 1) {
                    vm.shelfSubTab = 1
                }
                Spacer()
                if vm.shelfSubTab == 0 {
                    if !vm.shelfItems.isEmpty {
                        Button { vm.airdropShelfItems(vm.shelfItems) } label: {
                            Label("隔空投送", systemImage: "paperplane.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(DaozaiColors.blue.opacity(0.9)))
                        }
                        .buttonStyle(.plain)
                        .help("通过 AirDrop 发送全部文件")
                    }

                    Button { vm.pickShelfFiles() } label: {
                        Label("添加", systemImage: "plus")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(palette.primaryText)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(palette.buttonBackground))
                    }
                    .buttonStyle(.plain)

                    if !vm.shelfItems.isEmpty {
                        Button { vm.clearShelf() } label: {
                            Text("清空")
                                .font(.system(size: 10.5))
                                .foregroundStyle(palette.secondaryText)
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    if !vm.clipboardEntries.isEmpty {
                        Button { vm.clearUnpinnedClipboard() } label: {
                            Text("清空未固定")
                                .font(.system(size: 10.5))
                                .foregroundStyle(palette.secondaryText)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if vm.shelfSubTab == 0 {
                shelfGrid
            } else {
                clipboardList
            }
        }
        .padding(.horizontal, 4)
    }

    private var shelfGrid: some View {
        Group {
            if vm.shelfItems.isEmpty {
                VStack(spacing: 5) {
                    Image(systemName: "arrow.down.doc")
                        .font(.system(size: 20))
                        .foregroundStyle(palette.dimText)
                    Text("将文件拖到这里临时存放，拖出即可发给其他应用")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.secondaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(palette.strokeBorder, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                )
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(vm.shelfItems) { item in
                            ShelfItemCard(item: item, palette: palette, vm: vm)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var clipboardList: some View {
        Group {
            if !vm.settings.clipboardEnabled {
                Text("剪贴板历史已关闭，可在设置中重新开启")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if vm.clipboardEntries.isEmpty {
                Text("复制文字或截图后会自动记录在这里（密码管理器敏感项自动跳过）")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 4) {
                        ForEach(vm.clipboardEntries) { entry in
                            HStack(spacing: 6) {
                                if let imgFile = entry.imageFileName,
                                   let nsImg = NSImage(contentsOf: ClipboardService.imageURL(for: imgFile)) {
                                    Image(nsImage: nsImg)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 34, height: 22)
                                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                                .stroke(palette.strokeBorder, lineWidth: 0.6)
                                        )
                                } else if let code = entry.detectedCode {
                                    Text(code)
                                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .background(RoundedRectangle(cornerRadius: 4).fill(DaozaiColors.green))
                                } else {
                                    Circle()
                                        .fill(entry.pinned ? DaozaiColors.blue : palette.dimText.opacity(0.6))
                                        .frame(width: 5, height: 5)
                                }

                                Text(entry.text.replacingOccurrences(of: "\n", with: " "))
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.primaryText)
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                Text(shortTime(entry.copiedAt))
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(palette.dimText)

                                Button { vm.togglePinClipboard(entry) } label: {
                                    Image(systemName: entry.pinned ? "pin.fill" : "pin")
                                        .font(.system(size: 10))
                                        .foregroundStyle(entry.pinned ? DaozaiColors.blue : palette.dimText)
                                }
                                .buttonStyle(.plain)

                                Button { vm.removeClipboardEntry(entry) } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(palette.dimText)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4.5)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(palette.cardBackground))
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if let code = entry.detectedCode {
                                    vm.copyClipboardEntry(ClipboardEntry(text: code))
                                } else {
                                    vm.copyClipboardEntry(entry)
                                }
                            }
                        }
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func tabPill(title: String, count: Int, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title)
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .opacity(0.8)
                }
            }
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(active ? .white : palette.secondaryText)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(Capsule().fill(active ? DaozaiColors.purple.opacity(0.85) : palette.buttonBackground))
        }
        .buttonStyle(.plain)
    }

    private func shortTime(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        return fmt.string(from: date)
    }
}

private struct ShelfItemCard: View {
    let item: ShelfItem
    let palette: SkinPalette
    @ObservedObject var vm: DaozaiViewModel

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 4) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: item.path))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 36, height: 36)

                Text(item.fileName)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.primaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)

                HStack(spacing: 5) {
                    Text(item.exists ? "可拖出" : "已移动")
                        .font(.system(size: 8.5))
                        .foregroundStyle(item.exists ? palette.dimText : DaozaiColors.orange)
                    if item.exists {
                        Button {
                            vm.airdropShelfItems([item])
                        } label: {
                            Image(systemName: "paperplane.fill")
                                .font(.system(size: 8.5))
                                .foregroundStyle(DaozaiColors.blue)
                        }
                        .buttonStyle(.plain)
                        .help("隔空投送此文件")
                    }
                }
            }
            .frame(width: 74, height: 84)
            .padding(.horizontal, 4)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.cardBackground))
            .contentShape(Rectangle())
            .onTapGesture {
                vm.openShelfItem(item)
            }
            .onDrag {
                NSItemProvider(object: item.url as NSURL)
            }
            .contextMenu {
                Button("打开") { vm.openShelfItem(item) }
                Button("通过隔空投送分享…") { vm.airdropShelfItems([item]) }
                Button("在访达中显示") { vm.revealShelfItem(item) }
                Divider()
                Button("从置物架移除", role: .destructive) { vm.removeShelfItem(item) }
            }

            Button {
                vm.removeShelfItem(item)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.dimText)
            }
            .buttonStyle(.plain)
            .offset(x: 3, y: -3)
        }
        .padding(.top, 3)
        .padding(.trailing, 3)
    }
}
