import AppKit
import CoreGraphics
import Foundation

/// 把太阳位置画成墙面上的光影。16 种 look 由「光斑形状 + 内部图案 + 颜色模式」组合而成。
struct RenderEngine {
    func image(for position: SolarPosition, look: Look = .blinds, cloudCover: Double = 0, size: CGSize) -> CGImage {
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

        drawWall(context: context, width: width, height: height, cloudCover: cloudCover)

        if position.altitude > 0 {
            drawSunlight(
                context: context, width: width, height: height,
                position: position, look: look, cloudCover: cloudCover
            )
        } else {
            drawMoonlight(context: context, width: width, height: height)
        }

        return context.makeImage()!
    }

    // MARK: - 墙面

    private func drawWall(context: CGContext, width: Int, height: Int, cloudCover: Double) {
        let brightness = 0.84 - cloudCover * 0.16
        let colors = [
            NSColor(calibratedWhite: brightness, alpha: 1).cgColor,
            NSColor(calibratedWhite: brightness - 0.16, alpha: 1).cgColor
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

        context.setFillColor(NSColor(calibratedWhite: 0.35, alpha: 0.035).cgColor)
        var noise = SeededRandom(seed: 987)
        for _ in 0..<(width * height) / 1_200 {
            let x = CGFloat(noise.next()) * CGFloat(width)
            let y = CGFloat(noise.next()) * CGFloat(height)
            context.fill(CGRect(x: x, y: y, width: 1.2, height: 1.2))
        }
    }

    // MARK: - 光斑几何

    private struct SpotGeometry {
        let rect: CGRect
        let path: CGPath
    }

    private func spotGeometry(for look: Look, position: SolarPosition, width: Int, height: Int) -> SpotGeometry {
        let rad = Double.pi / 180
        let relativeAzimuth = max(-72, min(72, position.azimuth - 180)) * rad
        let altitudeRad = max(1.0, position.altitude) * rad

        let centerX = CGFloat(width) / 2 + CGFloat(sin(relativeAzimuth) * Double(width) * 0.28)
        let verticalProgress = min(1, position.altitude / 80)
        let centerY = CGFloat(height) * CGFloat(0.72 - verticalProgress * 0.42)

        let spotWidth = CGFloat(width) * look.widthFactor
        let stretch = min(0.80, 0.22 / max(0.18, sin(altitudeRad)))
        let spotHeight = CGFloat(height) * stretch

        let rect = CGRect(
            x: centerX - spotWidth / 2,
            y: centerY - spotHeight / 2,
            width: spotWidth,
            height: spotHeight
        )

        let path: CGPath
        switch look.aperture {
        case .rect:
            path = CGPath(roundedRect: rect, cornerWidth: 6, cornerHeight: 6, transform: nil)
        case .arch:
            path = archPath(in: rect)
        case .circle:
            let side = min(rect.width, rect.height)
            path = CGPath(ellipseIn: CGRect(
                x: rect.midX - side / 2, y: rect.midY - side / 2,
                width: side, height: side
            ), transform: nil)
        case .organic:
            path = organicPath(in: rect)
        }
        return SpotGeometry(rect: rect, path: path)
    }

    private func archPath(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let radius = rect.width / 2
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - radius))
        path.addArc(
            tangent1End: CGPoint(x: rect.minX, y: rect.maxY),
            tangent2End: CGPoint(x: rect.maxX, y: rect.maxY),
            radius: radius
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.closeSubpath()
        return path
    }

