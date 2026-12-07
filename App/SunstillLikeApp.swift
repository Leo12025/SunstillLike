import AppKit
import SwiftUI

// MARK: - 菜单栏控制器：左键弹面板，右键出传统菜单

@MainActor
final class MenuBarController: NSObject {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private let controller = WallpaperController.shared
    private var eventMonitor: Any?

    override init() {
        super.init()
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "sun.max.fill", accessibilityDescription: "SunstillLike")
            button.action = #selector(handleClick(_:))
            button.target = self
        }
        popover.contentViewController = NSHostingController(rootView: ControlPanel())
        popover.behavior = .transient
        popover.animates = true

        // 监控菜单栏区域的右键点击（button action 默认只响应左键）
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: .rightMouseDown) { [weak self] event in
            guard let self, let button = self.statusItem.button else { return }
            let buttonFrame = button.frame
            let screenFrame = button.window?.convertToScreen(buttonFrame) ?? buttonFrame
            let mouse = NSEvent.mouseLocation
            if mouse.x >= screenFrame.minX - 10, mouse.x <= screenFrame.maxX + 10,
               mouse.y >= screenFrame.minY - 10, mouse.y <= screenFrame.maxY + 10 {
                Task { @MainActor in self.showMenu() }
            }
        }
    }

    deinit {
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
    }

    @objc private func handleClick(_ sender: NSStatusBarButton) {
        togglePopover(sender)
    }

    private func togglePopover(_ sender: NSStatusBarButton) {
        if popover.isShown {
            popover.close()
        } else {
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func showMenu() {
        popover.close()
        let menu = NSMenu()
        menu.addItem(withTitle: "打开面板", action: #selector(openPanel), keyEquivalent: "o").target = self
        menu.addItem(withTitle: controller.followsSun ? "定格时间" : "跟随太阳",
                     action: #selector(toggleFollowSun), keyEquivalent: "t").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "刷新壁纸", action: #selector(refreshWallpaper), keyEquivalent: "r").target = self
        menu.addItem(withTitle: "屏保设置", action: #selector(openSaverSettings), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出 SunstillLike", action: #selector(quitApp), keyEquivalent: "q").target = self
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func openPanel() {
        if let button = statusItem.button { togglePopover(button) }
    }

    @objc private func toggleFollowSun() {
        if controller.followsSun {
            let calendar = Calendar(identifier: .gregorian)
            let minutes = Double(calendar.component(.hour, from: Date()) * 60
                               + calendar.component(.minute, from: Date()))
            controller.setTime(minutes: minutes)
        } else {
            controller.followSun()
        }
    }

    @objc private func refreshWallpaper() { controller.refreshNow() }

    @objc private func openSaverSettings() {
        ScreenSaverInstaller.openScreenSaverSettings()
    }

    @objc private func quitApp() { NSApp.terminate(nil) }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menuBarController: MenuBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Task.detached { CityStore.shared.loadIfNeeded() }

        // 跑 XCTest 时不启动壁纸与菜单栏
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        menuBarController = MenuBarController()
        WallpaperController.shared.start()
    }
}

@main
struct SunstillLikeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}
