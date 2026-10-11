import Foundation

/// The user's display unit for weights.
///
/// Storage is always pounds (that is what the database holds), so every conversion happens at the
/// edge: stored lbs → shown in the chosen unit, and typed values → converted back to lbs on save.
enum WeightUnit: String, CaseIterable, Identifiable {
    case lbs
    case kg
    
    static let storageKey = "weightUnit"
    private static let lbsPerKg = 2.2046226218
    
    var id: String { rawValue }
    var symbol: String { rawValue }
    var title: String { self == .lbs ? "Pounds" : "Kilograms" }
    
    /// Stored pounds → this unit.
    func fromLbs(_ lbs: Double) -> Double {
        self == .kg ? lbs / Self.lbsPerKg : lbs
    }
    
    /// A value in this unit → pounds for storage.
    func toLbs(_ value: Double) -> Double {
        self == .kg ? value * Self.lbsPerKg : value
    }
    
    /// Formats a value that is already in this unit: whole numbers have no decimals, otherwise one.
    static func formatValue(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        return rounded.truncatingRemainder(dividingBy: 1) == 0
            ? String(format: "%.0f", rounded)
            : String(format: "%.1f", rounded)
    }
    
    /// Formats a stored (lbs) weight for display in this unit, without the unit symbol.
    func format(_ lbs: Double) -> String {
        Self.formatValue(fromLbs(lbs))
    }
    
    /// Formats a stored (lbs) weight with the unit symbol, e.g. "52.5 lbs".
    func display(_ lbs: Double) -> String {
        "\(format(lbs)) \(symbol)"
    }
    
    /// Text for an editable field (no grouping separators, up to 2 decimals).
    func editableText(_ lbs: Double) -> String {
        let value = (fromLbs(lbs) * 100).rounded() / 100
        return value.truncatingRemainder(dividingBy: 1) == 0
            ? String(format: "%.0f", value)
            : String(value)
    }
}
