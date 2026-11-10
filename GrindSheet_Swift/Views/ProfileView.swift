import SwiftUI
import Supabase

/// Settings, as a standard grouped form.
struct ProfileView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var healthViewModel: HealthViewModel
    
    @State private var showLogoutConfirmation = false
    @AppStorage("preferredColorScheme") private var preferredColorScheme: String = "system"
    
    var body: some View {
        NavigationStack {
            Form {
                accountSection
                healthSection
                preferencesSection
                statsSection
                aboutSection
                signOutSection
            }
            .appBackground()
            .scrollContentBackground(.hidden)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.large)
            .alert("Sign Out", isPresented: $showLogoutConfirmation) {
                Button("Cancel", role: .cancel) { }
                Button("Sign Out", role: .destructive) {
                    Task { await authViewModel.signOut() }
                }
            } message: {
                Text("Are you sure you want to sign out?")
            }
        }
    }
    
    // MARK: - Account
    
    @ViewBuilder
    private var accountSection: some View {
        if let user = authViewModel.user {
            Section {
                HStack(spacing: 14) {
                    Text(authViewModel.initials)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Color.brandColor)
                        .frame(width: 56, height: 56)
                        .background(Color.brandColor.opacity(0.15), in: Circle())
                        .accessibilityHidden(true)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text(authViewModel.displayName)
                            .font(.headline)
                        Text(user.email ?? "")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            }
        }
    }
    
    // MARK: - Apple Health
    
    @ViewBuilder
    private var healthSection: some View {
        Section {
            if !healthViewModel.isHealthDataAvailable {
                Label("Health data isn't available on this device", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.secondary)
            } else if healthViewModel.isAuthorized {
                Label("Connected", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                Button {
                    Task { await healthViewModel.requestAuthorization() }
                } label: {
                    Label("Connect Apple Health", systemImage: "heart.fill")
                        .foregroundStyle(.red)
                }
            }
        } header: {
            Text("Apple Health")
        } footer: {
            Text("Workouts from your watch and other apps appear in History, count toward your streak, and add to your training load. GrindSheet only reads workouts.")
        }
    }
    
    // MARK: - Preferences
    
    private var preferencesSection: some View {
        Section("Preferences") {
            Picker("Appearance", selection: $preferredColorScheme) {
                Text("System").tag("system")
                Text("Light").tag("light")
                Text("Dark").tag("dark")
            }
            
            Picker("Weight unit", selection: $appViewModel.weightUnit) {
                ForEach(WeightUnit.allCases) { unit in
                    Text(unit.title).tag(unit)
                }
            }
            .onChange(of: appViewModel.weightUnit) { _, _ in Haptics.selection() }
        }
    }
    
    // MARK: - Stats
    
    private var statsSection: some View {
        Section("Your Stats") {
            LabeledContent("Exercises tracked", value: Set(appViewModel.exerciseLogs.map(\.exerciseId)).count.formatted())
            LabeledContent("Total logs", value: appViewModel.exerciseLogs.count.formatted())
            LabeledContent("Personal records", value: appViewModel.getPersonalRecords().count.formatted())
        }
    }
    
    // MARK: - About
    
    private var aboutSection: some View {
        Section("About") {
            LabeledContent("Version", value: Bundle.main.appVersion)
            LabeledContent("Build", value: Bundle.main.appBuild)
        }
    }
    
    // MARK: - Sign out
    
    private var signOutSection: some View {
        Section {
            Button("Sign Out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                showLogoutConfirmation = true
            }
        }
    }
}
