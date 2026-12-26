import SwiftUI
import UIKit

// MARK: - Contextual "Take Control" Detector

enum BrowserControlPromptDetector {
    private static let directTakeoverPhrases: [String] = [
        "take control",
        "take over",
        "open the browser",
        "live view",
        "log in manually",
        "sign in manually",
        "manual login",
        "complete the login",
        "solve the captcha",
        "complete verification",
        "verify in the browser"
    ]

    private static let authChallengePhrases: [String] = [
        "captcha",
        "verify you are human",
        "cloudflare",
        "two-factor",
        "2fa",
        "one-time code",
        "otp",
        "passkey",
        "sign in",
        "log in",
        "login page",
        "login required",
        "authentication required",
        "session expired",
        "bot check",
        "human verification",
        "blocked"
    ]

    private static let browserContextWords: [String] = [
        "browser",
        "page",
        "website",
        "site",
        "tab",
        "url",
        "profile",
        "screen",
        "portal"
    ]

    static func needsHumanBrowserControl(
        message: ChatMessage,
        isLatestAssistant: Bool,
        isBrowserRunning: Bool
    ) -> Bool {
        guard message.role == .assistant, !message.isStreaming else {
            return false
        }

        if let approval = message.approval,
           approval.state == "waiting",
           let tool = approval.tool?.lowercased(),
           tool.contains("browser") {
            return true
        }

        guard isLatestAssistant else { return false }
        let lower = message.text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty else { return false }

        if directTakeoverPhrases.contains(where: { lower.contains($0) }) {
            return true
        }

        let hasChallenge = authChallengePhrases.contains(where: { lower.contains($0) })
        if hasChallenge {
            return isBrowserRunning || browserContextWords.contains(where: { lower.contains($0) })
        }

        return false
    }
}

// MARK: - Presentation Wrapper

struct PresentedBrowserSession: Identifiable, Equatable {
    let id = UUID()
    let mode: BrowserControlMode
}

// MARK: - In-App Native Mobile Browser & App-Controlled Chrome

struct BrowserLiveSheetView: View {
    let viewModel: ChatViewModel
    let botName: String
    let initialMode: BrowserControlMode

    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale

    @State private var mode: BrowserControlMode
    @State private var liveView: RemoteBrowserLiveView?
    @State private var streamClient = NativeBrowserStreamClient()
    @State private var viewportSize: CGSize = CGSize(width: 390, height: 700)
    @State private var hasMeasuredViewport = false
    @State private var isConnecting = false
    @State private var isHandingBack = false
    @State private var isSessionClosed = false
    @State private var isEditingURL = false
    @State private var isKeyboardPresented = false
    @State private var urlDraft = ""
    @State private var showTabSwitcher = false
    @State private var errorMessage: String?
    @State private var toastText: String?
    @State private var toastTask: Task<Void, Never>?
    @FocusState private var isURLFieldFocused: Bool

    init(
        viewModel: ChatViewModel,
        botName: String,
        initialMode: BrowserControlMode
    ) {
        self.viewModel = viewModel
        self.botName = botName
        self.initialMode = initialMode
        _mode = State(initialValue: initialMode)
    }

    private var displayedTabs: [RemoteBrowserTab] {
        streamClient.hasReceivedLiveTabs ? streamClient.liveTabs : viewModel.browserTabs
    }

    private var activeTab: RemoteBrowserTab? {
        displayedTabs.first(where: { $0.isActive }) ?? displayedTabs.first
    }

    private var tabCount: Int {
        streamClient.hasReceivedLiveTabs ? streamClient.liveTabs.count : viewModel.displayedBrowserTabCount
    }

    private var currentMobileViewport: BrowserViewport {
        let clampedWidth = Int(min(max(viewportSize.width, 360), 450))
        let clampedHeight = Int(min(max(viewportSize.height, 520), 920))
        let clampedScale = min(max(Double(displayScale), 1.0), 2.0)
        return BrowserViewport(
            width: clampedWidth,
            height: clampedHeight,
            mobile: true,
            touch: true,
            scale: clampedScale
        )
    }

    private var overlayErrorMessage: String? {
        if let errorMessage { return errorMessage }
        switch streamClient.connectionState {
        case .expired:
            return "This live view session expired."
        case .failed(let msg):
            return msg
        default:
            return nil
        }
    }

