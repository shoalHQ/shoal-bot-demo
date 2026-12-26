import SwiftUI

/// Asymmetric continuous bubble shape matching the reference video (t_6.png, t_45.png).
/// Sharp corner anchors on the speaker's side with smooth continuous radii on opposite corners.
func chatBubbleShape(
    isUser: Bool,
    groupedWithPrevious: Bool = false,
    groupedWithNext: Bool = false
) -> UnevenRoundedRectangle {
    if isUser {
        return UnevenRoundedRectangle(
            cornerRadii: .init(
                topLeading: 22,
                bottomLeading: 22,
                bottomTrailing: groupedWithNext ? 8 : 6,
                topTrailing: groupedWithPrevious ? 8 : 22
            ),
            style: .continuous
        )
    } else {
        return UnevenRoundedRectangle(
            cornerRadii: .init(
                topLeading: groupedWithPrevious ? 8 : 22,
                bottomLeading: groupedWithNext ? 8 : 6,
                bottomTrailing: 22,
                topTrailing: 22
            ),
            style: .continuous
        )
    }
}

struct MessageRowView: View {
    let message: ChatMessage
    var bot: Bot? = nil
    var isHighlighted: Bool = false
    var groupedWithPrevious: Bool = false
    var groupedWithNext: Bool = false
    var onVoiceCallTap: (() -> Void)? = nil
    var onRegenerate: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil
    var onAnswerQuestion: ((String) -> Void)? = nil
    var onDecideApproval: ((Bool) -> Void)? = nil
    var previewStore: FilePreviewStore? = nil
    var onLoadFile: ((MessageFileRef) async throws -> URL)? = nil
    var onOpenPreview: ((URL) -> Void)? = nil
    var showBrowserTakeControl: Bool = false
    var onTakeControlBrowser: (() -> Void)? = nil

    var body: some View {
        Group {
            switch message.kind {
            case .voiceCall(let duration):
                voiceCallRow(duration: duration)

            case .comparisonTable(let rows):
                ComparisonTableView(
                    rows: rows,
                    groupedWithPrevious: groupedWithPrevious,
                    groupedWithNext: groupedWithNext
                )

            case .text:
                if message.role == .user {
                    userRow
                } else {
                    assistantRow
                }
            }
        }
        .background(
            isHighlighted
                ? RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(AppTheme.accent.opacity(0.16))
                    .padding(-6)
                : nil
        )
        .animation(.easeInOut(duration: 0.25), value: isHighlighted)
    }

    // Reference (t_6.png): plain centered gray waveform + "Voice call · 6:56", no chevron
    private func voiceCallRow(duration: String) -> some View {
        HStack {
            Spacer()
            Button {
                haptic()
                onVoiceCallTap?()
            } label: {
                HStack(spacing: 6) {
                    ShoalSymbol(name: "waveform", size: 12.5, weight: .medium, tint: AppTheme.textSecondary)
                    Text("Voice call · \(duration)")
                        .font(AppTheme.font(13.5))
                        .foregroundStyle(AppTheme.textSecondary)
                }
                .padding(.vertical, 4)
            }
            .buttonStyle(PressableButtonStyle())
            Spacer()
        }
    }

