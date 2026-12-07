import Foundation

/// M1 只实现 Blinds；后续 look 按同一种子类型扩展即可。
enum Look: String, CaseIterable, Identifiable {
    case blinds = "Blinds"

    var id: String { rawValue }
}
