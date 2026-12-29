import Foundation
import AppKit
import Vision
import PDFKit
import DaozaiCore

public struct ShelfExtractedText: Equatable, Sendable {
    public let sourceName: String
    public let fullText: String
    public let pageCount: Int?
    public let todoCandidates: [String]

    public init(sourceName: String, fullText: String, pageCount: Int? = nil, todoCandidates: [String]) {
        self.sourceName = sourceName
        self.fullText = fullText
        self.pageCount = pageCount
        self.todoCandidates = todoCandidates
    }
}

public enum ShelfOCRError: Error, LocalizedError, Sendable {
    case unsupportedFile
    case readFailed
    case noTextFound

    public var errorDescription: String? {
        switch self {
        case .unsupportedFile:
            return "仅支持图片（PNG/JPG/WebP/HEIC 等）或 PDF 文件文字提取"
        case .readFailed:
            return "无法读取该文件内容"
        case .noTextFound:
            return "未在文件里识别到可提取的文字"
        }
    }
}

/// 100% on-device macOS Vision OCR (Chinese + English) and PDFKit text extractor.
/// Zero network requests, zero extra system permissions, zero third-party dependencies.
public enum ShelfOCRService {
    public static let supportedImageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "webp", "heic", "heif", "tif", "tiff", "bmp", "gif"
    ]

    public static func supportsExtraction(url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return ext == "pdf" || supportedImageExtensions.contains(ext)
    }

    public static func extract(from url: URL) async throws -> ShelfExtractedText {
        try await Task.detached(priority: .userInitiated) {
            let ext = url.pathExtension.lowercased()
            let sourceName = url.lastPathComponent
            if ext == "pdf" {
                return try extractPDF(from: url, sourceName: sourceName)
            } else if supportedImageExtensions.contains(ext) {
                return try extractImageOCR(from: url, sourceName: sourceName)
            } else {
                throw ShelfOCRError.unsupportedFile
            }
        }.value
    }

    private static func extractPDF(from url: URL, sourceName: String) throws -> ShelfExtractedText {
        guard let doc = PDFDocument(url: url) else {
            throw ShelfOCRError.readFailed
        }
        let maxPages = min(doc.pageCount, 12)
        var chunks: [String] = []
        chunks.reserveCapacity(maxPages)
        for idx in 0..<maxPages {
            if let pageText = doc.page(at: idx)?.string,
               !pageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                chunks.append(pageText)
            }
        }
        let cleaned = TextExtractionHelper.cleanText(chunks.joined(separator: "\n\n"))
        guard !cleaned.isEmpty else {
            throw ShelfOCRError.noTextFound
        }
        return ShelfExtractedText(
            sourceName: sourceName,
            fullText: cleaned,
            pageCount: doc.pageCount,
            todoCandidates: TextExtractionHelper.extractTodoCandidates(from: cleaned, limit: 5)
        )
    }

    private static func extractImageOCR(from url: URL, sourceName: String) throws -> ShelfExtractedText {
        guard let nsImage = NSImage(contentsOf: url),
              let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil)
        else {
            throw ShelfOCRError.readFailed
        }

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try handler.perform([request])

        let observations = request.results ?? []
        let lines = observations.compactMap { $0.topCandidates(1).first?.string }
        let cleaned = TextExtractionHelper.cleanText(lines.joined(separator: "\n"))
        guard !cleaned.isEmpty else {
            throw ShelfOCRError.noTextFound
        }
        return ShelfExtractedText(
            sourceName: sourceName,
            fullText: cleaned,
            pageCount: nil,
            todoCandidates: TextExtractionHelper.extractTodoCandidates(from: cleaned, limit: 5)
        )
    }
}
