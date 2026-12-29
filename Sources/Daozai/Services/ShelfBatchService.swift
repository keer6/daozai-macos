import Foundation
import SwiftUI
import CoreGraphics
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import Darwin
import DaozaiCore

public enum ShelfBatchOperation: String, CaseIterable, Identifiable, Sendable {
    case zipArchive
    case compressJPEG
    case convertToPNG
    case resizeHalfPNG
    case stitchVertical
    case mergePDF

    public var id: String { rawValue }

    public var displayName: String {
        displayName(english: false)
    }

    public func displayName(english: Bool) -> String {
        switch self {
        case .zipArchive: return english ? "ZIP" : "打包 ZIP"
        case .compressJPEG: return english ? "JPEG" : "压缩 JPG"
        case .convertToPNG: return english ? "To PNG" : "转 PNG"
        case .resizeHalfPNG: return english ? "50% Size" : "缩小 50%"
        case .stitchVertical: return english ? "Stitch" : "拼长图"
        case .mergePDF: return english ? "Merge PDF" : "合 PDF"
        }
    }

    public var symbolName: String {
        switch self {
        case .zipArchive: return "doc.zipper"
        case .compressJPEG: return "photo.badge.arrow.down"
        case .convertToPNG: return "photo"
        case .resizeHalfPNG: return "arrow.down.right.and.arrow.up.left"
        case .stitchVertical: return "rectangle.split.1x2"
        case .mergePDF: return "doc.on.doc.fill"
        }
    }
}

public enum ShelfBatchError: Error, LocalizedError, Equatable, Sendable {
    case emptyOrInvalidFiles
    case imageTooLarge
    case imageDecodeFailed
    case zipFailed(String)
    case exportFailed(String)

    public var errorDescription: String? {
        switch self {
        case .emptyOrInvalidFiles:
            return "请选择可访问的文件，暂不处理文件夹"
        case .imageTooLarge:
            return "图片过大（超过 64 MiB 或 2,400 万像素上限），请缩小后再试"
        case .imageDecodeFailed:
            return "部分图片无法读取或格式不受支持"
        case .zipFailed(let detail):
            return "打包 ZIP 失败：\(detail)"
        case .exportFailed(let detail):
            return "导出文件失败：\(detail)"
        }
    }
}

@MainActor
public final class ShelfBatchStore: ObservableObject {
    @Published public var isProcessing: Bool = false
    @Published public var lastError: String? = nil
    @Published public var lastExportedURLs: [URL] = []

    private let customOutputDirectory: URL?

    public init(outputDirectory: URL? = nil) {
        self.customOutputDirectory = outputDirectory
    }

    public static func defaultOutputDirectory() -> URL {
        if let custom = ProcessInfo.processInfo.environment["DAOZAI_DATA_DIR"], !custom.isEmpty {
            return DaozaiStorage.baseDirectory.appendingPathComponent("岛仔导出", isDirectory: true)
        }
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads", isDirectory: true)
        return downloads.appendingPathComponent("岛仔导出", isDirectory: true)
    }

    public func runBatch(
        _ op: ShelfBatchOperation,
        files: [URL],
        onComplete: @escaping ([URL]) -> Void
    ) {
        guard !isProcessing else {
            lastError = "已有批处理任务正在进行中"
            return
        }

        let targetDir = customOutputDirectory ?? Self.defaultOutputDirectory()
        isProcessing = true
        lastError = nil

        Task.detached(priority: .userInitiated) {
            do {
                let exported = try Self.executeBatch(op: op, files: files, outputDir: targetDir)
                await MainActor.run {
                    self.isProcessing = false
                    self.lastError = nil
                    self.lastExportedURLs = exported
                    onComplete(exported)
                }
            } catch {
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                await MainActor.run {
                    self.isProcessing = false
                    self.lastError = message
                    onComplete([])
                }
            }
        }
    }

    // MARK: - Off-Main-Thread Worker

