import AppKit
import Foundation
import SwiftUI

/// 壁纸刷新协调器。M1：默认地点北京，每分钟刷新一次，拖动滑块立即刷新。
@MainActor
final class WallpaperController: ObservableObject {
    static let shared = WallpaperController()

    @Published var time: Date = Date()
    @Published var followsSun = true
    @Published private(set) var lastError: String?

    let city = City(name: "北京", latitude: 39.9042, longitude: 116.4074)

    private let renderer = RenderEngine()
    private var timer: Timer?

    private init() {}

    var position: SolarPosition {
        SolarEngine.position(at: time, latitude: city.latitude, longitude: city.longitude)
    }

    func start() {
        refresh()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.followsSun { self.time = Date() }
                self.refresh()
            }
        }
    }

    func setTime(minutes: Double) {
        followsSun = false
        let start = Calendar(identifier: .gregorian).startOfDay(for: Date())
        time = start.addingTimeInterval(minutes * 60)
        refresh()
    }

    func followSun() {
        followsSun = true
        time = Date()
        refresh()
    }

    private func refresh() {
        let image = renderer.image(for: position, size: CGSize(width: 2560, height: 1600))
        do {
            let url = try writeToDisk(image)
            let options: [NSWorkspace.DesktopImageOptionKey: Any] = [
                .imageScaling: NSImageScaling.scaleAxesIndependently.rawValue,
                .allowClipping: false
            ]
            for screen in NSScreen.screens {
                try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: options)
            }
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func writeToDisk(_ image: CGImage) throws -> URL {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SunstillLike", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("wallpaper.png")
        let representation = NSBitmapImageRep(cgImage: image)
        guard let data = representation.representation(using: .png, properties: [:]) else {
            throw NSError(
                domain: "SunstillLike",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "PNG encoding failed"]
            )
        }
        try data.write(to: url)
        return url
    }
}
