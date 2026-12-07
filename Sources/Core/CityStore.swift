import Foundation

/// 内置常用城市列表（作为缓存未就绪时的回退）。
enum CityStore {
    static let beijing = City(id: "1814991", name: "北京", country: "中国", latitude: 39.9042, longitude: 116.4074)

    static let fallback: [City] = [
        beijing,
        City(id: "1796236", name: "上海", country: "中国", latitude: 31.2304, longitude: 121.4737),
        City(id: "1809858", name: "广州", country: "中国", latitude: 23.1291, longitude: 113.2644),
        City(id: "1795565", name: "深圳", country: "中国", latitude: 22.5431, longitude: 114.0579),
        City(id: "1816670", name: "成都", country: "中国", latitude: 30.5728, longitude: 104.0668),
        City(id: "1796236", name: "杭州", country: "中国", latitude: 30.2741, longitude: 120.1551),
        City(id: "1850147", name: "东京", country: "日本", latitude: 35.6762, longitude: 139.6503),
        City(id: "1835848", name: "首尔", country: "韩国", latitude: 37.5665, longitude: 126.9780),
        City(id: "1880252", name: "新加坡", country: "新加坡", latitude: 1.3521, longitude: 103.8198),
        City(id: "2643743", name: "伦敦", country: "英国", latitude: 51.5072, longitude: -0.1276),
        City(id: "2988507", name: "巴黎", country: "法国", latitude: 48.8566, longitude: 2.3522),
        City(id: "2867714", name: "慕尼黑", country: "德国", latitude: 48.1351, longitude: 11.5820),
        City(id: "5128581", name: "纽约", country: "美国", latitude: 40.7128, longitude: -74.0060),
        City(id: "5375480", name: "旧金山", country: "美国", latitude: 37.7749, longitude: -122.4194)
    ]

    /// 完整城市库（异步加载，约 34,000 条）
    static let shared = CityDatabase()

    /// 兼容旧调用：同步搜索（需先调用 CityStore.shared.loadIfNeeded()）
    static func search(_ query: String) -> [City] {
        shared.search(query)
    }

    static func city(withID id: String) -> City? {
        shared.city(withID: id) ?? fallback.first { $0.id == id }
    }
}

/// 完整城市库：一次性加载 JSON 到内存，建立前缀索引，搜索在后台线程执行。
final class CityDatabase {
    private var cities: [City] = []
    private var index: [String: [Int]] = [:]
    private var isLoaded = false
    private let loadLock = NSLock()

    /// 首次调用时从 Bundle 加载数据（约 4MB JSON，耗时 < 200ms）
    func loadIfNeeded() {
        loadLock.lock()
        defer { loadLock.unlock() }
        guard !isLoaded else { return }

        let start = Date()
        guard let url = Bundle.main.url(forResource: "cities", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let raw = try? JSONDecoder().decode([RawCity].self, from: data) else {
            // 加载失败时用内置列表兜底
            cities = CityStore.fallback
            buildIndex()
            isLoaded = true
            return
        }

        cities = raw.map { $0.toCity() }
        buildIndex()
        isLoaded = true
        print("[CityDatabase] 加载 \(cities.count) 座城市，耗时 \(String(format: "%.0f", Date().timeIntervalSince(start) * 1000))ms")
    }

    /// 同步搜索（数据已加载后调用；仅遍历前缀索引命中的条目）
    func search(_ query: String, limit: Int = 8) -> [City] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return Array(cities.prefix(limit)) }

        let lower = trimmed.lowercased()
        var matchedIndices = Set<Int>()

        // 前缀索引：查询词的前 1-3 个字符
        for length in 1...min(3, lower.count) {
            let prefix = String(lower.prefix(length))
            if let ids = index[prefix] { matchedIndices.formUnion(ids) }
        }

        // 从候选中精确过滤（前缀匹配优先，包含匹配次之）
        var prefixMatches: [City] = []
        var containsMatches: [City] = []
        for i in matchedIndices {
            let city = cities[i]
            let fields = city.searchFields
            if fields.contains(where: { $0.hasPrefix(lower) }) {
                prefixMatches.append(city)
            } else if fields.contains(where: { $0.contains(lower) }) {
                containsMatches.append(city)
            }
            if prefixMatches.count >= limit { break }
        }
        return Array((prefixMatches + containsMatches).prefix(limit))
    }

    var count: Int { cities.count }

    func city(withID id: String) -> City? {
        cities.first { $0.id == id }
    }

    // MARK: - 索引

    private func buildIndex() {
        for (i, city) in cities.enumerated() {
            var keys = Set<String>()
            for field in city.searchFields {
                for length in 1...min(3, field.count) {
                    keys.insert(String(field.prefix(length)))
                }
            }
            for key in keys {
                index[key, default: []].append(i)
            }
        }
    }

    // MARK: - JSON 模型

    private struct RawCity: Decodable {
        let i: String
        let n: String
        let a: String
        let z: [String]
        let p: [String]
        let y: Double
        let x: Double
        let c: String
        let k: String

        func toCity() -> City {
            // 中文别名含汉字的优先作为显示名（取第一个含常用汉字的）
            let chineseAlias = z.first(where: { alias in
                alias.unicodeScalars.contains { $0.value >= 0x4E00 && $0.value <= 0x9FFF }
            })
            let displayName = chineseAlias ?? n
            var allAliases = z + p
            allAliases.append(n)
            allAliases.append(a)
            return City(
                id: i,
                name: displayName,
                country: c,
                latitude: y,
                longitude: x,
                aliases: allAliases
            )
        }
    }
}
