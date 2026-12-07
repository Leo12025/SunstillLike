import AppKit
import CoreGraphics
import Foundation
import Metal
import simd

/// Metal 实时渲染后端。用 compute shader 每帧生成光影，比 CG 路径更顺滑。
/// 如果设备不支持 Metal，调用方应回退到 RenderEngine。
final class MetalRenderEngine {
    private let device: MTLDevice?
    private let commandQueue: MTLCommandQueue?
    private let pipelineState: MTLComputePipelineState?
    private let functionName = "renderLight"

    /// 参数内存布局必须与 shader 里的 LightParams 一致（6 个 float4 = 96 字节）
    private struct LightParams {
        var resolution: SIMD4<Float> = .zero  // xy = 尺寸
        var spotCenter: SIMD4<Float> = .zero  // xy = 中心
        var spotSize: SIMD4<Float> = .zero    // xy = 大小
        var lightColor: SIMD4<Float> = .zero
        var extras: SIMD4<Float> = .zero      // cloud, altitude, azimuth, time
        var modes: SIMD4<Float> = .zero       // pattern, aperture
    }

    var isAvailable: Bool { pipelineState != nil }

    init() {
        device = MTLCreateSystemDefaultDevice()
        commandQueue = device?.makeCommandQueue()
        if let device, let library = device.makeDefaultLibrary(),
           let function = library.makeFunction(name: functionName) {
            pipelineState = try? device.makeComputePipelineState(function: function)
        } else {
            pipelineState = nil
        }
    }

    /// 同步渲染一帧（用于壁纸）。返回 CGImage。
    func render(
        for position: SolarPosition,
        look: Look,
        cloudCover: Double,
        size: CGSize,
        time: TimeInterval = 0
    ) -> CGImage? {
        guard let device, let commandQueue, let pipelineState else { return nil }

        let width = Int(size.width)
        let height = Int(size.height)
        guard width > 0, height > 0 else { return nil }

        let textureDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        textureDescriptor.usage = [.shaderWrite, .shaderRead]
        guard let texture = device.makeTexture(descriptor: textureDescriptor) else { return nil }

        var params = makeParams(for: position, look: look, cloudCover: cloudCover, size: size, time: time)
        guard let buffer = device.makeBuffer(bytes: &params, length: MemoryLayout<LightParams>.size, options: .storageModeShared),
              let commandBuffer = commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeComputeCommandEncoder() else { return nil }

        encoder.setComputePipelineState(pipelineState)
        encoder.setTexture(texture, index: 0)
        encoder.setBuffer(buffer, offset: 0, index: 0)

        let threadgroup = MTLSize(width: 16, height: 16, depth: 1)
        let grid = MTLSize(
            width: (width + threadgroup.width - 1) / threadgroup.width,
            height: (height + threadgroup.height - 1) / threadgroup.height,
            depth: 1
        )
        encoder.dispatchThreads(grid, threadsPerThreadgroup: threadgroup)
        encoder.endEncoding()
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        return image(from: texture)
    }

    // MARK: - 参数

    private func makeParams(
        for position: SolarPosition, look: Look,
        cloudCover: Double, size: CGSize, time: TimeInterval
    ) -> LightParams {
        let rad = Double.pi / 180
        let relAz = max(-72, min(72, position.azimuth - 180)) * rad
        let centerX = 0.5 + sin(relAz) * 0.28
        let verticalProgress = min(1, position.altitude / 80)
        let centerY = 0.72 - verticalProgress * 0.42
        let stretch = min(0.8, 0.22 / max(0.18, sin(max(1, position.altitude) * rad)))
        let spotWidth = look.widthFactor

        let (r, g, b, a) = colorComponents(altitude: position.altitude, mode: look.colorMode)

        var params = LightParams()
        params.resolution = SIMD4(Float(size.width), Float(size.height), 0, 0)
        params.spotCenter = SIMD4(Float(centerX), Float(centerY), 0, 0)
        params.spotSize = SIMD4(Float(spotWidth), Float(stretch), 0, 0)
        params.lightColor = SIMD4(Float(r), Float(g), Float(b), Float(a * (1 - cloudCover * 0.55)))
        params.extras = SIMD4(Float(cloudCover), Float(position.altitude), Float(position.azimuth), Float(time))
        params.modes = SIMD4(Float(patternCode(look.pattern)), Float(apertureCode(look.aperture)), 0, 0)
        return params
    }

    private func patternCode(_ pattern: Pattern) -> Int {
        switch pattern {
        case .none, .horizontalSlats, .diagonalSlats, .verticalSlats: return 1
        case .leaves: return 2
        case .waves: return 3
        case .rain: return 3
        case .grid, .lattice: return 4
        case .prism: return 5
        }
    }

    private func apertureCode(_ aperture: Aperture) -> Int {
        switch aperture {
        case .rect: return 0
        case .arch: return 1
        case .circle: return 2
        case .organic: return 3
        }
    }

    private func colorComponents(altitude: Double, mode: ColorMode) -> (Double, Double, Double, Double) {
        var r = 1.0, g = 0.8, b = 0.6, a = 0.65
        if altitude < 6 {
            let t = max(0, altitude) / 6
            g = 0.52 + 0.20 * t; b = 0.22 + 0.34 * t; a = 0.72
        } else if altitude < 15 {
            let t = (altitude - 6) / 9
            g = 0.72 + 0.12 * t; b = 0.52 + 0.22 * t; a = 0.68
        } else {
            let t = min(1, (altitude - 15) / 45)
            r = 1.0 - 0.06 * t; g = 0.84 + 0.08 * t; b = 0.74 + 0.18 * t; a = 0.60
        }
        switch mode {
        case .copper: (r, g, b) = (0.92, 0.58, 0.36)
        case .cool: (r, g, b) = (0.82, 0.90, 1.0); a *= 0.9
        case .prism: (r, g, b) = (1.0, 0.94, 0.86); a *= 0.85
        case .natural: break
        }
        return (r, g, b, a)
    }

    // MARK: - 纹理转 CGImage

    private func image(from texture: MTLTexture) -> CGImage? {
        let width = texture.width, height = texture.height
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
        texture.getBytes(&pixels, bytesPerRow: bytesPerRow, from: MTLRegion(
            origin: MTLOrigin(x: 0, y: 0, z: 0),
            size: MTLSize(width: width, height: height, depth: 1)
        ), mipmapLevel: 0)

        let cs = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: &pixels, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: bytesPerRow,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let image = context.makeImage() else { return nil }
        return image
    }
}
