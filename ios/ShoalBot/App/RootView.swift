import SwiftUI

struct RootView: View {
    let config: AppConfig
    @State private var store = AppStore()
    @State private var viewModel: ChatViewModel
    @State private var drawerOpen = false
    @State private var activeSheet: RootSheet? = nil
    @State private var presentedBrowser: PresentedBrowserSession? = nil
    @State private var pendingDrawerRoute: BotMenuRoute? = nil

    init(config: AppConfig) {
        self.config = config
        let client = ShoalBackendClient(baseURL: config.apiBaseURL)
        _viewModel = State(initialValue: ChatViewModel(backend: client))
    }

    enum RootSheet: Identifiable {
        case createBot
        case editBot(Bot)
        case profile
        case library
        case computer
        case slack
        case routines
        case findInChat(Bot)
        case botProfile(Bot)
        case shareBot(Bot)

        var id: String {
            switch self {
            case .createBot: return "create"
            case .editBot(let b): return "edit-\(b.id)"
            case .profile: return "profile"
            case .library: return "library"
            case .computer: return "computer"
            case .slack: return "slack"
            case .routines: return "routines"
            case .findInChat(let b): return "find-\(b.id)"
            case .botProfile(let b): return "botprofile-\(b.id)"
            case .shareBot(let b): return "share-\(b.id)"
            }
        }
    }

    @State private var shareText: String = ""
    @State private var showShareSheet = false
    @State private var toastMessage: String?

