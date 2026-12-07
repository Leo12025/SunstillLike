import AppKit
import CoreLocation
import Foundation
import ServiceManagement
import SwiftUI

/// 壁纸刷新协调器。负责：偏好持久化、定时刷新、全屏暂停、位置、开机自启。
@MainActor
final class WallpaperController: ObservableObject {
    static let shared = WallpaperController()

    // MARK: - 用户可见状态
    @Published var time: Date = Date()
    @Published var followsSun = true
    @Published var look: Look = .blinds
    @Published var skyMode: SkyMode = .clear
    @Published var city: City = CityStore.beijing {
        didSet { savePreferences() }
    }
    @Published var cityQuery = ""
    @Published var isUsingCurrentLocation = false
    @Published var isPausedForFullScreen = false
    @Published var launchAtLogin = false
    @Published private(set) var lastError: String?
    @Published private(set) var cloudCover: Double = 0

    private let renderer = RenderEngine()
    private let metalRenderer = MetalRenderEngine()
    private let weatherService = WeatherService.shared
    private let locationManager = CLLocationManager()
    private var timer: Timer?
    private var fullScreenObserver: NSObjectProtocol?
    private let defaults = UserDefaults.standard

    private enum Keys {
        static let cityID = "cityID"
        static let look = "look"
        static let skyMode = "skyMode"
        static let useCurrentLocation = "useCurrentLocation"
    }

    private init() {
        loadPreferences()
        locationManager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
    }

    // MARK: - 计算属性

    var position: SolarPosition {
        SolarEngine.position(at: time, latitude: city.latitude, longitude: city.longitude)
    }

    var statusText: String {
        if isPausedForFullScreen { return "全屏中 · 已暂停" }
        if followsSun { return "跟随太阳" }
        return "时间已定格"
    }

    // MARK: - 生命周期

