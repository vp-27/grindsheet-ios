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
    
    // All PRs across all users
    var prLeaderboard: [PRLeaderboardEntry] {
        calculatePRLeaderboard()
    }
    
    // Filtered and sorted PRs
    var filteredAndSortedPRs: [PRLeaderboardEntry] {
        var filtered = prLeaderboard
        
        // Filter by category
        if let categoryId = selectedCategoryId {
            filtered = filtered.filter { $0.categoryId == categoryId }
        }
        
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
    
    // Summary stats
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
        if let categoryId = selectedCategoryId {
            let index = appViewModel.categories.firstIndex { $0.id == categoryId } ?? 0
            return Color.categoryColor(for: index)
        }
        return .brandTeal
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    if isLoading {
                        loadingView
                    } else {
                        // Header Section
                        headerSection
                            .padding(.top, 8)
                        
                        // Category Filter + Search
                        categoryFilterSection
                        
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
            .themeBackground(themeColor)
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
    
    // MARK: - Header Section
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Title with dynamic color based on category
            HStack(alignment: .center) {
                Text(headerTitle)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(headerTitleColor)
                
                Spacer()
            }
            
            // Summary stats row
            HStack(spacing: 16) {
                // Your PRs
                StatPill(
                    value: "\(summaryStats.yourPRs)",
                    label: "Your PRs",
                    color: .positiveGain,
                    icon: "trophy.fill"
                )
                
                // Others beating you
                StatPill(
                    value: "\(summaryStats.beatingYou)",
                    label: "Beat You",
                    color: summaryStats.beatingYou > 0 ? .orange : .secondary,
                    icon: "person.2.fill"
                )
                
                // Total exercises
                StatPill(
                    value: "\(summaryStats.total)",
                    label: "Exercises",
                    color: .secondary,
                    icon: "dumbbell.fill"
                )
            }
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
    
    // MARK: - Category Filter Section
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
            
            // Search bar
            SearchBar(text: $searchQuery, placeholder: "Search exercises or users...")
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
    
    private func calculatePRLeaderboard() -> [PRLeaderboardEntry] {
        var entries: [PRLeaderboardEntry] = []
        
        for exercise in appViewModel.exercises {
            let logsForExercise = allExerciseLogs.filter { $0.exerciseId == exercise.id }
            guard let maxLog = logsForExercise.max(by: { $0.weight < $1.weight }) else { continue }
            
            let maxWeight = maxLog.weight
            let tiedLogs = logsForExercise.filter { $0.weight == maxWeight }
            
            // Get unique user IDs who have the max weight
            let uniqueUserIds = Set(tiedLogs.map { $0.userId })
            let tiedUsers = uniqueUserIds.compactMap { userId in allUsers.first(where: { $0.id == userId }) }
            
            let category = appViewModel.categories.first(where: { $0.id == exercise.categoryId })
            let categoryIndex = appViewModel.categories.firstIndex(where: { $0.id == exercise.categoryId })
            
            // Get current user's best for this exercise
            let currentUserBest: Double? = {
                guard let userId = currentUserId else { return nil }
                return logsForExercise.filter { $0.userId == userId }.map { $0.weight }.max()
            }()
            
            // Calculate deficit (how much the user needs to beat the PR)
            let deficit: Double? = {
                guard let userBest = currentUserBest else { return maxWeight } // No logs = full deficit
                if userBest >= maxWeight { return nil } // User holds PR or is tied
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
    
    private var themeColor: Color {
        if let categoryId = selectedCategoryId {
            let index = appViewModel.categories.firstIndex { $0.id == categoryId } ?? 0
            return Color.categoryColor(for: index)
        }
        return .brandTeal
    }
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

// MARK: - User Avatar View
struct UserAvatarView: View {
    let user: UserProfile
    var size: CGFloat = 32
    
    private var themeColor: Color {
        if let categoryId = selectedCategoryId {
            let index = appViewModel.categories.firstIndex { $0.id == categoryId } ?? 0
            return Color.categoryColor(for: index)
        }
        return .brandTeal
    }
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

// MARK: - PR Record Card (Redesigned)
struct PRRecordCard: View {
    let entry: PRLeaderboardEntry
    let currentUserId: UUID?
    let categories: [Category]
    
    private var categoryColor: Color {
        guard let index = entry.categoryIndex else { return .brandTeal }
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
    
    private var themeColor: Color {
        if let categoryId = selectedCategoryId {
            let index = appViewModel.categories.firstIndex { $0.id == categoryId } ?? 0
            return Color.categoryColor(for: index)
        }
        return .brandTeal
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
                    
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(users.count) users tied")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.primary)
                        Text(entry.timestamp.formattedRelative())
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                } else {
                    UserAvatarView(user: entry.user, size: 28)
                    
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
