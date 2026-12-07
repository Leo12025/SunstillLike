import Foundation
import ScreenSaver

/// SunstillLike 屏保：Metal 实时渲染 30fps 动画，CG 作为回退。
final class SunstillSaverView: ScreenSaverView {
    private let renderer = RenderEngine()
    private let metalRenderer = MetalRenderEngine()
    private let startDate = Date()
    private var cachedPreferences: SharedPreferences?
    private var preferencesLoadedAt = Date.distantPast
    private var cachedImage: CGImage?
    private var cachedPosition: SolarPosition?
    private var cachedPositionMinute = -1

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
        let preferences = currentPreferences()
        let look = Look(rawValue: preferences?.look ?? "blinds") ?? .blinds
        let latitude = preferences?.latitude ?? 39.9042
        let longitude = preferences?.longitude ?? 116.4074
        let cloud = preferences?.cloudCover ?? 0

        // 太阳位置每分钟算一次即可（二分日出日落较重）
        let calendar = Calendar(identifier: .gregorian)
        let minute = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        let position: SolarPosition
        if minute != cachedPositionMinute || cachedPosition == nil {
            position = SolarEngine.position(at: now, latitude: latitude, longitude: longitude)
            cachedPosition = position
            cachedPositionMinute = minute
        } else {
            position = cachedPosition!
        }

        // 水波/雨丝/叶隙有流动动画，其余 look 静态渲染
        let animated = look == .tidal || look == .rainlight || look == .komorebi
        let elapsed = now.timeIntervalSince(startDate)

        let image: CGImage?
        if animated, let metalImage = metalRenderer.render(
            for: position, look: look, cloudCover: cloud,
            size: CGSize(width: rect.width, height: rect.height), time: elapsed
        ) {
            image = metalImage
        } else {
            image = renderer.image(
                for: position, look: look, cloudCover: cloud,
                size: CGSize(width: rect.width, height: rect.height)
            )
        }

        if let image {
            context.draw(image, in: rect)
            cachedImage = image
        } else if let cachedImage {
            context.draw(cachedImage, in: rect)
        }
    }

    override func animateOneFrame() {
        setNeedsDisplay(bounds)
    }

    private func currentPreferences() -> SharedPreferences? {
        // 每 60 秒重新读一次共享偏好，捕捉主 App 的更改
        if Date().timeIntervalSince(preferencesLoadedAt) > 60 || cachedPreferences == nil {
            cachedPreferences = SharedPreferences.load()
            preferencesLoadedAt = Date()
        }
        return cachedPreferences
    }
}
