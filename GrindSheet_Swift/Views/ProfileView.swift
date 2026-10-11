import SwiftUI
import Supabase

struct ProfileView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var healthViewModel: HealthViewModel
    @Environment(\.dismiss) private var dismiss
    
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
                    
                    // Units Section
                    unitsSection
                    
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
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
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
                
                if authViewModel.user != nil {
                    Text(authViewModel.initials)
                        .scaledFont(size: 32, weight: .bold)
                        .foregroundColor(.brandColor)
                }
            }
            
            // Name & Email
            if let user = authViewModel.user {
                VStack(spacing: 4) {
                    Text(authViewModel.displayName)
                        .scaledFont(size: 22, weight: .bold)
                        .foregroundColor(.primary)
                    
                    Text(user.email ?? "")
                        .scaledFont(size: 14)
                        .foregroundColor(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .appCard(cornerRadius: Radius.xl)
    }
    
    // MARK: - Apple Health Section
    private var healthSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsSectionHeader(icon: "heart.fill", iconColor: Color.ringMove, title: "Apple Health")
            
            VStack(spacing: 0) {
                // Connection status / Connect button
                if healthViewModel.isHealthDataAvailable {
                    if healthViewModel.isAuthorized {
                        // Connected status
                        HStack(spacing: 14) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 22))
                                .foregroundColor(Color.ringExercise)
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Connected")
                                    .scaledFont(size: 16, weight: .medium)
                                    .foregroundColor(.primary)
                                Text("Health data is syncing")
                                    .scaledFont(size: 12)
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
                            iconColor: Color.ringMove,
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
                                                colors: [Color.ringMove, Color(hex: "FF6B6B")],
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
                                        .scaledFont(size: 16, weight: .medium)
                                        .foregroundColor(.primary)
                                    Text("View activity, workouts & more")
                                        .scaledFont(size: 12)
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
                                .scaledFont(size: 16, weight: .medium)
                                .foregroundColor(.primary)
                            Text("Health data unavailable on this device")
                                .scaledFont(size: 12)
                                .foregroundColor(.secondary)
                        }
                        
                        Spacer()
                    }
                    .padding(14)
                }
            }
            .appCard()
        }
    }
    
    // MARK: - Appearance Section
    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsSectionHeader(icon: "paintpalette.fill", iconColor: .purple, title: "Appearance")
            
            VStack(spacing: 2) {
                Text("Theme")
                    .scaledFont(size: 13)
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
            .appCard()
        }
    }
    
    // MARK: - Units Section
    private var unitsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsSectionHeader(icon: "scalemass.fill", iconColor: .brandColor, title: "Units")
            
            VStack(alignment: .leading, spacing: 10) {
                Text("Weight")
                    .scaledFont(size: 13)
                    .foregroundColor(.secondary)
                
                Picker("Weight unit", selection: $appViewModel.weightUnit) {
                    ForEach(WeightUnit.allCases) { unit in
                        Text(unit.title).tag(unit)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: appViewModel.weightUnit) { _, _ in Haptics.selection() }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .appCard()
        }
    }
    
    // MARK: - Stats Section
    private var statsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsSectionHeader(icon: "chart.bar.fill", iconColor: .brandColor, title: "Your Stats")
            
            VStack(spacing: 0) {
                SettingsStatsRow(
                    icon: "dumbbell.fill",
                    title: "Exercises Tracked",
                    value: "\(Set(appViewModel.exerciseLogs.map(\.exerciseId)).count)"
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
            .appCard()
        }
    }
    
    // MARK: - About Section
    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsSectionHeader(icon: "info.circle.fill", iconColor: .blue, title: "About")
            
            VStack(spacing: 0) {
                SettingsInfoRow(title: "Version", value: Bundle.main.appVersion)
                
                Divider()
                    .padding(.leading, 16)
                
                SettingsInfoRow(title: "Build", value: Bundle.main.appBuild)
            }
            .appCard()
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
                    .scaledFont(size: 17, weight: .medium)
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary.opacity(0.5))
            }
            .foregroundColor(.red)
            .padding(16)
            .appCard()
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
                .scaledFont(size: 14, weight: .semibold)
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
                    .scaledFont(size: 12, weight: .medium)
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
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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
                .scaledFont(size: 16)
                .foregroundColor(.primary)
            
            Spacer()
            
            Text(value)
                .scaledFont(size: 16, weight: .semibold, design: .rounded)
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
                .scaledFont(size: 16)
                .foregroundColor(.primary)
            
            Spacer()
            
            Text(value)
                .scaledFont(size: 16)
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
                    .scaledFont(size: 16)
                    .foregroundColor(.primary)
                Text(subtitle)
                    .scaledFont(size: 12)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .tint(iconColor)
        }
        .padding(14)
    }
}
