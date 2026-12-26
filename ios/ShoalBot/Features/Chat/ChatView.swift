import SwiftUI

struct ChatView: View {
    let config: AppConfig
    let store: AppStore
    @Bindable var viewModel: ChatViewModel
    var focusComposerTrigger: Int = 0
    var onOpenDrawer: () -> Void
    var onOpenCreateBot: () -> Void
    var onOpenBotProfile: (Bot) -> Void
    var onEditBot: (Bot) -> Void
    var onRenameBot: (Bot) -> Void
    var onFindInChat: (Bot) -> Void = { _ in }
    var onShareBot: (Bot) -> Void = { _ in }
    var onNewPrompt: (String) -> Void
    var onToast: (String) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var activeSheet: ChatSheet? = nil
    @State private var presentedBrowser: PresentedBrowserSession? = nil
    @State private var pendingBotMenuRoute: BotMenuRoute? = nil
    @State private var showTopPopover = false
    @State private var showAttachPopover = false
    @State private var showScrollToBottom = false
    @State private var isPinnedToBottom = true
    @State private var isUserScrolling = false
    @State private var isScrollDriven = false
    @State private var lastStreamScrollAt: Date = .distantPast
    @State private var scrollProxy: ScrollViewProxy? = nil
    @State private var inputFocused = false
    @State private var previewedFile: PreviewedFileItem? = nil
    @State private var springEngine = MessageSpringEngine()
    @State private var composerHeight: CGFloat = 56
    @State private var bottomSafeAreaInset: CGFloat = 0

    private var isComposerExpanded: Bool {
        (inputFocused || !viewModel.inputText.isEmpty || !viewModel.pendingAttachments.isEmpty)
            && viewModel.voiceCallPhase == .idle
    }

    enum ChatSheet: Identifiable {
        case botMenu
        case library
        case computer
        case slack
        case routines

        var id: String {
            switch self {
            case .botMenu: return "menu"
            case .library: return "library"
            case .computer: return "computer"
            case .slack: return "slack"
            case .routines: return "routines"
            }
        }
    }

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()

            // Measure container bottom safe area without reacting to keyboard height
            Color.clear
                .ignoresSafeArea(.keyboard)
                .allowsHitTesting(false)
                .background(
                    GeometryReader { geo in
                        Color.clear
                            .onAppear { bottomSafeAreaInset = geo.safeAreaInsets.bottom }
                            .onChange(of: geo.safeAreaInsets.bottom) { _, val in
                                bottomSafeAreaInset = val
                            }
                    }
                )

            // Full-bleed content scrolls behind top header blur AND beneath floating glass composer
            contentLayer
                .ignoresSafeArea(.container, edges: .bottom)
                .overlay(alignment: .top) {
                    topHeaderScrim
                        .ignoresSafeArea(edges: .top)
                }
                .safeAreaInset(edge: .top, spacing: 0) {
                    VStack(spacing: 10) {
                        floatingTopBar
                        if viewModel.voiceCallPhase != .idle {
                            VoiceCallPillBar(
                                botName: viewModel.activeBot?.name ?? "Shoal Bot",
                                isStarred: viewModel.activeBot?.isStarred ?? false,
                                phase: viewModel.voiceCallPhase,
                                isMuted: viewModel.voiceCallMuted,
                                micLevel: viewModel.voiceMicLevel,
                                isSpeaking: viewModel.isVoiceSpeaking,
                                liveTranscript: viewModel.voiceLiveTranscript,
                                errorText: viewModel.displayedVoiceError,
                                onSettings: {
                                    haptic()
                                    activeSheet = .computer
                                },
                                onInterrupt: {
                                    viewModel.interruptVoiceSpeech()
                                },
                                onToggleMute: {
                                    viewModel.toggleVoiceCallMute()
                                },
                                onEnd: {
                                    haptic(style: .medium)
                                    viewModel.endVoiceCall(appendHistory: true)
                                }
                            )
                            .padding(.horizontal, 18)
                            .transition(.move(edge: .top).combined(with: .opacity))
                        }
                    }
                    .padding(.top, 4)
                    .padding(.bottom, 6)
                }

