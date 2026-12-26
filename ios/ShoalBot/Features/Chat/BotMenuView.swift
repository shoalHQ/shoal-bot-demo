import SwiftUI

enum BotMenuRoute: Identifiable, Equatable {
    case library
    case computer
    case browser
    case slack
    case routines

    var id: String {
        switch self {
        case .library: return "library"
        case .computer: return "computer"
        case .browser: return "browser"
        case .slack: return "slack"
        case .routines: return "routines"
        }
    }
}

/// Unified Bot Info / Profile Sheet matching reference frame t_41.png
struct BotMenuView: View {
    let bot: Bot?
    let store: AppStore
    var canDelete: Bool = true
    var isBrowserRunning: Bool = false
    var onEdit: () -> Void
    var onRename: () -> Void = {}
    var onShare: () -> Void = {}
    var onDelete: () -> Void = {}
    var onRoute: (BotMenuRoute) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .top) {
            AppTheme.sheetBackground.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    // Hero: large centered organic mascot, bold name, compact Edit pill
                    VStack(spacing: 10) {
                        BotMascotView(mascot: bot?.mascot ?? .blueBean, size: 68)

                        Text(bot?.name ?? "New Bot")
                            .font(AppTheme.font(22, weight: .bold))
                            .foregroundStyle(AppTheme.textPrimary)
                            .padding(.top, 2)

                        Button {
                            haptic()
                            dismiss()
                            onEdit()
                        } label: {
                            Text("Edit")
                                .font(AppTheme.font(14.5, weight: .semibold))
                                .foregroundStyle(AppTheme.textPrimary)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(AppTheme.surfaceElevated))
                                .overlay(
                                    Capsule()
                                        .stroke(Color.white.opacity(0.08), lineWidth: 0.75)
                                )
                        }
                        .buttonStyle(PressableButtonStyle())
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 84)
                    .padding(.bottom, 26)

                    // Card 1: Library / Computer
                    groupedCard {
                        navRow(icon: "square.stack.3d.up", title: "Library") {
                            dismiss()
                            onRoute(.library)
                        }
                        cardDivider
                        navRow(icon: "laptopcomputer", title: "Computer") {
                            dismiss()
                            onRoute(.computer)
                        }
                        if isBrowserRunning {
                            cardDivider
                            navRow(icon: "globe", title: "Browser") {
                                dismiss()
                                onRoute(.browser)
                            }
                        }
                    }

                    // Plain gray sentence-case section label
                    Text("Configure bot")
                        .font(AppTheme.font(14, weight: .medium))
                        .foregroundStyle(AppTheme.textSecondary)
                        .padding(.horizontal, 24)
                        .padding(.top, 22)
                        .padding(.bottom, 10)

                    // Card 2: Add to Slack / Routines
                    groupedCard {
                        navRow(
                            icon: "number",
                            title: "Add to Slack",
                            trailing: store.slackConnected ? "Connected" : nil,
                            trailingColor: AppTheme.iosGreen
                        ) {
                            dismiss()
                            onRoute(.slack)
                        }
                        cardDivider
                        navRow(
                            icon: "clock.arrow.circlepath",
                            title: "Routines",
                            trailing: "\(store.enabledRoutinesCount) on"
                        ) {
                            dismiss()
                            onRoute(.routines)
                        }
                    }

                    // Card 3: Inline Notifications toggle (green iOS switch)
                    groupedCard {
                        HStack(spacing: 12) {
                            Text("Notifications")
                                .font(AppTheme.font(16, weight: .regular))
                                .foregroundStyle(AppTheme.textPrimary)
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { store.notificationsEnabled },
                                set: {
                                    store.notificationsEnabled = $0
                                    haptic()
                                }
                            ))
                            .labelsHidden()
                            .tint(AppTheme.iosGreen)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                    .padding(.top, 16)

                    Text("Get notified when this Bot finishes or needs input")
                        .font(AppTheme.font(13))
                        .foregroundStyle(AppTheme.textMuted)
                        .padding(.horizontal, 24)
                        .padding(.top, 8)
                }
                .padding(.bottom, 32)
            }

            // Floating circular top-left X and top-right ... menu (t_41.png)
            HStack {
                Button {
                    haptic()
                    dismiss()
                } label: {
                    ShoalSymbol(name: "xmark", size: 16, weight: .light)
                        .frame(width: 42, height: 42)
                        .glassCircle(fill: AppTheme.glassFillSolid.opacity(0.9))
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel("Close")

                Spacer()

                Menu {
                    Button {
                        dismiss()
                        onRename()
                    } label: {
                        Label("Rename", systemImage: "pencil.line")
                    }
                    Button {
                        dismiss()
                        onShare()
                    } label: {
                        Label("Share as Template", systemImage: "square.and.arrow.up")
                    }
                    if canDelete {
                        Divider()
                        Button(role: .destructive) {
                            haptic(style: .medium)
                            dismiss()
                            onDelete()
                        } label: {
                            Label("Delete Bot", systemImage: "trash")
                        }
                    }
                } label: {
                    ShoalSymbol(name: "ellipsis", size: 16, weight: .light)
                        .frame(width: 42, height: 42)
                        .glassCircle(fill: AppTheme.glassFillSolid.opacity(0.9))
                }
                .accessibilityLabel("More bot actions")
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
        }
        .preferredColorScheme(.dark)
    }

    private func groupedCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            content()
        }
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(AppTheme.cardSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.05), lineWidth: 0.75)
        )
        .padding(.horizontal, 16)
    }

    private var cardDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.07))
            .frame(height: 0.75)
            .padding(.leading, 52)
    }

    private func navRow(
        icon: String,
        title: String,
        trailing: String? = nil,
        trailingColor: Color = AppTheme.textSecondary,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            haptic()
            action()
        } label: {
            HStack(spacing: 14) {
                ShoalSymbol(name: icon, size: 16.5, weight: .light)
                    .frame(width: 24)
                Text(title)
                    .font(AppTheme.font(16, weight: .regular))
                    .foregroundStyle(AppTheme.textPrimary)
                Spacer()
                if let trailing {
                    Text(trailing)
                        .font(AppTheme.font(15))
                        .foregroundStyle(trailingColor)
                }
                ShoalSymbol(name: "chevron.right", size: 12.5, weight: .light, tint: AppTheme.textMuted)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 15)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
