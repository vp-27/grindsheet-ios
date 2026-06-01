import SwiftUI

struct TournamentRulebookView: View {
    @Environment(\.dismiss) private var dismiss
    
    // States for expanding point categories
    @State private var expandedSection: String? = "performance"
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Quick Overview Card
                    overviewCard
                    
                    // Point Categories Sections
                    VStack(alignment: .leading, spacing: 14) {
                        Text("How to Earn Points")
                            .font(.brandHeading(size: 20))
                            .foregroundColor(.primary)
                            .padding(.horizontal, 4)
                        
                        pointCategoryRow(
                            id: "performance",
                            title: "Performance",
                            subtitle: "PRs & Competition",
                            icon: "trophy.fill",
                            color: .categoryChest,
                            maxPoints: "150+",
                            items: [
                                RuleItem(name: "Personal Records", points: "50", desc: "Set a new personal best for any exercise"),
                                RuleItem(name: "Improvement Bonus", points: "2x", desc: "Extra points per 1% improvement (max 50pts) - awarded for ANY progress, even if not a PR"),
                                RuleItem(name: "Beat Friends", points: "20", desc: "Surpass another user's best weight"),
                                RuleItem(name: "Close Victory", points: "10", desc: "Win by less than 5% margin")
                            ]
                        )
                        
                        pointCategoryRow(
                            id: "volume",
                            title: "Volume",
                            subtitle: "Work & Consistency",
                            icon: "waveform.path.ecg",
                            color: .categoryArms,
                            maxPoints: "200+",
                            items: [
                                RuleItem(name: "Daily Workout", points: "6", desc: "Complete 2+ exercises in a day"),
                                RuleItem(name: "Exercise Points", points: "8", desc: "Points per exercise completed"),
                                RuleItem(name: "Exercise Variety", points: "4", desc: "Bonus per exercise beyond 2nd in a day"),
                                RuleItem(name: "Consistency Bonus", points: "60", desc: "5+ workout days in the week"),
                                RuleItem(name: "Weekend Warrior", points: "8", desc: "Extra points for weekend workouts")
                            ]
                        )
                        
                        pointCategoryRow(
                            id: "bonuses",
                            title: "Bonuses",
                            subtitle: "Achievements",
                            icon: "sparkles",
                            color: .categoryBack,
                            maxPoints: "125+",
                            items: [
                                RuleItem(name: "Category Master", points: "50", desc: "Work all muscle groups in a week"),
                                RuleItem(name: "Core Focus", points: "15", desc: "Bonus per core exercise completed"),
                                RuleItem(name: "First Time PR", points: "10", desc: "First log for any exercise"),
                                RuleItem(name: "New Exercise Bonus", points: "25", desc: "25pts for each new unique exercise per category (up to 5 per category per user, lifetime)")
                            ]
                        )
                    }
                    
