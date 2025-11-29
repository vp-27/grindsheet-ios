import SwiftUI
import Supabase

struct HistoryView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    
    @State private var searchQuery: String = ""
    @State private var selectedCategory: UUID? = nil
    @State private var sortOrder: SortOrder = .newest
    @State private var expandedLogId: UUID? = nil
    
    enum SortOrder: String, CaseIterable {
        case newest = "Newest"
        case oldest = "Oldest"
    }
    
    // Filtered and grouped logs
    var groupedLogs: [(date: Date, logs: [ExerciseLog])] {
        var filtered = appViewModel.exerciseLogs
        
        // Search filter
        if !searchQuery.isEmpty {
            let query = searchQuery.lowercased()
            filtered = filtered.filter { log in
                let exerciseName = appViewModel.getExerciseName(id: log.exerciseId).lowercased()
                let categoryName = getCategoryName(for: log.exerciseId).lowercased()
                let note = log.note?.lowercased() ?? ""
                return exerciseName.contains(query) || categoryName.contains(query) || note.contains(query)
            }
        }
        
        // Category filter
        if let categoryId = selectedCategory {
            let categoryExercises = appViewModel.exercises.filter { $0.categoryId == categoryId }.map { $0.id }
            filtered = filtered.filter { categoryExercises.contains($0.exerciseId) }
        }
        
        // Sort
        filtered.sort { log1, log2 in
            sortOrder == .newest ? log1.timestamp > log2.timestamp : log1.timestamp < log2.timestamp
        }
        
        // Group by date
        let grouped = Dictionary(grouping: filtered) { log in
            Calendar.current.startOfDay(for: log.timestamp)
        }
        
        let sortedDates = grouped.keys.sorted { sortOrder == .newest ? $0 > $1 : $0 < $1 }
        
        return sortedDates.map { date in
            (date, grouped[date]!)
        }
    }
    
    func getCategoryName(for exerciseId: UUID) -> String {
        guard let exercise = appViewModel.exercises.first(where: { $0.id == exerciseId }),
              let category = appViewModel.categories.first(where: { $0.id == exercise.categoryId }) else {
            return ""
        }
        return category.name
    }
    
    func getCategoryColor(for exerciseId: UUID) -> Color {
        guard let exercise = appViewModel.exercises.first(where: { $0.id == exerciseId }),
              let categoryIndex = appViewModel.categories.firstIndex(where: { $0.id == exercise.categoryId }) else {
            return .brandTeal
        }
        return Color.categoryColor(for: categoryIndex)
    }
    
    func getExercise(for exerciseId: UUID) -> Exercise? {
        appViewModel.exercises.first(where: { $0.id == exerciseId })
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Category Filter Pills
                categoryFilterSection
                
                // Content
                if appViewModel.exerciseLogs.isEmpty {
                    emptyStateView
                } else if groupedLogs.isEmpty {
                    noResultsView
                } else {
                    historyListView
                }
            }
            .background(Color(UIColor.systemBackground))
            .navigationTitle("History")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    sortMenuButton
                }
            }
            .searchable(text: $searchQuery, prompt: "Search exercises...")
            .refreshable {
                if let userId = authViewModel.user?.id {
                    await appViewModel.fetchLogs(userId: userId)
                }
            }
        }
    }
    
    // MARK: - Category Filter Section
    private var categoryFilterSection: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                // All filter
                CategoryFilterChip(
                    title: "All",
                    isSelected: selectedCategory == nil,
                    color: .brandTeal,
                    action: { 
                        withAnimation(.spring(response: 0.3)) {
                            selectedCategory = nil 
                        }
                    }
                )
                
                // Category filters
                ForEach(Array(appViewModel.categories.enumerated()), id: \.element.id) { index, category in
                    CategoryFilterChip(
                        title: category.name,
                        isSelected: selectedCategory == category.id,
                        color: Color.categoryColor(for: index),
                        action: { 
                            withAnimation(.spring(response: 0.3)) {
                                selectedCategory = category.id 
                            }
                        }
                    )
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }
    
    // MARK: - Sort Menu Button
    private var sortMenuButton: some View {
        Menu {
            Picker("Sort By", selection: $sortOrder) {
                ForEach(SortOrder.allCases, id: \.self) { order in
                    Label(order.rawValue, systemImage: order == .newest ? "arrow.down" : "arrow.up")
                        .tag(order)
                }
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.brandTeal)
        }
    }
    
    // MARK: - Empty State
    private var emptyStateView: some View {
        VStack {
            Spacer()
            EmptyStateView(
                icon: "clock.fill",
                title: "No Exercise History",
                message: "Start logging exercises to see your history here!"
            )
            .padding(.horizontal, 20)
            Spacer()
        }
    }
    
    // MARK: - No Results
    private var noResultsView: some View {
        VStack {
            Spacer()
            EmptyStateView(
                icon: "magnifyingglass",
                title: "No Results Found",
                message: "Try adjusting your search or filters",
                action: {
                    searchQuery = ""
                    selectedCategory = nil
                },
                actionTitle: "Clear Filters"
            )
            .padding(.horizontal, 20)
            Spacer()
        }
    }
    
    // MARK: - History List
    private var historyListView: some View {
        ScrollView {
            LazyVStack(spacing: 24) {
                ForEach(groupedLogs, id: \.date) { group in
                    HistoryDayGroup(
                        date: group.date,
                        logs: group.logs,
                        expandedLogId: $expandedLogId,
                        getCategoryColor: getCategoryColor,
                        getExercise: getExercise,
                        appViewModel: appViewModel,
                        authViewModel: authViewModel
                    )
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 100)
        }
    }
}

