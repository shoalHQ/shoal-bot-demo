import Foundation

enum AppEnvironment: String, CaseIterable, Sendable {
    case development
    case staging
    case production

    var displayName: String {
        rawValue.capitalized
    }
}

struct AppConfig: Sendable, Equatable {
    let environment: AppEnvironment
    let apiBaseURL: URL
    let bundleIdentifier: String
    let appVersion: String
    let buildNumber: String

    init(
        environment: AppEnvironment,
        apiBaseURL: URL,
        bundleIdentifier: String = Bundle.main.bundleIdentifier ?? "com.useshoal.demo",
        appVersion: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0",
        buildNumber: String = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
    ) {
        self.environment = environment
        self.apiBaseURL = apiBaseURL
        self.bundleIdentifier = bundleIdentifier
        self.appVersion = appVersion
        self.buildNumber = buildNumber
    }

    static var current: AppConfig {
        load(processEnvironment: ProcessInfo.processInfo.environment, infoDictionary: Bundle.main.infoDictionary)
    }

    static func load(
        processEnvironment: [String: String],
        infoDictionary: [String: Any]? = nil
    ) -> AppConfig {
        let envString = processEnvironment["APP_ENV"]
            ?? infoDictionary?["APP_ENV"] as? String
            ?? AppEnvironment.development.rawValue
        let environment = AppEnvironment(rawValue: envString.lowercased()) ?? .development

        let defaultBaseURL = defaultBaseURL(for: environment)
        let rawURL = processEnvironment["API_BASE_URL"]
            ?? infoDictionary?["API_BASE_URL"] as? String
            ?? defaultBaseURL.absoluteString
        let baseURL = validatedURL(rawURL) ?? defaultBaseURL

        let bundleId = infoDictionary?["CFBundleIdentifier"] as? String
            ?? Bundle.main.bundleIdentifier
            ?? "com.useshoal.demo"
        let version = infoDictionary?["CFBundleShortVersionString"] as? String
            ?? Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
            ?? "0.1.0"
        let build = infoDictionary?["CFBundleVersion"] as? String
            ?? Bundle.main.infoDictionary?["CFBundleVersion"] as? String
            ?? "1"

        return AppConfig(
            environment: environment,
            apiBaseURL: baseURL,
            bundleIdentifier: bundleId,
            appVersion: version,
            buildNumber: build
        )
    }

    static func defaultBaseURL(for environment: AppEnvironment) -> URL {
        switch environment {
        case .development:
            URL(string: "http://localhost:8787")!
        case .staging:
            URL(string: "https://staging-api.shoalbot.app")!
        case .production:
            URL(string: "https://api.shoalbot.app")!
        }
    }

    private static func validatedURL(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host,
              !host.isEmpty
        else {
            return nil
        }
        return url
    }
}
