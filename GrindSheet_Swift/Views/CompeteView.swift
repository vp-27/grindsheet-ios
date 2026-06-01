import SwiftUI

struct CompeteView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var healthViewModel: HealthViewModel

    @State private var showProfileSheet = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(LinearGradient.brandGradient)

                Text("Compete")
                    .font(.system(size: 28, weight: .bold, design: .rounded))

                Text("Coming soon")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .themeBackground(.brandColor)
            .navigationTitle("Compete")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showProfileSheet = true
                    } label: {
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: 20, weight: .semibold))
                    }
                    .accessibilityLabel("Open profile")
                }
            }
            .sheet(isPresented: $showProfileSheet) {
                ProfileView()
                    .environmentObject(authViewModel)
                    .environmentObject(appViewModel)
                    .environmentObject(healthViewModel)
            }
        }
    }
}