    private var statusSpinnerLabel: String? {
        if isConnecting { return "Connecting live browser…" }
        if streamClient.currentImage != nil { return nil }
        switch streamClient.connectionState {
        case .connecting, .waitingForFrame, .reconnecting:
            return streamClient.connectionState.statusLabel
        default:
            return nil
        }
    }

    private var liveStatusColor: Color {
        switch streamClient.connectionState {
        case .reconnecting, .connecting, .waitingForFrame:
            return AppTheme.amberMascot
        case .expired, .failed:
            return AppTheme.error
        default:
            return streamClient.inControl ? AppTheme.iosGreen : Color.white.opacity(0.65)
        }
    }

    private var liveStatusTitle: String {
        switch streamClient.connectionState {
        case .reconnecting:
            return "Reconnecting…"
        case .connecting, .waitingForFrame:
            return "Connecting…"
        case .expired:
            return "Expired"
        case .failed:
            return "Disconnected"
        default:
            if mode == .control {
                return streamClient.inControl ? "In Control" : "Taking Control…"
            }
            return "Watching"
        }
    }

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()

            VStack(spacing: 0) {
                topChrome
                    .padding(.horizontal, 14)
                    .padding(.top, 8)
                    .padding(.bottom, 10)

                viewportArea
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onGeometryChange(for: CGSize.self) { proxy in
                        proxy.size
                    } action: { newSize in
                        if newSize.width > 100 && newSize.height > 100 {
                            viewportSize = newSize
                            if !hasMeasuredViewport {
                                hasMeasuredViewport = true
                            }
                        }
                    }

                if !isSessionClosed {
                    bottomBrowserBar
                        .padding(.horizontal, 12)
                        .padding(.top, 10)
                        .padding(.bottom, 8)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.88), value: mode)
        .animation(.spring(response: 0.24, dampingFraction: 0.9), value: isSessionClosed)
        .animation(.spring(response: 0.24, dampingFraction: 0.9), value: isEditingURL)
        .animation(.spring(response: 0.22, dampingFraction: 0.9), value: isKeyboardPresented)
        .animation(.easeOut(duration: 0.2), value: toastText)
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(true)
        .sheet(isPresented: $showTabSwitcher) {
            BrowserTabSwitcherSheet(
                viewModel: viewModel,
                streamClient: streamClient,
                canModify: mode == .control,
                onDidSelectTab: { _ in },
                onDidMutateTab: {
                    if streamClient.isConnected {
                        streamClient.reload()
                    }
                }
            )
            .presentationDetents([.medium, .large])
            .presentationBackground(AppTheme.sheetBackground)
        }
        .task {
            streamClient.onTabsUpdated = { [weak viewModel] tabs in
                viewModel?.applyPushedBrowserTabs(tabs)
            }
            // Fallback guard if initial layout measurement takes >150ms
            try? await Task.sleep(for: .milliseconds(150))
            if !hasMeasuredViewport {
                hasMeasuredViewport = true
            }
        }
        .task(id: hasMeasuredViewport) {
            guard hasMeasuredViewport, liveView == nil else { return }
            await connect(to: mode)
        }
        .onDisappear {
            toastTask?.cancel()
            isKeyboardPresented = false
            streamClient.disconnect()
        }
        .task(id: isSessionClosed) {
            guard !isSessionClosed else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled else { return }
                await viewModel.refreshBrowserStatus()
                if viewModel.browserStatus?.isRunning != true {
                    isSessionClosed = true
                    isKeyboardPresented = false
                    errorMessage = nil
                    streamClient.disconnect()
                    try? await Task.sleep(for: .milliseconds(1200))
                    if !Task.isCancelled {
                        dismiss()
                    }
                    return
                }
                if !streamClient.hasReceivedLiveTabs {
                    await viewModel.refreshBrowserTabs()
                }
            }
        }
    }

    // MARK: - Minimal Liquid Glass Top Chrome

    private var topChrome: some View {
        HStack(spacing: 10) {
            Button {
                haptic()
                dismiss()
            } label: {
                ShoalSymbol(name: "xmark", size: 14, weight: .medium)
                    .frame(width: 38, height: 38)
                    .glassCircle(interactive: true)
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel("Close browser")

            Spacer(minLength: 4)

            Button {
                guard !isSessionClosed else { return }
                haptic()
                switchMode(to: mode == .control ? .view : .control)
            } label: {
                HStack(spacing: 7) {
                    Circle()
                        .fill(liveStatusColor)
                        .frame(width: 7, height: 7)
                    Text(liveStatusTitle)
                        .font(AppTheme.font(13, weight: .semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                        .lineLimit(1)
                        .contentTransition(.numericText())
                }
                .padding(.horizontal, 14)
                .frame(height: 34)
                .glassCapsule(interactive: true, tint: Color.black.opacity(0.35))
            }
            .buttonStyle(PressableButtonStyle())
            .disabled(isSessionClosed)
            .accessibilityLabel("Browser mode: \(liveStatusTitle). Tap to toggle.")

            Spacer(minLength: 4)

            Menu {
                if !isSessionClosed {
                    Button {
                        haptic()
                        switchMode(to: mode == .control ? .view : .control)
                    } label: {
                        Label(
                            mode == .control ? "Switch to Watch" : "Take Control",
                            systemImage: mode == .control ? "eye" : "hand.tap"
                        )
                    }

                    if let url = activeTab?.url, !url.isEmpty {
                        Button {
                            haptic()
                            UIPasteboard.general.string = url
                            showToast("URL copied")
                        } label: {
                            Label("Copy URL", systemImage: "doc.on.doc")
                        }
                    }

                    Button {
                        haptic()
                        triggerReload()
                    } label: {
                        Label("Reload", systemImage: "arrow.clockwise")
                    }

                    Divider()

                    Button(role: .destructive) {
                        haptic(style: .medium)
                        isKeyboardPresented = false
                        streamClient.disconnect()
                        Task {
                            do {
                                try await viewModel.stopBrowser()
                                dismiss()
                            } catch {
                                errorMessage = error.localizedDescription
                            }
                        }
                    } label: {
                        Label("Stop Browser", systemImage: "stop.circle")
                    }
                }
            } label: {
                ShoalSymbol(name: "ellipsis", size: 14, weight: .medium)
                    .frame(width: 38, height: 38)
                    .glassCircle(interactive: true)
            }
            .accessibilityLabel("Browser actions")
        }
    }

    private func switchMode(to target: BrowserControlMode) {
        guard mode != target else { return }
        mode = target
        if target != .control {
            isEditingURL = false
            isURLFieldFocused = false
            isKeyboardPresented = false
        }
        if streamClient.isConnected && streamClient.sessionMode == .control {
            if target == .control {
                streamClient.takeControl()
            } else {
                streamClient.releaseControl()
            }
            return
        }
        Task { await connect(to: target) }
    }

    // MARK: - Viewport Area

    private var viewportArea: some View {
        ZStack {
            if !isSessionClosed {
                NativeBrowserCanvasView(
                    streamClient: streamClient,
                    isKeyboardPresented: $isKeyboardPresented,
                    onTapWhileWatching: {
                        showToast("Tap Take Control to interact")
                    }
                )
                .opacity(streamClient.currentImage == nil ? 0 : 1)
                .animation(.easeOut(duration: 0.2), value: streamClient.currentImage != nil)
            } else {
                AppTheme.tableSurface
            }

            if isSessionClosed {
                VStack(spacing: 12) {
                    ShoalSymbol(name: "checkmark.circle", size: 28, weight: .light, tint: AppTheme.textSecondary)
                    Text("Browser closed")
                        .font(AppTheme.font(16, weight: .semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                    Text("The browser stays open while your input is needed and closes automatically once the task finishes.")
                        .font(AppTheme.font(13.5))
                        .foregroundStyle(AppTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(2)
                    Button {
                        haptic()
                        dismiss()
                    } label: {
                        Text("Back to Chat")
                            .font(AppTheme.font(14, weight: .semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            .background(Capsule().fill(Color.white))
                    }
                    .buttonStyle(PressableButtonStyle())
                    .padding(.top, 4)
                }
                .padding(24)
                .frame(maxWidth: 310)
                .glassCard(cornerRadius: 22, fill: AppTheme.glassPopoverFill, tint: Color.black.opacity(0.6))
            } else if let spinnerLabel = statusSpinnerLabel, overlayErrorMessage == nil {
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(.white)
                    Text(spinnerLabel)
                        .font(AppTheme.font(14, weight: .medium))
                        .foregroundStyle(AppTheme.textSecondary)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .glassCard(cornerRadius: 18, fill: AppTheme.glassPopoverFill, tint: Color.black.opacity(0.55))
            } else if let displayError = overlayErrorMessage {
                VStack(spacing: 12) {
                    ShoalSymbol(name: "exclamationmark.triangle", size: 22, weight: .light, tint: AppTheme.textSecondary)
                    Text("Unable to load browser view")
                        .font(AppTheme.font(15, weight: .semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                    Text(displayError)
                        .font(AppTheme.font(13))
                        .foregroundStyle(AppTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                    Button {
                        haptic()
                        Task { await connect(to: mode) }
                    } label: {
                        Text("Retry")
                            .font(AppTheme.font(14, weight: .semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 9)
                            .background(Capsule().fill(Color.white))
                    }
                    .buttonStyle(PressableButtonStyle())
                }
                .padding(24)
                .frame(maxWidth: 300)
                .glassCard(cornerRadius: 22, fill: AppTheme.glassPopoverFill, tint: Color.black.opacity(0.6))
            }

            if let toastText, !isSessionClosed {
                VStack {
                    Spacer()
                    Text(toastText)
                        .font(AppTheme.font(13, weight: .medium))
                        .foregroundStyle(AppTheme.textPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .glassCapsule(fill: AppTheme.glassPopoverFill, tint: Color.black.opacity(0.55))
                        .padding(.bottom, 14)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
                .allowsHitTesting(false)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(AppTheme.border, lineWidth: 0.75)
                .allowsHitTesting(false)
        )
        .padding(.horizontal, 10)
    }

    // MARK: - Safari-Style Liquid Glass Bottom Dock

    private var bottomBrowserBar: some View {
        VStack(spacing: 8) {
            addressPill

            HStack(spacing: 2) {
                toolbarIconButton(icon: "chevron.left", label: "Back", enabled: mode == .control) {
                    if streamClient.isConnected && mode == .control {
                        if !streamClient.inControl { streamClient.takeControl() }
                        streamClient.goBack()
                    } else {
                        runAction { try await viewModel.browserGoBack() }
                    }
                }

                toolbarIconButton(icon: "chevron.right", label: "Forward", enabled: mode == .control) {
                    if streamClient.isConnected && mode == .control {
                        if !streamClient.inControl { streamClient.takeControl() }
                        streamClient.goForward()
                    } else {
                        runAction { try await viewModel.browserGoForward() }
                    }
                }

                if mode == .control {
                    Button {
                        haptic()
                        isEditingURL = false
                        isURLFieldFocused = false
                        isKeyboardPresented.toggle()
                    } label: {
                        Image(systemName: isKeyboardPresented ? "keyboard.chevron.compact.down" : "keyboard")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(isKeyboardPresented ? .black : AppTheme.textPrimary)
                            .frame(width: 36, height: 32)
                            .background(
                                Capsule().fill(isKeyboardPresented ? Color.white : Color.clear)
                            )
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityLabel(isKeyboardPresented ? "Dismiss keyboard" : "Show keyboard")
                }

                Button {
                    haptic()
                    isEditingURL = false
                    isURLFieldFocused = false
                    isKeyboardPresented = false
                    showTabSwitcher = true
                    if !streamClient.hasReceivedLiveTabs {
                        Task { await viewModel.refreshBrowserTabs() }
                    }
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(AppTheme.textPrimary.opacity(0.88), lineWidth: 1.4)
                            .frame(width: 20, height: 20)
                        Text("\(max(tabCount, 0))")
                            .font(AppTheme.font(11, weight: .bold))
                            .foregroundStyle(AppTheme.textPrimary)
                    }
                    .frame(width: 38, height: 36)
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel("Tabs, \(tabCount) open")

                Spacer(minLength: 6)

                if mode == .control {
                    Button {
                        guard !isHandingBack else { return }
                        haptic(style: .medium)
                        isHandingBack = true
                        isKeyboardPresented = false
                        streamClient.releaseControl()
                        Task {
                            _ = await streamClient.awaitControlState(false, timeoutMs: 800)
                            await viewModel.releaseBrowserControl()
                            isHandingBack = false
                            dismiss()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if isHandingBack {
                                ProgressView()
                                    .tint(.black)
                                    .scaleEffect(0.8)
                            } else {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .bold))
                            }
                            Text("Done")
                                .font(AppTheme.font(13.5, weight: .semibold))
                        }
                        .foregroundStyle(.black)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.white))
                    }
                    .disabled(isHandingBack)
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityLabel("Done, hand control back to agent")
                } else {
                    Button {
                        haptic(style: .medium)
                        switchMode(to: .control)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "hand.tap")
                                .font(.system(size: 12, weight: .semibold))
                            Text("Take Control")
                                .font(AppTheme.font(13.5, weight: .semibold))
                        }
                        .foregroundStyle(.black)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.white))
                    }
                    .buttonStyle(PressableButtonStyle())
                }
            }
            .padding(.horizontal, 4)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .glassCard(cornerRadius: 24, fill: AppTheme.glassFillSolid.opacity(0.92), tint: Color.black.opacity(0.45))
    }

    @ViewBuilder
    private var addressPill: some View {
        if isEditingURL && mode == .control {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(AppTheme.textMuted)
                TextField("Search or enter URL", text: $urlDraft)
                    .font(AppTheme.font(14))
                    .foregroundStyle(AppTheme.textPrimary)
                    .tint(.white)
                    .focused($isURLFieldFocused)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .onSubmit(submitURL)

                if !urlDraft.isEmpty {
                    Button {
                        urlDraft = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(AppTheme.textMuted)
                    }
                    .buttonStyle(.plain)
                }

                Button("Go", action: submitURL)
                    .font(AppTheme.font(12.5, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.white))
                    .buttonStyle(PressableButtonStyle())

                Button {
                    isURLFieldFocused = false
                    isEditingURL = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AppTheme.textSecondary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(Capsule().fill(Color.white.opacity(0.09)))
        } else {
            ZStack {
                Button {
                    guard mode == .control else { return }
                    haptic()
                    isKeyboardPresented = false
                    urlDraft = activeTab?.url ?? ""
                    isEditingURL = true
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(40))
                        isURLFieldFocused = true
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: activeTab?.url.hasPrefix("https://") == true ? "lock.fill" : "globe")
                            .font(.system(size: 10.5))
                            .foregroundStyle(AppTheme.textMuted)
                        Text(activeTab?.displayHost ?? botName)
                            .font(AppTheme.font(13.5, weight: .medium))
                            .foregroundStyle(AppTheme.textPrimary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 36)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(mode != .control)

                HStack {
                    Spacer()
                    Button {
                        haptic()
                        triggerReload()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(AppTheme.textSecondary)
                            .frame(width: 30, height: 30)
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityLabel("Reload page")
                }
                .padding(.trailing, 3)
            }
            .frame(height: 36)
            .background(Capsule().fill(Color.white.opacity(0.08)))
        }
    }

    private func toolbarIconButton(
        icon: String,
        label: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            haptic()
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(enabled ? AppTheme.textPrimary : AppTheme.textMuted.opacity(0.38))
                .frame(width: 36, height: 36)
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    // MARK: - Actions

    private func showToast(_ text: String) {
        toastTask?.cancel()
        toastText = text
        toastTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1800))
            guard !Task.isCancelled else { return }
            toastText = nil
        }
    }

    private func triggerReload() {
        if streamClient.isConnected {
            streamClient.reload()
            if !streamClient.hasReceivedLiveTabs {
                Task { await viewModel.refreshBrowserTabs() }
            }
        } else {
            Task { await connect(to: mode) }
        }
    }

    private func submitURL() {
        let trimmed = urlDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        haptic()
        isURLFieldFocused = false
        isEditingURL = false
        let normalized = (trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://"))
            ? trimmed
            : "https://\(trimmed)"
        if streamClient.isConnected && mode == .control {
            if !streamClient.inControl { streamClient.takeControl() }
            streamClient.navigate(url: normalized)
        } else {
            runAction {
                try await viewModel.navigateBrowser(to: normalized)
            }
        }
    }

    private func runAction(_ work: @escaping () async throws -> Void) {
        Task {
            do {
                try await work()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func connect(to targetMode: BrowserControlMode) async {
        isConnecting = true
        isSessionClosed = false
        errorMessage = nil
        defer { isConnecting = false }
        do {
            let result = try await viewModel.requestBrowserLiveView(
                mode: targetMode,
                viewport: currentMobileViewport
            )
            liveView = result
            streamClient.connect(liveView: result, autoTakeControl: targetMode == .control)
        } catch is ChatViewModel.BrowserSessionError {
            liveView = nil
            streamClient.disconnect(resetImage: true)
            isSessionClosed = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - App-Controlled Tab Switcher Sheet

private struct BrowserTabSwitcherSheet: View {
    let viewModel: ChatViewModel
    let streamClient: NativeBrowserStreamClient
    let canModify: Bool
    let onDidSelectTab: (String) -> Void
    let onDidMutateTab: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var newTabURL = ""
    @State private var showNewTabInput = false
    @State private var closingTabIds: Set<String> = []
    @State private var tabError: String? = nil
    @FocusState private var isNewTabFocused: Bool

    var body: some View {
        let tabs = streamClient.hasReceivedLiveTabs ? streamClient.liveTabs : viewModel.browserTabs
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 10) {
                    if let tabError {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(AppTheme.amberMascot)
                            Text(tabError)
                                .font(AppTheme.font(13))
                                .foregroundStyle(AppTheme.textPrimary)
                                .lineLimit(2)
                            Spacer()
                            Button {
                                self.tabError = nil
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(AppTheme.textSecondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(AppTheme.cardSurface)
                        )
                    }

                    if canModify && showNewTabInput {
                        HStack(spacing: 8) {
                            Image(systemName: "plus.circle")
                                .font(.system(size: 15))
                                .foregroundStyle(AppTheme.textMuted)
                            TextField("Open URL in new tab…", text: $newTabURL)
                                .font(AppTheme.font(14.5))
                                .foregroundStyle(AppTheme.textPrimary)
                                .tint(.white)
                                .focused($isNewTabFocused)
                                .keyboardType(.URL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .submitLabel(.go)
                                .onSubmit(openDraftTab)

                            Button("Open", action: openDraftTab)
                                .font(AppTheme.font(13, weight: .semibold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(Color.white))
                                .buttonStyle(PressableButtonStyle())
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(AppTheme.cardSurface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(AppTheme.borderStrong, lineWidth: 0.75)
                        )
                    }

                    if tabs.isEmpty {
                        VStack(spacing: 10) {
                            ShoalSymbol(name: "square.on.square", size: 24, weight: .light, tint: AppTheme.textMuted)
                            Text("No open tabs")
                                .font(AppTheme.font(14.5, weight: .medium))
                                .foregroundStyle(AppTheme.textSecondary)
                            if canModify && !showNewTabInput {
                                Button {
                                    haptic()
                                    withAnimation { showNewTabInput = true }
                                    Task { @MainActor in
                                        try? await Task.sleep(for: .milliseconds(50))
                                        isNewTabFocused = true
                                    }
                                } label: {
                                    Text("New Tab")
                                        .font(AppTheme.font(13.5, weight: .semibold))
                                        .foregroundStyle(.black)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 8)
                                        .background(Capsule().fill(Color.white))
                                }
                                .buttonStyle(PressableButtonStyle())
                                .padding(.top, 4)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 44)
                    } else {
                        ForEach(tabs) { tab in
                            HStack(spacing: 12) {
                                Button {
                                    haptic()
                                    tabError = nil
                                    if streamClient.isConnected {
                                        if canModify {
                                            if !streamClient.inControl {
                                                streamClient.takeControl()
                                            }
                                            streamClient.switchTab(target: tab.id)
                                            streamClient.markActiveTab(tab.id)
                                            let optimistic = tabs.map {
                                                RemoteBrowserTab(id: $0.id, title: $0.title, url: $0.url, isActive: $0.id == tab.id)
                                            }
                                            viewModel.applyPushedBrowserTabs(optimistic)
                                        } else {
                                            streamClient.switchTab(target: tab.id)
                                        }
                                        onDidSelectTab(tab.id)
                                        dismiss()
                                    } else {
                                        Task {
                                            do {
                                                try await viewModel.switchBrowserTab(tab.id)
                                                onDidSelectTab(tab.id)
                                                onDidMutateTab()
                                                dismiss()
                                            } catch {
                                                tabError = error.localizedDescription
                                            }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 12) {
                                        domainMonogramTile(for: tab)

                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack(spacing: 6) {
                                                Text(tab.title.isEmpty ? tab.displayHost : tab.title)
                                                    .font(AppTheme.font(15, weight: tab.isActive ? .semibold : .medium))
                                                    .foregroundStyle(AppTheme.textPrimary)
                                                    .lineLimit(1)

                                                if tab.isActive {
                                                    Text("Active")
                                                        .font(AppTheme.font(10.5, weight: .semibold))
                                                        .foregroundStyle(AppTheme.iosGreen)
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 2)
                                                        .background(
                                                            Capsule().fill(AppTheme.iosGreen.opacity(0.14))
                                                        )
                                                }
                                            }
                                            Text(tab.displayHost)
                                                .font(AppTheme.font(12.5))
                                                .foregroundStyle(AppTheme.textSecondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if canModify {
                                    let isClosing = closingTabIds.contains(tab.id)
                                    Button {
                                        guard !isClosing else { return }
                                        haptic()
                                        tabError = nil
                                        closingTabIds.insert(tab.id)
                                        Task {
                                            defer { closingTabIds.remove(tab.id) }
                                            do {
                                                try await streamClient.performWithTemporaryRelease {
                                                    try await viewModel.closeBrowserTab(tab.id)
                                                }
                                                onDidMutateTab()
                                            } catch {
                                                tabError = error.localizedDescription
                                            }
                                        }
                                    } label: {
                                        Group {
                                            if isClosing {
                                                ProgressView()
                                                    .tint(AppTheme.textSecondary)
                                                    .scaleEffect(0.7)
                                            } else {
                                                Image(systemName: "xmark")
                                                    .font(.system(size: 11.5, weight: .semibold))
                                                    .foregroundStyle(AppTheme.textSecondary)
                                            }
                                        }
                                        .frame(width: 28, height: 28)
                                        .background(Circle().fill(AppTheme.surfaceElevated))
                                    }
                                    .disabled(isClosing)
                                    .buttonStyle(PressableButtonStyle())
                                    .accessibilityLabel("Close tab")
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 11)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(tab.isActive ? AppTheme.surfaceElevated : AppTheme.cardSurface)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(tab.isActive ? AppTheme.borderStrong : AppTheme.border, lineWidth: 0.75)
                                    .allowsHitTesting(false)
                            )
                            .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        }
                    }

                    if !canModify && !tabs.isEmpty {
                        Text("Switch to Control to open or close tabs")
                            .font(AppTheme.font(12.5))
                            .foregroundStyle(AppTheme.textMuted)
                            .padding(.top, 6)
                    }
                }
                .padding(16)
                .animation(.spring(response: 0.28, dampingFraction: 0.88), value: tabs)
            }
            .background(AppTheme.sheetBackground)
            .navigationTitle("Tabs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(AppTheme.textPrimary)
                }
                if canModify {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            haptic()
                            withAnimation { showNewTabInput.toggle() }
                            if showNewTabInput {
                                Task { @MainActor in
                                    try? await Task.sleep(for: .milliseconds(50))
                                    isNewTabFocused = true
                                }
                            }
                        } label: {
                            Image(systemName: "plus")
                                .foregroundStyle(AppTheme.textPrimary)
                        }
                        .accessibilityLabel("New tab")
                    }
                }
            }
            .task {
                if !streamClient.hasReceivedLiveTabs {
                    await viewModel.refreshBrowserTabs()
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func domainMonogramTile(for tab: RemoteBrowserTab) -> some View {
        let trimmed = tab.displayHost.trimmingCharacters(in: .whitespacesAndNewlines)
        let firstChar = trimmed.first.map { String($0).uppercased() }
        return ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(tab.isActive ? Color.white.opacity(0.1) : AppTheme.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(tab.isActive ? AppTheme.borderStrong : AppTheme.border, lineWidth: 0.6)
                )
            if let firstChar, firstChar.rangeOfCharacter(from: .alphanumerics) != nil {
                Text(firstChar)
                    .font(AppTheme.font(15, weight: .semibold))
                    .foregroundStyle(AppTheme.textPrimary)
            } else {
                Image(systemName: "globe")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(AppTheme.textSecondary)
            }
        }
        .frame(width: 36, height: 36)
    }

    private func openDraftTab() {
        let trimmed = newTabURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        haptic()
        isNewTabFocused = false
        tabError = nil
        newTabURL = ""
        showNewTabInput = false
        Task {
            do {
                try await streamClient.performWithTemporaryRelease {
                    try await viewModel.openBrowserTab(url: trimmed)
                }
                onDidMutateTab()
                dismiss()
            } catch {
                tabError = error.localizedDescription
            }
        }
    }
}
