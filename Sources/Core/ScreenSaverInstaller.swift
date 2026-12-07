import AppKit
import Foundation

/// 屏保安装辅助：打开屏保目录，方便用户把编译出的 .saver 拖进去。
enum ScreenSaverInstaller {
    static var screenSaversDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Screen Savers", isDirectory: true)
    }

    static func openScreenSaversDirectory() {
        try? FileManager.default.createDirectory(
            at: screenSaversDirectory, withIntermediateDirectories: true
        )
        NSWorkspace.shared.open(screenSaversDirectory)
    }

    static func openScreenSaverSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Screen-Saver-Settings.extension")!)
    }
}
