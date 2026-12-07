import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // 跑 XCTest 时宿主 App 会被拉起，此时不要真的改壁纸
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        WallpaperController.shared.start()
    }
}

@main
struct SunstillLikeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("SunstillLike", systemImage: "sun.max") {
            ControlPanel()
        }
        .menuBarExtraStyle(.window)
    }
}
