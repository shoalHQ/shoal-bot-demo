import SwiftUI

enum DrawerAction: Equatable {
    case profile
    case viewProfile(Bot)
    case renameBot(Bot)
    case findInChat(Bot)
    case shareBot(Bot)
    case library
}

struct DrawerView: View {
    let store: AppStore
    let activeBot: Bot?
    let bots: [Bot]
    var onSelectBot: (Bot) -> Void
    var onQuickCreateBot: () -> Void
    var onCustomCreateBot: () -> Void
    var onAction: (DrawerAction) -> Void

    @State private var isSearching = false
    @State private var searchQuery = ""
    @State private var isCreatingSpinner = false
    @FocusState private var searchFocused: Bool

    private var filteredBots: [Bot] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return bots }
        return bots.filter { $0.name.lowercased().contains(q) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Top search bar (f_032.png)
            HStack(spacing: 10) {
                Button {
                    haptic()
                    withAnimation(.easeOut(duration: 0.2)) {
                        isSearching.toggle()
                        if !isSearching {
                            searchQuery = ""
                            searchFocused = false
                        } else {
                            searchFocused = true
                        }
                    }
                } label: {
                    ShoalSymbol(name: isSearching ? "xmark" : "magnifyingglass", size: 17, weight: .light)
                        .frame(width: 44, height: 44)
                        .glassCircle(fill: AppTheme.glassFillSolid.opacity(0.9))
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel(isSearching ? "Close search" : "Search")

                if isSearching {
                    TextField(
                        "",
                        text: $searchQuery,
                        prompt: Text("Search bots").foregroundStyle(AppTheme.textMuted)
                    )
                    .font(AppTheme.font(15.5))
                    .foregroundStyle(AppTheme.textPrimary)
                    .tint(AppTheme.accent)
                    .focused($searchFocused)
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .glassCapsule(fill: AppTheme.cardSurface)
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 12)

            // Bots list only
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) {
                    // Bots list with organic mascots + rounded active highlight
                    ForEach(filteredBots) { bot in
                        let selected = activeBot?.id == bot.id
                        Button {
                            haptic()
                            onSelectBot(bot)
                        } label: {
                            HStack(spacing: 12) {
                                BotMascotView(mascot: bot.mascot, size: 26)
                                Text(bot.name)
                                    .font(AppTheme.font(16, weight: selected ? .semibold : .medium))
                                    .foregroundStyle(AppTheme.textPrimary)
                                    .lineLimit(1)
                                Spacer(minLength: 8)
                                if bot.isStarred {
                                    Image(systemName: "star.fill")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(AppTheme.textMuted)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 11)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(selected ? AppTheme.cardSurface : Color.clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 8)
                        .contextMenu {
                            BotContextMenuItems(bot: bot, onAction: onAction)
                        }
                    }
                }
                .padding(.bottom, 20)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)

            Spacer(minLength: 0)

            // Bottom bar — ONLY inside sidebar (bots only)
            HStack(spacing: 10) {
                Button {
                    haptic()
                    onAction(.profile)
                } label: {
                    ZStack {
                        Circle()
                            .fill(AppTheme.userAvatarBackground)
                            .frame(width: 44, height: 44)
                        Circle()
                            .stroke(Color.white.opacity(0.10), lineWidth: 0.75)
                            .frame(width: 44, height: 44)
                        Text(store.user.initials)
                            .font(AppTheme.font(17, weight: .semibold))
                            .foregroundStyle(AppTheme.userAvatarText)
                    }
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel("Profile")

                Spacer(minLength: 0)

                // Solid white "New Bot" capsule pill (brief spinner → quickCreateNewBot; long-press for custom)
                Button {
                    guard !isCreatingSpinner else { return }
                    haptic(style: .medium)
                    isCreatingSpinner = true
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(450))
                        isCreatingSpinner = false
                        onQuickCreateBot()
                    }
                } label: {
                    HStack(spacing: 8) {
                        if isCreatingSpinner {
                            ProgressView()
                                .tint(.black)
                                .scaleEffect(0.85)
                                .frame(width: 22, height: 22)
                        } else {
                            CreateBotGlyph(color: .black)
                        }
                        Text("New Bot")
                            .font(AppTheme.font(15.5, weight: .semibold))
                            .foregroundStyle(.black)
                    }
                    .padding(.horizontal, 18)
                    .frame(height: 44)
                    .background(Capsule().fill(Color.white))
                }
                .buttonStyle(PressableButtonStyle())
                .contextMenu {
                    Button {
                        onQuickCreateBot()
                    } label: {
                        Label("Quick New Bot", systemImage: "sparkles")
                    }
                    Button {
                        onCustomCreateBot()
                    } label: {
                        Label("Custom Bot…", systemImage: "slider.horizontal.3")
                    }
                }
                .accessibilityLabel("Create new bot")
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 26)
        }
        .background(AppTheme.drawerBackground.ignoresSafeArea())
    }
}

/// Matches the reference video's bot menu items:
/// View Profile · Rename · Find in Chat · Library · Share as Template
struct BotContextMenuItems: View {
    let bot: Bot
    var onAction: (DrawerAction) -> Void

    var body: some View {
        Button {
            haptic()
            onAction(.viewProfile(bot))
        } label: {
            Label("View Profile", systemImage: "person.crop.circle")
        }
        Button {
            haptic()
            onAction(.renameBot(bot))
        } label: {
            Label("Rename", systemImage: "pencil.line")
        }
        Button {
            haptic()
            onAction(.findInChat(bot))
        } label: {
            Label("Find in Chat", systemImage: "magnifyingglass")
        }
        Button {
            haptic()
            onAction(.library)
        } label: {
            Label("Library", systemImage: "square.stack.3d.up")
        }
        Button {
            haptic()
            onAction(.shareBot(bot))
        } label: {
            Label("Share as Template", systemImage: "square.and.arrow.up")
        }
    }
}
