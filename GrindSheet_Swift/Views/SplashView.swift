import SwiftUI

/// Shown while the stored Supabase session is being restored, so returning users
/// never see a flash of the login screen.
struct SplashView: View {
    var body: some View {
        VStack(spacing: 20) {
            BrandMark(size: 80)
            ProgressView()
                .tint(.brandColor)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .themeBackground(.brandColor)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }
}

/// The app icon tile used on the splash and sign-in screens.
struct BrandMark: View {
    var size: CGFloat = 80
    
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                .fill(LinearGradient.brandGradient)
                .frame(width: size, height: size)
                .shadow(color: Color.brandColor.opacity(0.35), radius: size * 0.2, y: size * 0.06)
            
            Image(systemName: "figure.strengthtraining.traditional")
                .font(.system(size: size * 0.45, weight: .medium))
                .foregroundColor(.black)
        }
        .accessibilityHidden(true)
    }
}

#Preview {
    SplashView()
}