    // Reference (t_6.png): right-aligned dark-gray rounded bubble (#454547), white text
    private var userRow: some View {
        HStack {
            Spacer(minLength: 54)
            VStack(alignment: .trailing, spacing: 8) {
                if !message.files.isEmpty,
                   let previewStore,
                   let onLoadFile,
                   let onOpenPreview {
                    MessageFileAttachmentsView(
                        files: message.files,
                        agentId: bot?.agentId,
                        previewStore: previewStore,
                        onLoadFile: onLoadFile,
                        onOpenPreview: onOpenPreview
                    )
                    .frame(maxWidth: 260)
                }

                Text(message.text)
                    .font(AppTheme.font(16))
                    .foregroundStyle(AppTheme.textPrimary)
                    .lineSpacing(3.5)
                    .textSelection(.enabled)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        chatBubbleShape(
                            isUser: true,
                            groupedWithPrevious: groupedWithPrevious,
                            groupedWithNext: groupedWithNext
                        )
                        .fill(AppTheme.userBubble)
                    )
                    .contextMenu {
                        Button {
                            UIPasteboard.general.string = message.text
                            haptic()
                        } label: {
                            Label("Copy", systemImage: "doc.on.doc")
                        }
                        if let onDelete {
                            Button(role: .destructive) {
                                onDelete()
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
            }
        }
    }

    // Reference (t_6.png, t_45.png): left-aligned dark rounded bubble (#161617), trailing inset ~38pt,
    // no cluttered Copy/Regenerate row underneath (actions in .contextMenu).
    private var assistantRow: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                if !message.text.isEmpty {
                    MarkdownMessageView(text: message.text)
                        .transition(.opacity)
                } else if message.isStreaming {
                    TypingIndicatorView()
                        .padding(.vertical, 5)
                        .transition(.opacity)
                }

                if !message.files.isEmpty,
                   !message.isStreaming,
                   let previewStore,
                   let onLoadFile,
                   let onOpenPreview {
                    MessageFileAttachmentsView(
                        files: message.files,
                        agentId: bot?.agentId,
                        previewStore: previewStore,
                        onLoadFile: onLoadFile,
                        onOpenPreview: onOpenPreview
                    )
                    .padding(.top, 2)
                }

                if let question = message.question {
                    questionControls(question)
                }

                if let approval = message.approval {
                    approvalControls(approval)
                }

                if showBrowserTakeControl, let onTakeControlBrowser {
                    Button {
                        haptic(style: .medium)
                        onTakeControlBrowser()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "hand.tap")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Take Control of Browser")
                                .font(AppTheme.font(13.5, weight: .semibold))
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(AppTheme.textMuted)
                        }
                        .foregroundStyle(AppTheme.textPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(AppTheme.surfaceElevated)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(AppTheme.borderStrong.opacity(0.65), lineWidth: 0.75)
                                .allowsHitTesting(false)
                        )
                    }
                    .buttonStyle(PressableButtonStyle())
                    .padding(.top, 2)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .animation(.spring(response: 0.30, dampingFraction: 0.88), value: message.text.isEmpty)
            .background(
                chatBubbleShape(
                    isUser: false,
                    groupedWithPrevious: groupedWithPrevious,
                    groupedWithNext: groupedWithNext
                )
                .fill(AppTheme.assistantBubble)
            )
            .overlay(
                chatBubbleShape(
                    isUser: false,
                    groupedWithPrevious: groupedWithPrevious,
                    groupedWithNext: groupedWithNext
                )
                .stroke(
                    Color.white.opacity(message.isStreaming && !message.text.isEmpty ? 0.08 : 0.0),
                    lineWidth: 0.75
                )
                .allowsHitTesting(false)
                .animation(.easeOut(duration: 0.24), value: message.isStreaming)
            )
            .contextMenu {
                Button {
                    UIPasteboard.general.string = message.text
                    haptic()
                } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                }
                if let onRegenerate {
                    Button {
                        onRegenerate()
                    } label: {
                        Label("Regenerate", systemImage: "arrow.clockwise")
                    }
                }
                if let onDelete {
                    Button(role: .destructive) {
                        onDelete()
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }

            Spacer(minLength: 38)
        }
    }

    @ViewBuilder
    private func questionControls(_ question: PendingQuestion) -> some View {
        if question.state == "waiting", !question.choices.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(question.choices, id: \.self) { choice in
                    Button {
                        onAnswerQuestion?(choice)
                    } label: {
                        Text(choice)
                            .font(AppTheme.font(14, weight: .semibold))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(Capsule().fill(Color.white))
                    }
                    .buttonStyle(PressableButtonStyle())
                }
            }
            .padding(.top, 4)
        } else if let answer = question.answer, !answer.isEmpty {
            Text("Answered: \(answer)")
                .font(AppTheme.font(12.5, weight: .medium))
                .foregroundStyle(AppTheme.textSecondary)
                .padding(.top, 2)
        }
    }

    @ViewBuilder
    private func approvalControls(_ approval: PendingApproval) -> some View {
        if approval.state == "waiting" {
            VStack(alignment: .leading, spacing: 8) {
                if let action = approval.action ?? approval.tool {
                    Text(action)
                        .font(AppTheme.font(13))
                        .foregroundStyle(AppTheme.textSecondary)
                }
                HStack(spacing: 8) {
                    Button {
                        onDecideApproval?(true)
                    } label: {
                        Text("Approve")
                            .font(AppTheme.font(14, weight: .semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 9)
                            .background(Capsule().fill(Color.white))
                    }
                    .buttonStyle(PressableButtonStyle())

                    Button {
                        onDecideApproval?(false)
                    } label: {
                        Text("Deny")
                            .font(AppTheme.font(14, weight: .semibold))
                            .foregroundStyle(AppTheme.textPrimary)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 9)
                            .background(Capsule().fill(AppTheme.surfaceHighlight))
                    }
                    .buttonStyle(PressableButtonStyle())
                }
            }
            .padding(.top, 4)
        } else {
            Text(approval.state.capitalized)
                .font(AppTheme.font(12.5, weight: .medium))
                .foregroundStyle(approval.state == "approved" ? AppTheme.iosGreen : AppTheme.textSecondary)
                .padding(.top, 2)
        }
    }

    // Delegates to MarkdownMessageView.inlineAttributed for backward compatibility.
    static func attributedMessage(_ raw: String) -> AttributedString {
        MarkdownMessageView.inlineAttributed(raw)
    }
}

