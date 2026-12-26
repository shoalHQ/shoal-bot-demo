import QuickLook
import SwiftUI
import UIKit

struct PreviewedFileItem: Identifiable, Sendable {
    let id = UUID()
    let url: URL
}

// MARK: - Full-screen Native QuickLook Sheet

struct QuickLookPreviewSheet: UIViewControllerRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator {
        Coordinator(url: url)
    }

    func makeUIViewController(context: Context) -> UINavigationController {
        let ql = QLPreviewController()
        ql.dataSource = context.coordinator
        ql.navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .done,
            target: context.coordinator,
            action: #selector(Coordinator.dismiss)
        )
        let nav = UINavigationController(rootViewController: ql)
        nav.overrideUserInterfaceStyle = .dark
        nav.navigationBar.tintColor = .white
        context.coordinator.navController = nav
        return nav
    }

    func updateUIViewController(_ uiViewController: UINavigationController, context: Context) {
        if context.coordinator.url != url {
            context.coordinator.url = url
            if let ql = uiViewController.viewControllers.first as? QLPreviewController {
                ql.reloadData()
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        var url: URL
        weak var navController: UINavigationController?

        init(url: URL) {
            self.url = url
        }

        @objc func dismiss() {
            navController?.dismiss(animated: true)
        }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int {
            1
        }

        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
}

// MARK: - Inline Message File Attachments

struct MessageFileAttachmentsView: View {
    let files: [MessageFileRef]
    let agentId: String?
    let previewStore: FilePreviewStore
    let onLoadFile: (MessageFileRef) async throws -> URL
    let onOpenPreview: (URL) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(files) { file in
                MessageFilePreviewCard(
                    file: file,
                    agentId: agentId,
                    previewStore: previewStore,
                    onLoadFile: onLoadFile,
                    onOpenPreview: onOpenPreview
                )
            }
        }
    }
}

private struct MessageFilePreviewCard: View {
    let file: MessageFileRef
    let agentId: String?
    let previewStore: FilePreviewStore
    let onLoadFile: (MessageFileRef) async throws -> URL
    let onOpenPreview: (URL) -> Void

    @State private var localURL: URL?
    @State private var metadata: FilePreviewMetadata?
    @State private var isLoading = false
    @State private var didFail = false

    var body: some View {
        Button {
            haptic()
            Task { @MainActor in
                if let localURL {
                    onOpenPreview(localURL)
                } else {
                    await fetchFile(openWhenReady: true)
                }
            }
        } label: {
            Group {
                switch file.category {
                case .image:
                    imageCard
                case .pdf:
                    pdfCard
                default:
                    documentCard
                }
            }
        }
        .buttonStyle(PressableButtonStyle())
        .task(id: file.id) {
            await fetchFile(openWhenReady: false)
        }
    }

    // MARK: - Image Inline Preview

