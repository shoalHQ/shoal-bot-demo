import Foundation
import PDFKit
import QuickLookThumbnailing
import UIKit

struct FilePreviewMetadata: @unchecked Sendable {
    let thumbnail: UIImage?
    let pageCount: Int?
    let fileSizeBytes: Int64
}

@MainActor
final class FilePreviewStore {
    private let rootDirectory: URL
    private var inflight: [String: Task<URL, Error>] = [:]
    private var metadataCache: [String: FilePreviewMetadata] = [:]

    init() {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("ShoalFilePreviews", isDirectory: true)
        self.rootDirectory = base
    }

    private func cacheKey(agentId: String, path: String) -> String {
        let clean = path.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "^/+", with: "", options: .regularExpression)
        return "\(agentId)::\(clean)"
    }

    private func destinationURL(agentId: String, path: String) -> URL {
        let clean = path.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "^/+", with: "", options: .regularExpression)
        let safeAgent = agentId.replacingOccurrences(of: "/", with: "_")
        var url = rootDirectory.appendingPathComponent(safeAgent, isDirectory: true)
        for segment in clean.split(separator: "/") {
            let s = String(segment)
            if s == ".." || s.isEmpty { continue }
            url.appendPathComponent(s)
        }
        return url
    }

    func cachedFileURL(agentId: String, path: String) -> URL? {
        let url = destinationURL(agentId: agentId, path: path)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func localFileURL(
        agentId: String,
        path: String,
        backend: ShoalBackendClient
    ) async throws -> URL {
        let dest = destinationURL(agentId: agentId, path: path)
        if FileManager.default.fileExists(atPath: dest.path) {
            return dest
        }

        let key = cacheKey(agentId: agentId, path: path)
        if let existing = inflight[key] {
            return try await existing.value
        }

        let task = Task<URL, Error> {
            let data = try await backend.downloadFile(agentId: agentId, path: path)
            let dir = dest.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try data.write(to: dest, options: .atomic)
            return dest
        }

        inflight[key] = task
        defer { inflight[key] = nil }
        return try await task.value
    }

    func loadPreviewMetadata(
        for localURL: URL,
        category: FilePreviewCategory
    ) async -> FilePreviewMetadata {
        let key = localURL.path
        if let cached = metadataCache[key] {
            return cached
        }

        let sizeBytes = (try? FileManager.default.attributesOfItem(atPath: localURL.path)[.size] as? NSNumber)?.int64Value ?? 0

        let metadata: FilePreviewMetadata
        switch category {
        case .image:
            let image = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                guard let img = UIImage(contentsOfFile: localURL.path) else { return nil }
                return img.preparingThumbnail(of: Self.scaledSize(img.size, maxDimension: 900)) ?? img
            }.value
            metadata = FilePreviewMetadata(thumbnail: image, pageCount: nil, fileSizeBytes: sizeBytes)

        case .pdf:
            let pdfInfo = await Task.detached(priority: .userInitiated) { () -> (UIImage?, Int?) in
                guard let doc = PDFDocument(url: localURL) else { return (nil, nil) }
                let count = doc.pageCount
                let thumb = doc.page(at: 0)?.thumbnail(of: CGSize(width: 560, height: 720), for: .mediaBox)
                return (thumb, count)
            }.value
            metadata = FilePreviewMetadata(thumbnail: pdfInfo.0, pageCount: pdfInfo.1, fileSizeBytes: sizeBytes)

        case .document, .spreadsheet, .presentation, .text, .other:
            let thumb = await generateQuickLookThumbnail(for: localURL)
            metadata = FilePreviewMetadata(thumbnail: thumb, pageCount: nil, fileSizeBytes: sizeBytes)
        }

        metadataCache[key] = metadata
        return metadata
    }

    nonisolated private static func scaledSize(_ size: CGSize, maxDimension: CGFloat) -> CGSize {
        let maxSide = max(size.width, size.height)
        guard maxSide > maxDimension, maxSide > 0 else { return size }
        let ratio = maxDimension / maxSide
        return CGSize(width: max(1, size.width * ratio), height: max(1, size.height * ratio))
    }

    private func generateQuickLookThumbnail(for localURL: URL) async -> UIImage? {
        let request = QLThumbnailGenerator.Request(
            fileAt: localURL,
            size: CGSize(width: 180, height: 220),
            scale: 2.0,
            representationTypes: .thumbnail
        )
        return await withCheckedContinuation { continuation in
            QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { rep, _ in
                continuation.resume(returning: rep?.uiImage)
            }
        }
    }

    static func formattedFileSize(_ bytes: Int64) -> String? {
        guard bytes > 0 else { return nil }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}
