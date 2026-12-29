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
    @State private var selectedItemIDs: Set<UUID> = []
    @State private var ocrResult: ShelfExtractedText? = nil
    @State private var ocrLoading: Bool = false
    @State private var ocrError: String? = nil

    private static let shortTimeFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    private var activeShelfTargets: [ShelfItem] {
        let chosen = vm.shelfItems.filter { selectedItemIDs.contains($0.id) }
        return chosen.isEmpty ? vm.shelfItems : chosen
    }

    private var firstExtractableURL: URL? {
        activeShelfTargets.first(where: { $0.exists && ShelfOCRService.supportsExtraction(url: $0.url) })?.url
    }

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
        ZStack {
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
                        if !selectedItemIDs.isEmpty {
                            Button {
                                selectedItemIDs.removeAll()
                            } label: {
                                Text("已选 \(selectedItemIDs.count) · 取消")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(DaozaiColors.purple)
                                    .padding(.horizontal, 6.5)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(DaozaiColors.purple.opacity(0.16)))
                            }
                            .buttonStyle(.plain)
                        }

                        if !vm.shelfItems.isEmpty {
                            Button { vm.airdropShelfItems(activeShelfTargets) } label: {
                                Label(selectedItemIDs.isEmpty ? "隔空投送" : "投送(\(activeShelfTargets.count))", systemImage: "paperplane.fill")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(DaozaiColors.blue.opacity(0.9)))
                            }
                            .buttonStyle(.plain)
                            .help(selectedItemIDs.isEmpty ? "通过 AirDrop 发送全部文件" : "通过 AirDrop 发送已选文件")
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
                            Button {
                                if selectedItemIDs.isEmpty {
                                    vm.clearShelf()
                                } else {
                                    vm.removeShelfItems(ids: selectedItemIDs)
                                    selectedItemIDs.removeAll()
                                }
                            } label: {
                                Text(selectedItemIDs.isEmpty ? "清空" : "移除所选")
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

                if let ocrError {
                    HStack(spacing: 5) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(DaozaiColors.orange)
                        Text(ocrError)
                            .font(.system(size: 9.5))
                            .foregroundStyle(palette.primaryText)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Button { self.ocrError = nil } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(palette.dimText)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 6).fill(DaozaiColors.orange.opacity(0.14)))
                }

                if vm.shelfSubTab == 0 {
                    shelfGrid
                } else {
                    clipboardList
                }
            }
            .opacity(ocrResult != nil ? 0.12 : 1.0)
            .allowsHitTesting(ocrResult == nil)

            if let extracted = ocrResult {
                ocrResultOverlay(extracted)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .padding(.horizontal, 4)
        .animation(.easeInOut(duration: 0.16), value: ocrResult != nil)
        .onChange(of: vm.shelfItems) { _, items in
            let validIDs = Set(items.map(\.id))
            selectedItemIDs = selectedItemIDs.intersection(validIDs)
        }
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
                                ShelfItemCard(
                                    item: item,
                                    palette: palette,
                                    vm: vm,
                                    isSelected: selectedItemIDs.contains(item.id),
                                    onToggleSelect: {
                                        if selectedItemIDs.contains(item.id) {
                                            selectedItemIDs.remove(item.id)
                                        } else {
                                            selectedItemIDs.insert(item.id)
                                        }
                                    },
                                    onExtractText: { url in
                                        runTextExtraction(for: url)
                                    }
                                )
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
                    batchStore: batchStore ?? fallbackBatchStore,
                    targetItems: activeShelfTargets,
                    extractableURL: firstExtractableURL,
                    ocrLoading: ocrLoading,
                    onExtractText: { url in
                        runTextExtraction(for: url)
                    }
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

                                if let imgFile = entry.imageFileName {
                                    Button {
                                        runTextExtraction(for: ClipboardService.imageURL(for: imgFile))
                                    } label: {
                                        Image(systemName: ocrLoading ? "hourglass" : "text.viewfinder")
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(DaozaiColors.cyan)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(ocrLoading)
                                    .help("本机 Vision OCR 识别截图文字")
                                }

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
        Self.shortTimeFmt.string(from: date)
    }

    private func runTextExtraction(for url: URL) {
        guard !ocrLoading else { return }
        ocrLoading = true
        ocrError = nil
        Task {
            do {
                let result = try await ShelfOCRService.extract(from: url)
                await MainActor.run {
                    self.ocrLoading = false
                    self.ocrResult = result
                }
            } catch {
                await MainActor.run {
                    self.ocrLoading = false
                    self.ocrError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                }
            }
        }
    }

    private func ocrResultOverlay(_ extracted: ShelfExtractedText) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: extracted.pageCount != nil ? "doc.text.magnifyingglass" : "text.viewfinder")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DaozaiColors.cyan)
                Text(extracted.sourceName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                    .lineLimit(1)
                if let pages = extracted.pageCount {
                    Text("\(pages)页")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(palette.dimText)
                }
                Spacer(minLength: 4)
                Button {
                    let pb = NSPasteboard.general
                    pb.clearContents()
                    pb.setString(extracted.fullText, forType: .string)
                    vm.showToast(IslandToast(
                        icon: "doc.on.clipboard.fill",
                        title: "已复制提取文字",
                        detail: "共 \(extracted.fullText.count) 字",
                        accentHex: "#66DBFF",
                        duration: 2.0
                    ))
                } label: {
                    Label("复制全部", systemImage: "doc.on.doc")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(DaozaiColors.blue))
                }
                .buttonStyle(.plain)

                if !extracted.todoCandidates.isEmpty {
                    Button {
                        let added = vm.addTodosFromExtractedLines(extracted.todoCandidates)
                        if added > 0 {
                            ocrResult = nil
                        }
                    } label: {
                        Label("转待办(\(extracted.todoCandidates.count))", systemImage: "checklist")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7.5)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(DaozaiColors.green))
                    }
                    .buttonStyle(.plain)
                    .help("将识别出的重点条目一键添加到待办清单")
                }

                Button {
                    ocrResult = nil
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
                Text(extracted.fullText)
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.primaryText)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(7)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.buttonBackground.opacity(0.6)))
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(palette.cardBackground.opacity(0.97))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(palette.strokeBorder, lineWidth: 1))
        )
    }
}

