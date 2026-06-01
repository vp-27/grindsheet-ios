import SwiftUI
import Supabase

struct CompeteView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    
    // Switch between Tournament and global PR Leaderboard
    enum CompeteContext: String, CaseIterable {
        case tournament = "Weekly Tournament"
        case prRecords = "PR Leaderboard"
        
        var icon: String {
            switch self {
            case .tournament: return "trophy.fill"
            case .prRecords: return "dumbbell.fill"
            }
        }
    }
    
    // UI State
    @State private var competeContext: CompeteContext = .tournament
    @State private var selectedTournamentId: String? = nil
    @State private var showRulebook: Bool = false
    @State private var expandedParticipantId: UUID? = nil
    @State private var expandedBadgesParticipantId: UUID? = nil
    
    // PR Leaderboard state (legacy supporting PR Leaderboard mode)
    @State private var selectedCategoryId: UUID?
    @State private var searchQuery: String = ""
    @State private var sortBy: PRSortOption = .weight
    
    // Supabase Data State
    @State private var allUsers: [UserProfile] = []
    @State private var allExerciseLogs: [ExerciseLog] = []
    @State private var isLoading: Bool = true
    @State private var contentReady: Bool = false
    
    enum PRSortOption: String, CaseIterable {
        case weight = "Weight"
        case recent = "Recent"
        case exercise = "Exercise"
        
        var icon: String {
            switch self {
            case .weight: return "arrow.up.right"
            case .recent: return "clock"
            case .exercise: return "dumbbell"
            }
        }
    }
    
    // MARK: - Computed Properties
    
    var currentUserId: UUID? {
        authViewModel.user?.id
    }
    
    // Dynamic Tournament Generators
    var currentTournament: Tournament? {
        if allUsers.isEmpty || allExerciseLogs.isEmpty || appViewModel.exercises.isEmpty || appViewModel.categories.isEmpty {
            return nil
        }
        return TournamentEngine.generateCurrentTournament(
            users: allUsers,
            logs: allExerciseLogs,
            exercises: appViewModel.exercises,
            categories: appViewModel.categories
        )
    }
    
    var tournamentHistory: [Tournament] {
        if allUsers.isEmpty || allExerciseLogs.isEmpty || appViewModel.exercises.isEmpty || appViewModel.categories.isEmpty {
            return []
        }
        return TournamentEngine.generateTournamentHistory(
            users: allUsers,
            logs: allExerciseLogs,
            exercises: appViewModel.exercises,
            categories: appViewModel.categories,
            weeksBack: 4
        )
    }
    
    var selectedTournament: Tournament? {
        if let selectedId = selectedTournamentId {
            if let curr = currentTournament, curr.id == selectedId {
                return curr
            }
            if let hist = tournamentHistory.first(where: { $0.id == selectedId }) {
                return hist
            }
        }
        return currentTournament
    }
    
    var roastMessage: String {
        guard let tournament = selectedTournament, let currentUserId = currentUserId else {
            return "Join the competition! Log a workout to get points."
        }
        return TournamentEngine.getCurrentUserRoast(tournament: tournament, currentUserId: currentUserId)
    }
    
    var countdownInfo: TournamentEngine.CountdownInfo? {
        guard let tournament = selectedTournament else { return nil }
        return TournamentEngine.getTournamentCountdown(endDate: tournament.weekEnd)
    }
    
    // PR records computed properties
    var prLeaderboard: [PRLeaderboardEntry] {
        calculatePRLeaderboard()
    }
    
    var filteredAndSortedPRs: [PRLeaderboardEntry] {
        var filtered = prLeaderboard
        
        if let categoryId = selectedCategoryId {
            filtered = filtered.filter { $0.categoryId == categoryId }
        }
        
        if !searchQuery.isEmpty {
            filtered = filtered.filter { entry in
                entry.exerciseName.lowercased().contains(searchQuery.lowercased()) ||
                entry.user.name.lowercased().contains(searchQuery.lowercased()) ||
                (entry.categoryName?.lowercased().contains(searchQuery.lowercased()) ?? false)
            }
        }
        
        switch sortBy {
        case .weight:
            return filtered.sorted { $0.weight > $1.weight }
        case .recent:
            return filtered.sorted { $0.timestamp > $1.timestamp }
        case .exercise:
            return filtered.sorted { $0.exerciseName < $1.exerciseName }
        }
    }
    
    var summaryStats: (yourPRs: Int, beatingYou: Int, total: Int) {
        guard let userId = currentUserId else { return (0, 0, 0) }
        let filtered = selectedCategoryId == nil ? prLeaderboard :
            prLeaderboard.filter { $0.categoryId == selectedCategoryId }
        
        let yourPRs = filtered.filter { entry in
            if entry.isTie, let users = entry.tiedUsers {
                return users.contains { $0.id == userId }
            }
            return entry.user.id == userId
        }.count
        
        let beatingYou = filtered.filter { entry in
            if entry.isTie, let users = entry.tiedUsers {
                return !users.contains { $0.id == userId }
            }
            return entry.user.id != userId
        }.count
        
        return (yourPRs, beatingYou, filtered.count)
    }
    
    private var themeColor: Color {
        if competeContext == .prRecords, let categoryId = selectedCategoryId {
            let index = appViewModel.categories.firstIndex { $0.id == categoryId } ?? 0
            return Color.categoryColor(for: index)
        }
        return .brandColor
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    if isLoading {
                        loadingView
                    } else {
                        // Premium context switcher (Tournament vs PR Records)
                        contextSwitcher
                            .padding(.top, 12)
                        
                        if competeContext == .tournament {
                            // WEEKLY TOURNAMENT VIEW
                            tournamentHeaderSection
                            
                            tournamentLeaderboardSection
                        } else {
                            // GLOBAL PR LEADERBOARD VIEW
                            prHeaderSection
                            
                            categoryFilterSection
                            
                            sortOptionsSection
                            
                            prLeaderboardSection
                        }
                    }
                }
                .padding(.bottom, 100)
                .opacity(contentReady ? 1 : 0)
                .offset(y: contentReady ? 0 : 20)
                .animation(.easeOut(duration: 0.4), value: contentReady)
            }
            .themeBackground(themeColor)
            .refreshable {
                await fetchAllData()
            }
            .sheet(isPresented: $showRulebook) {
                TournamentRulebookView()
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
        .task {
            await fetchAllData()
        }
    }
    
    // MARK: - Subviews: Loading View
    private var loadingView: some View {
        VStack(spacing: 20) {
            ProgressView()
                .scaleEffect(1.5)
            Text("Loading Competition Board...")
                .font(.system(size: 15))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 400)
    }
    
    // MARK: - Subviews: Context Switcher
    private var contextSwitcher: some View {
        HStack(spacing: 0) {
            ForEach(CompeteContext.allCases, id: \.self) { context in
                Button(action: {
                    let impact = UISelectionFeedbackGenerator()
                    impact.selectionChanged()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        competeContext = context
                    }
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: context.icon)
                            .font(.system(size: 13, weight: .bold))
                        Text(context.rawValue)
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundColor(competeContext == context ? .white : .secondary)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(
                        Capsule()
                            .fill(competeContext == context ? Color.brandColor : Color.clear)
                    )
                }
            }
        }
        .padding(4)
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .stroke(Color(UIColor.separator).opacity(0.12), lineWidth: 0.5)
        )
        .padding(.horizontal, 20)
    }
    
    // MARK: - Subviews: Tournament Header Section
    private var tournamentHeaderSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Title & Right Side Controls
            HStack(alignment: .center) {
                Text("Compete")
                    .font(.brandTitle(size: 34))
                    .foregroundColor(.brandColor)
                
                Spacer()
                
                // Week Selector & Countdown
                Menu {
                    // Current Tournament
                    if let curr = currentTournament {
                        Button {
                            withAnimation { selectedTournamentId = curr.id }
                        } label: {
                            HStack {
                                Text("This Week")
                                if selectedTournament?.id == curr.id {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                    // Past Tournaments
                    ForEach(tournamentHistory) { tournament in
                        Button {
                            withAnimation { selectedTournamentId = tournament.id }
                        } label: {
                            HStack {
                                Text(tournament.name)
                                if selectedTournament?.id == tournament.id {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "calendar")
                            .font(.system(size: 13, weight: .semibold))
                        Text(selectedTournament?.id == currentTournament?.id ? "This Week" : (selectedTournament?.name.replacingOccurrences(of: "Week of ", with: "") ?? "Select Week"))
                            .font(.system(size: 13, weight: .bold))
                        
                        if let info = countdownInfo {
                            Text(info.text)
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(getUrgencyColor(urgency: info.urgency))
                                .clipShape(Capsule())
                        }
                        
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .foregroundColor(.primary)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                
                // Guide Button
                Button {
                    let impact = UIImpactFeedbackGenerator(style: .medium)
                    impact.impactOccurred()
                    showRulebook = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "book.closed.fill")
                            .font(.system(size: 13))
                        Text("Guide")
                            .font(.system(size: 13, weight: .semibold))
                    }
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
            }
            .padding(.horizontal, 20)
            
            // Custom Roast/Motivator Card
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(roastMessage)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(.primary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                    
                    if let participant = selectedTournament?.participants.first(where: { $0.userId == currentUserId }), participant.totalPoints == 0 {
                        Text("Time to get those gains!")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                }
                Spacer()
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(UIColor.secondarySystemGroupedBackground))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(Color(UIColor.separator).opacity(0.12), lineWidth: 0.5)
                    )
            )
            .padding(.horizontal, 20)
        }
    }
    
    // MARK: - Subviews: Tournament Leaderboard Section
    private var tournamentLeaderboardSection: some View {
        VStack(spacing: 12) {
            if let tournament = selectedTournament, !tournament.participants.isEmpty {
                ForEach(tournament.participants) { participant in
                    tournamentParticipantCard(participant: participant)
                }
            } else {
                EmptyStateView(
                    icon: "trophy",
                    title: "No Participants Yet",
                    message: "Log a workout to join the tournament!"
                )
                .padding(.vertical, 40)
            }
        }
        .padding(.horizontal, 20)
    }
    
    private func getUrgencyColor(urgency: String) -> Color {
        switch urgency {
        case "low": return .green
        case "medium": return .yellow
        case "high": return .orange
        case "critical": return .red
        default: return .secondary
        }
    }
    
    // MARK: - Subview Helpers: Tournament Participant Card
    private func tournamentParticipantCard(participant: TournamentParticipant) -> some View {
        let isCurrentUser = participant.userId == currentUserId
        let isExpanded = expandedParticipantId == participant.userId
        let isBadgesExpanded = expandedBadgesParticipantId == participant.userId
        
        let rankStyling = getRankCardStyling(rank: participant.rank, isCurrentUser: isCurrentUser)
        
        return VStack(spacing: 0) {
            HStack(spacing: 12) {
                // Rank Badge
                rankBadgeView(rank: participant.rank)
                
                // User Details
                HStack(spacing: 10) {
                    userAvatarView(user: participant.user, size: 36)
                        .overlay(
                            Circle()
                                .stroke(isCurrentUser ? Color.brandColor.opacity(0.5) : Color.clear, lineWidth: 1.5)
                        )
                    
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(participant.user.name)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(isCurrentUser ? .brandColor : .primary)
                            
                            if isCurrentUser {
                                Text("You")
                                    .font(.system(size: 9, weight: .black))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(Color.blue)
                                    .clipShape(Capsule())
                            }
                        }
                        
                        // Badges Row
                        HStack(spacing: 4) {
                            // Flame streak badge if 1st place and holds streak
                            if participant.rank == 1 && selectedTournament?.id == currentTournament?.id {
                                HStack(spacing: 2) {
                                    Image(systemName: "flame.fill")
                                        .font(.system(size: 8))
                                    Text("Winner")
                                        .font(.system(size: 9, weight: .bold))
                                }
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(LinearGradient.brandGradient)
                                .clipShape(Capsule())
                            }
                            
                            let badgesToShow = isBadgesExpanded ? participant.badges : Array(participant.badges.prefix(2))
                            ForEach(badgesToShow) { badge in
                                HStack(spacing: 2) {
                                    Image(systemName: badge.type.icon)
                                        .font(.system(size: 8))
                                    Text(badge.type.name)
                                        .font(.system(size: 9, weight: .bold))
                                }
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(getBadgeGradient(type: badge.type))
                                .clipShape(Capsule())
                            }
                            
                            if participant.badges.count > 2 {
                                Button(action: {
                                    withAnimation {
                                        expandedBadgesParticipantId = isBadgesExpanded ? nil : participant.userId
                                    }
                                }) {
                                    Text(isBadgesExpanded ? "Less" : "+\(participant.badges.count - 2) more")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundColor(.secondary)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 3)
                                        .background(Color(UIColor.tertiarySystemGroupedBackground))
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                
                Spacer()
                
                // Points Counter
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(participant.totalPoints)")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(.primary)
                    Text("pts • \(participant.workoutDays.count)d")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: isExpanded ? 20 : 20, style: .continuous)
                    .fill(rankStyling.bgColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(rankStyling.borderColor, lineWidth: rankStyling.lineWidth)
            )
            
            // Point breakdown expansion row
            VStack(spacing: 0) {
                Button(action: {
                    let impact = UIImpactFeedbackGenerator(style: .light)
                    impact.impactOccurred()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        expandedParticipantId = isExpanded ? nil : participant.userId
                    }
                }) {
                    HStack(spacing: 6) {
                        Text(isExpanded ? "Hide Point Breakdown" : "Show Point Breakdown")
                            .font(.system(size: 12, weight: .semibold))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                            .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    }
                    .foregroundColor(isCurrentUser ? .brandColor : .secondary)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(Color(UIColor.secondarySystemGroupedBackground).opacity(0.4))
                }
                .buttonStyle(.plain)
                
                if isExpanded {
                    Divider()
                    
                    VStack(alignment: .leading, spacing: 16) {
                        // 3 Category points columns
                        HStack(spacing: 8) {
                            pointsBreakdownColumn(
                                title: "Performance",
                                value: participant.pointsBreakdown.prPoints + participant.pointsBreakdown.improvementPoints + participant.pointsBreakdown.competitivePoints,
                                desc: "PRs & Competition",
                                color: .categoryChest
                            )
                            pointsBreakdownColumn(
                                title: "Volume",
                                value: participant.pointsBreakdown.exercisePoints + participant.pointsBreakdown.varietyPoints + participant.pointsBreakdown.participationPoints + participant.pointsBreakdown.consistencyPoints,
                                desc: "Work & Consistency",
                                color: .categoryArms
                            )
                            pointsBreakdownColumn(
                                title: "Bonuses",
                                value: participant.pointsBreakdown.bonusPoints,
                                desc: "Achievements",
                                color: .categoryBack
                            )
                        }
                        
                        Divider()
                        
                        // Performance Details
                        let perfPoints = participant.pointsBreakdown.prPoints + participant.pointsBreakdown.improvementPoints + participant.pointsBreakdown.competitivePoints
                        if perfPoints > 0 {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("Performance Details")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(.primary)
                                    Spacer()
                                    Text("+\(perfPoints) pts")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(.categoryChest)
                                }
                                
                                // Personal Records List
                                ForEach(participant.prDetails, id: \.exerciseId) { pr in
                                    detailItemRow(icon: "trophy.fill", title: "\(pr.exerciseName) PR", desc: pr.previousBest > 0 ? "\(pr.previousBest.formatted()) → \(pr.weight.formatted()) lbs" : "\(pr.weight.formatted()) lbs (First Time)", points: "+\(TournamentEngine.prAchievementPoints)", color: .categoryChest)
                                }
                                // Improvement Records List
                                ForEach(participant.improvementDetails, id: \.exerciseId) { imp in
                                    detailItemRow(icon: "arrow.up.forward.circle.fill", title: "\(imp.exerciseName) Gain", desc: "+\(imp.improvementPercent.formatted())% Improvement", points: "+\(min(Int(imp.improvementPercent) * 2, TournamentEngine.improvementCap))", color: .categoryChest)
                                }
                                // Competitors Takeovers
                                ForEach(participant.competitiveDetails, id: \.exerciseId) { comp in
                                    detailItemRow(icon: "bolt.fill", title: "\(comp.type) \(comp.targetUser ?? "Friend")", desc: comp.exerciseName, points: "+\(comp.points)", color: .categoryChest)
                                }
                            }
                            
                            Divider()
                        }
                        
                        // Volume Details
                        let volPoints = participant.pointsBreakdown.exercisePoints + participant.pointsBreakdown.varietyPoints + participant.pointsBreakdown.participationPoints + participant.pointsBreakdown.consistencyPoints
                        if volPoints > 0 {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("Volume & Consistency Details")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(.primary)
                                    Spacer()
                                    Text("+\(volPoints) pts")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(.categoryArms)
                                }
                                
                                if participant.pointsBreakdown.participationPoints > 0 {
                                    detailItemRow(icon: "calendar", title: "Daily Workouts", desc: "\(participant.workoutDays.count) days logged", points: "+\(participant.pointsBreakdown.participationPoints)", color: .categoryArms)
                                }
                                if participant.pointsBreakdown.varietyPoints > 0 {
                                    detailItemRow(icon: "plus.forward.to.arrow", title: "Exercise Variety", desc: "Logged exercises beyond 2 in single days", points: "+\(participant.pointsBreakdown.varietyPoints)", color: .categoryArms)
                                }
                                if participant.pointsBreakdown.exercisePoints > 0 {
                                    detailItemRow(icon: "dumbbell.fill", title: "Exercise Volume", desc: "\(participant.exerciseStats.totalExercises) exercises completed", points: "+\(participant.pointsBreakdown.exercisePoints)", color: .categoryArms)
                                }
                                if participant.pointsBreakdown.consistencyPoints > 0 {
                                    detailItemRow(icon: "checkmark.circle.fill", title: "Consistency Bonus", desc: "Worked out 5+ days this week", points: "+\(participant.pointsBreakdown.consistencyPoints)", color: .categoryArms)
                                }
                            }
                            
                            Divider()
                        }
                        
                        // Bonuses details
                        if participant.pointsBreakdown.bonusPoints > 0 {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("Achievement & Bonuses")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(.primary)
                                    Spacer()
                                    Text("+\(participant.pointsBreakdown.bonusPoints) pts")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(.categoryBack)
                                }
                                
                                if participant.exerciseStats.newExerciseBonusPoints > 0 {
                                    detailItemRow(icon: "sparkles", title: "New Exercise Bonus", desc: "Added new unique exercises to category", points: "+\(participant.exerciseStats.newExerciseBonusPoints)", color: .categoryBack)
                                }
                                
                                ForEach(participant.badges) { badge in
                                    detailItemRow(icon: badge.type.icon, title: badge.name, desc: badge.description, points: "+\(badge.points)", color: .categoryBack)
                                }
                            }
                            
                            Divider()
                        }
                        
                        // Quick Stats Footer
                        HStack(spacing: 0) {
                            quickStatItem(value: "\(participant.prDetails.count)", label: "PRs Set")
                            quickStatItem(value: "\(participant.exerciseStats.totalExercises)", label: "Exercises")
                            quickStatItem(value: "\(participant.workoutDays.count)/7", label: "Days")
                            quickStatItem(value: "\(participant.badges.count)", label: "Badges")
                        }
                    }
                    .padding(18)
                    .background(Color(UIColor.secondarySystemGroupedBackground).opacity(0.8))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(rankStyling.borderColor, lineWidth: rankStyling.lineWidth)
            )
        }
        .floatingShadow(color: isCurrentUser ? Color.brandColor.opacity(0.12) : Color.black.opacity(0.04), radius: 10, y: 3)
    }
    
    private struct RankCardStyling {
        let bgColor: Color
        let borderColor: Color
        let lineWidth: CGFloat
    }
    
    private func getRankCardStyling(rank: Int, isCurrentUser: Bool) -> RankCardStyling {
        switch rank {
        case 1:
            return RankCardStyling(
                bgColor: Color(UIColor.secondarySystemGroupedBackground),
                borderColor: Color.categoryChest.opacity(0.5),
                lineWidth: 1.5
            )
        case 2:
            return RankCardStyling(
                bgColor: Color(UIColor.secondarySystemGroupedBackground),
                borderColor: Color.gray.opacity(0.2),
                lineWidth: 1
            )
        case 3:
            return RankCardStyling(
                bgColor: Color(UIColor.secondarySystemGroupedBackground),
                borderColor: Color.categoryChest.opacity(0.2),
                lineWidth: 1
            )
        default:
            return RankCardStyling(
                bgColor: Color(UIColor.secondarySystemGroupedBackground),
                borderColor: isCurrentUser ? Color.brandColor.opacity(0.3) : Color(UIColor.separator).opacity(0.08),
                lineWidth: isCurrentUser ? 1.5 : 0.6
            )
        }
    }
    
    private func rankBadgeView(rank: Int) -> some View {
        ZStack {
            if rank == 1 {
                Circle()
                    .fill(LinearGradient(colors: [Color(hex: "fbbf24"), Color(hex: "d97706")], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 28, height: 28)
                Image(systemName: "crown.fill")
                    .font(.system(size: 13))
                    .foregroundColor(.white)
            } else if rank == 2 {
                Circle()
                    .fill(LinearGradient(colors: [Color(hex: "d1d5db"), Color(hex: "9ca3af")], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 28, height: 28)
                Image(systemName: "medal.fill")
                    .font(.system(size: 13))
                    .foregroundColor(.white)
            } else if rank == 3 {
                Circle()
                    .fill(LinearGradient(colors: [Color(hex: "f59e0b"), Color(hex: "b45309")], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 28, height: 28)
                Image(systemName: "award.fill")
                    .font(.system(size: 13))
                    .foregroundColor(.white)
            } else {
                Circle()
                    .fill(Color(UIColor.tertiarySystemGroupedBackground))
                    .frame(width: 28, height: 28)
                Text("\(rank)")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(.secondary)
            }
        }
    }
    
    private func getBadgeGradient(type: BadgeType) -> LinearGradient {
        switch type {
        case .firstPr:
            return LinearGradient(colors: [Color(hex: "ea580c"), Color(hex: "d97706")], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .consistencyKing, .volumeCrusher:
            return LinearGradient(colors: [Color(hex: "2563eb"), Color(hex: "9333ea")], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .perfectWeek:
            return LinearGradient(colors: [Color(hex: "dc2626"), Color(hex: "b91c1c")], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .categoryMaster, .coreDestroyer:
            return LinearGradient(colors: [Color(hex: "059669"), Color(hex: "047857")], startPoint: .topLeading, endPoint: .bottomTrailing)
        default:
            return LinearGradient(colors: [Color.gray, Color.gray.opacity(0.8)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
    
    private func pointsBreakdownColumn(title: String, value: Int, desc: String, color: Color) -> some View {
        VStack(alignment: .center, spacing: 2) {
            Text(title)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
            Text("\(value)")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundColor(color)
            Text(desc)
                .font(.system(size: 9))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color(UIColor.tertiarySystemGroupedBackground).opacity(0.4))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
    
    private func detailItemRow(icon: String, title: String, desc: String, points: String, color: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14))
                .foregroundColor(color)
                .frame(width: 20)
            
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.primary)
                Text(desc)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            Text(points)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundColor(.positiveGain)
        }
        .padding(.vertical, 4)
    }
    
    private func quickStatItem(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(.primary)
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
    
    // MARK: - Subviews: PR Header Section (PR Leaderboard mode)
    private var prHeaderSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                Text(headerTitle)
                    .font(.brandTitle(size: 28))
                    .foregroundColor(headerTitleColor)
                Spacer()
            }
            .padding(.horizontal, 20)
            
            HStack(spacing: 16) {
                StatPill(
                    value: "\(summaryStats.yourPRs)",
                    label: "Your PRs",
                    color: .positiveGain,
                    icon: "trophy.fill"
                )
                StatPill(
                    value: "\(summaryStats.beatingYou)",
                    label: "Beat You",
                    color: summaryStats.beatingYou > 0 ? .orange : .secondary,
                    icon: "person.2.fill"
                )
                StatPill(
                    value: "\(summaryStats.total)",
                    label: "Exercises",
                    color: .secondary,
                    icon: "dumbbell.fill"
                )
            }
            .padding(.horizontal, 20)
        }
    }
    
    private var headerTitle: String {
        if let categoryId = selectedCategoryId,
           let category = appViewModel.categories.first(where: { $0.id == categoryId }) {
            return "\(category.name) Records"
        }
        return "PR Leaderboard"
    }
    
    private var headerTitleColor: Color {
        if let categoryId = selectedCategoryId {
            let index = appViewModel.categories.firstIndex { $0.id == categoryId } ?? 0
            return Color.categoryColor(for: index)
        }
        return .primary
    }
    
    // MARK: - Subviews: Category Filter Section (PR Leaderboard mode)
    private var categoryFilterSection: some View {
        VStack(spacing: 12) {
            let categoryItems: [ScrollableSegmentPicker<UUID>.SegmentItem] = appViewModel.categories.enumerated().map { index, category in
                ScrollableSegmentPicker<UUID>.SegmentItem(
                    id: category.id,
                    title: category.name,
                    color: Color.categoryColor(for: index)
                )
            }
            
            ScrollableSegmentPicker<UUID>(
                items: categoryItems,
                selection: $selectedCategoryId,
                showAllOption: true,
                allOptionTitle: "All"
            )
            
            SearchBar(text: $searchQuery, placeholder: "Search exercises or users...")
        }
        .padding(.horizontal, 20)
    }
    
    // MARK: - Subviews: Sort Options Section (PR Leaderboard mode)
    private var sortOptionsSection: some View {
        HStack(spacing: 8) {
            ForEach(PRSortOption.allCases, id: \.self) { option in
                Button(action: {
                    withAnimation(.spring(response: 0.3)) {
                        sortBy = option
                    }
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: option.icon)
                            .font(.system(size: 12))
                        Text(option.rawValue)
                            .font(.system(size: 13, weight: .medium))
                    }
                    .foregroundColor(sortBy == option ? .white : .secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(sortBy == option ? Color.primary : Color(UIColor.tertiarySystemBackground))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 20)
    }
    
    // MARK: - Subviews: PR Leaderboard Section (PR Leaderboard mode)
    private var prLeaderboardSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            if filteredAndSortedPRs.isEmpty {
                EmptyStateView(
                    icon: searchQuery.isEmpty ? "trophy" : "magnifyingglass",
                    title: searchQuery.isEmpty ? "No PR Records" : "No Results",
                    message: searchQuery.isEmpty ?
                        (selectedCategoryId != nil ? "No records in this category yet." : "Start logging workouts to see personal records!") :
                        "No records match \"\(searchQuery)\""
                )
            } else {
                ForEach(filteredAndSortedPRs) { entry in
                    PRRecordCard(
                        entry: entry,
                        currentUserId: currentUserId,
                        categories: appViewModel.categories
                    )
                }
            }
        }
        .padding(.horizontal, 20)
    }
    
    // MARK: - Data Fetching
    private func fetchAllData() async {
        // AppViewModel fetchData
        if appViewModel.categories.isEmpty || appViewModel.exercises.isEmpty {
            await appViewModel.fetchData()
        }
        
        do {
            // Fetch all users
            let users: [UserProfile] = try await SupabaseService.shared.client
                .from("profiles")
                .select()
                .execute()
                .value
            
            // Fetch ALL exercise logs (not just current user)
            let logs: [ExerciseLog] = try await SupabaseService.shared.client
                .from("exercise_logs")
                .select()
                .execute()
                .value
            
            await MainActor.run {
                self.allUsers = users
                self.allExerciseLogs = logs
                self.isLoading = false
                
                withAnimation(.easeOut(duration: 0.4).delay(0.1)) {
                    self.contentReady = true
                }
            }
        } catch {
            print("Error fetching dynamic compete / tournament data: \(error)")
            await MainActor.run {
                self.isLoading = false
                self.contentReady = true
            }
        }
    }
    
    // MARK: - Calculations for PR records
    private func calculatePRLeaderboard() -> [PRLeaderboardEntry] {
        var entries: [PRLeaderboardEntry] = []
        
        for exercise in appViewModel.exercises {
            let logsForExercise = allExerciseLogs.filter { $0.exerciseId == exercise.id }
            guard let maxLog = logsForExercise.max(by: { $0.weight < $1.weight }) else { continue }
            
            let maxWeight = maxLog.weight
            let tiedLogs = logsForExercise.filter { $0.weight == maxWeight }
            
            let uniqueUserIds = Set(tiedLogs.map { $0.userId })
            let tiedUsers = uniqueUserIds.compactMap { userId in allUsers.first(where: { $0.id == userId }) }
            
            let category = appViewModel.categories.first(where: { $0.id == exercise.categoryId })
            let categoryIndex = appViewModel.categories.firstIndex(where: { $0.id == exercise.categoryId })
            
            let currentUserBest: Double? = {
                guard let userId = currentUserId else { return nil }
                return logsForExercise.filter { $0.userId == userId }.map { $0.weight }.max()
            }()
            
            let deficit: Double? = {
                guard let userBest = currentUserBest else { return maxWeight }
                if userBest >= maxWeight { return nil }
                return maxWeight - userBest
            }()
            
            if tiedUsers.count == 1 {
                entries.append(PRLeaderboardEntry(
                    id: UUID(),
                    exerciseId: exercise.id,
                    exerciseName: exercise.name,
                    categoryId: exercise.categoryId,
                    categoryName: category?.name,
                    categoryIndex: categoryIndex,
                    user: tiedUsers[0],
                    weight: maxWeight,
                    timestamp: maxLog.timestamp,
                    isTie: false,
                    tiedUsers: nil,
                    currentUserBest: currentUserBest,
                    deficit: deficit
                ))
            } else if tiedUsers.count > 1 {
                entries.append(PRLeaderboardEntry(
                    id: UUID(),
                    exerciseId: exercise.id,
                    exerciseName: exercise.name,
                    categoryId: exercise.categoryId,
                    categoryName: category?.name,
                    categoryIndex: categoryIndex,
                    user: tiedUsers[0],
                    weight: maxWeight,
                    timestamp: maxLog.timestamp,
                    isTie: true,
                    tiedUsers: tiedUsers,
                    currentUserBest: currentUserBest,
                    deficit: deficit
                ))
            }
        }
        
        return entries
    }
    
    // MARK: - Avatar Helper View
    private func userAvatarView(user: UserProfile, size: CGFloat) -> some View {
        if let avatarUrl = user.avatarUrl, let url = URL(string: avatarUrl) {
            return AnyView(
                AsyncImage(url: url) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    avatarPlaceholder(user: user, size: size)
                }
                .frame(width: size, height: size)
                .clipShape(Circle())
            )
        } else {
            return AnyView(avatarPlaceholder(user: user, size: size))
        }
    }
    
    private func avatarPlaceholder(user: UserProfile, size: CGFloat) -> some View {
        ZStack {
            Circle()
                .fill(Color.brandColor.opacity(0.2))
                .frame(width: size, height: size)
            
            Text(String(user.name.prefix(1)).uppercased())
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundColor(.brandColor)
        }
    }
}

// MARK: - Supporting Models

struct PRLeaderboardEntry: Identifiable {
    let id: UUID
    let exerciseId: UUID
    let exerciseName: String
    let categoryId: UUID
    let categoryName: String?
    let categoryIndex: Int?
    let user: UserProfile
    let weight: Double
    let timestamp: Date
    let isTie: Bool
    let tiedUsers: [UserProfile]?
    let currentUserBest: Double?
    let deficit: Double? // nil means user holds or ties the PR
}

// MARK: - Stat Pill (compact stat display)
struct StatPill: View {
    let value: String
    let label: String
    let color: Color
    let icon: String
    
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundColor(color)
            
            VStack(alignment: .leading, spacing: 0) {
                Text(value)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                Text(label)
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(color.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

// MARK: - PR Record Card (Redesigned)
struct PRRecordCard: View {
    let entry: PRLeaderboardEntry
    let currentUserId: UUID?
    let categories: [Category]
    
    private var categoryColor: Color {
        guard let index = entry.categoryIndex else { return .brandColor }
        return Color.categoryColor(for: index)
    }
    
    private var isCurrentUserPR: Bool {
        if entry.isTie, let users = entry.tiedUsers {
            return users.contains { $0.id == currentUserId }
        }
        return entry.user.id == currentUserId
    }
    
    private var statusInfo: (text: String, color: Color, icon: String) {
        if isCurrentUserPR {
            if entry.isTie {
                return ("You're Tied", .orange, "equal.circle.fill")
            }
            return ("Your PR", .positiveGain, "trophy.fill")
        } else if let deficit = entry.deficit {
            return ("+\(deficit.formatted()) to beat", .orange, "arrow.up.circle.fill")
        } else {
            return ("Beating you", .secondary, "person.fill")
        }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Top row: Exercise name + category badge
            HStack(alignment: .center) {
                Text(entry.exerciseName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(categoryColor)
                    .lineLimit(1)
                
                Spacer()
                
                // Status badge
                HStack(spacing: 4) {
                    Image(systemName: statusInfo.icon)
                        .font(.system(size: 10))
                    Text(statusInfo.text)
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundColor(statusInfo.color)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(statusInfo.color.opacity(0.12))
                .clipShape(Capsule())
            }
            
            // Bottom row: User info + Weight
            HStack(alignment: .center, spacing: 12) {
                // User avatars
                if entry.isTie, let users = entry.tiedUsers {
                    HStack(spacing: -8) {
                        ForEach(users.prefix(3), id: \.id) { user in
                            UserProfileAvatarView(user: user, size: 28)
                                .overlay(
                                    Circle()
                                        .stroke(Color(UIColor.systemBackground), lineWidth: 2)
                                )
                        }
                        
                        if users.count > 3 {
                            ZStack {
                                Circle()
                                    .fill(Color(UIColor.tertiarySystemBackground))
                                    .frame(width: 28, height: 28)
                                
                                Text("+\(users.count - 3)")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(.secondary)
                            }
                            .overlay(
                                Circle()
                                    .stroke(Color(UIColor.systemBackground), lineWidth: 2)
                            )
                        }
                    }
                    
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(users.count) users tied")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.primary)
                        Text(entry.timestamp.formattedRelative())
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                } else {
                    UserProfileAvatarView(user: entry.user, size: 28)
                    
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text(entry.user.name)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.primary)
                            
                            if isCurrentUserPR && !entry.isTie {
                                Text("You")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(Color.blue)
                                    .clipShape(Capsule())
                            }
                        }
                        Text(entry.timestamp.formattedRelative())
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                }
                
                Spacer()
                
                // Weight display
                VStack(alignment: .trailing, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(entry.weight.formatted())
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundColor(.primary)
                        Text("lbs")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                    
                    // Show user's best if not holding PR
                    if !isCurrentUserPR, let userBest = entry.currentUserBest {
                        Text("Your best: \(userBest.formatted())")
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(UIColor.secondarySystemBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [categoryColor.opacity(isCurrentUserPR ? 0.1 : 0.04), Color.clear],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isCurrentUserPR ? categoryColor.opacity(0.25) : categoryColor.opacity(0.1), lineWidth: isCurrentUserPR ? 1.5 : 1)
        )
    }
}

// MARK: - UserProfileAvatarView (avatar helper for PRRecordCard)
struct UserProfileAvatarView: View {
    let user: UserProfile
    var size: CGFloat = 32
    
    var body: some View {
        if let avatarUrl = user.avatarUrl, let url = URL(string: avatarUrl) {
            AsyncImage(url: url) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } placeholder: {
                avatarPlaceholder
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
        } else {
            avatarPlaceholder
        }
    }
    
    private var avatarPlaceholder: some View {
        ZStack {
            Circle()
                .fill(Color.brandColor.opacity(0.2))
                .frame(width: size, height: size)
            
            Text(String(user.name.prefix(1)).uppercased())
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundColor(.brandColor)
        }
    }
}

