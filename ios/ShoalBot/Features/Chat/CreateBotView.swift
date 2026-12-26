import SwiftUI

struct CreateBotView: View {
    @Environment(\.dismiss) private var dismiss

    var editingBot: Bot? = nil
    let onSave: (
        _ name: String,
        _ tagline: String,
        _ persona: String,
        _ icon: BotIcon,
        _ style: BotStyle,
        _ mascot: BotMascotStyle
    ) -> Void

    @State private var name: String = ""
    @State private var tagline: String = ""
    @State private var persona: String = ""
    @State private var selectedIcon: BotIcon = .sparkles
    @State private var selectedStyle: BotStyle = .concise
    @State private var selectedMascot: BotMascotStyle = .blueBean
    @State private var didLoad = false

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedTagline: String { tagline.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var canSave: Bool {
        !trimmedName.isEmpty && !trimmedTagline.isEmpty
    }

    private var title: String {
        editingBot == nil ? "Create Bot" : "Configure Bot"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    previewRow

                    mascotPicker
                    fieldSection(title: "BOT NAME", placeholder: "e.g. Code Reviewer", text: $name)
                    fieldSection(title: "TAGLINE", placeholder: "What does this bot do?", text: $tagline)
                    personaSection
                    iconPicker
                    stylePicker
                }
                .padding(16)
                .padding(.bottom, 16)
            }
            .background(AppTheme.sheetBackground.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(AppTheme.sheetBackground, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                        .font(AppTheme.font(16))
                        .foregroundStyle(AppTheme.textSecondary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(editingBot == nil ? "Create" : "Save") {
                        onSave(name, tagline, persona, selectedIcon, selectedStyle, selectedMascot)
                        dismiss()
                    }
                    .font(AppTheme.font(16, weight: .semibold))
                    .foregroundStyle(canSave ? AppTheme.accent : AppTheme.textMuted)
                    .disabled(!canSave)
                }
            }
            .onAppear {
                guard !didLoad else { return }
                didLoad = true
                if let bot = editingBot {
                    name = bot.name
                    tagline = bot.tagline
                    persona = bot.persona
                    selectedIcon = bot.icon
                    selectedStyle = bot.style
                    selectedMascot = bot.mascot
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var previewRow: some View {
        HStack(spacing: 14) {
            BotMascotView(mascot: selectedMascot, size: 48)

            VStack(alignment: .leading, spacing: 3) {
                Text(trimmedName.isEmpty ? "New Bot" : trimmedName)
                    .font(AppTheme.font(17, weight: .bold))
                    .foregroundStyle(AppTheme.textPrimary)
                    .lineLimit(1)
                Text(trimmedTagline.isEmpty ? "Your custom bot" : trimmedTagline)
                    .font(AppTheme.font(13.5))
                    .foregroundStyle(AppTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            Text(selectedStyle.displayName)
                .font(AppTheme.font(12, weight: .medium))
                .foregroundStyle(AppTheme.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(AppTheme.accentSoft))
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(AppTheme.cardSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.06), lineWidth: 0.75)
        )
    }

    private var mascotPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("EMBLEM")
                .sectionLabelStyle()

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(BotMascotStyle.allCases, id: \.self) { mascot in
                    let selected = selectedMascot == mascot
                    Button {
                        haptic()
                        selectedMascot = mascot
                    } label: {
                        VStack(spacing: 6) {
                            BotMascotView(mascot: mascot, size: 36)
                            Text(mascot.displayName)
                                .font(AppTheme.font(12, weight: selected ? .semibold : .medium))
                                .foregroundStyle(selected ? .white : AppTheme.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(selected ? AppTheme.surfaceHighlight : AppTheme.cardSurface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(selected ? Color.white.opacity(0.65) : Color.white.opacity(0.06), lineWidth: selected ? 1.2 : 0.6)
                        )
                    }
                    .buttonStyle(PressableButtonStyle())
                }
            }
        }
    }

    private func fieldSection(title: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .sectionLabelStyle()
            TextField(
                "",
                text: text,
                prompt: Text(placeholder).foregroundStyle(AppTheme.textMuted)
            )
            .font(AppTheme.font(16))
            .foregroundStyle(AppTheme.textPrimary)
            .tint(AppTheme.accent)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(AppTheme.cardSurface)
            )
        }
    }

    private var personaSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("PERSONA / INSTRUCTIONS")
                .sectionLabelStyle()
            TextField(
                "",
                text: $persona,
                prompt: Text("Optional").foregroundStyle(AppTheme.textMuted),
                axis: .vertical
            )
            .lineLimit(3...5)
            .font(AppTheme.font(16))
            .foregroundStyle(AppTheme.textPrimary)
            .tint(AppTheme.accent)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(AppTheme.cardSurface)
            )
        }
    }

    private var iconPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("BADGE ICON")
                .sectionLabelStyle()

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                ForEach(BotIcon.allCases, id: \.self) { icon in
                    let selected = selectedIcon == icon
                    Button {
                        selectedIcon = icon
                    } label: {
                        Image(systemName: icon.systemName)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(selected ? .white : AppTheme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 42)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(selected ? AppTheme.accent : AppTheme.cardSurface)
                            )
                    }
                    .buttonStyle(PressableButtonStyle())
                }
            }
        }
    }

    private var stylePicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("REPLY STYLE")
                .sectionLabelStyle()

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(BotStyle.allCases, id: \.self) { style in
                    let selected = selectedStyle == style
                    Button {
                        selectedStyle = style
                    } label: {
                        Text(style.displayName)
                            .font(AppTheme.font(15, weight: .medium))
                            .foregroundStyle(selected ? .white : AppTheme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(selected ? AppTheme.accent : AppTheme.cardSurface)
                            )
                    }
                    .buttonStyle(PressableButtonStyle())
                }
            }
        }
    }
}
