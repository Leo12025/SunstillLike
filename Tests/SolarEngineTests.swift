import XCTest

final class SolarEngineTests: XCTestCase {
    private func beijingTime(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3_600)!
        return calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour, minute: minute
        ))!
    }

    func testSummerSolsticeNoonAltitudeInBeijing() {
        let date = beijingTime(2026, 6, 21, 12)
        let position = SolarEngine.position(at: date, latitude: 39.9042, longitude: 116.4074)
        // 夏至北京正午：90 - 39.9 + 23.44 ≈ 73.5°
        XCTAssertEqual(position.altitude, 73.5, accuracy: 2.0)
        XCTAssertEqual(position.azimuth, 180, accuracy: 18.0)
    }

    func testWinterSolsticeNoonAltitudeInBeijing() {
        let date = beijingTime(2026, 12, 21, 12)
        let position = SolarEngine.position(at: date, latitude: 39.9042, longitude: 116.4074)
        // 冬至北京正午：90 - 39.9 - 23.44 ≈ 26.7°
        XCTAssertEqual(position.altitude, 26.7, accuracy: 2.0)
    }

    func testMidnightIsBelowHorizon() {
        let date = beijingTime(2026, 6, 21, 0)
        let position = SolarEngine.position(at: date, latitude: 39.9042, longitude: 116.4074)
        XCTAssertLessThan(position.altitude, 0)
    }

    func testSunriseAndSunsetAreOrderedAndRealistic() throws {
        let date = beijingTime(2026, 6, 21, 12)
        let position = SolarEngine.position(at: date, latitude: 39.9042, longitude: 116.4074)
        let sunrise = try XCTUnwrap(position.sunrise)
        let sunset = try XCTUnwrap(position.sunset)
        XCTAssertLessThan(sunrise, sunset)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3_600)!
        let riseHour = calendar.component(.hour, from: sunrise)
        let setHour = calendar.component(.hour, from: sunset)
        // 北京夏至日出约 04:45，日落约 19:47
        XCTAssertEqual(riseHour, 4, accuracy: 1)
        XCTAssertEqual(setHour, 19, accuracy: 1)
    }
}
