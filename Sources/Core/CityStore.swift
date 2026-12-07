import Foundation

/// 内置常用城市列表。M1 阶段不接入完整 GeoNames 库，先用精选城市覆盖主要时区。
/// 后续 P1 可把这里替换为 34,000 城市的本地 JSON。
enum CityStore {
    static let beijing = City(id: "beijing", name: "北京", country: "中国", latitude: 39.9042, longitude: 116.4074)

    static let all: [City] = [
        beijing,
        City(id: "shanghai", name: "上海", country: "中国", latitude: 31.2304, longitude: 121.4737),
        City(id: "guangzhou", name: "广州", country: "中国", latitude: 23.1291, longitude: 113.2644),
        City(id: "shenzhen", name: "深圳", country: "中国", latitude: 22.5431, longitude: 114.0579),
        City(id: "chengdu", name: "成都", country: "中国", latitude: 30.5728, longitude: 104.0668),
        City(id: "hangzhou", name: "杭州", country: "中国", latitude: 30.2741, longitude: 120.1551),
        City(id: "hongkong", name: "香港", country: "中国", latitude: 22.3193, longitude: 114.1694),
        City(id: "taipei", name: "台北", country: "中国", latitude: 25.0330, longitude: 121.5654),
        City(id: "tokyo", name: "东京", country: "日本", latitude: 35.6762, longitude: 139.6503),
        City(id: "seoul", name: "首尔", country: "韩国", latitude: 37.5665, longitude: 126.9780),
        City(id: "singapore", name: "新加坡", country: "新加坡", latitude: 1.3521, longitude: 103.8198),
        City(id: "bangkok", name: "曼谷", country: "泰国", latitude: 13.7563, longitude: 100.5018),
        City(id: "dubai", name: "迪拜", country: "阿联酋", latitude: 25.2048, longitude: 55.2708),
        City(id: "london", name: "伦敦", country: "英国", latitude: 51.5072, longitude: -0.1276),
        City(id: "paris", name: "巴黎", country: "法国", latitude: 48.8566, longitude: 2.3522),
        City(id: "berlin", name: "柏林", country: "德国", latitude: 52.5200, longitude: 13.4050),
        City(id: "munich", name: "慕尼黑", country: "德国", latitude: 48.1351, longitude: 11.5820),
        City(id: "newyork", name: "纽约", country: "美国", latitude: 40.7128, longitude: -74.0060),
        City(id: "sanfrancisco", name: "旧金山", country: "美国", latitude: 37.7749, longitude: -122.4194),
        City(id: "losangeles", name: "洛杉矶", country: "美国", latitude: 34.0522, longitude: -118.2437),
        City(id: "sydney", name: "悉尼", country: "澳大利亚", latitude: -33.8688, longitude: 151.2093),
        City(id: "auckland", name: "奥克兰", country: "新西兰", latitude: -36.8509, longitude: 174.7645)
    ]

    static func search(_ query: String) -> [City] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return all }
        return all.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed)
                || $0.country.localizedCaseInsensitiveContains(trimmed)
        }
    }

    static func city(withID id: String) -> City? {
        all.first { $0.id == id }
    }
}
