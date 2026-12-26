import Foundation
import Observation
import UIKit

// MARK: - Models for secondary screens

struct AutomationItem: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var subtitle: String
    var icon: String
    var isEnabled: Bool
}

struct ProjectItem: Identifiable, Equatable {
    let id = UUID()
    var name: String
    var description: String
    var itemCount: Int
}

struct LibraryItem: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var category: String
    var prompt: String
    var icon: String
}

struct RoutineItem: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var schedule: String
    var isEnabled: Bool
}

struct UserProfile: Equatable {
    var name: String
    var handle: String
    var plan: String
    var initials: String { String(name.prefix(1)).uppercased() }
}

struct Attachment: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let icon: String
}

// MARK: - App store (shared state for all interactions)

@MainActor
@Observable
final class AppStore {
    var user = UserProfile(name: "Karthik", handle: "@karthik", plan: "Demo plan")

    var automations: [AutomationItem] = [
        AutomationItem(
            title: "Daily voice model digest",
            subtitle: "Summarize new voice API releases every morning",
            icon: "newspaper.fill",
            isEnabled: true
        ),
        AutomationItem(
            title: "Deploy watcher",
            subtitle: "Alert when a deploy returns 5xx errors",
            icon: "bolt.fill",
            isEnabled: false
        ),
        AutomationItem(
            title: "Weekly spend report",
            subtitle: "Compile API usage and cost breakdown",
            icon: "chart.bar.fill",
            isEnabled: false
        )
    ]

    var projects: [ProjectItem] = [
        ProjectItem(name: "Voice stack research", description: "Indian language STT/TTS evaluation", itemCount: 12),
        ProjectItem(name: "Kloudlite billing", description: "Wallet, credits and cost screens", itemCount: 6),
        ProjectItem(name: "Shoal Bot mobile", description: "iOS and Android clients", itemCount: 4)
    ]

    var libraryItems: [LibraryItem] = [
        LibraryItem(
            title: "Live voice models for Indian languages",
            category: "Research",
            prompt: "Find the best live voice models for Indian languages.",
            icon: "waveform"
        ),
        LibraryItem(
            title: "Debug 503 after deploy",
            category: "Engineering",
            prompt: "Debug a 503 API error after deploy.",
            icon: "wrench.and.screwdriver.fill"
        ),
        LibraryItem(
            title: "Explain shoaling behavior",
            category: "Concepts",
            prompt: "Explain how a shoal of fish stays in sync.",
            icon: "fish.fill"
        ),
        LibraryItem(
            title: "Launch announcement",
            category: "Writing",
            prompt: "Draft a short launch announcement for Shoal Bot.",
            icon: "megaphone.fill"
        ),
        LibraryItem(
            title: "Bot feature brainstorm",
            category: "Product",
            prompt: "Brainstorm 4 features for our bot app.",
            icon: "lightbulb.fill"
        )
    ]

    var routines: [RoutineItem] = [
        RoutineItem(title: "Morning brief", schedule: "Every day · 8:00 AM", isEnabled: false),
        RoutineItem(title: "Deploy watch", schedule: "On push to main", isEnabled: false),
        RoutineItem(title: "Friday recap", schedule: "Every Friday · 5:00 PM", isEnabled: false)
    ]

    var notificationsEnabled = true
    var notifyOnFinish = true
    var notifyOnInput = true
    var slackConnected = false
    var slackWorkspace = "useshoal.slack.com"

    var computerConnected = false

    var enabledRoutinesCount: Int {
        routines.filter(\.isEnabled).count
    }

    func toggleRoutine(_ id: UUID) {
        guard let index = routines.firstIndex(where: { $0.id == id }) else { return }
        routines[index].isEnabled.toggle()
        haptic()
    }

    func toggleAutomation(_ id: UUID) {
        guard let index = automations.firstIndex(where: { $0.id == id }) else { return }
        automations[index].isEnabled.toggle()
        haptic()
    }

    func addAutomation() {
        automations.insert(
            AutomationItem(
                title: "New automation",
                subtitle: "Runs when you ask it to",
                icon: "sparkles",
                isEnabled: true
            ),
            at: 0
        )
        haptic()
    }

    func addProject() {
        projects.insert(
            ProjectItem(name: "Untitled project", description: "New project", itemCount: 0),
            at: 0
        )
        haptic()
    }

    func addRoutine() {
        routines.insert(
            RoutineItem(title: "New routine", schedule: "Manual · on demand", isEnabled: true),
            at: 0
        )
        haptic()
    }
}

// MARK: - Haptics

@MainActor
func haptic(style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
    let generator = UIImpactFeedbackGenerator(style: style)
    generator.impactOccurred()
}