    var body: some View {
        ZStack {
            DrawerShellView(
                isOpen: $drawerOpen,
                sidebar: DrawerView(
                    store: store,
                    activeBot: viewModel.activeBot,
                    bots: viewModel.bots,
                    onSelectBot: { bot in
                        viewModel.selectBot(bot)
                        closeDrawer()
                    },
                    onQuickCreateBot: {
                        viewModel.quickCreateNewBot()
                        closeDrawer()
                    },
                    onCustomCreateBot: {
                        closeDrawer()
                        activeSheet = .createBot
                    },
                    onAction: handleDrawerAction
                ),
                main: ChatView(
                    config: config,
                    store: store,
                    viewModel: viewModel,
                    onOpenDrawer: {
                        openDrawer()
                    },
                    onOpenCreateBot: {
                        activeSheet = .createBot
                    },
                    onOpenBotProfile: { bot in
                        activeSheet = .botProfile(bot)
                    },
                    onEditBot: { bot in
                        activeSheet = .editBot(bot)
                    },
                    onRenameBot: { bot in
                        activeSheet = .editBot(bot)
                    },
                    onFindInChat: { bot in
                        activeSheet = .findInChat(bot)
                    },
                    onShareBot: { bot in
                        activeSheet = .shareBot(bot)
                    },
                    onNewPrompt: { prompt in
                        viewModel.sendPrompt(prompt)
                        closeDrawer()
                    },
                    onToast: { message in
                        withAnimation(.easeOut(duration: 0.2)) {
                            toastMessage = message
                        }
                        Task {
                            try? await Task.sleep(for: .milliseconds(1800))
                            withAnimation(.easeIn(duration: 0.2)) {
                                if toastMessage == message {
                                    toastMessage = nil
                                }
                            }
                        }
                    }
                )
            )

            if let toastMessage {
                VStack {
                    Spacer()
                    Text(toastMessage)
                        .font(AppTheme.font(14, weight: .medium))
                        .foregroundStyle(AppTheme.textPrimary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassCapsule(fill: AppTheme.surfaceHighlight.opacity(0.95))
                        .padding(.bottom, 88)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
                .frame(maxWidth: .infinity)
                .allowsHitTesting(false)
            }
        }
        .sheet(item: $activeSheet, onDismiss: {
            handleDeferredDrawerRoute()
        }) { sheet in
            sheetContent(for: sheet)
        }
        .fullScreenCover(item: $presentedBrowser) { session in
            BrowserLiveSheetView(
                viewModel: viewModel,
                botName: viewModel.activeBot?.name ?? "Shoal Bot",
                initialMode: session.mode
            )
            .presentationBackground(AppTheme.background)
        }
        .sheet(isPresented: $showShareSheet) {
            ShareSheet(items: [shareText])
        }
        .preferredColorScheme(.dark)
        .background(AppTheme.background.ignoresSafeArea())
        .task {
            await viewModel.connectAndLoadBots()
        }
    }

    @ViewBuilder
    private func sheetContent(for sheet: RootSheet) -> some View {
        switch sheet {
        case .createBot:
            CreateBotView { name, tagline, persona, icon, style, mascot in
                viewModel.createBot(
                    name: name,
                    tagline: tagline,
                    persona: persona,
                    icon: icon,
                    style: style,
                    mascot: mascot
                )
            }
            .presentationBackground(AppTheme.sheetBackground)

        case .editBot(let bot):
            CreateBotView(editingBot: bot) { name, tagline, persona, icon, style, mascot in
                viewModel.updateBot(
                    bot,
                    name: name,
                    tagline: tagline,
                    persona: persona,
                    icon: icon,
                    style: style,
                    mascot: mascot
                )
            }
            .presentationBackground(AppTheme.sheetBackground)

        case .profile:
            ProfileView(store: store)
                .presentationBackground(AppTheme.sheetBackground)

        case .library:
            LibraryView(store: store) { prompt in
                viewModel.sendPrompt(prompt)
            }
            .presentationBackground(AppTheme.sheetBackground)

        case .computer:
            ComputerView(
                store: store,
                bot: viewModel.activeBot,
                isBackendConnected: viewModel.isBackendConnected,
                browserStatus: viewModel.browserStatus,
                onOpenBrowser: { mode in
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(250))
                        presentedBrowser = PresentedBrowserSession(mode: mode)
                    }
                }
            ) {
                viewModel.startVoiceCall()
            }
            .presentationBackground(AppTheme.sheetBackground)

        case .slack:
            SlackConnectView(store: store)
                .presentationBackground(AppTheme.sheetBackground)

        case .routines:
            RoutinesView(store: store)
                .presentationBackground(AppTheme.sheetBackground)

        case .findInChat(let bot):
            FindInChatView(bot: bot) { message in
                viewModel.selectBot(bot)
                viewModel.highlightedMessageId = message.id
            }
            .presentationBackground(AppTheme.sheetBackground)

        case .botProfile(let bot):
            BotMenuView(
                bot: bot,
                store: store,
                canDelete: viewModel.bots.count > 1,
                isBrowserRunning: viewModel.isBrowserRunning,
                onEdit: {
                    activeSheet = .editBot(bot)
                },
                onRename: {
                    activeSheet = .editBot(bot)
                },
                onShare: {
                    activeSheet = .shareBot(bot)
                },
                onDelete: {
                    if viewModel.bots.count > 1 {
                        viewModel.deleteBot(bot)
                    }
                },
                onRoute: { route in
                    pendingDrawerRoute = route
                }
            )
            .presentationBackground(AppTheme.sheetBackground)

        case .shareBot(let bot):
            VStack(alignment: .leading, spacing: 16) {
                Text("Share as Template")
                    .font(AppTheme.font(19, weight: .bold))
                    .foregroundStyle(AppTheme.textPrimary)
                Text(templateText(for: bot))
                    .font(AppTheme.font(14))
                    .foregroundStyle(AppTheme.textSecondary)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(AppTheme.cardSurface))
                Button {
                    shareText = templateText(for: bot)
                    activeSheet = nil
                    showShareSheet = true
                } label: {
                    Label("Share template", systemImage: "square.and.arrow.up")
                        .font(AppTheme.font(16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(AppTheme.accent))
                }
                .buttonStyle(PressableButtonStyle())
                Spacer()
            }
            .padding(20)
            .background(AppTheme.sheetBackground.ignoresSafeArea())
            .presentationDetents([.medium])
        }
    }

    private func handleDeferredDrawerRoute() {
        guard let route = pendingDrawerRoute else { return }
        pendingDrawerRoute = nil
        switch route {
        case .library: activeSheet = .library
        case .computer: activeSheet = .computer
        case .browser: presentedBrowser = PresentedBrowserSession(mode: viewModel.isBrowserRunning ? .view : .control)
        case .slack: activeSheet = .slack
        case .routines: activeSheet = .routines
        }
    }

    private func templateText(for bot: Bot) -> String {
        "Bot template: \(bot.name)\nTagline: \(bot.tagline)\nStyle: \(bot.style.displayName)\nPersona: \(bot.persona.isEmpty ? "—" : bot.persona)"
    }

