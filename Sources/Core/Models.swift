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

/// 一个用于展示的地点。M1 只内置一个默认城市，城市库留到 P1。
struct City: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let latitude: Double
    let longitude: Double
}
