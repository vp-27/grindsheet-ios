import SwiftUI
import UIKit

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
    
    // Legacy support for older code compatibility
    static let brandTeal = brandColor
    static let brandTealDark = brandColorDark
    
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
    
    static func categoryColor(for categoryName: String) -> Color {
        let name = categoryName.lowercased()
        switch name {
        case "arms": return .categoryArms
        case "back": return .categoryBack
        case "chest": return .categoryChest
        case "core": return .categoryCore
        case "legs": return .categoryLegs
        case "shoulders": return .categoryShoulders
        default: return .categoryArms
        }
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
    
    // Legacy support
    static let chartColors: [Color] = categoryColors
    
    static func color(for index: Int) -> Color {
        return categoryColor(for: index)
    }
    
    // MARK: - Glass Card Colors
    static let glassBackground = Color(UIColor.systemBackground).opacity(0.8)
    static let glassBorder = Color(UIColor.separator).opacity(0.3)
    
    // MARK: - Semantic Colors
    static let positiveGain = Color(hex: "14b8a6") // Teal for gains
    static let negativeGain = Color(hex: "ef4444") // Red for losses
    
    // Brand Background Adapting to Light/Dark Mode
    static let brandBackground = Color(UIColor { traitCollection in
        switch traitCollection.userInterfaceStyle {
        case .dark:
            // Very dark version of brandColor (FF6B35) for dark mode
            return UIColor(red: 26/255.0, green: 11/255.0, blue: 5/255.0, alpha: 1.0)
        default:
            // Very light version of brandColor (FF6B35) for light mode
            return UIColor(red: 255/255.0, green: 248/255.0, blue: 242/255.0, alpha: 1.0)
        }
    })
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
    
    /// Apply glass card styling
    func glassCard(cornerRadius: CGFloat = 20) -> some View {
        self
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.glassBorder, lineWidth: 0.5)
            )
    }
    
    /// Apply category tinted card styling
    func categoryCard(color: Color, cornerRadius: CGFloat = 16) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color(UIColor.secondarySystemBackground))
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [color.opacity(0.1), color.opacity(0.02)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(color.opacity(0.2), lineWidth: 1)
            )
    }
    
    /// Apply floating shadow
    func floatingShadow(color: Color = .black.opacity(0.1), radius: CGFloat = 12, y: CGFloat = 4) -> some View {
        self.shadow(color: color, radius: radius, x: 0, y: y)
    }
}

// MARK: - Font Extensions
extension Font {
    /// Brand display title font for page-level headers (e.g. 34pt).
    /// Uses Tiempos Text when available for a distinctive editorial feel,
    /// falls back to system bold otherwise.
    static func brandTitle(size: CGFloat) -> Font {
        if UIFont(name: "Tiempos Text", size: size) != nil {
            return .custom("Tiempos Text", size: size)
        }
        return .system(size: size, weight: .bold)
    }
    
    /// Brand heading font for section-level headers (e.g. 20-28pt).
    /// Uses Tiempos Text when available, falls back to system semibold.
    static func brandHeading(size: CGFloat) -> Font {
        if UIFont(name: "Tiempos Text", size: size) != nil {
            return .custom("Tiempos Text", size: size)
        }
        return .system(size: size, weight: .semibold)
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
            let formatter = DateFormatter()
            formatter.dateFormat = "EEEE"
            return formatter.string(from: self)
        } else {
            let formatter = DateFormatter()
            formatter.dateFormat = "MMM d, yyyy"
            return formatter.string(from: self)
        }
    }
    
    func formattedTime() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: self)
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