    private func handleDrawerAction(_ action: DrawerAction) {
        closeDrawer()
        switch action {
        case .profile:
            activeSheet = .profile
        case .viewProfile(let bot):
            activeSheet = .botProfile(bot)
        case .renameBot(let bot):
            activeSheet = .editBot(bot)
        case .findInChat(let bot):
            activeSheet = .findInChat(bot)
        case .shareBot(let bot):
            activeSheet = .shareBot(bot)
        case .library:
            activeSheet = .library
        }
    }

    private func openDrawer() {
        withAnimation(.spring(duration: 0.34, bounce: 0.0)) {
            drawerOpen = true
        }
    }

    private func closeDrawer() {
        withAnimation(.spring(duration: 0.32, bounce: 0.0)) {
            drawerOpen = false
        }
    }
}

/// Isolates high-frequency drag state from `RootView`, `DrawerView`, and `ChatView`
/// and keeps view identities stable across open/close/drag transitions (no conditional wrapping).
private struct DrawerShellView<Sidebar: View, Main: View>: View {
    @Binding var isOpen: Bool
    let sidebar: Sidebar
    let main: Main

    @State private var dragTranslation: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let drawerWidth = min(geo.size.width * 0.83, 336)
            let baseOffset: CGFloat = isOpen ? drawerWidth : 0
            let currentOffset = min(drawerWidth, max(0, baseOffset + dragTranslation))
            let openProgress = drawerWidth > 0 ? currentOffset / drawerWidth : 0

            ZStack(alignment: .leading) {
                AppTheme.drawerBackground.ignoresSafeArea()

                sidebar
                    .frame(width: drawerWidth)
                    .offset(x: -36 * (1 - openProgress))
                    .opacity(0.50 + 0.50 * openProgress)
                    .ignoresSafeArea(.keyboard)

                ZStack {
                    main

                    // Always present (no structural if/else) so dim fades smoothly frame-by-frame
                    Color.black.opacity(0.28 * openProgress)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .allowsHitTesting(isOpen)
                        .onTapGesture {
                            withAnimation(.spring(duration: 0.34, bounce: 0.0)) {
                                isOpen = false
                                dragTranslation = 0
                            }
                        }
                        .highPriorityGesture(
                            DragGesture(minimumDistance: 10, coordinateSpace: .named("drawerShell"))
                                .onChanged { value in
                                    guard isOpen, value.translation.width < 0 else { return }
                                    dragTranslation = value.translation.width
                                }
                                .onEnded { value in
                                    guard isOpen else { return }
                                    let projected = value.predictedEndTranslation.width
                                    let shouldClose = value.translation.width < -drawerWidth * 0.25 || projected < -140
                                    withAnimation(.spring(duration: 0.34, bounce: 0.0)) {
                                        isOpen = !shouldClose
                                        dragTranslation = 0
                                    }
                                }
                        )
                }
                .overlay(alignment: .leading) {
                    // Left-edge vertical hairline divider while sliding open (no clipShape, keeps top unclipped)
                    Rectangle()
                        .fill(Color.white.opacity(0.10 * openProgress))
                        .frame(width: 0.5)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                }
                .overlay(alignment: .leading) {
                    // Stationary-coordinate edge swipe handle when closed (scoped to middle band to avoid top/composer taps)
                    Color.clear
                        .frame(width: 24)
                        .padding(.vertical, 96)
                        .contentShape(Rectangle())
                        .allowsHitTesting(!isOpen)
                        .gesture(
                            DragGesture(minimumDistance: 10, coordinateSpace: .named("drawerShell"))
                                .onChanged { value in
                                    guard !isOpen else { return }
                                    let horizontal = abs(value.translation.width) > abs(value.translation.height) * 1.15
                                    guard horizontal || dragTranslation > 0 else { return }
                                    dragTranslation = max(0, value.translation.width)
                                }
                                .onEnded { value in
                                    guard !isOpen, dragTranslation > 0 else {
                                        dragTranslation = 0
                                        return
                                    }
                                    let projected = value.predictedEndTranslation.width
                                    let shouldOpen = value.translation.width > drawerWidth * 0.28 || projected > 140
                                    withAnimation(.spring(duration: 0.34, bounce: 0.0)) {
                                        isOpen = shouldOpen
                                        dragTranslation = 0
                                    }
                                }
                        )
                }
                .frame(width: geo.size.width)
                .offset(x: currentOffset)
                .shadow(color: .black.opacity(0.55 * openProgress), radius: 22, x: -8)
            }
            .coordinateSpace(name: "drawerShell")
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
