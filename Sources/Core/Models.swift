import Foundation

/// 太阳在某地点某时刻的位置，以及当天的日出日落。
struct SolarPosition {
    /// 太阳高度角（度）。负值表示在地平线以下。
    let altitude: Double
    /// 太阳方位角（度），从正北起顺时针。
    let azimuth: Double
    let sunrise: Date?
    let sunset: Date?
}

/// 天空模式：跟随真实云量，或强制晴/阴。
enum SkyMode: String, CaseIterable, Identifiable {
    case live, clear, overcast

    var id: String { rawValue }

    var label: String {
        switch self {
        case .live: return "真实云量"
        case .clear: return "晴朗"
        case .overcast: return "阴天"
        }
    }
}

/// 一个地点。内置城市列表见 CityStore。
struct City: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let country: String
    let latitude: Double
    let longitude: Double
    /// 搜索用的别名（中文名、拼音、原始名等）
    var aliases: [String] = []

    var displayName: String { "\(name), \(country)" }

    var searchFields: [String] {
        var fields = [name, name.lowercased(), country, country.lowercased()]
        for alias in aliases {
            fields.append(alias)
            fields.append(alias.lowercased())
        }
        return fields
    }
}
