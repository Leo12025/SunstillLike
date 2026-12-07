import Foundation

/// 基于 Meeus / SunCalc 近似的太阳位置计算。误差约 1 分钟，足够驱动壁纸光影。
enum SolarEngine {
    /// 日出日落按太阳上边缘接触地平线计算（含大气折射修正）。
    static let sunRadius = 0.833

    static func position(at date: Date, latitude: Double, longitude: Double) -> SolarPosition {
        let (altitude, azimuth) = altitudeAzimuth(at: date, latitude: latitude, longitude: longitude)
        let dayStart = Calendar(identifier: .gregorian).startOfDay(for: date)
        let (sunrise, sunset) = sunEvents(on: dayStart, latitude: latitude, longitude: longitude)
        return SolarPosition(altitude: altitude, azimuth: azimuth, sunrise: sunrise, sunset: sunset)
    }

    // MARK: - 核心天文计算

    private static func julianDay(_ date: Date) -> Double {
        date.timeIntervalSince1970 / 86_400.0 + 2_440_587.5
    }

    private static func altitudeAzimuth(at date: Date, latitude: Double, longitude: Double) -> (Double, Double) {
        let jd = julianDay(date)
        let n = jd - 2_451_545.0
        let rad = Double.pi / 180

        // 几何平黄经与平近点角（黄经修正项为度数，需转弧度后再相加）
        let L = (280.460 + 0.9856474 * n).truncatingRemainder(dividingBy: 360) * rad
        let g = (357.528 + 0.9856003 * n).truncatingRemainder(dividingBy: 360) * rad
        let lambda = L + (1.915 * sin(g) + 0.020 * sin(2 * g)) * rad
        let epsilon = (23.439 - 0.0000004 * n) * rad

        // 赤经赤纬
        let ra = atan2(cos(epsilon) * sin(lambda), cos(lambda))
        let dec = asin(sin(epsilon) * sin(lambda))

        // 格林尼治平恒星时 → 本地恒星时（东经为正），归一化到 0...2π
        let gmstHours = (18.697_374_558 + 24.065_709_824_419_08 * n).truncatingRemainder(dividingBy: 24)
        var lst = (gmstHours * 15 * rad + longitude * rad).truncatingRemainder(dividingBy: 2 * Double.pi)
        if lst < 0 { lst += 2 * Double.pi }

        var hourAngle = lst - ra
        while hourAngle > Double.pi { hourAngle -= 2 * Double.pi }
        while hourAngle < -Double.pi { hourAngle += 2 * Double.pi }

        let phi = latitude * rad
        let sinAlt = sin(phi) * sin(dec) + cos(phi) * cos(dec) * cos(hourAngle)
        let altitude = asin(max(-1, min(1, sinAlt))) / rad

        // atan2 结果从正南起算，减 π 转为从正北顺时针
        var azimuth = (atan2(
            sin(hourAngle),
            cos(hourAngle) * sin(phi) - tan(dec) * cos(phi)
        ) - Double.pi) / rad
        azimuth = (azimuth + 360).truncatingRemainder(dividingBy: 360)
        return (altitude, azimuth)
    }

    // MARK: - 日出日落：10 分钟采样 + 二分细化

    private static func sunEvents(on dayStart: Date, latitude: Double, longitude: Double) -> (Date?, Date?) {
        let step = 600.0
        let total = 24.0 * 3_600.0
        var rise: Date?
        var set: Date?
        var previous = dayStart
        var previousAltitude = altitudeAzimuth(at: previous, latitude: latitude, longitude: longitude).0

        var t = step
        while t <= total {
            let current = dayStart.addingTimeInterval(t)
            let altitude = altitudeAzimuth(at: current, latitude: latitude, longitude: longitude).0
            if previousAltitude < -sunRadius, altitude >= -sunRadius {
                rise = refine(previous, current, latitude: latitude, longitude: longitude)
            }
            if previousAltitude >= -sunRadius, altitude < -sunRadius {
                set = refine(previous, current, latitude: latitude, longitude: longitude)
            }
            previous = current
            previousAltitude = altitude
            t += step
        }
        return (rise, set)
    }

    /// 二分求 altitude == -sunRadius 的时刻。不假设上升或下降方向。
    private static func refine(_ a: Date, _ b: Date, latitude: Double, longitude: Double) -> Date {
        var lo = a
        var hi = b
        let loValue = altitudeAzimuth(at: lo, latitude: latitude, longitude: longitude).0 + sunRadius
        let loIsNegative = loValue < 0

        for _ in 0..<24 {
            let mid = lo.addingTimeInterval(hi.timeIntervalSince(lo) / 2)
            let value = altitudeAzimuth(at: mid, latitude: latitude, longitude: longitude).0 + sunRadius
            if (value < 0) == loIsNegative {
                lo = mid
            } else {
                hi = mid
            }
        }
        return lo.addingTimeInterval(hi.timeIntervalSince(lo) / 2)
    }
}
