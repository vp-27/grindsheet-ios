import SwiftUI
import Supabase

// MARK: - PR Records View (Compete Tab)
struct TournamentView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    
    // Data state
    @State private var allUsers: [UserProfile] = []
    @State private var allExerciseLogs: [ExerciseLog] = []
    @State private var selectedCategoryId: UUID?
    @State private var searchQuery: String = ""
    @State private var sortBy: PRSortOption = .weight
    @State private var showSoloPRs: Bool = false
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
    
    // PR Championship Summary
    var prChampionship: PRChampionshipSummary {
        calculatePRChampionshipSummary()
    }
    
    // Friends' PRs that can be beaten
    var friendsSoloPRs: [FriendPRChallenge] {
        calculateFriendsSoloPRs()
    }
    
    // All PRs across all users
    var prLeaderboard: [PRLeaderboardEntry] {
        calculatePRLeaderboard()
    }
    
    // Filtered and sorted PRs
    var filteredAndSortedPRs: [PRLeaderboardEntry] {
        var filtered = prLeaderboard
        
        // Filter by search
        if !searchQuery.isEmpty {
            filtered = filtered.filter { entry in
                entry.exerciseName.lowercased().contains(searchQuery.lowercased()) ||
                entry.user.name.lowercased().contains(searchQuery.lowercased()) ||
                (entry.categoryName?.lowercased().contains(searchQuery.lowercased()) ?? false)
            }
        }
        
        // Sort
        switch sortBy {
        case .weight:
            return filtered.sorted { $0.weight > $1.weight }
        case .recent:
            return filtered.sorted { $0.timestamp > $1.timestamp }
        case .exercise:
            return filtered.sorted { $0.exerciseName < $1.exerciseName }
        }
    }
    
    // Current user ID
    var currentUserId: UUID? {
        authViewModel.user?.id
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 20) {
                    if isLoading {
                        loadingView
                    } else {
                        // Category Filter
                        categoryFilterSection
                            .padding(.top, 8)
                        
                        // PR Champion Summary Card
                        prChampionCard
                        
                        // Friends' PRs to Beat (Challenges)
                        if !friendsSoloPRs.isEmpty {
                            friendsChallengesSection
                        }
                        
                        // Search Bar
                        SearchBar(text: $searchQuery, placeholder: "Search records...")
                        
                        // Sort Options
                        sortOptionsSection
                        
                        // PR Leaderboard
                        prLeaderboardSection
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 100)
                .opacity(contentReady ? 1 : 0)
                .offset(y: contentReady ? 0 : 20)
                .animation(.easeOut(duration: 0.4), value: contentReady)
            }
            .background(Color(UIColor.systemBackground))
            .navigationTitle("PR Records")
            .navigationBarTitleDisplayMode(.large)
            .refreshable {
                await fetchAllData()
            }
        }
        .task {
            await fetchAllData()
        }
    }
    
    // MARK: - Loading View
    private var loadingView: some View {
        VStack(spacing: 20) {
            ProgressView()
                .scaleEffect(1.5)
            Text("Loading PR Records...")
                .font(.system(size: 15))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 300)
    }
    
    // MARK: - Category Filter Section
    private var categoryFilterSection: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                // All button
                CategoryFilterChip(
                    title: "All",
                    isSelected: selectedCategoryId == nil,
                    color: .primary,
                    action: {
                        withAnimation(.spring(response: 0.3)) {
                            selectedCategoryId = nil
                        }
                    }
                )
                
                // Category buttons
                ForEach(Array(appViewModel.categories.enumerated()), id: \.element.id) { index, category in
                    CategoryFilterChip(
                        title: category.name,
                        isSelected: selectedCategoryId == category.id,
                        color: Color.categoryColor(for: index),
                        action: {
                            withAnimation(.spring(response: 0.3)) {
                                selectedCategoryId = category.id
                            }
                        }
                    )
                }
            }
        }
    }
    
    // MARK: - PR Champion Card
    private var prChampionCard: some View {
        let categoryColor = selectedCategoryId.flatMap { catId in
            appViewModel.categories.firstIndex(where: { $0.id == catId }).map { Color.categoryColor(for: $0) }
        } ?? Color(hex: "fbbf24") // Default amber/gold
        
        return VStack(spacing: 16) {
            // Header with Crown icon
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [categoryColor.opacity(0.3), categoryColor.opacity(0.6)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 48, height: 48)
                    
                    Image(systemName: "crown.fill")
                        .font(.system(size: 22))
                        .foregroundColor(categoryColor)
                }
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(prChampionship.champion != nil ? "PR Champion: \(prChampionship.champion!.name)" : "PR Championship")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(categoryColor)
                    
                    Text(prChampionship.champion != nil ?
                         "\(prChampionship.championCount) PR\(prChampionship.championCount != 1 ? "s" : "") out of \(prChampionship.totalExercises) exercises" :
                         "\(prChampionship.totalExercises) exercises tracked")
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                }
                
                Spacer()
            }
            
            // Leaderboard summary
            if !prChampionship.summary.isEmpty {
                Divider()
                
                VStack(spacing: 8) {
                    ForEach(Array(prChampionship.summary.prefix(3).enumerated()), id: \.element.user.id) { index, item in
                        HStack(spacing: 12) {
                            // Rank icon
                            Group {
                                if index == 0 {
                                    Image(systemName: "crown.fill")
                                        .foregroundColor(categoryColor)
                                } else if index == 1 {
                                    Image(systemName: "medal.fill")
                                        .foregroundColor(.gray)
                                } else {
                                    Image(systemName: "trophy.fill")
                                        .foregroundColor(Color(hex: "CD7F32"))
                                }
                            }
                            .font(.system(size: 14))
                            .frame(width: 20)
                            
                            // Avatar
                            UserAvatarView(user: item.user, size: 32)
                            
                            // Name
                            Text(item.user.name)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.primary)
                            
                            Spacer()
                            
                            // PR Count badge
                            Text("\(item.prCount) PR\(item.prCount != 1 ? "s" : "")")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(categoryColor)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(categoryColor.opacity(0.15))
                                .clipShape(Capsule())
                        }
                        .padding(.vertical, 8)
                        .padding(.horizontal, 12)
                        .background(categoryColor.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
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
                                colors: [categoryColor.opacity(0.1), Color.clear],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(categoryColor.opacity(0.2), lineWidth: 1)
        )
    }
    
    // MARK: - Friends Challenges Section
    private var friendsChallengesSection: some View {
        VStack(spacing: 12) {
            // Header button
            Button(action: {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                    showSoloPRs.toggle()
                }
            }) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(Color.orange.opacity(0.15))
                            .frame(width: 40, height: 40)
                        
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 18))
                            .foregroundColor(.orange)
                    }
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Friends' PRs to Beat")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.primary)
                        
                        Text("\(friendsSoloPRs.count) challenges available")
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                    }
                    
                    Spacer()
                    
                    Text(showSoloPRs ? "Hide" : "Show")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.orange)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.orange.opacity(0.1))
                        .clipShape(Capsule())
                    
                    Image(systemName: "chevron.down")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.orange)
                        .rotationEffect(.degrees(showSoloPRs ? 180 : 0))
                }
                .padding(16)
                .background(Color(UIColor.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.orange.opacity(0.2), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            
            // Challenges list
            if showSoloPRs {
                VStack(spacing: 10) {
                    ForEach(friendsSoloPRs.prefix(10)) { challenge in
                        FriendChallengeCard(challenge: challenge, categories: appViewModel.categories)
                    }
                    
                    if friendsSoloPRs.count > 10 {
                        Text("And \(friendsSoloPRs.count - 10) more challenges...")
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                            .padding(.top, 8)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
    
    // MARK: - Sort Options Section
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
    }
    
    // MARK: - PR Leaderboard Section
    private var prLeaderboardSection: some View {
        VStack(alignment: .leading, spacing: 12) {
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
                    PRLeaderboardCard(
                        entry: entry,
                        isCurrentUser: entry.user.id == currentUserId,
                        categories: appViewModel.categories
                    )
                }
            }
        }
    }
    
    // MARK: - Data Fetching
    private func fetchAllData() async {
        isLoading = true
        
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
                
                // Animate content in
                withAnimation(.easeOut(duration: 0.4).delay(0.1)) {
                    self.contentReady = true
                }
            }
        } catch {
            print("Error fetching PR data: \(error)")
            await MainActor.run {
                self.isLoading = false
                self.contentReady = true
            }
        }
    }
    
    // MARK: - Calculations
    
    private func calculatePRChampionshipSummary() -> PRChampionshipSummary {
        guard !allUsers.isEmpty, !allExerciseLogs.isEmpty else {
            return PRChampionshipSummary(champion: nil, championCount: 0, totalExercises: 0, summary: [])
        }
        
        let filteredExercises = selectedCategoryId == nil ?
            appViewModel.exercises :
            appViewModel.exercises.filter { $0.categoryId == selectedCategoryId }
        
        // For each exercise, find who holds the PR
        var prCountByUser: [UUID: Int] = [:]
        
        for exercise in filteredExercises {
            let logsForExercise = allExerciseLogs.filter { $0.exerciseId == exercise.id }
            if let maxLog = logsForExercise.max(by: { $0.weight < $1.weight }) {
                // Find all users with this max weight (ties)
                let maxWeight = maxLog.weight
                let tiedUsers = Set(logsForExercise.filter { $0.weight == maxWeight }.map { $0.userId })
                
                for userId in tiedUsers {
                    prCountByUser[userId, default: 0] += 1
                }
            }
        }
        
        // Build summary
        let summary: [PRChampionEntry] = prCountByUser.compactMap { userId, count in
            guard let user = allUsers.first(where: { $0.id == userId }) else { return nil }
            return PRChampionEntry(user: user, prCount: count)
        }.sorted { $0.prCount > $1.prCount }
        
        let champion = summary.first
        
        return PRChampionshipSummary(
            champion: champion?.user,
            championCount: champion?.prCount ?? 0,
            totalExercises: filteredExercises.count,
            summary: summary
        )
    }
    
    private func calculateFriendsSoloPRs() -> [FriendPRChallenge] {
        guard let currentUserId = currentUserId else { return [] }
        
        var challenges: [FriendPRChallenge] = []
        
        let filteredExercises = selectedCategoryId == nil ?
            appViewModel.exercises :
            appViewModel.exercises.filter { $0.categoryId == selectedCategoryId }
        
        let currentUserLogs = allExerciseLogs.filter { $0.userId == currentUserId }
        let friendsLogs = allExerciseLogs.filter { $0.userId != currentUserId }
        
        for exercise in filteredExercises {
            // Get current user's best
            let currentUserBest = currentUserLogs
                .filter { $0.exerciseId == exercise.id }
                .map { $0.weight }
                .max() ?? 0
            
            // Get friends' PRs for this exercise
            var friendsPRs: [UUID: (weight: Double, timestamp: Date)] = [:]
            for log in friendsLogs where log.exerciseId == exercise.id {
                if let existing = friendsPRs[log.userId] {
                    if log.weight > existing.weight {
                        friendsPRs[log.userId] = (log.weight, log.timestamp)
                    }
                } else {
                    friendsPRs[log.userId] = (log.weight, log.timestamp)
                }
            }
            
            // Find beatable PRs
            for (userId, pr) in friendsPRs where pr.weight > currentUserBest {
                guard let friend = allUsers.first(where: { $0.id == userId }) else { continue }
                
                let category = appViewModel.categories.first(where: { $0.id == exercise.categoryId })
                
                challenges.append(FriendPRChallenge(
                    id: UUID(),
                    exerciseId: exercise.id,
                    exerciseName: exercise.name,
                    categoryId: exercise.categoryId,
                    categoryName: category?.name,
                    friend: friend,
                    friendPR: pr.weight,
                    userBest: currentUserBest,
                    deficit: pr.weight - currentUserBest,
                    timestamp: pr.timestamp
                ))
            }
        }
        
        // Sort by smallest deficit (closest to beating)
        return challenges.sorted { $0.deficit < $1.deficit }
    }
    
    private func calculatePRLeaderboard() -> [PRLeaderboardEntry] {
        var entries: [PRLeaderboardEntry] = []
        
        let filteredExercises = selectedCategoryId == nil ?
            appViewModel.exercises :
            appViewModel.exercises.filter { $0.categoryId == selectedCategoryId }
        
        for exercise in filteredExercises {
            let logsForExercise = allExerciseLogs.filter { $0.exerciseId == exercise.id }
            guard let maxLog = logsForExercise.max(by: { $0.weight < $1.weight }) else { continue }
            
            let maxWeight = maxLog.weight
            let tiedLogs = logsForExercise.filter { $0.weight == maxWeight }
            
            // Get unique user IDs who have the max weight
            let uniqueUserIds = Set(tiedLogs.map { $0.userId })
            let tiedUsers = uniqueUserIds.compactMap { userId in allUsers.first(where: { $0.id == userId }) }
            
            let category = appViewModel.categories.first(where: { $0.id == exercise.categoryId })
            let categoryIndex = appViewModel.categories.firstIndex(where: { $0.id == exercise.categoryId })
            
            // Check if the PR holder is currently at their PR (most recent log equals PR)
            let isAtPR = tiedLogs.contains { log in
                let userLogs = logsForExercise.filter { $0.userId == log.userId }.sorted { $0.timestamp > $1.timestamp }
                return userLogs.first?.weight == maxWeight
            }
            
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
                    isAtPR: isAtPR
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
                    isAtPR: isAtPR
                ))
            }
        }
        
        return entries
    }
}