    func start() {
        Task { await refresh() }
        startTimer()
        observeFullScreen()
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.followsSun { self.time = Date() }
                await self.refresh()
            }
        }
    }

    /// UI 里手动触发的刷新（不改变时间等状态）
    func refreshNow() {
        Task { await refresh() }
    }

    // MARK: - 用户操作

    func setTime(minutes: Double) {
        followsSun = false
        let start = Calendar(identifier: .gregorian).startOfDay(for: Date())
        time = start.addingTimeInterval(minutes * 60)
        Task { await refresh() }
    }

    func followSun() {
        followsSun = true
        time = Date()
        Task { await refresh() }
    }

    func setLook(_ newLook: Look) {
        look = newLook
        savePreferences()
        Task { await refresh() }
    }

    func setSkyMode(_ mode: SkyMode) {
        skyMode = mode
        savePreferences()
        Task { await refresh() }
    }

    func selectCity(_ selected: City) {
        city = selected
        isUsingCurrentLocation = false
        savePreferences()
        Task { await refresh() }
    }

    func useCurrentLocation() {
        isUsingCurrentLocation = true
        savePreferences()
        requestLocation()
    }

    func setLaunchAtLogin(_ enabled: Bool) async {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try await SMAppService.mainApp.unregister()
            }
            launchAtLogin = enabled
        } catch {
            lastError = "开机自启设置失败: \(error.localizedDescription)"
        }
    }

    func syncLaunchAtLoginStatus() {
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    // MARK: - 刷新

    private func refresh() async {
        guard !isPausedForFullScreen else { return }

        // Live 模式才请求 MET Norway（内部按小时缓存）；其它模式不联网
        var effectiveCloud: Double
        switch skyMode {
        case .clear: effectiveCloud = 0
        case .overcast: effectiveCloud = 0.9
        case .live:
            let value = await weatherService.cloudCover(
                latitude: city.latitude, longitude: city.longitude
            )
            if abs(value - cloudCover) > 0.01 {
                cloudCover = value
                savePreferences()
            }
            effectiveCloud = value
        }

        // 每屏独立光照：按屏幕序号给方位角一个微小偏移，并匹配该屏实际像素尺寸
        let screens = NSScreen.screens
        let options: [NSWorkspace.DesktopImageOptionKey: Any] = [
            .imageScaling: NSImageScaling.scaleAxesIndependently.rawValue,
            .allowClipping: false
        ]
        do {
            for (index, screen) in screens.enumerated() {
                let shifted = shiftedPosition(position, forScreen: index, of: screens.count)
                let pixelSize = screenPixelSize(screen)

                let image = metalRenderer.render(
                    for: shifted, look: look, cloudCover: effectiveCloud, size: pixelSize
                ) ?? renderer.image(
                    for: shifted, look: look, cloudCover: effectiveCloud, size: pixelSize
                )
                let url = try writeToDisk(image, suffix: screens.count > 1 ? "-\(index)" : "")
                try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: options)
            }
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// 多屏时给每屏一个方位偏移（中心屏为 0，左右各 ±12°），模拟不同朝向的墙面
    private func shiftedPosition(_ position: SolarPosition, forScreen index: Int, of total: Int) -> SolarPosition {
        guard total > 1 else { return position }
        let center = Double(total - 1) / 2
        let offset = (Double(index) - center) * 12
        return SolarPosition(
            altitude: position.altitude,
            azimuth: (position.azimuth + offset + 360).truncatingRemainder(dividingBy: 360),
            sunrise: position.sunrise,
            sunset: position.sunset
        )
    }

    private func screenPixelSize(_ screen: NSScreen) -> CGSize {
        let scale = screen.backingScaleFactor
        return CGSize(
            width: max(800, screen.frame.width * scale),
            height: max(500, screen.frame.height * scale)
        )
    }

    var lastWeatherUpdate: Date? {
        weatherService.lastFetchDate()
    }

    // MARK: - 全屏检测

    private func observeFullScreen() {
        fullScreenObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            else { return }
            Task { @MainActor in
                self?.checkFullScreen(for: app)
            }
        }
    }

    private func checkFullScreen(for app: NSRunningApplication) {
        let isFullScreen = isAppInFullScreen(app)
        if isFullScreen != isPausedForFullScreen {
            isPausedForFullScreen = isFullScreen
            if !isFullScreen { Task { await refresh() } }
        }
    }

    /// 通过 CGWindowList 检查是否有覆盖整个主屏的无边框窗口。
    private func isAppInFullScreen(_ app: NSRunningApplication) -> Bool {
        let pid = app.processIdentifier
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return false }
        guard let screenFrame = NSScreen.main?.frame else { return false }

        return windows.contains { window in
            guard let ownerPID = window[kCGWindowOwnerPID as String] as? Int,
                  ownerPID == pid,
                  let bounds = window[kCGWindowBounds as String] as? [String: Any],
                  let width = bounds["Width"] as? CGFloat,
                  let height = bounds["Height"] as? CGFloat,
                  let layer = window[kCGWindowLayer as String] as? Int,
                  layer == 0 else { return false }
            return width >= screenFrame.width - 2 && height >= screenFrame.height - 2
        }
    }

    // MARK: - 定位

    private func requestLocation() {
        switch locationManager.authorizationStatus {
        case .notDetermined:
            locationManager.delegate = locationDelegate
            locationManager.requestWhenInUseAuthorization()
        case .authorized, .authorizedAlways:
            locationManager.delegate = locationDelegate
            locationManager.requestLocation()
        default:
            lastError = "定位权限未开启，请在系统设置中允许"
        }
    }

    private lazy var locationDelegate: LocationDelegate = {
        let delegate = LocationDelegate()
        delegate.onLocation = { [weak self] location in
            Task { @MainActor in
                guard let self else { return }
                self.city = City(
                    id: "current",
                    name: "当前位置",
                    country: "",
                    latitude: location.coordinate.latitude,
                    longitude: location.coordinate.longitude
                )
                Task { await self.refresh() }
            }
        }
        delegate.onError = { [weak self] message in
            Task { @MainActor in self?.lastError = message }
        }
        return delegate
    }()

    // MARK: - 偏好持久化

    private func loadPreferences() {
        if let id = defaults.string(forKey: Keys.cityID), let savedCity = CityStore.city(withID: id) {
            city = savedCity
        }
        if let raw = defaults.string(forKey: Keys.look), let savedLook = Look(rawValue: raw) {
            look = savedLook
        }
        if let raw = defaults.string(forKey: Keys.skyMode), let savedMode = SkyMode(rawValue: raw) {
            skyMode = savedMode
        }
        isUsingCurrentLocation = defaults.bool(forKey: Keys.useCurrentLocation)
        syncLaunchAtLoginStatus()
    }

    private func savePreferences() {
        defaults.set(city.id, forKey: Keys.cityID)
        defaults.set(look.rawValue, forKey: Keys.look)
        defaults.set(skyMode.rawValue, forKey: Keys.skyMode)
        defaults.set(isUsingCurrentLocation, forKey: Keys.useCurrentLocation)

        // 同步给屏保（免费签名下不用 App Group，直接写共享 JSON）
        let shared = SharedPreferences(
            look: look.rawValue,
            cityID: city.id,
            cityName: city.name,
            latitude: city.latitude,
            longitude: city.longitude,
            skyMode: skyMode.rawValue,
            cloudCover: cloudCover
        )
        shared.save()
    }

    // MARK: - 图片落盘

    private func writeToDisk(_ image: CGImage, suffix: String = "") throws -> URL {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SunstillLike", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("wallpaper\(suffix).png")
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

// MARK: - CLLocationManagerDelegate

private final class LocationDelegate: NSObject, CLLocationManagerDelegate {
    var onLocation: ((CLLocation) -> Void)?
    var onError: ((String) -> Void)?

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        if let location = locations.last { onLocation?(location) }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        onError?("定位失败: \(error.localizedDescription)")
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorized || manager.authorizationStatus == .authorizedAlways {
            manager.requestLocation()
        }
    }
}
