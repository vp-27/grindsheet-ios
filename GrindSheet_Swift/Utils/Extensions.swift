import SwiftUI
import UIKit

// MARK: - Layout Tokens
enum Radius {
    static let sm: CGFloat = 8     // chips, note pills
    static let md: CGFloat = 12    // inputs, small tiles
    static let lg: CGFloat = 16    // cards (default)
    static let xl: CGFloat = 24    // hero / island containers
}

enum Spacing {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 20    // page gutter
    static let xxl: CGFloat = 24
}

// MARK: - Color Extensions
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }

        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
    
    // MARK: - Brand Colors (Coral-Orange - clear separation from Apple Green)
    static let brandColor = Color(hex: "FF6B35")  // Vibrant Coral-Orange (Vibrant Accent)
    static let brandColorDark = Color(hex: "E84A23")  // Deep Coral
    
    // MARK: - Category Colors (matching PWA)
    // Arms - Blue
    static let categoryArms = Color(hex: "3b82f6")
    // Back - Emerald Green
    static let categoryBack = Color(hex: "10b981")
    // Chest - Yellow/Amber
    static let categoryChest = Color(hex: "f59e0b")
    // Core - Red
    static let categoryCore = Color(hex: "ef4444")
    // Legs - Purple
    static let categoryLegs = Color(hex: "8b5cf6")
    // Shoulders - Pink
    static let categoryShoulders = Color(hex: "ec4899")
    
    // Category color array for indexed access
    static let categoryColors: [Color] = [
        .categoryArms,      // 0 - Arms
        .categoryBack,      // 1 - Back
        .categoryChest,     // 2 - Chest
        .categoryCore,      // 3 - Core
        .categoryLegs,      // 4 - Legs
        .categoryShoulders  // 5 - Shoulders
    ]
    
    static func categoryColor(for index: Int) -> Color {
        return categoryColors[index % categoryColors.count]
    }
    
    // MARK: - Exercise Colors (for multi-line category charts)
    // A separate color palette for exercises within a category
    static let exerciseColors: [Color] = [
        Color(hex: "34C759"), // Green
        Color(hex: "5AC8FA"), // Light Blue
        Color(hex: "FF9500"), // Orange
        Color(hex: "FF2D55"), // Pink
        Color(hex: "AF52DE"), // Purple
        Color(hex: "00C7BE"), // Cyan
        Color(hex: "FF6B35"), // Coral
        Color(hex: "4ECDC4"), // Teal
        Color(hex: "FFD93D"), // Yellow
        Color(hex: "6C5CE7"), // Indigo
    ]
    
    static func exerciseColor(for index: Int) -> Color {
        return exerciseColors[index % exerciseColors.count]
    }
    
    // MARK: - Semantic Colors
    static let positiveGain = Color(hex: "14b8a6") // Teal for gains
    static let negativeGain = Color(hex: "ef4444") // Red for losses
    
    // MARK: - Surfaces
    /// Card surface shared by every page (white in light mode, elevated gray in dark).
    static let cardSurface = Color(UIColor.secondarySystemGroupedBackground)
    static let cardStroke = Color(UIColor.separator).opacity(0.3)
    
    // MARK: - Health / Activity Colors
    static let ringMove = Color(hex: "FF2D55")       // Move ring, heart, activity accent
    static let ringExercise = Color(hex: "34C759")   // Exercise ring, cardio green
    static let ringStand = Color(hex: "00C7BE")      // Stand ring
    static let activityGreen = ringExercise
    static let healthRed = ringMove
    
    // MARK: - Category Colour by Name
    /// Stable colour for a category name. Known names keep their fixed colour; any new
    /// category gets a deterministic colour from the palette instead of silently reusing "Arms".
    static func categoryColor(named name: String) -> Color {
        switch name.lowercased() {
        case "arms": return .categoryArms
        case "back": return .categoryBack
        case "chest": return .categoryChest
        case "core": return .categoryCore
        case "legs": return .categoryLegs
        case "shoulders": return .categoryShoulders
        default:
            let hash = name.lowercased().unicodeScalars.reduce(5381) { ($0 &* 33) &+ Int($1.value) }
            return categoryColors[abs(hash) % categoryColors.count]
        }
    }
}

// MARK: - Gradient Extensions
extension LinearGradient {
    static let brandGradient = LinearGradient(
        colors: [.brandColor, .brandColorDark],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

// MARK: - View Extensions
extension View {
    /// Apply dynamic theme background adaptive to light/dark mode for any color
    func themeBackground(_ themeColor: Color, opacity: Double = 0.08) -> some View {
        self.background(
            ZStack {
                Color(UIColor.systemBackground)
                themeColor.opacity(opacity)
            }
            .ignoresSafeArea()
        )
    }
    
    /// The app's single card treatment: grouped-surface fill, hairline border and an
    /// optional tint (e.g. a category colour). Use this instead of hand-rolling
    /// `RoundedRectangle` backgrounds so every page shares the same surface.
    func appCard(cornerRadius: CGFloat = Radius.lg, tint: Color? = nil) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.cardSurface)
                    .overlay {
                        if let tint {
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [tint.opacity(0.1), tint.opacity(0.02)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                        }
                    }
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        tint.map { $0.opacity(0.2) } ?? Color.cardStroke,
                        lineWidth: tint == nil ? 0.5 : 1
                    )
            )
    }
    
    /// Category tinted card (kept as a readable alias of `appCard(tint:)`).
    func categoryCard(color: Color, cornerRadius: CGFloat = Radius.lg) -> some View {
        appCard(cornerRadius: cornerRadius, tint: color)
    }
    
    /// Apply floating shadow
    func floatingShadow(color: Color = .black.opacity(0.1), radius: CGFloat = 12, y: CGFloat = 4) -> some View {
        self.shadow(color: color, radius: radius, x: 0, y: y)
    }
}

