import SwiftUI
import UIKit

@main
struct ShoalBotApp: App {
    private let config = AppConfig.current

    init() {
        UIScrollView.appearance().indicatorStyle = .white
    }

    var body: some Scene {
        WindowGroup {
            RootView(config: config)
        }
    }
}