            // Floating bottom layer rides above the keyboard while letting touches pass through Spacer
            VStack(spacing: 0) {
                Spacer(minLength: 0)

                if showScrollToBottom && !viewModel.messages.isEmpty {
                    HStack {
                        Spacer()
                        Button {
                            haptic()
                            isPinnedToBottom = true
                            showScrollToBottom = false
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.92)) {
                                scrollProxy?.scrollTo("bottom-anchor", anchor: .bottom)
                            }
                        } label: {
                            ShoalSymbol(name: "chevron.down", size: 15, weight: .light)
                                .frame(width: 38, height: 38)
                                .glassCircle(interactive: true)
                        }
                        .buttonStyle(PressableButtonStyle())
                        .accessibilityLabel("Scroll to bottom")
                        .padding(.trailing, 14)
                        .padding(.bottom, 10)
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.85)))
                }

                floatingComposerBar
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { newHeight in
                        if abs(composerHeight - newHeight) > 0.5 {
                            composerHeight = newHeight
                        }
                    }
                    .padding(.bottom, inputFocused ? 8 : 4)
            }

            // Custom floating glass popovers float above everything
            if showTopPopover || showAttachPopover {
                Color.black.opacity(0.01)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(.easeOut(duration: 0.16)) {
                            showTopPopover = false
                            showAttachPopover = false
                        }
                    }

                if showTopPopover {
                    VStack {
                        HStack {
                            Spacer()
                            TopOptionsPopover(
                                isBrowserLive: viewModel.isBrowserRunning,
                                onViewProfile: {
                                    dismissPopovers()
                                    activeSheet = .botMenu
                                },
                                onBrowser: {
                                    dismissPopovers()
                                    presentedBrowser = PresentedBrowserSession(mode: viewModel.isBrowserRunning ? .view : .control)
                                },
                                onRename: {
                                    dismissPopovers()
                                    if let bot = viewModel.activeBot {
                                        onRenameBot(bot)
                                    }
                                },
                                onFindInChat: {
                                    dismissPopovers()
                                    if let bot = viewModel.activeBot {
                                        onFindInChat(bot)
                                    }
                                },
                                onLibrary: {
                                    dismissPopovers()
                                    activeSheet = .library
                                },
                                onShare: {
                                    dismissPopovers()
                                    if let bot = viewModel.activeBot {
                                        onShareBot(bot)
                                    }
                                }
                            )
                        }
                        .padding(.top, 56)
                        .padding(.trailing, 14)
                        Spacer()
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .topTrailing)))
                }

                if showAttachPopover {
                    VStack {
                        Spacer()
                        HStack {
                            AttachOptionsPopover { attachment in
                                dismissPopovers()
                                viewModel.addAttachment(attachment)
                                onToast("Attached \(attachment.name)")
                            }
                            Spacer()
                        }
                        .padding(.bottom, composerHeight + 16)
                        .padding(.leading, 14)
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .bottomLeading)))
                }
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: viewModel.voiceCallPhase)
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: viewModel.isBrowserRunning)
        .animation(.easeOut(duration: 0.16), value: showTopPopover)
        .animation(.easeOut(duration: 0.16), value: showAttachPopover)
        .animation(.easeOut(duration: 0.18), value: showScrollToBottom)
        .sheet(item: $activeSheet, onDismiss: {
            handleDeferredRoute()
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
        .sheet(item: $previewedFile) { item in
            QuickLookPreviewSheet(url: item.url)
                .ignoresSafeArea()
        }
        .onChange(of: focusComposerTrigger) { _, _ in
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(220))
                inputFocused = true
            }
        }
        .onDisappear {
            viewModel.stopResponding()
            viewModel.endVoiceCall()
        }
    }

    private func dismissPopovers() {
        withAnimation(.easeOut(duration: 0.16)) {
            showTopPopover = false
            showAttachPopover = false
        }
    }

    // MARK: - Content Layer

    @ViewBuilder
    private var contentLayer: some View {
        if viewModel.isBootstrappingNewBot && viewModel.messages.isEmpty {
            NewBotWorkingState(
                botName: viewModel.activeBot?.name ?? "New Bot",
                mascot: viewModel.activeBot?.mascot ?? .blueBean
            )
            .padding(.top, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else if viewModel.messages.isEmpty {
            EmptyChatGreeting(
                store: store,
                prompts: DummyChatData.starterPrompts,
                bottomPadding: composerHeight + max(bottomSafeAreaInset, 16) + 24,
                onPromptTap: { viewModel.sendPrompt($0) }
            )
        } else {
            messagesList
        }
    }

    @ViewBuilder
    private var topHeaderScrim: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0.0),
                            .init(color: .black, location: 0.50),
                            .init(color: .black.opacity(0.68), location: 0.70),
                            .init(color: .black.opacity(0.18), location: 0.88),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.92), location: 0.0),
                    .init(color: .black.opacity(0.78), location: 0.44),
                    .init(color: .black.opacity(0.30), location: 0.74),
                    .init(color: .clear, location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(height: 122)
        .allowsHitTesting(false)
    }

    // MARK: - Floating Top Bar (t_6.png, t_23.png, t_45.png, t_48.png)

    private var floatingTopBar: some View {
        ZStack(alignment: .top) {
            // Center: Mascot + tucked dark glass name pill
            Button {
                haptic()
                dismissPopovers()
                activeSheet = .botMenu
            } label: {
                VStack(spacing: 0) {
                    BotMascotView(
                        mascot: viewModel.activeBot?.mascot ?? .whiteOrb,
                        size: 50
                    )

                    if viewModel.voiceCallPhase == .idle {
                        HStack(spacing: 5) {
                            Text(viewModel.activeBot?.name ?? "Shoal Bot")
                                .font(AppTheme.font(14.5, weight: .semibold))
                                .foregroundStyle(AppTheme.textPrimary)
                                .lineLimit(1)
                            if viewModel.activeBot?.isStarred == true {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(AppTheme.textMuted)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .glassCapsule(interactive: true, tint: Color.black.opacity(0.34))
                        .offset(y: -7)
                    }
                }
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel("Bot profile")

            // Left & Right controls
            HStack(alignment: .top) {
                HStack(spacing: 8) {
                    Button {
                        haptic()
                        dismissPopovers()
                        inputFocused = false
                        onOpenDrawer()
                    } label: {
                        TwoLineMenuIcon()
                            .frame(width: 44, height: 44)
                            .glassCircle(interactive: true)
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityLabel("Open menu")

                    if viewModel.isBrowserRunning && viewModel.voiceCallPhase == .idle {
                        Button {
                            haptic()
                            dismissPopovers()
                            inputFocused = false
                            presentedBrowser = PresentedBrowserSession(
                                mode: viewModel.browserStatus?.controller == "person" ? .control : .view
                            )
                        } label: {
                            ShoalSymbol(name: "globe", size: 17, weight: .light)
                                .frame(width: 44, height: 44)
                                .overlay(alignment: .topTrailing) {
                                    Circle()
                                        .fill(AppTheme.iosGreen)
                                        .frame(width: 7.5, height: 7.5)
                                        .overlay(
                                            Circle()
                                                .stroke(Color.black, lineWidth: 1.5)
                                        )
                                        .offset(x: -9, y: 9)
                                }
                                .glassCircle(interactive: true)
                        }
                        .buttonStyle(PressableButtonStyle())
                        .accessibilityLabel("Live browser, \(viewModel.displayedBrowserTabCount) tabs")
                        .transition(.scale(scale: 0.75).combined(with: .opacity))
                    }
                }

                Spacer()

                if viewModel.voiceCallPhase == .idle {
                    HStack(spacing: 0) {
                        Button {
                            haptic()
                            showAttachPopover = false
                            withAnimation(.easeOut(duration: 0.16)) {
                                showTopPopover.toggle()
                            }
                        } label: {
                            ShoalSymbol(name: "ellipsis", size: 16, weight: .light)
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Bot options")

                        Button {
                            dismissPopovers()
                            viewModel.startVoiceCall()
                        } label: {
                            ShoalSymbol(name: "phone", size: 17, weight: .light)
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Start voice call")
                    }
                    .padding(.horizontal, 4)
                    .glassCapsule(interactive: true)
                } else {
                    Button {
                        haptic()
                        showAttachPopover = false
                        withAnimation(.easeOut(duration: 0.16)) {
                            showTopPopover.toggle()
                        }
                    } label: {
                        ShoalSymbol(name: "ellipsis", size: 16, weight: .light)
                            .frame(width: 44, height: 44)
                            .glassCircle(interactive: true)
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityLabel("Bot options")
                }
            }
            .padding(.horizontal, 14)
        }
    }

    // MARK: - Messages List

    private var messagesList: some View {
        GeometryReader { scrollGeo in
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        let latestAssistantId = viewModel.messages.last(where: { $0.role == .assistant })?.id
                        ForEach(Array(viewModel.messages.enumerated()), id: \.element.id) { index, message in
                            let showTime = shouldShowTimestamp(at: index)
                            let groupedPrev = isGroupedWithPrevious(at: index, showTime: showTime)
                            let groupedNext = isGroupedWithNext(at: index)
                            let isLatestAssistant = message.id == latestAssistantId
                            let isWaitingBrowserApproval = message.approval?.state == "waiting"
                                && (message.approval?.tool?.lowercased().contains("browser") == true)
                            let showTakeControl = viewModel.isBackendConnected
                                && (viewModel.isBrowserRunning || isWaitingBrowserApproval)
                                && BrowserControlPromptDetector.needsHumanBrowserControl(
                                    message: message,
                                    isLatestAssistant: isLatestAssistant,
                                    isBrowserRunning: viewModel.isBrowserRunning
                                )

                            VStack(alignment: .leading, spacing: 10) {
                                if showTime {
                                    Text(DummyChatData.messageTimeLabel(for: message.createdAt))
                                        .font(AppTheme.font(12.5))
                                        .foregroundStyle(AppTheme.textMuted)
                                        .frame(maxWidth: .infinity, alignment: .center)
                                        .padding(.vertical, 4)
                                }

                                MessageRowView(
                                    message: message,
                                    bot: viewModel.activeBot,
                                    isHighlighted: viewModel.highlightedMessageId == message.id,
                                    groupedWithPrevious: groupedPrev,
                                    groupedWithNext: groupedNext,
                                    onVoiceCallTap: { viewModel.startVoiceCall() },
                                    onRegenerate: { viewModel.regenerateLastReply() },
                                    onDelete: { viewModel.deleteMessage(message) },
                                    onAnswerQuestion: { answer in
                                        viewModel.answerQuestion(message: message, answer: answer)
                                    },
                                    onDecideApproval: { approve in
                                        viewModel.decideApproval(message: message, approve: approve)
                                    },
                                    previewStore: viewModel.filePreviewStore,
                                    onLoadFile: { file in
                                        guard let agentId = viewModel.activeBot?.agentId else {
                                            throw APIError.invalidURL
                                        }
                                        return try await viewModel.downloadPreviewFile(for: file, agentId: agentId)
                                    },
                                    onOpenPreview: { url in
                                        previewedFile = PreviewedFileItem(url: url)
                                    },
                                    showBrowserTakeControl: showTakeControl,
                                    onTakeControlBrowser: {
                                        presentedBrowser = PresentedBrowserSession(mode: .control)
                                    }
                                )
                            }
                            .padding(.top, index == 0 ? 0 : (groupedPrev ? 5 : 12))
                            .modifier(SpringScrollRowModifier(id: message.id, engine: springEngine))
                            .id(message.id)
                            .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
                        }

                        // Breathing gap so last message sits cleanly above the floating glass composer
                        Color.clear
                            .frame(
                                height: max(
                                    composerHeight + (inputFocused ? 20 : max(bottomSafeAreaInset, 16) + 22),
                                    86
                                )
                            )

                        // Zero-height bottom anchor for scrollTo & iOS 17 fallback tracking
                        Color.clear
                            .frame(height: 1)
                            .id("bottom-anchor")
                            .background {
                                if #unavailable(iOS 18.0) {
                                    GeometryReader { anchorGeo in
                                        Color.clear.preference(
                                            key: BottomAnchorMaxYKey.self,
                                            value: anchorGeo.frame(in: .named("chatScroll")).maxY
                                        )
                                    }
                                }
                            }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 12)
                    .padding(.bottom, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .animation(.spring(response: 0.32, dampingFraction: 0.88), value: viewModel.messages.count)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if inputFocused {
                            inputFocused = false
                        }
                    }
                }
                .id(viewModel.activeBotId)
                .defaultScrollAnchor(.bottom)
                .scrollBounceBehavior(.always)
                .scrollDismissesKeyboard(.interactively)
                .modifier(ChatScrollEdgeEffectModifier())
                .coordinateSpace(name: "chatScroll")
                .modifier(
                    ChatScrollObserverModifier(
                        viewportHeight: scrollGeo.size.height,
                        isPinnedToBottom: $isPinnedToBottom,
                        showScrollToBottom: $showScrollToBottom,
                        isUserScrolling: $isUserScrolling,
                        isScrollDriven: $isScrollDriven,
                        springEngine: springEngine,
                        reduceMotion: reduceMotion
                    )
                )
                .onAppear {
                    scrollProxy = proxy
                    showScrollToBottom = false
                    isPinnedToBottom = true
                    isUserScrolling = false
                    isScrollDriven = false
                }
                .onChange(of: viewModel.activeBotId) { _, _ in
                    scrollProxy = proxy
                    showScrollToBottom = false
                    isPinnedToBottom = true
                    isUserScrolling = false
                    isScrollDriven = false
                    springEngine.reset()
                }
                .onChange(of: viewModel.messages.last?.text) { _, _ in
                    guard isPinnedToBottom && !isUserScrolling else { return }
                    let now = Date()
                    guard now.timeIntervalSince(lastStreamScrollAt) >= 0.055 else { return }
                    lastStreamScrollAt = now
                    withAnimation(.easeOut(duration: 0.14)) {
                        proxy.scrollTo("bottom-anchor", anchor: .bottom)
                    }
                }
                .onChange(of: viewModel.isResponding) { _, responding in
                    guard !responding && isPinnedToBottom && !isUserScrolling else { return }
                    withAnimation(.easeOut(duration: 0.18)) {
                        proxy.scrollTo("bottom-anchor", anchor: .bottom)
                    }
                }
                .onChange(of: viewModel.messages.count) { oldCount, newCount in
                    guard newCount > oldCount, let last = viewModel.messages.last else { return }
                    if last.role == .user {
                        isPinnedToBottom = true
                        showScrollToBottom = false
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.92)) {
                            proxy.scrollTo("bottom-anchor", anchor: .bottom)
                        }
                    } else if isPinnedToBottom && !isUserScrolling {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.92)) {
                            proxy.scrollTo("bottom-anchor", anchor: .bottom)
                        }
                    }
                }
                .onChange(of: inputFocused) { _, focused in
                    guard focused && isPinnedToBottom else { return }
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(160))
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.92)) {
                            proxy.scrollTo("bottom-anchor", anchor: .bottom)
                        }
                    }
                }
                .onChange(of: viewModel.highlightedMessageId) { _, newId in
                    guard let newId else { return }
                    withAnimation(.easeInOut(duration: 0.25)) {
                        proxy.scrollTo(newId, anchor: .center)
                    }
                }
            }
        }
    }

    private func shouldShowTimestamp(at index: Int) -> Bool {
        let message = viewModel.messages[index]
        if message.kind != .text { return false }
        if index == 0 {
            return viewModel.messages.count <= 2
        }
        let previous = viewModel.messages[index - 1]
        if previous.kind != .text && message.role == .user { return true }
        return message.createdAt.timeIntervalSince(previous.createdAt) > 300
    }

    private func isVoiceCall(_ message: ChatMessage) -> Bool {
        if case .voiceCall = message.kind { return true }
        return false
    }

    private func isGroupedWithPrevious(at index: Int, showTime: Bool) -> Bool {
        guard index > 0, !showTime else { return false }
        let current = viewModel.messages[index]
        let previous = viewModel.messages[index - 1]
        guard !isVoiceCall(current), !isVoiceCall(previous) else { return false }
        return current.role == previous.role
    }

    private func isGroupedWithNext(at index: Int) -> Bool {
        guard index + 1 < viewModel.messages.count else { return false }
        let nextShowTime = shouldShowTimestamp(at: index + 1)
        guard !nextShowTime else { return false }
        let current = viewModel.messages[index]
        let next = viewModel.messages[index + 1]
        guard !isVoiceCall(current), !isVoiceCall(next) else { return false }
        return current.role == next.role
    }

    // MARK: - Floating Composer Bar (t_6.png, t_45.png, t_48.png)

    private var floatingComposerBar: some View {
        VStack(spacing: 8) {
            if !viewModel.pendingAttachments.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(viewModel.pendingAttachments) { attachment in
                            HStack(spacing: 6) {
                                Image(systemName: attachment.icon)
                                    .font(.system(size: 11, weight: .medium))
                                Text(attachment.name)
                                    .font(AppTheme.font(13, weight: .medium))
                                Button {
                                    viewModel.removeAttachment(attachment)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(AppTheme.textSecondary)
                                }
                            }
                            .foregroundStyle(AppTheme.textPrimary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .glassCapsule(fill: AppTheme.surfaceHighlight.opacity(0.95))
                        }
                    }
                    .padding(.horizontal, 14)
                }
            }

            ComposerContainerLayout(isExpanded: isComposerExpanded) {
                Button {
                    haptic()
                    showTopPopover = false
                    withAnimation(.easeOut(duration: 0.16)) {
                        showAttachPopover.toggle()
                    }
                } label: {
                    ShoalSymbol(name: "plus", size: 18, weight: .light)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel("Attach")

                ComposerTextView(
                    text: $viewModel.inputText,
                    isFocused: $inputFocused,
                    placeholder: viewModel.isDictating ? "Listening…" : "Message \(viewModel.activeBot?.name ?? "Shoal Bot")",
                    placeholderColor: viewModel.isDictating ? AppTheme.accent : AppTheme.textMuted,
                    isDisabled: viewModel.voiceCallPhase != .idle,
                    canSend: viewModel.canSend,
                    onSubmit: {
                        haptic()
                        viewModel.sendMessage()
                    }
                )

                HStack(spacing: 8) {
                    if viewModel.voiceCallPhase != .idle {
                        VoiceEqualizerIcon(color: Color.white.opacity(0.28), barWidth: 2, spacing: 2, heights: [5, 10, 14, 9, 5])
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(Color.white.opacity(0.08)))
                    } else {
                        Button {
                            viewModel.toggleDictation()
                        } label: {
                            ShoalSymbol(
                                name: viewModel.isDictating ? "mic.fill" : "mic",
                                size: 16,
                                weight: .light,
                                tint: viewModel.isDictating ? .white : AppTheme.textSecondary
                            )
                            .frame(width: 36, height: 36)
                            .background(
                                Circle()
                                    .fill(viewModel.isDictating ? AppTheme.hangupRed : Color.white.opacity(0.08))
                            )
                        }
                        .buttonStyle(PressableButtonStyle())
                        .accessibilityLabel(viewModel.isDictating ? "Stop dictation" : "Dictate message")

                        composerPrimaryButton
                    }
                }
            }
            .padding(.horizontal, isComposerExpanded ? 10 : 7)
            .padding(.vertical, isComposerExpanded ? 10 : 7)
            .frame(minHeight: 52)
            .glassCard(
                cornerRadius: isComposerExpanded ? 24 : 27,
                fill: Color(white: 0.12).opacity(0.50),
                tint: Color.black.opacity(0.24)
            )
            .padding(.horizontal, 12)
        }
        .animation(.spring(response: 0.30, dampingFraction: 0.86), value: isComposerExpanded)
        .animation(.spring(response: 0.24, dampingFraction: 0.88), value: viewModel.pendingAttachments.count)
    }

    private var composerPrimaryState: String {
        if viewModel.isResponding { return "stop" }
        if viewModel.canSend { return "send" }
        return "voice"
    }

    private var composerPrimaryButton: some View {
        ZStack {
            if viewModel.isResponding {
                Button {
                    haptic()
                    viewModel.stopResponding()
                } label: {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Color.white))
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel("Stop generating")
                .transition(.scale(scale: 0.72).combined(with: .opacity))
            } else if viewModel.canSend {
                Button {
                    haptic()
                    viewModel.sendMessage()
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Color.white))
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel("Send message")
                .transition(.scale(scale: 0.72).combined(with: .opacity))
            } else {
                Button {
                    dismissPopovers()
                    viewModel.startVoiceCall()
                } label: {
                    VoiceEqualizerIcon(color: .black)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Color.white))
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel("Start voice mode")
                .transition(.scale(scale: 0.72).combined(with: .opacity))
            }
        }
        .frame(width: 38, height: 38)
        .animation(.spring(response: 0.24, dampingFraction: 0.82), value: composerPrimaryState)
    }

    // MARK: - Sheets

    @ViewBuilder
    private func sheetContent(for sheet: ChatSheet) -> some View {
        switch sheet {
        case .botMenu:
            BotMenuView(
                bot: viewModel.activeBot,
                store: store,
                canDelete: viewModel.bots.count > 1,
                isBrowserRunning: viewModel.isBrowserRunning,
                onEdit: {
                    if let bot = viewModel.activeBot {
                        onEditBot(bot)
                    } else {
                        onOpenCreateBot()
                    }
                },
                onRename: {
                    if let bot = viewModel.activeBot {
                        onRenameBot(bot)
                    }
                },
                onShare: {
                    if let bot = viewModel.activeBot {
                        onShareBot(bot)
                    }
                },
                onDelete: {
                    if let bot = viewModel.activeBot, viewModel.bots.count > 1 {
                        viewModel.deleteBot(bot)
                    }
                },
                onRoute: { route in
                    pendingBotMenuRoute = route
                }
            )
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
        }
    }

    private func handleDeferredRoute() {
        guard let route = pendingBotMenuRoute else { return }
        pendingBotMenuRoute = nil
        switch route {
        case .library: activeSheet = .library
        case .computer: activeSheet = .computer
        case .browser: presentedBrowser = PresentedBrowserSession(mode: viewModel.isBrowserRunning ? .view : .control)
        case .slack: activeSheet = .slack
        case .routines: activeSheet = .routines
        }
    }
}

