import SwiftUI

// MARK: - Shared sheet chrome (matches t_41.png dark glass X & #161618 rounded cards)

private struct SheetContainer<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(title)
                    .font(AppTheme.font(17, weight: .bold))
                    .foregroundStyle(AppTheme.textPrimary)

                HStack {
                    Button {
                        haptic()
                        dismiss()
                    } label: {
                        ShoalSymbol(name: "xmark", size: 15, weight: .light)
                            .frame(width: 40, height: 40)
                            .glassCircle(fill: AppTheme.glassFillSolid.opacity(0.9))
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityLabel("Close")
                    Spacer()
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 14)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    content
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 28)
            }
        }
        .background(AppTheme.sheetBackground.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }
}

private struct GroupedCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(AppTheme.cardSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.05), lineWidth: 0.75)
        )
    }
}

private struct SheetRow: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    var trailingText: String? = nil

    var body: some View {
        HStack(spacing: 14) {
            ShoalSymbol(name: icon, size: 16, weight: .light)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(AppTheme.font(16, weight: .medium))
                    .foregroundStyle(AppTheme.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(AppTheme.font(13))
                        .foregroundStyle(AppTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            if let trailingText {
                Text(trailingText)
                    .font(AppTheme.font(13.5))
                    .foregroundStyle(AppTheme.textSecondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}

// MARK: - Library

struct LibraryView: View {
    let store: AppStore
    var onUsePrompt: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetContainer(title: "Library") {
            GroupedCard {
                ForEach(Array(store.libraryItems.enumerated()), id: \.element.id) { index, item in
                    Button {
                        haptic()
                        dismiss()
                        onUsePrompt(item.prompt)
                    } label: {
                        HStack(alignment: .center, spacing: 14) {
                            ShoalSymbol(name: item.icon, size: 16, weight: .light)
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title)
                                    .font(AppTheme.font(16, weight: .medium))
                                    .foregroundStyle(AppTheme.textPrimary)
                                    .multilineTextAlignment(.leading)
                                Text(item.category)
                                    .font(AppTheme.font(13))
                                    .foregroundStyle(AppTheme.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AppTheme.textMuted)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < store.libraryItems.count - 1 {
                        Divider().overlay(Color.white.opacity(0.07)).padding(.leading, 52)
                    }
                }
            }
        }
    }
}

// MARK: - Routines

struct RoutinesView: View {
    let store: AppStore

    var body: some View {
        SheetContainer(title: "Routines") {
            GroupedCard {
                ForEach(Array(store.routines.enumerated()), id: \.element.id) { index, routine in
                    HStack(spacing: 14) {
                        ShoalSymbol(name: "clock.arrow.circlepath", size: 16, weight: .light)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(routine.title)
                                .font(AppTheme.font(16, weight: .medium))
                                .foregroundStyle(AppTheme.textPrimary)
                            Text(routine.schedule)
                                .font(AppTheme.font(13))
                                .foregroundStyle(AppTheme.textSecondary)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { routine.isEnabled },
                            set: { _ in store.toggleRoutine(routine.id) }
                        ))
                        .labelsHidden()
                        .tint(AppTheme.iosGreen)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)

                    if index < store.routines.count - 1 {
                        Divider().overlay(Color.white.opacity(0.07)).padding(.leading, 52)
                    }
                }
            }

            Button {
                store.addRoutine()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .semibold))
                    Text("New routine")
                        .font(AppTheme.font(15.5, weight: .semibold))
                }
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Capsule().fill(Color.white))
            }
            .buttonStyle(PressableButtonStyle())
        }
    }
}

// MARK: - Notifications

struct NotificationsView: View {
    let bot: Bot?
    let store: AppStore

    var body: some View {
        SheetContainer(title: "Notifications") {
            GroupedCard {
                toggleRow(
                    title: "All notifications",
                    isOn: Binding(
                        get: { store.notificationsEnabled },
                        set: { store.notificationsEnabled = $0; haptic() }
                    )
                )
                Divider().overlay(Color.white.opacity(0.07)).padding(.leading, 16)
                toggleRow(
                    title: "When a response finishes",
                    isOn: Binding(
                        get: { store.notifyOnFinish },
                        set: { store.notifyOnFinish = $0; haptic() }
                    )
                )
                Divider().overlay(Color.white.opacity(0.07)).padding(.leading, 16)
                toggleRow(
                    title: "When input is needed",
                    isOn: Binding(
                        get: { store.notifyOnInput },
                        set: { store.notifyOnInput = $0; haptic() }
                    )
                )
            }

            Text("Get notified when \(bot?.name ?? "this Bot") finishes or needs input.")
                .font(AppTheme.font(13))
                .foregroundStyle(AppTheme.textMuted)
                .padding(.horizontal, 8)
        }
    }