private struct ShelfItemCard: View {
    let item: ShelfItem
    let palette: SkinPalette
    @ObservedObject var vm: DaozaiViewModel
    let isSelected: Bool
    let onToggleSelect: () -> Void
    let onExtractText: (URL) -> Void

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
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? DaozaiColors.purple.opacity(palette.isLight ? 0.16 : 0.22) : palette.cardBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(isSelected ? DaozaiColors.purple : Color.clear, lineWidth: 1.4)
            )
            .contentShape(Rectangle())
            .onTapGesture {
                vm.openShelfItem(item)
            }
            .onDrag {
                NSItemProvider(object: item.url as NSURL)
            }
            .contextMenu {
                Button("打开") { vm.openShelfItem(item) }
                Button(isSelected ? "取消选中" : "选中参与批处理") { onToggleSelect() }
                if item.exists && ShelfOCRService.supportsExtraction(url: item.url) {
                    Button("提取文字（本机 OCR / PDF）") { onExtractText(item.url) }
                }
                Button("通过隔空投送分享…") { vm.airdropShelfItems([item]) }
                Button("在访达中显示") { vm.revealShelfItem(item) }
                Divider()
                Button("左移") { vm.moveShelfItem(item, by: -1) }
                Button("右移") { vm.moveShelfItem(item, by: 1) }
                Divider()
                Button("从置物架移除", role: .destructive) { vm.removeShelfItem(item) }
            }

            // Top-left multi-select toggle
            HStack {
                Button(action: onToggleSelect) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 11.5))
                        .foregroundStyle(isSelected ? DaozaiColors.purple : palette.dimText.opacity(0.65))
                }
                .buttonStyle(.plain)
                .help(isSelected ? "取消多选" : "多选参与批处理/隔空投送")
                Spacer()
                Button {
                    vm.removeShelfItem(item)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.dimText)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 2)
            .offset(y: -3)
        }
        .padding(.top, 3)
        .padding(.trailing, 3)
    }
}

private struct ShelfBatchToolbarView: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette
    @ObservedObject var batchStore: ShelfBatchStore
    let targetItems: [ShelfItem]
    let extractableURL: URL?
    let ocrLoading: Bool
    let onExtractText: (URL) -> Void

    @State private var showExportBanner = false

    private static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "webp", "heic", "heif", "tif", "tiff", "bmp", "gif"
    ]

    private var existingFileURLs: [URL] {
        targetItems.filter(\.exists).map(\.url)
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
                            .padding(.horizontal, 6.5)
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

                    if let extractableURL {
                        Button {
                            onExtractText(extractableURL)
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: ocrLoading ? "hourglass" : "text.viewfinder")
                                    .font(.system(size: 9, weight: .semibold))
                                Text("提文字")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(DaozaiColors.cyan)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 3.5)
                            .background(Capsule().fill(DaozaiColors.cyan.opacity(0.16)))
                        }
                        .buttonStyle(.plain)
                        .disabled(ocrLoading)
                        .help("本机 Vision OCR / PDFKit 离线提取图片或 PDF 文字并一键转待办")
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