// MARK: - Supporting Models

struct PRChampionshipSummary {
    let champion: UserProfile?
    let championCount: Int
    let totalExercises: Int
    let summary: [PRChampionEntry]
}

struct PRChampionEntry {
    let user: UserProfile
    let prCount: Int
}

struct FriendPRChallenge: Identifiable {
    let id: UUID
    let exerciseId: UUID
    let exerciseName: String
    let categoryId: UUID
    let categoryName: String?
    let friend: UserProfile
    let friendPR: Double
    let userBest: Double
    let deficit: Double
    let timestamp: Date
}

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
    let isAtPR: Bool // Whether user's most recent log is at their PR
}

// MARK: - User Avatar View
struct UserAvatarView: View {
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
                .fill(Color.brandTeal.opacity(0.2))
                .frame(width: size, height: size)
            
            Text(String(user.name.prefix(1)).uppercased())
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundColor(.brandTeal)
        }
    }
}

// MARK: - Friend Challenge Card
struct FriendChallengeCard: View {
    let challenge: FriendPRChallenge
    let categories: [Category]
    
    private var categoryColor: Color {
        guard let index = categories.firstIndex(where: { $0.id == challenge.categoryId }) else {
            return .brandTeal
        }
        return Color.categoryColor(for: index)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Top row: Exercise name + category
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(challenge.exerciseName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(categoryColor)
                    
                    Text("Beat \(challenge.friend.name)'s PR")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary.opacity(0.5))
            }
            