    private func toggleRow(title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 14) {
            Text(title)
                .font(AppTheme.font(16, weight: .regular))
                .foregroundStyle(AppTheme.textPrimary)
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(AppTheme.iosGreen)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

// MARK: - Automations

struct AutomationsView: View {
    let store: AppStore

    var body: some View {
        SheetContainer(title: "Automations") {
            GroupedCard {
                ForEach(Array(store.automations.enumerated()), id: \.element.id) { index, item in
                    HStack(spacing: 14) {
                        Image(systemName: item.icon)
                            .font(.system(size: 15, weight: .regular))
                            .foregroundStyle(AppTheme.textSecondary)
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .font(AppTheme.font(16, weight: .medium))
                                .foregroundStyle(AppTheme.textPrimary)
                            Text(item.subtitle)
                                .font(AppTheme.font(13))
                                .foregroundStyle(AppTheme.textSecondary)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { item.isEnabled },
                            set: { _ in store.toggleAutomation(item.id) }
                        ))
                        .labelsHidden()
                        .tint(AppTheme.iosGreen)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)

                    if index < store.automations.count - 1 {
                        Divider().overlay(Color.white.opacity(0.07)).padding(.leading, 52)
                    }
                }
            }

            Button {
                store.addAutomation()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .semibold))
                    Text("New automation")
                        .font(AppTheme.font(15.5, weight: .semibold))
                }
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Capsule().fill(Color.white))
            }
            .buttonStyle(PressableButtonStyle())
        }
    }
}

// MARK: - Projects

struct ProjectsView: View {
    let store: AppStore
    var onSelectProject: (ProjectItem) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetContainer(title: "Projects") {
            GroupedCard {
                ForEach(Array(store.projects.enumerated()), id: \.element.id) { index, project in
                    Button {
                        haptic()
                        dismiss()
                        onSelectProject(project)
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "folder")
                                .font(.system(size: 15, weight: .regular))
                                .foregroundStyle(AppTheme.textSecondary)
                                .frame(width: 22)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(project.name)
                                    .font(AppTheme.font(16, weight: .medium))
                                    .foregroundStyle(AppTheme.textPrimary)
                                Text(project.description)
                                    .font(AppTheme.font(13))
                                    .foregroundStyle(AppTheme.textSecondary)
                            }
                            Spacer()
                            Text("\(project.itemCount)")
                                .font(AppTheme.font(14))
                                .foregroundStyle(AppTheme.textMuted)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AppTheme.textMuted)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < store.projects.count - 1 {
                        Divider().overlay(Color.white.opacity(0.07)).padding(.leading, 52)
                    }
                }
            }

            Button {
                store.addProject()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .semibold))
                    Text("New project")
                        .font(AppTheme.font(15.5, weight: .semibold))
                }
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Capsule().fill(Color.white))
            }
            .buttonStyle(PressableButtonStyle())
        }
    }
}

// MARK: - Computer (voice session connection)

struct ComputerView: View {
    let store: AppStore
    var bot: Bot? = nil
    var isBackendConnected: Bool = false
    var browserStatus: RemoteBrowserStatus? = nil
    var onOpenBrowser: ((BrowserControlMode) -> Void)? = nil
    var onStartVoice: () -> Void
    @Environment(\.dismiss) private var dismiss

    private var isLiveComputer: Bool {
        isBackendConnected && bot?.agentId != nil
    }

