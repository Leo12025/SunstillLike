import Foundation
import ScreenSaver

/// SunstillLike 屏保：复用主 App 的太阳算法与渲染引擎，跟随真实时间。
final class SunstillSaverView: ScreenSaverView {
    private let renderer = RenderEngine()
    private var lastRenderedMinute = -1
    private var cachedPreferences: SharedPreferences?
    private var preferencesLoadedAt = Date.distantPast

    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        animationTimeInterval = 1.0 / 30.0
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ rect: NSRect) {
        super.draw(rect)
        guard let context = NSGraphicsContext.current?.cgContext else { return }

        let now = Date()
        let calendar = Calendar(identifier: .gregorian)
        let minute = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)

        let preferences = currentPreferences()
        let needsRedraw = minute != lastRenderedMinute || cachedPreferences?.look != preferences?.look

        if needsRedraw {
            let look = Look(rawValue: preferences?.look ?? "blinds") ?? .blinds
            let latitude = preferences?.latitude ?? 39.9042
            let longitude = preferences?.longitude ?? 116.4074
            let position = SolarEngine.position(at: now, latitude: latitude, longitude: longitude)
            let cloud = preferences?.cloudCover ?? 0

            let image = renderer.image(
                for: position,
                look: look,
                cloudCover: cloud,
                size: CGSize(width: rect.width, height: rect.height)
            )
            context.draw(image, in: rect)
            lastImage = image
            lastRenderedMinute = minute
            cachedPreferences = preferences
        } else if let image = lastImage {
            context.draw(image, in: rect)
        }
    }

    override func animateOneFrame() {
        // 每分钟才真正重绘一次，其余帧由系统复用缓存
        setNeedsDisplay(bounds)
    }

    private var lastImage: CGImage?

    private func currentPreferences() -> SharedPreferences? {
        // 每 60 秒重新读一次共享偏好，捕捉主 App 的更改
        if Date().timeIntervalSince(preferencesLoadedAt) > 60 || cachedPreferences == nil {
            cachedPreferences = SharedPreferences.load()
            preferencesLoadedAt = Date()
        }
        return cachedPreferences
    }
}
