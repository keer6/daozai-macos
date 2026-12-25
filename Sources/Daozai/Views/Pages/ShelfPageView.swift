import SwiftUI
import AppKit
import DaozaiCore

public struct ShelfPageView: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette
    private let batchStore: ShelfBatchStore?
    private let isDragTargeted: Bool

    @StateObject private var fallbackBatchStore = ShelfBatchStore()
    @State private var dragPulse: Bool = false

    public init(
        vm: DaozaiViewModel,
        palette: SkinPalette,
        batchStore: ShelfBatchStore? = nil,
        isDragTargeted: Bool = false
    ) {
        self.vm = vm
        self.palette = palette
        self.batchStore = batchStore
        self.isDragTargeted = isDragTargeted
    }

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
        .onChange(of: isDragTargeted) { _, targeted in
            if targeted {
                withAnimation(.easeInOut(duration: 0.75).repeatForever(autoreverses: true)) {
                    dragPulse = true
                }
            } else {
                withAnimation(.easeOut(duration: 0.15)) {
                    dragPulse = false
                }
            }
        }
    }

    private var shelfGrid: some View {
        VStack(spacing: 5) {
            ZStack {
                if vm.shelfItems.isEmpty {
                    VStack(spacing: 5) {
                        Image(systemName: isDragTargeted ? "tray.and.arrow.down.fill" : "arrow.down.doc")
                            .font(.system(size: 20))
                            .foregroundStyle(isDragTargeted ? DaozaiColors.purple : palette.dimText)
                        Text(isDragTargeted ? "松开即可放入置物架" : "将文件拖到这里临时存放，拖出即可发给其他应用")
                            .font(.system(size: 11, weight: isDragTargeted ? .semibold : .regular))
                            .foregroundStyle(isDragTargeted ? palette.primaryText : palette.secondaryText)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(isDragTargeted ? DaozaiColors.purple.opacity(palette.isLight ? 0.12 : 0.16) : Color.clear)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(
                                        isDragTargeted ? DaozaiColors.purple.opacity(dragPulse ? 0.95 : 0.5) : palette.strokeBorder,
                                        style: StrokeStyle(lineWidth: isDragTargeted ? 1.8 : 1, dash: isDragTargeted ? [] : [4, 4])
                                    )
                            )
                    )
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(vm.shelfItems) { item in
                                ShelfItemCard(item: item, palette: palette, vm: vm)
                            }
                        }
                        .padding(.vertical, 2)
                        .padding(.horizontal, isDragTargeted ? 4 : 0)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(
                                DaozaiColors.purple.opacity(isDragTargeted ? (dragPulse ? 0.95 : 0.45) : 0),
                                lineWidth: 2
                            )
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(DaozaiColors.purple.opacity(isDragTargeted ? 0.10 : 0))
                            )
                            .allowsHitTesting(false)
                    )
                }
            }
            .frame(maxHeight: .infinity)
            .animation(.easeInOut(duration: 0.18), value: isDragTargeted)

            if !vm.shelfItems.isEmpty {
                ShelfBatchToolbarView(
                    vm: vm,
                    palette: palette,
                    batchStore: batchStore ?? fallbackBatchStore
                )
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

private struct ShelfBatchToolbarView: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette
    @ObservedObject var batchStore: ShelfBatchStore

    @State private var showExportBanner = false

    private static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "webp", "heic", "heif", "tif", "tiff", "bmp", "gif"
    ]

    private var existingFileURLs: [URL] {
        vm.shelfItems.filter(\.exists).map(\.url)
    }

    private var existingImageURLs: [URL] {
        existingFileURLs.filter { Self.imageExtensions.contains($0.pathExtension.lowercased()) }
    }

    var body: some View {
        VStack(spacing: 4) {
            if let error = batchStore.lastError {
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(DaozaiColors.orange)
                    Text(error)
                        .font(.system(size: 9.5))
                        .foregroundStyle(palette.primaryText)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Button {
                        batchStore.lastError = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(palette.dimText)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(DaozaiColors.orange.opacity(palette.isLight ? 0.14 : 0.12))
                )
            } else if showExportBanner && !batchStore.lastExportedURLs.isEmpty {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 9.5))
                        .foregroundStyle(DaozaiColors.green)
                    Text("已导出 \(batchStore.lastExportedURLs.count) 项到「岛仔导出」")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(palette.primaryText)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Button("在访达中显示") {
                        NSWorkspace.shared.activateFileViewerSelecting(batchStore.lastExportedURLs)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(DaozaiColors.blue)
                    Button {
                        showExportBanner = false
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(palette.dimText)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(DaozaiColors.green.opacity(palette.isLight ? 0.14 : 0.12))
                )
            }

            HStack(spacing: 5) {
                if batchStore.isProcessing {
                    HStack(spacing: 5) {
                        ProgressView()
                            .controlSize(.mini)
                        Text("正在处理文件并导出…")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(palette.secondaryText)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(palette.buttonBackground))
                } else {
                    ForEach(ShelfBatchOperation.allCases) { op in
                        let hasImages = !existingImageURLs.isEmpty
                        let enabled = op == .zipArchive ? !existingFileURLs.isEmpty : hasImages
                        Button {
                            trigger(op)
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: op.symbolName)
                                    .font(.system(size: 9, weight: .semibold))
                                Text(op.displayName)
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(enabled ? palette.primaryText : palette.dimText)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                            .background(
                                Capsule().fill(
                                    enabled ? palette.buttonBackground : palette.buttonBackground.opacity(0.45)
                                )
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(!enabled)
                        .help(helpText(for: op))
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func trigger(_ op: ShelfBatchOperation) {
        let targets = (op == .zipArchive) ? existingFileURLs : (existingImageURLs.isEmpty ? existingFileURLs : existingImageURLs)
        guard !targets.isEmpty else { return }
        showExportBanner = false
        batchStore.runBatch(op, files: targets) { exported in
            guard !exported.isEmpty else { return }
            vm.addShelfFiles(exported)
            showExportBanner = true
            vm.showToast(IslandToast(
                icon: op.symbolName,
                title: "\(op.displayName) 完成",
                detail: "已导出 \(exported.count) 项到「岛仔导出」",
                accentHex: "#A288FF",
                duration: 2.6
            ))
        }
    }

    private func helpText(for op: ShelfBatchOperation) -> String {
        switch op {
        case .zipArchive: return "将置物架文件打包为 ZIP 并导出到「岛仔导出」"
        case .compressJPEG: return "将图片压缩为 JPEG（质量 78%）并导出"
        case .resizeHalfPNG: return "将图片长宽缩小 50% 导出为 PNG"
        case .stitchVertical: return "将多张图片竖向拼接为一张长图"
        }
    }
}
