import SwiftUI
import Supabase

struct ProfileView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var healthViewModel: HealthViewModel
    @Environment(\.colorScheme) var colorScheme
    
    @State private var showLogoutConfirmation = false
    @AppStorage("preferredColorScheme") private var preferredColorScheme: String = "system"
    
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 24) {
                    // Profile Card
                    profileSection
                    
                    // Apple Health Section
                    healthSection
                    
                    // Appearance Section
                    appearanceSection
                    
                    // Stats Section
                    statsSection
                    
                    // About Section
                    aboutSection
                    
                    // Sign Out
                    signOutSection
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 100)
            }
            .themeBackground(.brandColor)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.large)
            .alert("Sign Out", isPresented: $showLogoutConfirmation) {
                Button("Cancel", role: .cancel) { }
                Button("Sign Out", role: .destructive) {
                    Task {
                        await authViewModel.signOut()
                    }
                }
            } message: {
                Text("Are you sure you want to sign out?")
            }
        }
    }
    
    // MARK: - Profile Section
    private var profileSection: some View {
        VStack(spacing: 16) {
            // Avatar
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color.brandColor.opacity(0.3), Color.brandColor.opacity(0.1)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 90, height: 90)
                
                if let user = authViewModel.user {
                    let name = extractString(from: user.userMetadata["name"]) ?? "User"
                    let initials = String(name.prefix(2)).uppercased()
                    
                    Text(initials)
                        .font(.system(size: 32, weight: .bold))
                        .foregroundColor(.brandColor)
                }
            }
            
            // Name & Email
            if let user = authViewModel.user {
                VStack(spacing: 4) {
                    Text(extractString(from: user.userMetadata["name"]) ?? "User")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(.primary)
                    
                    Text(user.email ?? "")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .background(Color(UIColor.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
    
    // MARK: - Apple Health Section
    private var healthSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsSectionHeader(icon: "heart.fill", iconColor: Color(hex: "FF2D55"), title: "Apple Health")
            
            VStack(spacing: 0) {
                // Connection status / Connect button
                if healthViewModel.isHealthDataAvailable {
                    if healthViewModel.isAuthorized {
                        // Connected status
                        HStack(spacing: 14) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 22))
                                .foregroundColor(Color(hex: "34C759"))
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Connected")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.primary)
                                Text("Health data is syncing")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                        }
                        .padding(14)
                        
                        Divider()
                            .padding(.leading, 52)
                        
                        // Show Activity Rings toggle
                        HealthSettingsToggle(
                            icon: "circle.circle",
                            iconColor: Color(hex: "FF2D55"),
                            title: "Activity Rings",
                            subtitle: "Show rings on dashboard",
                            isOn: $healthViewModel.showActivityRings
                        )
                        
                        Divider()
                            .padding(.leading, 52)
                        
                        // Show Training Load toggle
                        HealthSettingsToggle(
                            icon: "chart.bar.fill",
                            iconColor: Color(hex: "FF9500"),
                            title: "Training Load",
                            subtitle: "Show workout intensity",
                            isOn: $healthViewModel.showTrainingLoad
                        )
                    } else {
                        // Not connected - show connect button
                        Button {
                            Task {
                                await healthViewModel.requestAuthorization()
                            }
                        } label: {
                            HStack(spacing: 14) {
                                ZStack {
                                    Circle()
                                        .fill(
                                            LinearGradient(
                                                colors: [Color(hex: "FF2D55"), Color(hex: "FF6B6B")],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            )
                                        )
                                        .frame(width: 36, height: 36)
                                    
                                    Image(systemName: "heart.fill")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundColor(.white)
                                }
                                
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Connect Apple Health")
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundColor(.primary)
                                    Text("View activity, workouts & more")
                                        .font(.system(size: 12))
                                        .foregroundColor(.secondary)
                                }
                                
                                Spacer()
                                
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.secondary.opacity(0.5))
                            }
                            .padding(14)
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    // Health not available
                    HStack(spacing: 14) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 22))
                            .foregroundColor(Color(hex: "FF9500"))
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Not Available")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.primary)
                            Text("Health data unavailable on this device")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }
                        
                        Spacer()
                    }
                    .padding(14)
                }
            }
            .background(Color(UIColor.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
    
    // MARK: - Appearance Section
    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsSectionHeader(icon: "paintpalette.fill", iconColor: .purple, title: "Appearance")
            
            VStack(spacing: 2) {
                Text("Theme")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                
                // Theme Picker
                HStack(spacing: 8) {
                    ThemeOption(
                        icon: "sun.max.fill",
                        title: "Light",
                        isSelected: preferredColorScheme == "light",
                        action: { preferredColorScheme = "light" }
                    )
                    
                    ThemeOption(
                        icon: "moon.fill",
                        title: "Dark",
                        isSelected: preferredColorScheme == "dark",
                        action: { preferredColorScheme = "dark" }
                    )
                    
                    ThemeOption(
                        icon: "iphone",
                        title: "System",
                        isSelected: preferredColorScheme == "system",
                        action: { preferredColorScheme = "system" }
                    )
                }
                .padding(12)
            }
            .background(Color(UIColor.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
    
    // MARK: - Stats Section
    private var statsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsSectionHeader(icon: "chart.bar.fill", iconColor: .brandColor, title: "Your Stats")
            
            VStack(spacing: 0) {
                SettingsStatsRow(
                    icon: "dumbbell.fill",
                    title: "Total Exercises",
                    value: "\(appViewModel.exercises.count)"
                )
                
                Divider()
                    .padding(.leading, 52)
                
                SettingsStatsRow(
                    icon: "list.bullet",
                    title: "Total Logs",
                    value: "\(appViewModel.exerciseLogs.count)"
                )
                
                Divider()
                    .padding(.leading, 52)
                
                SettingsStatsRow(
                    icon: "trophy.fill",
                    title: "Personal Records",
                    value: "\(appViewModel.getPersonalRecords().count)"
                )
                
                Divider()
                    .padding(.leading, 52)
                
                SettingsStatsRow(
                    icon: "folder.fill",
                    title: "Categories",
                    value: "\(appViewModel.categories.count)"
                )
            }
            .background(Color(UIColor.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
    
    // MARK: - About Section
    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsSectionHeader(icon: "info.circle.fill", iconColor: .blue, title: "About")
            
            VStack(spacing: 0) {
                SettingsInfoRow(title: "Version", value: "1.0.0")
                
                Divider()
                    .padding(.leading, 16)
                
                SettingsInfoRow(title: "Build", value: "2025.11")
            }
            .background(Color(UIColor.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
    
    // MARK: - Sign Out Section
    private var signOutSection: some View {
        Button(action: {
            showLogoutConfirmation = true
        }) {
            HStack {
                Image(systemName: "rectangle.portrait.and.arrow.right")
                    .font(.system(size: 18))
                
                Text("Sign Out")
                    .font(.system(size: 17, weight: .medium))
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary.opacity(0.5))
            }
            .foregroundColor(.red)
            .padding(16)
            .background(Color(UIColor.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Settings Section Header
struct SettingsSectionHeader: View {
    let icon: String
    let iconColor: Color
    let title: String
    
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundColor(iconColor)
            
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.secondary)
                .textCase(.uppercase)
        }
    }
}

// MARK: - Theme Option
struct ThemeOption: View {
    let icon: String
    let title: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .foregroundColor(isSelected ? .white : .primary)
                
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(isSelected ? .white : .primary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(LinearGradient.brandGradient)
                } else {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(UIColor.tertiarySystemBackground))
                }
            }
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.3), value: isSelected)
    }
}

// MARK: - Settings Stats Row
struct SettingsStatsRow: View {
    let icon: String
    let title: String
    let value: String
    
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundColor(.brandColor)
                .frame(width: 36, height: 36)
                .background(Color.brandColor.opacity(0.12))
                .clipShape(Circle())
            
            Text(title)
                .font(.system(size: 16))
                .foregroundColor(.primary)
            
            Spacer()
            
            Text(value)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundColor(.secondary)
        }
        .padding(14)
    }
}

// MARK: - Settings Info Row
struct SettingsInfoRow: View {
    let title: String
    let value: String
    
    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 16))
                .foregroundColor(.primary)
            
            Spacer()
            
            Text(value)
                .font(.system(size: 16))
                .foregroundColor(.secondary)
        }
        .padding(16)
    }
}

// MARK: - Health Settings Toggle
struct HealthSettingsToggle: View {
    let icon: String
    let iconColor: Color
    let title: String
    let subtitle: String
    @Binding var isOn: Bool
    
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundColor(iconColor)
                .frame(width: 36, height: 36)
                .background(iconColor.opacity(0.12))
                .clipShape(Circle())
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16))
                    .foregroundColor(.primary)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .tint(iconColor)
        }
        .padding(14)
    }
}

// MARK: - Helper to extract String from AnyJSON
private func extractString(from json: AnyJSON?) -> String? {
    guard let json = json else { return nil }
    switch json {
    case .string(let value):
        return value
    default:
        return nil
    }
}