    var body: some View {
        SheetContainer(title: "Computer") {
            GroupedCard {
                HStack(spacing: 12) {
                    Circle()
                        .fill((isLiveComputer || store.computerConnected) ? AppTheme.iosGreen : AppTheme.textMuted)
                        .frame(width: 9, height: 9)
                    Text(isLiveComputer ? "Connected to Shoal" : (store.computerConnected ? "Connected (Demo)" : "Offline demo"))
                        .font(AppTheme.font(16, weight: .medium))
                        .foregroundStyle(AppTheme.textPrimary)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 15)

                if let bot, bot.agentId != nil {
                    Divider().overlay(Color.white.opacity(0.07)).padding(.leading, 16)
                    SheetRow(icon: "cpu", title: "Agent ID", trailingText: bot.agentId)
                    if let cid = bot.computerId {
                        Divider().overlay(Color.white.opacity(0.07)).padding(.leading, 16)
                        SheetRow(icon: "server.rack", title: "Computer", trailingText: cid)
                    }
                    Divider().overlay(Color.white.opacity(0.07)).padding(.leading, 16)
                    SheetRow(icon: "sparkles", title: "Model", trailingText: "\(bot.provider)/\(bot.model)")
                    if let mail = bot.mailAddress, !mail.isEmpty {
                        Divider().overlay(Color.white.opacity(0.07)).padding(.leading, 16)
                        SheetRow(icon: "envelope", title: "Inbox", subtitle: mail)
                    }
                    if isLiveComputer {
                        Divider().overlay(Color.white.opacity(0.07)).padding(.leading, 16)
                        SheetRow(
                            icon: "globe",
                            title: "Browser",
                            trailingText: browserStatus?.isRunning == true
                                ? "Active · \(browserStatus?.tabs ?? 0) tabs"
                                : "Closed"
                        )
                    }
                }
            }

            Text(
                isLiveComputer
                    ? "This bot runs on its own persistent Shoal computer with files, browser, data, documents, and mail."
                    : "Let the bot use your computer for voice calls, browsing, and file work."
            )
            .font(AppTheme.font(13.5))
            .foregroundStyle(AppTheme.textSecondary)
            .padding(.horizontal, 6)

            VStack(spacing: 10) {
                if isLiveComputer, browserStatus?.isRunning == true, let onOpenBrowser {
                    HStack(spacing: 10) {
                        Button {
                            haptic()
                            dismiss()
                            onOpenBrowser(.view)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "eye")
                                Text("Watch")
                            }
                            .font(AppTheme.font(15, weight: .semibold))
                            .foregroundStyle(AppTheme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(Capsule().fill(AppTheme.cardSurface))
                        }
                        .buttonStyle(PressableButtonStyle())

                        Button {
                            haptic(style: .medium)
                            dismiss()
                            onOpenBrowser(.control)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "hand.tap")
                                Text("Take Control")
                            }
                            .font(AppTheme.font(15, weight: .semibold))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(Capsule().fill(Color.white))
                        }
                        .buttonStyle(PressableButtonStyle())
                    }
                }

                if !isLiveComputer {
                    Button {
                        haptic(style: .medium)
                        store.computerConnected.toggle()
                    } label: {
                        Text(store.computerConnected ? "Disconnect" : "Connect computer")
                            .font(AppTheme.font(16, weight: .semibold))
                            .foregroundStyle(store.computerConnected ? AppTheme.textPrimary : .white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(
                                Capsule()
                                    .fill(store.computerConnected ? AppTheme.surfaceHighlight : AppTheme.accent)
                            )
                    }
                    .buttonStyle(PressableButtonStyle())
                }

                Button {
                    dismiss()
                    onStartVoice()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "waveform")
                        Text("Start voice session")
                    }
                    .font(AppTheme.font(16, weight: .semibold))
                    .foregroundStyle(AppTheme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Capsule().fill(AppTheme.cardSurface))
                }
                .buttonStyle(PressableButtonStyle())
            }
        }
    }
}

// MARK: - Add to Slack