// MARK: - History Day Group
struct HistoryDayGroup: View {
    let date: Date
    let logs: [ExerciseLog]
    @Binding var expandedLogId: UUID?
    let getCategoryColor: (UUID) -> Color
    let getExercise: (UUID) -> Exercise?
    let appViewModel: AppViewModel
    let authViewModel: AuthViewModel
    
    private var categoryColors: [Color] {
        var colors: [Color] = []
        var seenCategories: Set<UUID> = []
        
        for log in logs {
            if let exercise = appViewModel.exercises.first(where: { $0.id == log.exerciseId }),
               !seenCategories.contains(exercise.categoryId) {
                seenCategories.insert(exercise.categoryId)
                if let categoryIndex = appViewModel.categories.firstIndex(where: { $0.id == exercise.categoryId }) {
                    colors.append(Color.categoryColor(for: categoryIndex))
                }
            }
        }
        return colors
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Date Header
            HStack {
                Text(date.formattedRelative())
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.primary)
                
                Spacer()
                
                // Category dots
                if !categoryColors.isEmpty {
                    HStack(spacing: -4) {
                        ForEach(Array(categoryColors.prefix(4).enumerated()), id: \.offset) { _, color in
                            Circle()
                                .fill(color)
                                .frame(width: 12, height: 12)
                                .overlay(
                                    Circle()
                                        .stroke(Color(UIColor.systemBackground), lineWidth: 1.5)
                                )
                        }
                        if categoryColors.count > 4 {
                            Text("+\(categoryColors.count - 4)")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(.secondary)
                                .padding(.leading, 6)
                        }
                    }
                }
            }
            
            // Log Cards
            ForEach(logs) { log in
                let color = getCategoryColor(log.exerciseId)
                let exerciseName = appViewModel.getExerciseName(id: log.exerciseId)
                let exercise = getExercise(log.exerciseId)
                
                HistoryLogCardNew(
                    log: log,
                    exerciseName: exerciseName,
                    categoryColor: color,
                    exercise: exercise,
                    isExpanded: expandedLogId == log.id,
                    onTap: {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            if expandedLogId == log.id {
                                expandedLogId = nil
                            } else {
                                expandedLogId = log.id
                            }
                        }
                    },
                    onDelete: {
                        Task {
                            if let userId = authViewModel.user?.id {
                                await appViewModel.deleteLog(id: log.id, userId: userId)
                            }
                        }
                    }
                )
            }
            
            // Day Summary
            Text("\(logs.count) workout\(logs.count != 1 ? "s" : "")")
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 4)
        }
    }
}

// MARK: - History Log Card (Expandable with Actions)
struct HistoryLogCardNew: View {
    let log: ExerciseLog
    let exerciseName: String
    let categoryColor: Color
    let exercise: Exercise?
    let isExpanded: Bool
    let onTap: () -> Void
    let onDelete: () -> Void
    
    var body: some View {
        VStack(spacing: 0) {
            // Main Card Content
            Button(action: onTap) {
                HStack(spacing: 14) {
                    // Category indicator
                    RoundedRectangle(cornerRadius: 2)
                        .fill(categoryColor)
                        .frame(width: 4, height: isExpanded ? 70 : 50)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text(exerciseName)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.primary)
                        
                        HStack(spacing: 8) {
                            Text(log.timestamp.formattedTime())
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                            
                            if let note = log.note, !note.isEmpty {
                                Text("•")
                                    .foregroundColor(.secondary)
                                Text(note)
                                    .font(.system(size: 13))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    
                    Spacer()
                    
                    HStack(spacing: 4) {
                        Text(log.weight.formatted())
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundColor(categoryColor)
                        Text("lbs")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                    
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary.opacity(0.6))
                }
                .padding(14)
            }
            .buttonStyle(.plain)
            
            // Expanded Content
            if isExpanded {
                Divider()
                    .padding(.horizontal, 14)
                
                HStack(spacing: 12) {
                    // View Exercise Button
                    if let exercise = exercise {
                        NavigationLink(destination: ExerciseSpecificView(exercise: exercise)) {
                            HStack(spacing: 6) {
                                Image(systemName: "chart.line.uptrend.xyaxis")
                                    .font(.system(size: 14))
                                Text("View Progress")
                                    .font(.system(size: 14, weight: .medium))
                            }
                            .foregroundColor(categoryColor)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(categoryColor.opacity(0.1))
                            .clipShape(Capsule())
                        }
                    }
                    
                    Spacer()
                    
                    // Delete Button
                    Button(action: onDelete) {
                        HStack(spacing: 6) {
                            Image(systemName: "trash")
                                .font(.system(size: 14))
                            Text("Delete")
                                .font(.system(size: 14, weight: .medium))
                        }
                        .foregroundColor(.red)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Color.red.opacity(0.1))
                        .clipShape(Capsule())
                    }
                }
                .padding(14)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(UIColor.secondarySystemBackground))
        )
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: isExpanded)
    }
}
