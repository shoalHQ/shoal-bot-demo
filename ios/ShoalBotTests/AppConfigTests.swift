import XCTest
@testable import ShoalBot

final class AppConfigTests: XCTestCase {
    func testLoadsEnvironmentOverridesFromProcessEnvironment() {
        let config = AppConfig.load(
            processEnvironment: [
                "APP_ENV": "staging",
                "API_BASE_URL": "https://custom.example.com"
            ],
            infoDictionary: nil
        )

        XCTAssertEqual(config.environment, .staging)
        XCTAssertEqual(config.apiBaseURL.absoluteString, "https://custom.example.com")
    }

    func testDefaultsToDevelopmentWhenEnvironmentMissing() {
        let config = AppConfig.load(processEnvironment: [:], infoDictionary: nil)

        XCTAssertEqual(config.environment, .development)
        XCTAssertEqual(config.apiBaseURL, AppConfig.defaultBaseURL(for: .development))
    }

    func testFallsBackToDefaultURLForInvalidURL() {
        let config = AppConfig.load(
            processEnvironment: [
                "APP_ENV": "production",
                "API_BASE_URL": "not a url"
            ],
            infoDictionary: nil
        )

        XCTAssertEqual(config.environment, .production)
        XCTAssertEqual(config.apiBaseURL, AppConfig.defaultBaseURL(for: .production))
    }
}