    private nonisolated static func executeBatch(
        op: ShelfBatchOperation,
        files: [URL],
        outputDir: URL
    ) throws -> [URL] {
        guard !files.isEmpty else {
            throw ShelfBatchError.emptyOrInvalidFiles
        }

        let fm = FileManager.default
        for url in files {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue else {
                throw ShelfBatchError.emptyOrInvalidFiles
            }
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey])
            if values?.isRegularFile == false {
                throw ShelfBatchError.emptyOrInvalidFiles
            }
        }

        try fm.createDirectory(at: outputDir, withIntermediateDirectories: true)

        switch op {
        case .zipArchive:
            let stem = safeStem(for: files[0])
            let targetName = "\(stem)-打包.zip"
            let partURL = makePartURL(in: outputDir, extension: "zip")
            defer { try? fm.removeItem(at: partURL) }
            try createZipArchive(files: files, partZipURL: partURL)
            let published = try publishAtomically(partURL: partURL, desiredName: targetName, in: outputDir)
            return [published]

        case .compressJPEG:
            var pending: [(partURL: URL, desiredName: String)] = []
            defer {
                for item in pending {
                    try? fm.removeItem(at: item.partURL)
                }
            }
            for file in files {
                let image = try loadOrientedCGImage(from: file)
                let partURL = makePartURL(in: outputDir, extension: "jpg")
                try writeCompressedJPEG(image: image, to: partURL, quality: 0.78)
                pending.append((partURL, "\(safeStem(for: file))-压缩.jpg"))
            }
            var published: [URL] = []
            for item in pending {
                published.append(try publishAtomically(partURL: item.partURL, desiredName: item.desiredName, in: outputDir))
            }
            return published

        case .convertToPNG:
            var pending: [(partURL: URL, desiredName: String)] = []
            defer {
                for item in pending {
                    try? fm.removeItem(at: item.partURL)
                }
            }
            for file in files {
                let image = try loadOrientedCGImage(from: file)
                let partURL = makePartURL(in: outputDir, extension: "png")
                try writeCGImage(image, to: partURL, utType: UTType.png)
                pending.append((partURL, "\(safeStem(for: file)).png"))
            }
            var published: [URL] = []
            for item in pending {
                published.append(try publishAtomically(partURL: item.partURL, desiredName: item.desiredName, in: outputDir))
            }
            return published

        case .resizeHalfPNG:
            var pending: [(partURL: URL, desiredName: String)] = []
            defer {
                for item in pending {
                    try? fm.removeItem(at: item.partURL)
                }
            }
            for file in files {
                let image = try loadOrientedCGImage(from: file)
                let partURL = makePartURL(in: outputDir, extension: "png")
                try writeHalfSizePNG(image: image, to: partURL)
                pending.append((partURL, "\(safeStem(for: file))-缩小.png"))
            }
            var published: [URL] = []
            for item in pending {
                published.append(try publishAtomically(partURL: item.partURL, desiredName: item.desiredName, in: outputDir))
            }
            return published

        case .stitchVertical:
            let partURL = makePartURL(in: outputDir, extension: "png")
            defer { try? fm.removeItem(at: partURL) }
            try writeVerticalStitchPNG(files: files, to: partURL)
            let targetName = "\(safeStem(for: files[0]))-长图.png"
            let published = try publishAtomically(partURL: partURL, desiredName: targetName, in: outputDir)
            return [published]

        case .mergePDF:
            guard files.count >= 2 else {
                throw ShelfBatchError.exportFailed("合并 PDF 需要至少 2 份 PDF 文件")
            }
            let partURL = makePartURL(in: outputDir, extension: "pdf")
            defer { try? fm.removeItem(at: partURL) }
            let merged = PDFDocument()
            var insertIndex = 0
            for file in files {
                guard let doc = PDFDocument(url: file) else {
                    throw ShelfBatchError.exportFailed("无法读取 PDF：\(file.lastPathComponent)")
                }
                for p in 0..<doc.pageCount {
                    if let page = doc.page(at: p) {
                        merged.insert(page, at: insertIndex)
                        insertIndex += 1
                    }
                }
            }
            guard insertIndex > 0, merged.write(to: partURL) else {
                throw ShelfBatchError.exportFailed("写出合并后的 PDF 失败")
            }
            let targetName = "\(safeStem(for: files[0]))-合并.pdf"
            let published = try publishAtomically(partURL: partURL, desiredName: targetName, in: outputDir)
            return [published]
        }
    }

    // MARK: - ZIP Staging & Execution

    private nonisolated static func createZipArchive(files: [URL], partZipURL: URL) throws {
        let fm = FileManager.default
        let stagingDir = fm.temporaryDirectory.appendingPathComponent("daozai-zip-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: stagingDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: stagingDir) }

        var usedNames = Set<String>()
        var stagedRelativeArgs: [String] = []

        for file in files {
            let dedupName = ShelfBatchMath.deduplicatedFilename(file.lastPathComponent, usedLowercasedNames: &usedNames)
            let stagedFile = stagingDir.appendingPathComponent(dedupName)
            try fm.copyItem(at: file, to: stagedFile)
            stagedRelativeArgs.append("./\(dedupName)")
        }

        // `/usr/bin/zip` requires `.zip` extension or creates `<path>.zip`; `partZipURL` ends in `.zip`.
        if fm.fileExists(atPath: partZipURL.path) {
            try fm.removeItem(at: partZipURL)
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        process.currentDirectoryURL = stagingDir
        process.arguments = ["-q", "-j", partZipURL.path] + stagedRelativeArgs

        let errPipe = Pipe()
        process.standardError = errPipe
        process.standardOutput = FileHandle.nullDevice

        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0, fm.fileExists(atPath: partZipURL.path) else {
            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            let errText = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw ShelfBatchError.zipFailed(errText.isEmpty ? "退出码 \(process.terminationStatus)" : errText)
        }
    }

    // MARK: - Image Processing (ImageIO + CoreGraphics)

    private nonisolated static func inspectOrientedDimensions(url: URL) throws -> (width: Int, height: Int) {
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        let fileBytes = (attrs[.size] as? NSNumber)?.int64Value ?? 0
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            throw ShelfBatchError.imageDecodeFailed
        }
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let rawW = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let rawH = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue
        else {
            throw ShelfBatchError.imageDecodeFailed
        }

        let orientation = (props[kCGImagePropertyOrientation] as? NSNumber)?.uint32Value ?? 1
        let swapsAxes = (5...8).contains(orientation)
        let w = swapsAxes ? rawH : rawW
        let h = swapsAxes ? rawW : rawH

        guard ShelfBatchMath.validateImageBounds(fileBytes: fileBytes, width: w, height: h) else {
            throw ShelfBatchError.imageTooLarge
        }
        return (w, h)
    }

    private nonisolated static func loadOrientedCGImage(from url: URL) throws -> CGImage {
        let dims = try inspectOrientedDimensions(url: url)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            throw ShelfBatchError.imageDecodeFailed
        }
        let maxDim = max(dims.width, dims.height)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDim,
            kCGImageSourceShouldCacheImmediately: true
        ]
        if let oriented = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
            return oriented
        }
        if let fallback = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            return fallback
        }
        throw ShelfBatchError.imageDecodeFailed
    }

    private nonisolated static func writeCompressedJPEG(image: CGImage, to destURL: URL, quality: Double) throws {
        let w = image.width
        let h = image.height
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            throw ShelfBatchError.exportFailed("无法创建 JPEG 画布")
        }

        // Composite onto opaque white background so alpha transparency never renders black.
        ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))

        guard let flattened = ctx.makeImage() else {
            throw ShelfBatchError.exportFailed("生成 JPEG 图像失败")
        }
        try writeCGImage(
            flattened,
            to: destURL,
            utType: UTType.jpeg,
            properties: [kCGImageDestinationLossyCompressionQuality: quality]
        )
    }

    private nonisolated static func writeHalfSizePNG(image: CGImage, to destURL: URL) throws {
        let targetW = max(1, image.width / 2)
        let targetH = max(1, image.height / 2)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: targetW,
            height: targetH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw ShelfBatchError.exportFailed("无法创建 PNG 画布")
        }

        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: targetW, height: targetH))

        guard let resized = ctx.makeImage() else {
            throw ShelfBatchError.exportFailed("生成缩小图像失败")
        }
        try writeCGImage(resized, to: destURL, utType: UTType.png)
    }

    private nonisolated static func writeVerticalStitchPNG(files: [URL], to destURL: URL) throws {
        var sizes: [(width: Int, height: Int)] = []
        sizes.reserveCapacity(files.count)
        for file in files {
            sizes.append(try inspectOrientedDimensions(url: file))
        }

        guard let layout = ShelfBatchMath.computeVerticalStitchLayout(imageSizes: sizes) else {
            throw ShelfBatchError.imageTooLarge
        }

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: layout.targetWidth,
            height: layout.totalHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw ShelfBatchError.exportFailed("无法创建长图画布")
        }
        ctx.interpolationQuality = .high

        // CoreGraphics origin is bottom-left; draw index 0 at the top.
        var usedTopY = 0
        for (idx, file) in files.enumerated() {
            let scaledH = layout.scaledHeights[idx]
            let drawY = layout.totalHeight - usedTopY - scaledH
            let img = try loadOrientedCGImage(from: file)
            ctx.draw(img, in: CGRect(x: 0, y: drawY, width: layout.targetWidth, height: scaledH))
            usedTopY += scaledH
        }

        guard let stitched = ctx.makeImage() else {
            throw ShelfBatchError.exportFailed("合成长图失败")
        }
        try writeCGImage(stitched, to: destURL, utType: UTType.png)
    }

    private nonisolated static func writeCGImage(
        _ image: CGImage,
        to url: URL,
        utType: UTType,
        properties: [CFString: Any]? = nil
    ) throws {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, utType.identifier as CFString, 1, nil) else {
            throw ShelfBatchError.exportFailed("无法创建输出目标")
        }
        CGImageDestinationAddImage(dest, image, properties as CFDictionary?)
        guard CGImageDestinationFinalize(dest) else {
            throw ShelfBatchError.exportFailed("写入图像文件失败")
        }
    }

    // MARK: - Collision-Safe Atomic Publishing

    private nonisolated static func safeStem(for url: URL) -> String {
        let raw = url.deletingPathExtension().lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let clean = raw.isEmpty ? "file" : String(raw.prefix(80))
        return clean.replacingOccurrences(of: "/", with: "_")
    }

    private nonisolated static func makePartURL(in directory: URL, extension ext: String) -> URL {
        let name = ".daozai-\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString).part.\(ext)"
        return directory.appendingPathComponent(name)
    }

    /// Collision-safe atomic publish using POSIX `link` (which fails with `EEXIST` without overwriting),
    /// followed by unlinking `.part`. Never overwrites an existing exported file.
    private nonisolated static func publishAtomically(partURL: URL, desiredName: String, in directory: URL) throws -> URL {
        let fm = FileManager.default
        let baseURL = URL(fileURLWithPath: desiredName)
        let ext = baseURL.pathExtension
        let stem = ext.isEmpty ? desiredName : String(desiredName.dropLast(ext.count + 1))

        for n in 1...10_000 {
            let candidateName: String
            if n == 1 {
                candidateName = desiredName
            } else if ext.isEmpty {
                candidateName = "\(stem) (\(n))"
            } else {
                candidateName = "\(stem) (\(n)).\(ext)"
            }
            let destURL = directory.appendingPathComponent(candidateName)

            let linkResult = partURL.path.withCString { srcPtr in
                destURL.path.withCString { dstPtr in
                    Darwin.link(srcPtr, dstPtr)
                }
            }
            if linkResult == 0 {
                try? fm.removeItem(at: partURL)
                return destURL
            }
            if errno == EEXIST {
                continue
            }
            // Fallback for filesystems that disallow hard links
            if !fm.fileExists(atPath: destURL.path) {
                try fm.moveItem(at: partURL, to: destURL)
                return destURL
            }
        }
        throw ShelfBatchError.exportFailed("导出目录重名文件过多")
    }
}
