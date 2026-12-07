import Foundation

/// 主 App 与屏保之间共享的偏好。通过 Application Support 下的 JSON 文件交换，
/// 避免依赖 App Group entitlement（免费签名下更稳妥）。
struct SharedPreferences: Codable {
    var look: String
    var cityID: String
    var cityName: String
    var latitude: Double
    var longitude: Double
    var skyMode: String
    var cloudCover: Double

    static let sharedURL: URL = {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SunstillLike", isDirectory: true)
        return directory.appendingPathComponent("shared-preferences.json")
    }()

    static func load() -> SharedPreferences? {
        guard let data = try? Data(contentsOf: sharedURL) else { return nil }
        return try? JSONDecoder().decode(SharedPreferences.self, from: data)
    }

    func save() {
        try? FileManager.default.createDirectory(
            at: SharedPreferences.sharedURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        guard let data = try? JSONEncoder().encode(self) else { return }
        try? data.write(to: SharedPreferences.sharedURL)
    }
}