// MARK: - Top-Right Floating Popover (t_10.png)

private struct TopOptionsPopover: View {
    var isBrowserLive: Bool = false
    var onViewProfile: () -> Void
    var onBrowser: () -> Void
    var onRename: () -> Void
    var onFindInChat: () -> Void
    var onLibrary: () -> Void
    var onShare: () -> Void

    var body: some View {
        VStack(spacing: 2) {
            popoverRow(icon: "person.crop.circle", title: "View Profile", action: onViewProfile)
            if isBrowserLive {
                popoverRow(
                    icon: "globe",
                    title: "Browser",
                    badge: "Live",
                    action: onBrowser
                )
            }
            popoverRow(icon: "pencil.line", title: "Rename", action: onRename)
            popoverRow(icon: "magnifyingglass", title: "Find in Chat", action: onFindInChat)
            popoverRow(icon: "square.stack.3d.up", title: "Library", action: onLibrary)
            popoverRow(icon: "square.and.arrow.up", title: "Share as Template", action: onShare)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        .frame(width: 236)
        .glassCard(cornerRadius: 24, fill: AppTheme.glassPopoverFill, tint: Color.black.opacity(0.45))
        .shadow(color: .black.opacity(0.55), radius: 24, y: 10)
    }

    private func popoverRow(
        icon: String,
        title: String,
        badge: String? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            haptic()
            action()
        } label: {
            HStack(spacing: 12) {
                ShoalSymbol(name: icon, size: 17, weight: .light)
                    .frame(width: 24)
                Text(title)
                    .font(AppTheme.font(16, weight: .regular))
                    .foregroundStyle(AppTheme.textPrimary)
                Spacer()
                if let badge {
                    Text(badge)
                        .font(AppTheme.font(11.5, weight: .semibold))
                        .foregroundStyle(AppTheme.iosGreen)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(AppTheme.iosGreen.opacity(0.16)))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
    }
}

// MARK: - Compact Live Browser Pill (only shown when browser is running)

// MARK: - Bottom-Left Floating Attach Popover (f_030.png)

private struct AttachOptionsPopover: View {
    var onPick: (Attachment) -> Void

    private let options: [(title: String, icon: String, attachment: Attachment)] = [
        ("Camera", "camera", Attachment(name: "camera.jpg", icon: "camera")),
        ("Photo or Video", "photo.stack", Attachment(name: "photo.jpg", icon: "photo")),
        ("Files", "doc.text", Attachment(name: "document.pdf", icon: "doc"))
    ]

    var body: some View {
        VStack(spacing: 4) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                Button {
                    haptic()
                    onPick(option.attachment)
                } label: {
                    HStack(spacing: 12) {
                        ShoalSymbol(name: option.icon, size: 16, weight: .light, tint: Color.white.opacity(0.92))
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(AppTheme.surfaceHighlight))
                        Text(option.title)
                            .font(AppTheme.font(16, weight: .medium))
                            .foregroundStyle(AppTheme.textPrimary)
                        Spacer()
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableButtonStyle())
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        .frame(width: 226)
        .glassCard(cornerRadius: 24, fill: AppTheme.glassPopoverFill, tint: Color.black.opacity(0.45))
        .shadow(color: .black.opacity(0.55), radius: 24, y: 10)
    }
}

// MARK: - New Bot Working State (t_37.png)

private struct NewBotWorkingState: View {
    let botName: String
    let mascot: BotMascotStyle
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 10) {
            BotMascotView(mascot: mascot, size: 28)
                .scaleEffect(pulse ? 1.08 : 0.94)
                .animation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true), value: pulse)