            // Bottom row: User info + target
            HStack {
                UserAvatarView(user: challenge.friend, size: 28)
                
                VStack(alignment: .leading, spacing: 1) {
                    Text("Your best: \(challenge.userBest.formatted()) lbs")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                    
                    Text("Need +\(challenge.deficit.formatted()) lbs to beat")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.orange)
                }
                
                Spacer()
                
                VStack(alignment: .trailing, spacing: 1) {
                    Text(challenge.friendPR.formatted())
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundColor(.orange)
                    
                    Text("lbs PR")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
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
                                colors: [categoryColor.opacity(0.08), Color.clear],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(categoryColor.opacity(0.15), lineWidth: 1)
        )
    }
}

// MARK: - PR Leaderboard Card
struct PRLeaderboardCard: View {
    let entry: PRLeaderboardEntry
    let isCurrentUser: Bool
    let categories: [Category]
    
    private var categoryColor: Color {
        guard let index = entry.categoryIndex else { return .brandTeal }
        return Color.categoryColor(for: index)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Top row: Exercise name + time
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.exerciseName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(categoryColor)
                        .lineLimit(2)
                    
                    HStack(spacing: 4) {
                        if entry.isTie, let users = entry.tiedUsers {
                            Text("\(users.count) users tied")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        } else {
                            Text(entry.user.name)
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }
                        
                        if isCurrentUser {
                            Text("You")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.blue)
                                .clipShape(Capsule())
                        }
                        
                        // At PR indicator
                        if entry.isAtPR {
                            HStack(spacing: 2) {
                                Image(systemName: "flame.fill")
                                    .font(.system(size: 9))
                                Text("At PR")
                                    .font(.system(size: 10, weight: .medium))
                            }
                            .foregroundColor(.orange)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.15))
                            .clipShape(Capsule())
                        }
                    }
                }
                
                Spacer()
                
                VStack(alignment: .trailing, spacing: 2) {
                    Text(entry.timestamp.formattedRelative())
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                    
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary.opacity(0.5))
                }
            }
            
            // Bottom row: Avatars + Weight
            HStack {
                // User avatars
                if entry.isTie, let users = entry.tiedUsers {
                    HStack(spacing: -8) {
                        ForEach(users.prefix(3), id: \.id) { user in
                            UserAvatarView(user: user, size: 28)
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
                } else {
                    UserAvatarView(user: entry.user, size: 28)
                }
                
                Spacer()
                
                // Weight
                VStack(alignment: .trailing, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(entry.weight.formatted())
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundColor(.primary)
                    }
                    
                    HStack(spacing: 4) {
                        Text("lbs")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                        
                        if entry.isTie {
                            HStack(spacing: 2) {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 9))
                                Text("Tied")
                                    .font(.system(size: 10, weight: .medium))
                            }
                            .foregroundColor(Color(hex: "f59e0b"))
                        }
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
                                colors: [categoryColor.opacity(isCurrentUser ? 0.12 : 0.06), Color.clear],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isCurrentUser ? categoryColor.opacity(0.3) : categoryColor.opacity(0.12), lineWidth: isCurrentUser ? 1.5 : 1)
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

// MARK: - Feature Preview Row (kept for potential future use)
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
