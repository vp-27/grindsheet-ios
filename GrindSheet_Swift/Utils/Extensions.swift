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
    
    // MARK: - Category Colors
    // Each category has three roles, because one hex can't do all jobs:
    //   fill   - lines, dots, washes, chip tints (the identity colour, same in light and dark)
    //   text   - names/labels on a card; adapts so it stays readable (>= 4.5:1) in both modes
    //   solid  - background behind white button labels (the light-mode text shade)
    // Hues match the PWA. Categories with unknown names get a stable colour from `categoryFallbacks`.
    struct CategoryPalette {
        let fill: Color
        let text: Color
        let solid: Color
        
        init(fill: String, lightText: String, darkText: String) {
            self.fill = Color(hex: fill)
            self.text = Color.dynamic(light: lightText, dark: darkText)
            self.solid = Color(hex: lightText)
        }
    }
    
    private static let categoryPalettes: [String: CategoryPalette] = [
        "arms":      CategoryPalette(fill: "3B82F6", lightText: "196CF4", darkText: "3B82F6"),  // blue
        "back":      CategoryPalette(fill: "10B981", lightText: "0C855D", darkText: "10B981"),  // emerald
        "chest":     CategoryPalette(fill: "F59E0B", lightText: "A36907", darkText: "F59E0B"),  // amber
        "core":      CategoryPalette(fill: "EF4444", lightText: "E71414", darkText: "EF4949"),  // red
        "legs":      CategoryPalette(fill: "8B5CF6", lightText: "8452F5", darkText: "956AF7"),  // violet
        "shoulders": CategoryPalette(fill: "EC4899", lightText: "E0177A", darkText: "EC4899"),  // pink
    ]
    
    /// For categories added later: distinct from the six above and from the brand orange.
    private static let categoryFallbacks: [CategoryPalette] = [
        CategoryPalette(fill: "06B6D4", lightText: "047F94", darkText: "06B6D4"),  // cyan
        CategoryPalette(fill: "84CC16", lightText: "53800E", darkText: "84CC16"),  // lime
        CategoryPalette(fill: "14B8A6", lightText: "0E8376", darkText: "14B8A6"),  // teal
        CategoryPalette(fill: "A16207", lightText: "A16207", darkText: "BE7408"),  // brown
        CategoryPalette(fill: "64748B", lightText: "64748B", darkText: "78879E"),  // slate
        CategoryPalette(fill: "6366F1", lightText: "5E61F1", darkText: "7678F3"),  // indigo
    ]
    
    /// A colour that switches with light/dark mode.
    static func dynamic(light: String, dark: String) -> Color {
        Color(UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? dark : light))
        })
    }
    
    /// Stable palette for a category name. Known names keep their fixed colours; any other name
    /// maps deterministically into the fallbacks, so it never silently reuses "Arms" or the brand.
    static func categoryPalette(named name: String) -> CategoryPalette {
        let key = name.lowercased()
        if let known = categoryPalettes[key] { return known }
        let hash = key.unicodeScalars.reduce(5381) { ($0 &* 33) &+ Int($1.value) }
        return categoryFallbacks[abs(hash) % categoryFallbacks.count]
    }
    
    static func categoryColor(named name: String) -> Color { categoryPalette(named: name).fill }
    
    // MARK: - Semantic Colors
    // System colours adapt to light/dark. Always paired with an arrow or sign, never colour alone.
    static let positiveGain = Color(UIColor.systemGreen)
    static let negativeGain = Color(UIColor.systemRed)
    
    // MARK: - Surfaces
    /// Card surface shared by every page (white in light mode, elevated gray in dark).
    static let cardSurface = Color(UIColor.secondarySystemGroupedBackground)
    static let cardStroke = Color(UIColor.separator).opacity(0.3)
    
    // MARK: - Apple Health
    /// Tint for imported Apple Health workouts in History (distinct from category colours).
    static let healthWorkout = Color(hex: "34C759")
}

// MARK: - Gradient Extensions
extension LinearGradient {
    @MainActor static let brandGradient = LinearGradient(
        colors: [.brandColor, .brandColorDark],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

// MARK: - View Extensions
extension View {
    /// The app's flat page background. Pairs with `appCard` (a grouped surface on a grouped
    /// background), so every screen reads the same and colour is reserved for data.
    func appBackground() -> some View {
        self.background(Color(UIColor.systemGroupedBackground).ignoresSafeArea())
    }

    /// Grouped page background, washed with a category colour when one is given. Colour here means
    /// "this is Arms/Legs/..."; with no category it stays flat. Used by every category-tinted screen
    /// so Home, the log forms and exercise pages share one look.
    func categoryBackground(_ categoryColor: Color?) -> some View {
        self.background {
            ZStack {
                Color(UIColor.systemGroupedBackground)
                if let categoryColor { categoryColor.opacity(0.08) }
            }
            .ignoresSafeArea()
        }
    }
    
    /// Tinted page wash. Only for brand moments (splash, sign-in); app screens use `appBackground()`.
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
}

// MARK: - Font Extensions
extension Font {
    /// Page-level titles (e.g. 34pt): Apple's built-in serif (New York), which gives the
    /// editorial feel without bundling or licensing a font.
    static func brandTitle(size: CGFloat) -> Font {
        .system(size: size, weight: .bold, design: .serif)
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
    
    /// Chart axis label: "Nov 1", with the year added once the date isn't in the current year
    /// ("May 1 ’25"), so a long chart never leaves you guessing which May.
    func chartAxisLabel(calendar: Calendar = .current, now: Date = .now) -> String {
        let base = formatted(.dateTime.month(.abbreviated).day())
        guard !calendar.isDate(self, equalTo: now, toGranularity: .year) else { return base }
        return base + " ’" + formatted(.dateTime.year(.twoDigits))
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
    /// January 1sts that fall after `start` and no later than `end`: where a chart crosses into a new year.
    func yearStarts(after start: Date, through end: Date) -> [Date] {
        guard start < end else { return [] }
        let first = component(.year, from: start) + 1
        let last = component(.year, from: end)
        guard first <= last else { return [] }
        return (first...last).compactMap { date(from: DateComponents(year: $0, month: 1, day: 1)) }
            .filter { $0 > start && $0 <= end }
    }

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