            Text("\(botName) is working")
                .font(AppTheme.font(15, weight: .medium))
                .foregroundStyle(AppTheme.textMuted)
        }
        .padding(.horizontal, 16)
        .onAppear { pulse = true }
    }
}

// MARK: - Empty Greeting

private struct EmptyChatGreeting: View {
    let store: AppStore
    let prompts: [StarterPrompt]
    var bottomPadding: CGFloat = 92
    let onPromptTap: (String) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Hey \(store.user.name)! What would you like to use me for first?")
                        .font(AppTheme.font(16))
                        .foregroundStyle(AppTheme.textPrimary)
                        .lineSpacing(3.5)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .background(
                            chatBubbleShape(isUser: false)
                                .fill(AppTheme.assistantBubble)
                        )
                    Spacer(minLength: 38)
                }

                VStack(spacing: 8) {
                    ForEach(prompts) { item in
                        Button {
                            haptic()
                            onPromptTap(item.prompt)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: item.icon)
                                    .font(.system(size: 13))
                                    .foregroundStyle(AppTheme.textSecondary)
                                    .frame(width: 18)
                                Text(item.prompt)
                                    .font(AppTheme.font(14.5))
                                    .foregroundStyle(AppTheme.textPrimary)
                                    .multilineTextAlignment(.leading)
                                Spacer()
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 11)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(AppTheme.cardSurface)
                            )
                        }
                        .buttonStyle(PressableButtonStyle())
                    }
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 14)
            .padding(.top, 16)
            .padding(.bottom, bottomPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Voice Call Floating Pill Bar (t_23.png, t_48.png)

private struct VoiceCallPillBar: View {
    let botName: String
    let isStarred: Bool
    let phase: VoiceCallPhase
    let isMuted: Bool
    var micLevel: Double = 0
    var isSpeaking: Bool = false
    var liveTranscript: String = ""
    var errorText: String? = nil
    let onSettings: () -> Void
    var onInterrupt: () -> Void = {}
    let onToggleMute: () -> Void
    let onEnd: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(botName)
                        .font(AppTheme.font(16, weight: .semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                        .lineLimit(1)
                    if isStarred {
                        Image(systemName: "star.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(AppTheme.textMuted)
                    }
                }

                if let errorText, !errorText.isEmpty {
                    Text(errorText)
                        .font(AppTheme.font(12.5))
                        .foregroundStyle(AppTheme.hangupRed)
                        .lineLimit(1)
                } else {
                    switch phase {
                    case .connecting:
                        Text("Connecting voice…")
                            .font(AppTheme.font(13.5))
                            .foregroundStyle(AppTheme.textSecondary)
                    case .startTalking:
                        Text("Start talking")
                            .font(AppTheme.font(13.5))
                            .foregroundStyle(AppTheme.textSecondary)
                    case .active:
                        if isSpeaking {
                            Button(action: onInterrupt) {
                                WaveformView(
                                    isMuted: false,
                                    level: 0.85,
                                    isSpeaking: true
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Bot speaking")
                        } else if !liveTranscript.isEmpty {
                            Text(liveTranscript)
                                .font(AppTheme.font(12.5))
                                .foregroundStyle(AppTheme.textSecondary)
                                .lineLimit(1)
                        } else {
                            WaveformView(
                                isMuted: isMuted,
                                level: micLevel,
                                isSpeaking: false
                            )
                        }
                    case .idle:
                        EmptyView()
                    }
                }
            }

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                Button(action: onSettings) {
                    ShoalSymbol(name: "gearshape", size: 17, weight: .light)
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(AppTheme.glassControlFill))
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel("Voice settings")

                Button(action: onToggleMute) {
                    ShoalSymbol(
                        name: isMuted ? "mic.slash.fill" : "mic",
                        size: 17,
                        weight: .light,
                        tint: isMuted ? .black : Color.white.opacity(0.92)
                    )
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(isMuted ? Color.white : AppTheme.glassControlFill))
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel(isMuted ? "Unmute microphone" : "Mute microphone")

                Button(action: onEnd) {
                    Image(systemName: "phone.down.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(AppTheme.hangupRed))
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel("End voice call")
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, 10)
        .frame(height: 68)
        .glassCapsule(fill: AppTheme.glassFillSolid.opacity(0.94))
        .shadow(color: .black.opacity(0.5), radius: 18, y: 8)
    }
}

private struct WaveformView: View {
    var isMuted: Bool = false
    var level: Double = 0
    var isSpeaking: Bool = false
    @State private var animate = false

    private let baseHeights: [CGFloat] = [4, 7, 11, 6, 13, 8, 5, 10, 14, 7, 4, 9, 12, 6, 5, 8, 10, 5]

    var body: some View {
        let energy = min(1.0, max(0.25, level > 0.02 ? level : 0.35))
        HStack(spacing: 2.5) {
            ForEach(Array(baseHeights.enumerated()), id: \.offset) { index, peak in
                Capsule()
                    .fill(
                        isMuted
                            ? AppTheme.textMuted.opacity(0.40)
                            : (isSpeaking ? AppTheme.iosGreen.opacity(0.9) : Color.white.opacity(0.88))
                    )
                    .frame(
                        width: 2,
                        height: isMuted
                            ? 3
                            : (animate ? max(3.5, peak * energy) : max(3, peak * 0.35))
                    )
                    .animation(
                        isMuted
                            ? .easeOut(duration: 0.2)
                            : .easeInOut(duration: isSpeaking ? 0.34 : 0.48)
                                .repeatForever(autoreverses: true)
                                .delay(Double(index) * 0.035),
                        value: animate
                    )
            }
        }
        .frame(height: 16)
        .onAppear { animate = true }
    }
}

private struct ComposerContainerLayout: Layout {
    var isExpanded: Bool

    private let horizontalSpacing: CGFloat = 8
    private let expandedRowSpacing: CGFloat = 10
    private let expandedTextInset: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 3 else {
            return .zero
        }
        let width = max(proposal.width ?? 320, 120)
        let plusSize = subviews[0].sizeThatFits(.unspecified)
        let trailingSize = subviews[2].sizeThatFits(.unspecified)

        if isExpanded {
            let textWidth = max(40, width - expandedTextInset * 2)
            let textSize = subviews[1].sizeThatFits(ProposedViewSize(width: textWidth, height: nil))
            let textHeight = max(38, textSize.height)
            let controlsHeight = max(38, max(plusSize.height, trailingSize.height))
            return CGSize(width: width, height: 2 + textHeight + expandedRowSpacing + controlsHeight)
        } else {
            let textWidth = max(40, width - plusSize.width - trailingSize.width - horizontalSpacing * 2)
            let textSize = subviews[1].sizeThatFits(ProposedViewSize(width: textWidth, height: nil))
            let height = max(38, max(plusSize.height, max(trailingSize.height, textSize.height)))
            return CGSize(width: width, height: height)
        }
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let plusSize = subviews[0].sizeThatFits(.unspecified)
        let trailingSize = subviews[2].sizeThatFits(.unspecified)

        if isExpanded {
            let textWidth = max(40, bounds.width - expandedTextInset * 2)
            let textSize = subviews[1].sizeThatFits(ProposedViewSize(width: textWidth, height: nil))
            let textHeight = max(38, textSize.height)
            let controlsHeight = max(38, max(plusSize.height, trailingSize.height))
            let controlsMidY = bounds.minY + 2 + textHeight + expandedRowSpacing + controlsHeight / 2

            subviews[1].place(
                at: CGPoint(x: bounds.minX + expandedTextInset, y: bounds.minY + 2),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: textWidth, height: textHeight)
            )
            subviews[0].place(
                at: CGPoint(x: bounds.minX, y: controlsMidY),
                anchor: .leading,
                proposal: ProposedViewSize(plusSize)
            )
            subviews[2].place(
                at: CGPoint(x: bounds.maxX, y: controlsMidY),
                anchor: .trailing,
                proposal: ProposedViewSize(trailingSize)
            )
        } else {
            let textWidth = max(40, bounds.width - plusSize.width - trailingSize.width - horizontalSpacing * 2)
            let textSize = subviews[1].sizeThatFits(ProposedViewSize(width: textWidth, height: nil))

            subviews[0].place(
                at: CGPoint(x: bounds.minX, y: bounds.midY),
                anchor: .leading,
                proposal: ProposedViewSize(plusSize)
            )
            subviews[1].place(
                at: CGPoint(x: bounds.minX + plusSize.width + horizontalSpacing, y: bounds.midY),
                anchor: .leading,
                proposal: ProposedViewSize(width: textWidth, height: textSize.height)
            )
            subviews[2].place(
                at: CGPoint(x: bounds.maxX, y: bounds.midY),
                anchor: .trailing,
                proposal: ProposedViewSize(trailingSize)
            )
        }
    }
}

private struct ChatScrollEdgeEffectModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .scrollEdgeEffectStyle(.soft, for: .top)
                .scrollEdgeEffectHidden(true, for: .bottom)
        } else {
            content
        }
    }
}