    private var imageCard: some View {
        ZStack(alignment: .bottomLeading) {
            if let image = metadata?.thumbnail {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 200)
                    .clipped()
            } else {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(AppTheme.tableSurface)
                    .frame(maxWidth: .infinity)
                    .frame(height: 140)
                    .overlay {
                        if isLoading {
                            ProgressView()
                                .tint(AppTheme.textSecondary)
                        } else {
                            VStack(spacing: 6) {
                                ShoalSymbol(name: "photo", size: 22, weight: .light, tint: AppTheme.textSecondary)
                                Text(didFail ? "Tap to retry preview" : file.filename)
                                    .font(AppTheme.font(12.5))
                                    .foregroundStyle(AppTheme.textMuted)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 12)
                        }
                    }
            }

            if metadata?.thumbnail != nil {
                HStack(spacing: 5) {
                    Image(systemName: "photo")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(file.filename)
                        .font(AppTheme.font(12, weight: .medium))
                        .lineLimit(1)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.black.opacity(0.68)))
                .padding(8)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(AppTheme.borderStrong.opacity(0.65), lineWidth: 0.75)
                .allowsHitTesting(false)
        )
    }

    // MARK: - PDF Inline Card (page 1 thumbnail + metadata footer)

    private var pdfCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                if let thumb = metadata?.thumbnail {
                    Color.white
                        .overlay(alignment: .top) {
                            Image(uiImage: thumb)
                                .resizable()
                                .scaledToFill()
                                .frame(maxWidth: .infinity)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 152)
                        .clipped()
                } else {
                    AppTheme.surfaceElevated.opacity(0.55)
                        .frame(maxWidth: .infinity)
                        .frame(height: 82)
                        .overlay {
                            if isLoading {
                                HStack(spacing: 8) {
                                    ProgressView()
                                        .tint(AppTheme.textSecondary)
                                        .scaleEffect(0.85)
                                    Text("Loading PDF preview…")
                                        .font(AppTheme.font(12.5))
                                        .foregroundStyle(AppTheme.textMuted)
                                }
                            } else {
                                HStack(spacing: 8) {
                                    ShoalSymbol(name: "doc.richtext", size: 18, weight: .light, tint: AppTheme.textSecondary)
                                    Text(didFail ? "Tap to open PDF" : "PDF document")
                                        .font(AppTheme.font(13))
                                        .foregroundStyle(AppTheme.textMuted)
                                }
                            }
                        }
                }
            }

            Rectangle()
                .fill(AppTheme.border)
                .frame(height: 0.5)

            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(AppTheme.surfaceHighlight)
                    .frame(width: 32, height: 32)
                    .overlay {
                        ShoalSymbol(name: "doc.richtext", size: 14, weight: .medium, tint: AppTheme.textPrimary)
                    }

                VStack(alignment: .leading, spacing: 2) {
                    Text(file.filename)
                        .font(AppTheme.font(13.5, weight: .semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                        .lineLimit(1)
                    Text(subtitleText)
                        .font(AppTheme.font(12))
                        .foregroundStyle(AppTheme.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                ShoalSymbol(
                    name: "arrow.up.left.and.arrow.down.right",
                    size: 12,
                    weight: .medium,
                    tint: AppTheme.textMuted
                )
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(AppTheme.tableSurface)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(AppTheme.borderStrong.opacity(0.6), lineWidth: 0.75)
                .allowsHitTesting(false)
        )
    }

    // MARK: - Office / Doc / Text Compact Card

    private var documentCard: some View {
        HStack(spacing: 12) {
            ZStack {
                if let thumb = metadata?.thumbnail {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 44, height: 54)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Color.white.opacity(0.12), lineWidth: 0.5)
                        )
                } else {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(AppTheme.surfaceHighlight)
                        .frame(width: 44, height: 48)
                        .overlay {
                            if isLoading {
                                ProgressView()
                                    .tint(AppTheme.textSecondary)
                                    .scaleEffect(0.75)
                            } else {
                                ShoalSymbol(name: file.iconName, size: 18, weight: .light, tint: AppTheme.textPrimary)
                            }
                        }
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(file.filename)
                    .font(AppTheme.font(14, weight: .semibold))
                    .foregroundStyle(AppTheme.textPrimary)
                    .lineLimit(1)
                Text(subtitleText)
                    .font(AppTheme.font(12))
                    .foregroundStyle(AppTheme.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            ShoalSymbol(name: "chevron.right", size: 12, weight: .semibold, tint: AppTheme.textMuted)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(AppTheme.tableSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(AppTheme.borderStrong.opacity(0.6), lineWidth: 0.75)
                .allowsHitTesting(false)
        )
    }

    private var subtitleText: String {
        var parts: [String] = [file.typeLabel]
        if let pageCount = metadata?.pageCount, pageCount > 0 {
            parts.append(pageCount == 1 ? "1 page" : "\(pageCount) pages")
        }
        if let sizeBytes = metadata?.fileSizeBytes,
           let formatted = FilePreviewStore.formattedFileSize(sizeBytes) {
            parts.append(formatted)
        } else if didFail {
            parts.append("Tap to retry")
        }
        return parts.joined(separator: " · ")
    }

    @MainActor
    private func fetchFile(openWhenReady: Bool) async {
        guard agentId != nil else { return }
        if let cached = localURL {
            if metadata == nil {
                metadata = await previewStore.loadPreviewMetadata(for: cached, category: file.category)
            }
            if openWhenReady {
                onOpenPreview(cached)
            }
            return
        }

        isLoading = true
        didFail = false
        defer { isLoading = false }

        do {
            let url = try await onLoadFile(file)
            localURL = url
            metadata = await previewStore.loadPreviewMetadata(for: url, category: file.category)
            if openWhenReady {
                onOpenPreview(url)
            }
        } catch {
            didFail = true
        }
    }
}
