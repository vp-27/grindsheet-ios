import SwiftUI

struct TournamentView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    
    var personalRecords: [AppViewModel.PersonalRecord] {
        appViewModel.getPersonalRecords()
    }
    
    var topPR: AppViewModel.PersonalRecord? {
        personalRecords.first
    }
    
    // Stats
    var totalPRs: Int {
        personalRecords.count
    }
    
    var totalWeight: Double {
        personalRecords.reduce(0) { $0 + $1.weight }
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 24) {
                    // Hero PR Card
                    if let topPR = topPR {
                        heroPRCard(topPR)
                    }
                    
                    // Stats Row
                    statsSection
                    
                    // All PRs
                    prListSection
                    
                    // Coming Soon Section
                    comingSoonSection
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 100)
            }
            .background(Color(UIColor.systemBackground))
            .navigationTitle("Compete")
            .navigationBarTitleDisplayMode(.large)
        }
    }
    
    // MARK: - Hero PR Card
    private func heroPRCard(_ pr: AppViewModel.PersonalRecord) -> some View {
        VStack(spacing: 20) {
            // Trophy icon with glow
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color.yellow.opacity(0.3), Color.clear],
                            center: .center,
                            startRadius: 0,
                            endRadius: 60
                        )
                    )
                    .frame(width: 120, height: 120)
                
                Image(systemName: "trophy.fill")
                    .font(.system(size: 50))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color(hex: "FFD700"), Color(hex: "FFA500")],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .shadow(color: Color.yellow.opacity(0.5), radius: 10)
            }
            
            VStack(spacing: 8) {
                Text("Your Top PR")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.secondary)
                    .textCase(.uppercase)
                
                Text(pr.exerciseName)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(.primary)
                    .multilineTextAlignment(.center)
                
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(pr.weight.formatted())
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                        .foregroundColor(.brandTeal)
                    Text("lbs")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(.secondary)
                }
                
                Text("Achieved \(pr.date.formattedRelative())")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .padding(.horizontal, 20)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(UIColor.secondarySystemBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color.yellow.opacity(0.1), Color.clear],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.yellow.opacity(0.2), lineWidth: 1)
        )
    }
    
    // MARK: - Stats Section
    private var statsSection: some View {
        HStack(spacing: 12) {
            StatCard(
                icon: "medal.fill",
                iconColor: .orange,
                value: "\(totalPRs)",
                label: "Personal Records"
            )
            
            StatCard(
                icon: "scalemass.fill",
                iconColor: .brandTeal,
                value: totalWeight.formatted(),
                label: "Total PR Weight"
            )
        }
    }
    
    // MARK: - PR List Section
    private var prListSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "All Records", subtitle: "Your personal bests")
            
            if personalRecords.isEmpty {
                EmptyStateView(
                    icon: "trophy",
                    title: "No Records Yet",
                    message: "Start logging workouts to set personal records!"
                )
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(Array(personalRecords.enumerated()), id: \.element.id) { index, pr in
                        PRCard(
                            exerciseName: pr.exerciseName,
                            weight: pr.weight,
                            date: pr.date,
                            rank: index + 1
                        )
                    }
                }
            }
        }
    }
    
    // MARK: - Coming Soon Section
    private var comingSoonSection: some View {
        VStack(spacing: 16) {
            HStack {
                Image(systemName: "sparkles")
                    .font(.system(size: 24))
                    .foregroundColor(.purple)
                
                Text("Coming Soon")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.primary)
                
                Spacer()
            }
            
            VStack(alignment: .leading, spacing: 12) {
                FeaturePreviewRow(
                    icon: "person.2.fill",
                    title: "Friends Challenges",
                    description: "Compete with friends and see their PRs"
                )
                
                FeaturePreviewRow(
                    icon: "chart.bar.xaxis",
                    title: "Weekly Tournaments",
                    description: "Join weekly competitions and earn badges"
                )
                
                FeaturePreviewRow(
                    icon: "star.fill",
                    title: "Leaderboards",
                    description: "Climb the ranks and become the champion"
                )
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(UIColor.secondarySystemBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color.purple.opacity(0.1), Color.clear],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.purple.opacity(0.15), lineWidth: 1)
        )
    }
}

// MARK: - Stat Card
struct StatCard: View {
    let icon: String
    let iconColor: Color
    let value: String
    let label: String
    
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 24))
                .foregroundColor(iconColor)
            
            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundColor(.primary)
            
            Text(label)
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .background(Color(UIColor.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - Feature Preview Row
struct FeaturePreviewRow: View {
    let icon: String
    let title: String
    let description: String
    
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundColor(.purple)
                .frame(width: 36, height: 36)
                .background(Color.purple.opacity(0.15))
                .clipShape(Circle())
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text(description)
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
        }
    }
}
