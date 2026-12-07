import Foundation

/// MET Norway locationforecast 云量服务。
/// 隐私：请求前把坐标粗化到约 10km；仅在 Live 模式下调用；每小时最多一次；失败时用缓存降级。
final class WeatherService {
    static let shared = WeatherService()

    private let session: URLSession
    private let fileManager = FileManager.default
    private let cacheURL: URL
    private let ttl: TimeInterval = 3600

    private struct Cache: Codable {
        let cloudCover: Double
        let fetchedAt: Date
        let latitude: Double
        let longitude: Double
    }

    init(session: URLSession = .shared) {
        self.session = session
        let directory = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SunstillLike", isDirectory: true)
        self.cacheURL = directory.appendingPathComponent("cloud.json")
    }

    /// 返回当前云量 0...1。Live 模式下最多每小时请求一次，失败则返回上次缓存或 0。
    func cloudCover(latitude: Double, longitude: Double, forceRefresh: Bool = false) async -> Double {
        if let cached = readCache(),
           Date().timeIntervalSince(cached.fetchedAt) < ttl,
           !forceRefresh,
           isSameRoundedLocation(cached, latitude: latitude, longitude: longitude) {
            return cached.cloudCover
        }

        do {
            let value = try await fetch(latitude: latitude, longitude: longitude)
            writeCache(Cache(
                cloudCover: value,
                fetchedAt: Date(),
                latitude: rounded(latitude),
                longitude: rounded(longitude)
            ))
            return value
        } catch {
            // 网络失败：用旧缓存（即使过期）降级，再不行按晴天处理
            return readCache()?.cloudCover ?? 0
        }
    }

    /// 缓存的抓取时间，供 UI 显示。
    func lastFetchDate() -> Date? {
        readCache()?.fetchedAt
    }

    // MARK: - 网络

    private func fetch(latitude: Double, longitude: Double) async throws -> Double {
        let lat = rounded(latitude)
        let lon = rounded(longitude)
        guard let url = URL(string:
            "https://api.met.no/weatherapi/locationforecast/2.0/compact?lat=\(lat)&lon=\(lon)"
        ) else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        // MET 要求 User-Agent 标识应用并提供联系方式
        request.setValue(
            "SunstillLike/0.2 (https://github.com/; personal-use macOS wallpaper)",
            forHTTPHeaderField: "User-Agent"
        )

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        let decoded = try JSONDecoder().decode(METResponse.self, from: data)
        let percent = decoded.properties.timeseries.first?.data.instant.details.cloudAreaFraction ?? 0
        return min(1, max(0, percent / 100))
    }

    // MARK: - 缓存

    private func readCache() -> Cache? {
        guard let data = try? Data(contentsOf: cacheURL) else { return nil }
        return try? JSONDecoder().decode(Cache.self, from: data)
    }

    private func writeCache(_ cache: Cache) {
        try? fileManager.createDirectory(
            at: cacheURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        guard let data = try? JSONEncoder().encode(cache) else { return }
        try? data.write(to: cacheURL)
    }

    private func isSameRoundedLocation(_ cache: Cache, latitude: Double, longitude: Double) -> Bool {
        abs(cache.latitude - rounded(latitude)) < 0.001
            && abs(cache.longitude - rounded(longitude)) < 0.001
    }

    /// 约 0.1° ≈ 11km，保护隐私
    private func rounded(_ value: Double) -> Double {
        (value * 10).rounded() / 10
    }
}

// MARK: - MET Norway JSON 模型

private struct METResponse: Decodable {
    let properties: Properties

    struct Properties: Decodable {
        let timeseries: [TimeEntry]
    }

    struct TimeEntry: Decodable {
        let data: Data

        struct Data: Decodable {
            let instant: Instant

            struct Instant: Decodable {
                let details: Details

                struct Details: Decodable {
                    let cloudAreaFraction: Double

                    enum CodingKeys: String, CodingKey {
                        case cloudAreaFraction = "cloud_area_fraction"
                    }
                }
            }
        }
    }
}