struct SlackConnectView: View {
    let store: AppStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetContainer(title: "Add to Slack") {
            GroupedCard {
                HStack(spacing: 12) {
                    Image(systemName: "number")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                        .frame(width: 38, height: 38)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(AppTheme.surfaceElevated))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.slackWorkspace)
                            .font(AppTheme.font(16, weight: .medium))
                            .foregroundStyle(AppTheme.textPrimary)
                        Text(store.slackConnected ? "Connected" : "Not connected")
                            .font(AppTheme.font(13))
                            .foregroundStyle(store.slackConnected ? AppTheme.iosGreen : AppTheme.textSecondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }

            Text("Send your bot's answers and notifications to a Slack channel.")
                .font(AppTheme.font(13.5))
                .foregroundStyle(AppTheme.textSecondary)
                .padding(.horizontal, 6)

            Button {
                haptic(style: .medium)
                store.slackConnected.toggle()
            } label: {
                Text(store.slackConnected ? "Disconnect Slack" : "Connect Slack")
                    .font(AppTheme.font(16, weight: .semibold))
                    .foregroundStyle(store.slackConnected ? AppTheme.textPrimary : .white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(
                        Capsule()
                            .fill(store.slackConnected ? AppTheme.surfaceHighlight : AppTheme.accent)
                    )
            }
            .buttonStyle(PressableButtonStyle())
        }
    }
}

// MARK: - Find in Chat

struct FindInChatView: View {
    let bot: Bot?
    var onSelectMessage: (ChatMessage) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var results: [ChatMessage] {
        guard let bot else { return [] }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return bot.messages.filter { message in
            message.kind == .text &&
                message.role == .assistant &&
                !message.text.isEmpty &&
                (trimmed.isEmpty || message.text.lowercased().contains(trimmed))
        }
    }

    var body: some View {
        SheetContainer(title: "Find in Chat") {
            HStack(spacing: 8) {
                ShoalSymbol(name: "magnifyingglass", size: 15, weight: .light)
                TextField(
                    "",
                    text: $query,
                    prompt: Text("Search \(bot?.name ?? "chat")").foregroundStyle(AppTheme.textMuted)
                )
                .font(AppTheme.font(16))
                .foregroundStyle(AppTheme.textPrimary)
                .tint(AppTheme.accent)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .glassCapsule(fill: AppTheme.cardSurface)

            if results.isEmpty {
                Text("No matching messages.")
                    .font(AppTheme.font(14.5))
                    .foregroundStyle(AppTheme.textSecondary)
                    .padding(.horizontal, 8)
            } else {
                GroupedCard {
                    ForEach(Array(results.enumerated()), id: \.element.id) { index, message in
                        Button {
                            haptic()
                            dismiss()
                            onSelectMessage(message)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(message.text.prefix(100) + (message.text.count > 100 ? "…" : ""))
                                    .font(AppTheme.font(14.5))
                                    .foregroundStyle(AppTheme.textPrimary)
                                    .multilineTextAlignment(.leading)
                                Text(DummyChatData.messageTimeLabel(for: message.createdAt))
                                    .font(AppTheme.font(12))
                                    .foregroundStyle(AppTheme.textMuted)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if index < results.count - 1 {
                            Divider().overlay(Color.white.opacity(0.07)).padding(.leading, 16)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - User profile

struct ProfileView: View {
    let store: AppStore

    var body: some View {
        SheetContainer(title: "Profile") {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(AppTheme.userAvatarBackground)
                        .frame(width: 68, height: 68)
                    Text(store.user.initials)
                        .font(AppTheme.font(26, weight: .bold))
                        .foregroundStyle(AppTheme.userAvatarText)
                }
                Text(store.user.name)
                    .font(AppTheme.font(21, weight: .bold))
                    .foregroundStyle(AppTheme.textPrimary)
                Text("\(store.user.handle) · \(store.user.plan)")
                    .font(AppTheme.font(14))
                    .foregroundStyle(AppTheme.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)

            GroupedCard {
                HStack(spacing: 14) {
                    ShoalSymbol(name: "bell", size: 16, weight: .light)
                        .frame(width: 24)
                    Text("Notifications")
                        .font(AppTheme.font(16, weight: .regular))
                        .foregroundStyle(AppTheme.textPrimary)
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { store.notificationsEnabled },
                        set: { store.notificationsEnabled = $0; haptic() }
                    ))
                    .labelsHidden()
                    .tint(AppTheme.iosGreen)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                Divider().overlay(Color.white.opacity(0.07)).padding(.leading, 52)
                SheetRow(icon: "number", title: "Slack", trailingText: store.slackConnected ? "Connected" : "Not connected")
                Divider().overlay(Color.white.opacity(0.07)).padding(.leading, 52)
                SheetRow(icon: "laptopcomputer", title: "Computer", trailingText: store.computerConnected ? "Connected" : "Not connected")
            }
        }
    }
}
