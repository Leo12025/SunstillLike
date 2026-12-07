import AppKit
import CoreGraphics
import Foundation

/// 把太阳位置画成墙面上的光影。M1 只实现 Blinds（百叶窗）一种 look。
struct RenderEngine {
    func image(for position: SolarPosition, size: CGSize) -> CGImage {
        let width = Int(size.width)
        let height = Int(size.height)
        let space = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!

        drawWall(context: context, width: width, height: height)

        if position.altitude > 0 {
            drawSunlight(context: context, width: width, height: height, position: position)
        } else {
            drawMoonlight(context: context, width: width, height: height)
        }

        return context.makeImage()!
    }

    // MARK: - 墙面

    private func drawWall(context: CGContext, width: Int, height: Int) {
        let colors = [
            NSColor(calibratedWhite: 0.84, alpha: 1).cgColor,
            NSColor(calibratedWhite: 0.68, alpha: 1).cgColor
        ] as CFArray
        let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: colors,
            locations: [0, 1]
        )!
        context.drawLinearGradient(
            gradient,
            start: CGPoint(x: 0, y: CGFloat(height)),
            end: CGPoint(x: 0, y: 0),
            options: []
        )

        // 轻微颗粒，避免死板的纯色块
        context.setFillColor(NSColor(calibratedWhite: 0.35, alpha: 0.035).cgColor)
        for _ in 0..<(width * height) / 1_200 {
            let x = CGFloat.random(in: 0...CGFloat(width))
            let y = CGFloat.random(in: 0...CGFloat(height))
            context.fill(CGRect(x: x, y: y, width: 1.2, height: 1.2))
        }
    }

    // MARK: - 阳光与百叶投影

    private func drawSunlight(context: CGContext, width: Int, height: Int, position: SolarPosition) {
        let rad = Double.pi / 180
        // 墙面朝正南：太阳从东南移到西南，相对角决定光斑水平偏移
        let relativeAzimuth = max(-72, min(72, position.azimuth - 180)) * rad
        let altitudeRad = max(1.0, position.altitude) * rad

        // sin 映射有界，避免低角度时 tan 把光斑推出画布
        let centerX = CGFloat(width) / 2 + CGFloat(sin(relativeAzimuth) * Double(width) * 0.28)
        let verticalProgress = min(1, position.altitude / 80)
        // 太阳越高，光斑落点越靠下
        let centerY = CGFloat(height) * CGFloat(0.72 - verticalProgress * 0.42)

        let spotWidth = CGFloat(width) * 0.38
        // 低角度时投影被拉长，但控制在画布高度 80% 以内避免裁切
        let stretch = min(0.80, 0.22 / max(0.18, sin(altitudeRad)))
        let spotHeight = CGFloat(height) * stretch

        let rect = CGRect(
            x: centerX - spotWidth / 2,
            y: centerY - spotHeight / 2,
            width: spotWidth,
            height: spotHeight
        )

        let light = lightColor(altitude: position.altitude)

        // 先画柔光晕，再叠主体光斑，避免多层叠加导致中心过曝
        for layer in (0..<5).reversed() {
            let inset = CGFloat(layer) * 10
            let alpha = 0.08 + Double(layer) * 0.01
            context.setFillColor(CGColor(
                red: light.red, green: light.green, blue: light.blue, alpha: alpha
            ))
            context.fill(rect.insetBy(dx: -inset, dy: -inset))
        }
        context.setFillColor(CGColor(
            red: light.red, green: light.green, blue: light.blue, alpha: light.alpha
        ))
        let path = CGPath(roundedRect: rect, cornerWidth: 6, cornerHeight: 6, transform: nil)
        context.addPath(path)
        context.fillPath()

        // 百叶暗条
        let slats = 15
        let spacing = rect.height / CGFloat(slats)
        context.setFillColor(CGColor(red: 0.20, green: 0.17, blue: 0.14, alpha: 0.34))
        for index in 0..<slats {
            let y = rect.minY + CGFloat(index) * spacing + spacing * 0.10
            context.fill(CGRect(x: rect.minX, y: y, width: rect.width, height: spacing * 0.46))
        }

        context.setStrokeColor(CGColor(red: 0.35, green: 0.28, blue: 0.20, alpha: 0.18))
        context.setLineWidth(2)
        context.stroke(rect)
    }

    private func drawMoonlight(context: CGContext, width: Int, height: Int) {
        let colors = [
            NSColor(calibratedRed: 0.20, green: 0.24, blue: 0.34, alpha: 1).cgColor,
            NSColor(calibratedRed: 0.11, green: 0.13, blue: 0.20, alpha: 1).cgColor
        ] as CFArray
        let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: colors,
            locations: [0, 1]
        )!
        context.drawLinearGradient(
            gradient,
            start: CGPoint(x: 0, y: CGFloat(height)),
            end: CGPoint(x: CGFloat(width), y: 0),
            options: []
        )
    }

    // MARK: - 色温

    private struct LightColor {
        let red: Double
        let green: Double
        let blue: Double
        let alpha: Double
    }

    private func lightColor(altitude: Double) -> LightColor {
        switch altitude {
        case ..<6:
            let t = max(0, altitude) / 6
            return LightColor(
                red: 1.0,
                green: 0.52 + 0.20 * t,
                blue: 0.22 + 0.34 * t,
                alpha: 0.72
            )
        case 6..<15:
            let t = (altitude - 6) / 9
            return LightColor(
                red: 1.0,
                green: 0.72 + 0.12 * t,
                blue: 0.52 + 0.22 * t,
                alpha: 0.68
            )
        default:
            let t = min(1, (altitude - 15) / 45)
            return LightColor(
                red: 1.0 - 0.06 * t,
                green: 0.84 + 0.08 * t,
                blue: 0.74 + 0.18 * t,
                alpha: 0.60
            )
        }
    }
}