private struct ChatScrollMetrics: Equatable {
    let hiddenBelow: CGFloat
    let contentOffsetY: CGFloat
}

private struct ChatScrollObserverModifier: ViewModifier {
    let viewportHeight: CGFloat
    @Binding var isPinnedToBottom: Bool
    @Binding var showScrollToBottom: Bool
    @Binding var isUserScrolling: Bool
    @Binding var isScrollDriven: Bool
    let springEngine: MessageSpringEngine
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content
                .onScrollPhaseChange { _, newPhase in
                    let interacting = newPhase == .interacting || newPhase == .tracking
                    if isUserScrolling != interacting {
                        isUserScrolling = interacting
                    }
                    let driven = newPhase == .interacting || newPhase == .tracking || newPhase == .decelerating
                    if isScrollDriven != driven {
                        isScrollDriven = driven
                    }
                }
                .onScrollGeometryChange(for: ChatScrollMetrics.self) { geo in
                    ChatScrollMetrics(
                        hiddenBelow: max(0, geo.contentSize.height - geo.visibleRect.maxY),
                        contentOffsetY: geo.contentOffset.y
                    )
                } action: { _, metrics in
                    let pinned = metrics.hiddenBelow <= 40
                    if pinned != isPinnedToBottom && (isUserScrolling || pinned) {
                        isPinnedToBottom = pinned
                    }
                    let shouldShow = metrics.hiddenBelow > 40
                    if shouldShow != showScrollToBottom {
                        withAnimation(.easeOut(duration: 0.18)) {
                            showScrollToBottom = shouldShow
                        }
                    }
                    springEngine.applyScrollOffset(
                        metrics.contentOffsetY,
                        viewportHeight: viewportHeight,
                        isUserDriven: isScrollDriven,
                        reduceMotion: reduceMotion
                    )
                }
        } else {
            content
                .onPreferenceChange(BottomAnchorMaxYKey.self) { maxY in
                    let distanceFromBottom = maxY - viewportHeight
                    let pinned = distanceFromBottom <= 80
                    if pinned != isPinnedToBottom {
                        isPinnedToBottom = pinned
                    }
                    let shouldShow = distanceFromBottom > 80
                    if shouldShow != showScrollToBottom {
                        withAnimation(.easeOut(duration: 0.18)) {
                            showScrollToBottom = shouldShow
                        }
                    }
                }
        }
    }
}

private struct BottomAnchorMaxYKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