// MARK: - Font Extensions
private enum BrandFont {
    static let name = "Tiempos Text"
    /// Checked once; `UIFont(name:size:)` is too slow to call on every body pass.
    static let isAvailable = UIFont(name: name, size: 12) != nil
}

extension Font {
    /// Brand display title font for page-level headers (e.g. 34pt).
    /// Uses Tiempos Text when available for a distinctive editorial feel,
    /// falls back to system bold otherwise.
    static func brandTitle(size: CGFloat) -> Font {
        BrandFont.isAvailable ? .custom(BrandFont.name, size: size) : .system(size: size, weight: .bold)
    }
    
    /// Brand heading font for section-level headers (e.g. 20-28pt).
    /// Uses Tiempos Text when available, falls back to system semibold.
    static func brandHeading(size: CGFloat) -> Font {
        BrandFont.isAvailable ? .custom(BrandFont.name, size: size) : .system(size: size, weight: .semibold)
    }
}

// MARK: - Date Extensions
extension Date {
    var isToday: Bool {
        Calendar.current.isDateInToday(self)
    }
    
    var isYesterday: Bool {
        Calendar.current.isDateInYesterday(self)
    }
    
    var isThisWeek: Bool {
        Calendar.current.isDate(self, equalTo: Date(), toGranularity: .weekOfYear)
    }
    
    func formattedRelative() -> String {
        if isToday {
            return "Today"
        } else if isYesterday {
            return "Yesterday"
        } else if isThisWeek {
            return formatted(.dateTime.weekday(.wide))
        } else {
            return formatted(.dateTime.month(.abbreviated).day().year())
        }
    }
    
    /// Locale-aware time (12h or 24h depending on the user's settings).
    func formattedTime() -> String {
        formatted(date: .omitted, time: .shortened)
    }
}

// MARK: - Number Extensions
extension Double {
    func formatted(decimals: Int = 1) -> String {
        if self.truncatingRemainder(dividingBy: 1) == 0 {
            return String(format: "%.0f", self)
        }
        return String(format: "%.\(decimals)f", self)
    }
    
    var signedPercentage: String {
        let sign = self >= 0 ? "+" : ""
        return "\(sign)\(self.formatted())%"
    }
}

// MARK: - Bundle
extension Bundle {
    var appVersion: String { infoDictionary?["CFBundleShortVersionString"] as? String ?? "–" }
    var appBuild: String { infoDictionary?["CFBundleVersion"] as? String ?? "–" }
}

// MARK: - Calendar
extension Calendar {
    /// Days for a month grid: `nil` entries pad the leading/trailing partial weeks so the
    /// result is always a multiple of 7 and starts on the user's first weekday.
    func monthGrid(for month: Date) -> [Date?] {
        guard let monthStart = date(from: dateComponents([.year, .month], from: month)),
              let monthRange = range(of: .day, in: .month, for: month) else {
            return []
        }
        
        let firstWeekdayOfMonth = component(.weekday, from: monthStart)
        let leadingEmptyDays = (firstWeekdayOfMonth - firstWeekday + 7) % 7
        
        var days: [Date?] = Array(repeating: nil, count: leadingEmptyDays)
        for day in monthRange {
            if let date = date(byAdding: .day, value: day - 1, to: monthStart) {
                days.append(date)
            }
        }
        while days.count % 7 != 0 {
            days.append(nil)
        }
        return days
    }
}

// MARK: - Dynamic Type
/// Drop-in replacement for `.font(.system(size:weight:design:))` that scales with the user's
/// text-size setting. At the default size it renders exactly like the fixed font, so existing
/// layouts are unchanged; it only grows/shrinks when the user changes Dynamic Type.
private struct ScaledFontModifier: ViewModifier {
    @ScaledMetric private var scaledSize: CGFloat
    private let weight: Font.Weight
    private let design: Font.Design
    
    init(size: CGFloat, weight: Font.Weight, design: Font.Design) {
        _scaledSize = ScaledMetric(wrappedValue: size, relativeTo: Self.textStyle(for: size))
        self.weight = weight
        self.design = design
    }
    
    /// Scale along the curve of the nearest system text style, so a 12pt caption grows like a
    /// caption and a 28pt number grows like a title.
    private static func textStyle(for size: CGFloat) -> Font.TextStyle {
        switch size {
        case ..<11.5: return .caption2
        case ..<12.5: return .caption
        case ..<13.5: return .footnote
        case ..<15.5: return .subheadline
        case ..<16.5: return .callout
        case ..<18.5: return .body
        case ..<20.5: return .title3
        case ..<23.5: return .title2
        case ..<30: return .title
        default: return .largeTitle
        }
    }
    
    func body(content: Content) -> some View {
        content.font(.system(size: scaledSize, weight: weight, design: design))
    }
}

extension View {
    func scaledFont(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> some View {
        modifier(ScaledFontModifier(size: size, weight: weight, design: design))
    }
}
