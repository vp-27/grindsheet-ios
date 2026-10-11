import SwiftUI
import UIKit

/// App-wide UIKit appearance, so system-drawn chrome matches the custom headers.
enum Appearance {
    static func configure() {
        // Large navigation titles (Search) use the same face and colour as the custom
        // `brandTitle` headers on Home, History and Compete.
        let size: CGFloat = 34
        let font = UIFont(name: "Tiempos Text", size: size) ?? .systemFont(ofSize: size, weight: .bold)
        UINavigationBar.appearance().largeTitleTextAttributes = [
            .font: font,
            .foregroundColor: UIColor(Color.brandColor)
        ]
    }
}
