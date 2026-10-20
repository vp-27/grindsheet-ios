import SwiftUI

/// Shown while the stored Supabase session is being restored, so returning users
/// never see a flash of the login screen.
struct SplashView: View {
    var body: some View {
        VStack(spacing: 20) {
            BrandMark(size: 140)
            ProgressView()
                .tint(.brandColor)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .themeBackground(.brandColor)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }
}

/// The GrindSheet logo (transparent, brand orange) used on the splash and sign-in screens.
struct BrandMark: View {
    var size: CGFloat = 120
    
    var body: some View {
        Image("BrandLogo")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .shadow(color: Color.brandColor.opacity(0.3), radius: size * 0.12, y: size * 0.03)
            .accessibilityHidden(true)
    }
}

#Preview {
    SplashView()
}