// MARK: - Comparison Table Card (reference: t_19.png, t_23.png)

struct ComparisonTableView: View {
    let rows: [ComparisonRow]
    var groupedWithPrevious: Bool = false
    var groupedWithNext: Bool = false

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        HStack(alignment: .center, spacing: 10) {
                            HStack(alignment: .top, spacing: 7) {
                                ProviderBadgeIcon(rowId: row.id)
                                    .padding(.top, 1)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.model)
                                        .font(AppTheme.font(13.5, weight: .medium))
                                        .foregroundStyle(AppTheme.textPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Text(row.link)
                                        .font(AppTheme.font(13))
                                        .foregroundStyle(AppTheme.textSecondary)
                                        .lineLimit(1)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Text(row.kind)
                                .font(AppTheme.font(13.5))
                                .foregroundStyle(Color.white.opacity(0.88))
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(width: 130, alignment: .leading)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 11)

                        if index < rows.count - 1 {
                            Rectangle()
                                .fill(Color.white.opacity(0.07))
                                .frame(height: 0.75)
                                .padding(.horizontal, 10)
                        }
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(AppTheme.tableSurface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.06), lineWidth: 0.75)
                )
            }
            .padding(10)
            .background(
                chatBubbleShape(
                    isUser: false,
                    groupedWithPrevious: groupedWithPrevious,
                    groupedWithNext: groupedWithNext
                )
                .fill(AppTheme.assistantBubble)
            )

            Spacer(minLength: 38)
        }
    }
}

private struct ProviderBadgeIcon: View {
    let rowId: String

    private enum BadgeGlyph {
        case text(String)
        case symbol(String)
    }

    private var spec: (glyph: BadgeGlyph, bg: Color, fg: Color) {
        switch rowId {
        case "gemini": return (.text("G"), Color(red: 0.25, green: 0.52, blue: 0.96), .white)
        case "openai", "gptlive": return (.text("O"), Color(red: 0.14, green: 0.45, blue: 0.85), .white)
        case "hume": return (.text("H"), Color(white: 0.18), .white)
        case "nova": return (.text("a"), Color(red: 0.96, green: 0.62, blue: 0.14), .black)
        case "ultra": return (.text("U"), Color(red: 0.86, green: 0.24, blue: 0.22), .white)
        case "eleven", "scribe": return (.text("II"), .white, .black)
        case "sarvam", "samvaad": return (.symbol("circle.circle"), Color(white: 0.18), .white)
        case "cartesia": return (.symbol("asterisk"), Color(red: 0.18, green: 0.68, blue: 0.34), .white)
        case "deepgram": return (.text("D"), Color(red: 0.62, green: 0.30, blue: 0.86), .white)
        case "smallest": return (.symbol("bolt.fill"), Color(white: 0.20), .white)
        case "gnani": return (.text("g"), .white, .black)
        case "indic": return (.symbol("face.smiling"), Color(red: 0.98, green: 0.78, blue: 0.16), .black)
        default: return (.symbol("circle.fill"), AppTheme.surfaceHighlight, .white)
        }
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                .fill(spec.bg)
                .frame(width: 18, height: 18)

            switch spec.glyph {
            case .text(let label):
                Text(label)
                    .font(.system(size: label.count > 1 ? 9 : 10.5, weight: .bold, design: .default))
                    .foregroundStyle(spec.fg)
            case .symbol(let name):
                Image(systemName: name)
                    .font(.system(size: 10, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(spec.fg)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 0.5)
        )
    }
}

struct TypingIndicatorView: View {
    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { index in
                    let wave = (sin(t * 5.2 - Double(index) * 0.75) + 1.0) * 0.5
                    Circle()
                        .fill(AppTheme.textSecondary)
                        .frame(width: 6.5, height: 6.5)
                        .scaleEffect(0.86 + 0.24 * wave)
                        .opacity(0.28 + 0.67 * wave)
                        .offset(y: 0.8 - 3.0 * wave)
                }
            }
        }
        .frame(height: 12)
        .accessibilityLabel("Typing")
    }
}