    private func organicPath(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let steps = 24
        let phase = Double(rect.origin.x) * 0.01
        for i in 0...steps {
            let t = Double(i) / Double(steps) * 2 * Double.pi
            let wobble = 1 + 0.08 * sin(t * 3 + phase) + 0.05 * cos(t * 5 + phase)
            let x = rect.midX + cos(t) * rect.width / 2 * CGFloat(wobble)
            let y = rect.midY + sin(t) * rect.height / 2 * CGFloat(wobble)
            if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
            else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        path.closeSubpath()
        return path
    }

    // MARK: - 阳光

    private func drawSunlight(
        context: CGContext, width: Int, height: Int,
        position: SolarPosition, look: Look, cloudCover: Double
    ) {
        let geometry = spotGeometry(for: look, position: position, width: width, height: height)
        let rect = geometry.rect
        var light = lightColor(altitude: position.altitude, mode: look.colorMode)
        // 云量越大，光越弱越灰
        light.alpha *= 1 - cloudCover * 0.55

        // 柔光晕：多层扩大的圆角矩形，模拟光线在墙面上的散射
        for layer in (0..<5).reversed() {
            let expand = CGFloat(layer) * 14
            let haloRect = rect.insetBy(dx: -expand, dy: -expand)
            context.setFillColor(CGColor(
                red: light.red, green: light.green, blue: light.blue,
                alpha: 0.035 + Double(layer) * 0.010
            ))
            context.addPath(CGPath(roundedRect: haloRect, cornerWidth: 10 + expand / 2,
                                   cornerHeight: 10 + expand / 2, transform: nil))
            context.fillPath()
        }

        // 主体光斑 + 内部图案，统一裁剪到光斑形状内
        context.saveGState()
        context.addPath(geometry.path)
        context.clip()

        // 主体：中心实、边缘柔（径向渐变叠加）
        let colors = [
            CGColor(red: light.red, green: light.green, blue: light.blue, alpha: light.alpha),
            CGColor(red: light.red, green: light.green, blue: light.blue, alpha: light.alpha * 0.55)
        ] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let radius = max(rect.width, rect.height) / 2
            context.drawRadialGradient(
                gradient,
                startCenter: center, startRadius: 0,
                endCenter: center, endRadius: radius,
                options: []
            )
        }

        drawPattern(
            context: context, rect: rect, pattern: look.pattern,
            light: light, altitude: position.altitude
        )
        context.restoreGState()

        // 窗框描边
        context.setStrokeColor(CGColor(red: 0.35, green: 0.28, blue: 0.20, alpha: 0.16))
        context.setLineWidth(2)
        context.addPath(geometry.path)
        context.strokePath()
    }

    // MARK: - 内部图案

