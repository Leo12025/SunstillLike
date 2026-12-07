import Foundation

/// 16 种光影外观。每一种由「光斑形状 + 内部图案 + 颜色倾向」组合而成。
enum Look: String, CaseIterable, Identifiable {
    case olive, blinds, prism, suncatcher
    case arch, komorebi, tidal, rainlight
    case copper, opaline, jali, shoji
    case glassblock, porthole, ribbon, shutters

    var id: String { rawValue }

    var label: String {
        switch self {
        case .olive: return "Olive"
        case .blinds: return "Blinds"
        case .prism: return "Prism"
        case .suncatcher: return "Suncatcher"
        case .arch: return "Arch"
        case .komorebi: return "Komorebi"
        case .tidal: return "Tidal"
        case .rainlight: return "Rainlight"
        case .copper: return "Copper"
        case .opaline: return "Opaline"
        case .jali: return "Jali"
        case .shoji: return "Shoji"
        case .glassblock: return "Glassblock"
        case .porthole: return "Porthole"
        case .ribbon: return "Ribbon"
        case .shutters: return "Shutters"
        }
    }

    /// 光斑外形
    var aperture: Aperture {
        switch self {
        case .arch: return .arch
        case .porthole, .suncatcher, .komorebi: return .circle
        case .olive, .tidal: return .organic
        default: return .rect
        }
    }

    /// 光斑内部的投影图案
    var pattern: Pattern {
        switch self {
        case .olive, .komorebi: return .leaves
        case .blinds: return .horizontalSlats
        case .shutters: return .verticalSlats
        case .prism: return .prism
        case .suncatcher: return .prism
        case .arch: return .none
        case .tidal: return .waves
        case .rainlight: return .rain
        case .copper: return .none
        case .opaline: return .none
        case .jali: return .lattice
        case .shoji, .glassblock: return .grid
        case .porthole: return .none
        case .ribbon: return .diagonalSlats
        }
    }

    /// 颜色模式
    var colorMode: ColorMode {
        switch self {
        case .prism, .suncatcher: return .prism
        case .copper: return .copper
        case .opaline: return .cool
        case .tidal, .rainlight: return .cool
        default: return .natural
        }
    }

    /// 光斑尺寸系数（相对画布宽度）
    var widthFactor: CGFloat {
        switch self {
        case .porthole, .suncatcher: return 0.26
        case .arch: return 0.32
        case .komorebi, .olive: return 0.48
        case .ribbon: return 0.46
        default: return 0.38
        }
    }
}

enum Aperture {
    case rect, arch, circle, organic
}

enum Pattern {
    case none, horizontalSlats, verticalSlats, diagonalSlats, leaves, waves, rain, grid, lattice, prism
}

enum ColorMode {
    case natural, prism, copper, cool
}