                    // Key Achievement Badges
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Achievement Badges")
                            .font(.brandHeading(size: 20))
                            .foregroundColor(.primary)
                            .padding(.horizontal, 4)
                        
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                            ForEach(BadgeType.allCases, id: \.self) { badge in
                                badgeInfoCard(badge: badge)
                            }
                        }
                    }
                    
                    // Pro Tips Card
                    proTipsCard
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 20)
            }
            .themeBackground(.brandColor)
            .navigationTitle("Tournament Guide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Close") {
                        dismiss()
                    }
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.brandColor)
                }
            }
        }
    }
    
    // MARK: - Subviews
    
    private var overviewCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(colors: [.brandColor, .brandColorDark], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 44, height: 44)
                    
                    Image(systemName: "crown.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.white)
                }
                .floatingShadow(color: .brandColor.opacity(0.3), radius: 8, y: 3)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("Weekly Competition")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.primary)
                    
                    Text("Complete Monday-Sunday. Points reset each week. Compete with friends and track your fitness progress!")
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                        .lineSpacing(3)
                }
            }
            
            HStack(spacing: 12) {
                overviewMiniPill(icon: "calendar", title: "7 Days", desc: "Mon-Sun", color: .categoryArms)
                overviewMiniPill(icon: "person.2.fill", title: "Friends", desc: "Compete", color: .categoryBack)
                overviewMiniPill(icon: "arrow.up.forward.line", title: "Progress", desc: "Track", color: .categoryLegs)
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(UIColor.secondarySystemGroupedBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Color(UIColor.separator).opacity(0.12), lineWidth: 0.5)
                )
        )
    }
    
    private func overviewMiniPill(icon: String, title: String, desc: String, color: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 15))
                .foregroundColor(color)
                .frame(width: 24)
            
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.primary)
                Text(desc)
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .background(Color(UIColor.tertiarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
    
    private struct RuleItem: Hashable {
        let name: String
        let points: String
        let desc: String
    }
    
    private func pointCategoryRow(
        id: String,
        title: String,
        subtitle: String,
        icon: String,
        color: Color,
        maxPoints: String,
        items: [RuleItem]
    ) -> some View {
        let isExpanded = expandedSection == id
        
        return VStack(spacing: 0) {
            Button(action: {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    expandedSection = isExpanded ? nil : id
                }
            }) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(color.opacity(0.12))
                            .frame(width: 38, height: 38)
                        
                        Image(systemName: icon)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(color)
                    }
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.primary)
                        Text(subtitle)
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                    
                    Spacer()
                    
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(maxPoints)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundColor(.primary)
                        Text("pts max")
                            .font(.system(size: 9))
                            .foregroundColor(.secondary)
                    }
                    
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(UIColor.secondarySystemGroupedBackground))
                )
            }
            .buttonStyle(.plain)
            
            if isExpanded {
                VStack(spacing: 10) {
                    ForEach(items, id: \.self) { item in
                        HStack(alignment: .top, spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color(UIColor.tertiarySystemGroupedBackground))
                                    .frame(width: 32, height: 32)
                                
                                Text(item.points)
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundColor(.primary)
                            }
                            
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.name)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(.primary)
                                Text(item.desc)
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                                    .lineSpacing(2)
                            }
                            Spacer()
                        }
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(UIColor.secondarySystemGroupedBackground).opacity(0.6))
                        )
                        .padding(.horizontal, 8)
                    }
                }
                .padding(.top, 8)
                .padding(.bottom, 12)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(color.opacity(0.04))
                )
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
    
    private func badgeInfoCard(badge: BadgeType) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(Color.brandColor.opacity(0.1))
                        .frame(width: 28, height: 28)
                    
                    Image(systemName: badge.icon)
                        .font(.system(size: 13))
                        .foregroundColor(.brandColor)
                }
                
                Text(badge.name)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                
                Spacer()
                
                Text("+\(badge.points)")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(.positiveGain)
            }
            
            Text(badge.description)
                .font(.system(size: 10.5))
                .foregroundColor(.secondary)
                .lineSpacing(2.5)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(UIColor.secondarySystemGroupedBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color(UIColor.separator).opacity(0.12), lineWidth: 0.5)
                )
        )
    }
    
    private var proTipsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(Color.positiveGain.opacity(0.15))
                        .frame(width: 32, height: 32)
                    
                    Image(systemName: "lightbulb.fill")
                        .font(.system(size: 15))
                        .foregroundColor(.positiveGain)
                }
                
                Text("Pro Tips")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.primary)
            }
            
            VStack(alignment: .leading, spacing: 10) {
                tipItem(title: "Stay Consistent", desc: "Log workouts daily to earn consistency bonuses and daily workout points.")
                tipItem(title: "Beat Your Records", desc: "Focus on gradual improvements to earn performance points and improvement bonuses.")
                tipItem(title: "Mix It Up", desc: "Try different exercise categories to maximize variety bonuses and earn special badges.")
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.positiveGain.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Color.positiveGain.opacity(0.15), lineWidth: 1)
                )
        )
    }
    
    private func tipItem(title: String, desc: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(Color.positiveGain)
                .frame(width: 5, height: 5)
                .padding(.top, 6)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.primary)
                Text(desc)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .lineSpacing(2)
            }
        }
    }
}

#Preview {
    TournamentRulebookView()
}