    private func drawPattern(
        context: CGContext, rect: CGRect, pattern: Pattern,
        light: LightColor, altitude: Double
    ) {
        let shadow = CGColor(red: 0.20, green: 0.17, blue: 0.14, alpha: 0.38)
        switch pattern {
        case .none:
            break

        case .horizontalSlats:
            let slats = 15
            let spacing = rect.height / CGFloat(slats)
            context.setFillColor(shadow)
            for i in 0..<slats {
                let y = rect.minY + CGFloat(i) * spacing + spacing * 0.10
                context.fill(CGRect(x: rect.minX, y: y, width: rect.width, height: spacing * 0.46))
            }

        case .verticalSlats:
            let panels = 7
            let spacing = rect.width / CGFloat(panels)
            context.setFillColor(shadow)
            for i in 0..<panels {
                let x = rect.minX + CGFloat(i) * spacing
                context.fill(CGRect(x: x, y: rect.minY, width: spacing * 0.32, height: rect.height))
            }

        case .diagonalSlats:
            let count = 12
            let spacing = rect.width / CGFloat(count)
            context.setFillColor(shadow)
            for i in 0..<count {
                let x = rect.minX + CGFloat(i) * spacing
                let path = CGMutablePath()
                path.move(to: CGPoint(x: x, y: rect.minY))
                path.addLine(to: CGPoint(x: x + spacing * 0.45, y: rect.minY))
                path.addLine(to: CGPoint(x: x + spacing * 0.45 + rect.height * 0.35, y: rect.maxY))
                path.addLine(to: CGPoint(x: x + rect.height * 0.35, y: rect.maxY))
                path.closeSubpath()
                context.addPath(path)
            }
            context.fillPath()

        case .leaves:
            var rng = SeededRandom(seed: 12345)
            context.setFillColor(shadow)
            for _ in 0..<90 {
                let x = rect.minX + CGFloat(rng.next()) * rect.width
                let y = rect.minY + CGFloat(rng.next()) * rect.height
                let r: CGFloat = 3 + CGFloat(rng.next()) * 11
                context.fillEllipse(in: CGRect(x: x, y: y, width: r * 1.6, height: r * 0.8))
            }

        case .waves:
            context.setStrokeColor(shadow)
            context.setLineWidth(3)
            for row in 0..<12 {
                let baseY = rect.minY + CGFloat(row) * rect.height / 12
                let path = CGMutablePath()
                for i in 0...40 {
                    let x = rect.minX + CGFloat(i) / 40 * rect.width
                    let y = baseY + sin(CGFloat(i) * 0.45 + CGFloat(row)) * 6
                    if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                    else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
                context.addPath(path)
            }
            context.strokePath()

        case .rain:
            var rng = SeededRandom(seed: 42)
            context.setStrokeColor(CGColor(red: 0.25, green: 0.30, blue: 0.38, alpha: 0.48))
            context.setLineWidth(2)
            for _ in 0..<90 {
                let x = rect.minX + CGFloat(rng.next()) * rect.width
                let y = rect.minY + CGFloat(rng.next()) * rect.height
                let length: CGFloat = 20 + CGFloat(rng.next()) * 50
                context.move(to: CGPoint(x: x, y: y))
                context.addLine(to: CGPoint(x: x - 4, y: y - length))
            }
            context.strokePath()

        case .grid:
            let cols = 6
            let rows = 4
            context.setFillColor(shadow)
            for i in 0...cols {
                let x = rect.minX + CGFloat(i) * rect.width / CGFloat(cols)
                context.fill(CGRect(x: x - 2, y: rect.minY, width: 4, height: rect.height))
            }
            for i in 0...rows {
                let y = rect.minY + CGFloat(i) * rect.height / CGFloat(rows)
                context.fill(CGRect(x: rect.minX, y: y - 2, width: rect.width, height: 4))
            }

        case .lattice:
            let spacing: CGFloat = 26
            context.setStrokeColor(shadow)
            context.setLineWidth(2.5)
            var x = rect.minX
            while x < rect.maxX {
                context.move(to: CGPoint(x: x, y: rect.minY))
                context.addLine(to: CGPoint(x: x + rect.height, y: rect.maxY))
                x += spacing
            }
            var y = rect.minY
            while y < rect.maxY {
                context.move(to: CGPoint(x: rect.minX, y: y))
                context.addLine(to: CGPoint(x: rect.maxX, y: y + rect.width))
                y += spacing
            }
            context.strokePath()

        case .prism:
            let bands = [
                CGColor(red: 1.0, green: 0.55, blue: 0.45, alpha: 0.30),
                CGColor(red: 1.0, green: 0.85, blue: 0.50, alpha: 0.30),
                CGColor(red: 0.60, green: 0.90, blue: 0.75, alpha: 0.30),
                CGColor(red: 0.55, green: 0.70, blue: 1.0, alpha: 0.30)
            ]
            let bandHeight = rect.height / CGFloat(bands.count)
            for (index, color) in bands.enumerated() {
                context.setFillColor(color)
                context.fill(CGRect(
                    x: rect.minX,
                    y: rect.minY + CGFloat(index) * bandHeight,
                    width: rect.width,
                    height: bandHeight
                ))
            }
        }
    }

    // MARK: - 夜景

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

    // MARK: - 颜色

    private struct LightColor {
        let red: Double
        let green: Double
        let blue: Double
        var alpha: Double
    }

    private func lightColor(altitude: Double, mode: ColorMode) -> LightColor {
        var base: LightColor
        switch altitude {
        case ..<6:
            let t = max(0, altitude) / 6
            base = LightColor(red: 1.0, green: 0.52 + 0.20 * t, blue: 0.22 + 0.34 * t, alpha: 0.72)
        case 6..<15:
            let t = (altitude - 6) / 9
            base = LightColor(red: 1.0, green: 0.72 + 0.12 * t, blue: 0.52 + 0.22 * t, alpha: 0.68)
        default:
            let t = min(1, (altitude - 15) / 45)
            base = LightColor(red: 1.0 - 0.06 * t, green: 0.84 + 0.08 * t, blue: 0.74 + 0.18 * t, alpha: 0.60)
        }

        switch mode {
        case .natural:
            return base
        case .copper:
            return LightColor(red: 0.92, green: 0.58, blue: 0.36, alpha: base.alpha)
        case .cool:
            return LightColor(red: 0.82, green: 0.90, blue: 1.0, alpha: base.alpha * 0.9)
        case .prism:
            return LightColor(red: 1.0, green: 0.94, blue: 0.86, alpha: base.alpha * 0.85)
        }
    }

    // MARK: - 确定性随机

    private struct SeededRandom {
        private var state: UInt64

        init(seed: UInt64) {
            state = seed == 0 ? 1 : seed
        }

        mutating func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 11) / Double(1 << 53)
        }
    }
}
