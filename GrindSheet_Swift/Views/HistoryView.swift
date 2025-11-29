import SwiftUI
import Supabase

struct HistoryView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    
    @State private var searchQuery: String = ""
    @State private var selectedCategory: UUID? = nil
    @State private var sortOrder: SortOrder = .newest
    @State private var showFilters: Bool = false
    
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
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Search Bar
                SearchBar(text: $searchQuery, placeholder: "Search exercises, categories, notes...")
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                
                // Quick Filters
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        // All filter
                        CategoryFilterChip(
                            title: "All",
                            isSelected: selectedCategory == nil,
                            color: .brandTeal,
                            action: { selectedCategory = nil }
                        )
                        
                        // Category filters
                        ForEach(Array(appViewModel.categories.enumerated()), id: \.element.id) { index, category in
                            CategoryFilterChip(
                                title: category.name,
                                isSelected: selectedCategory == category.id,
                                color: Color.categoryColor(for: index),
                                action: { selectedCategory = category.id }
                            )
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 12)
                
                // Content
                if appViewModel.exerciseLogs.isEmpty {
                    Spacer()
                    EmptyStateView(
                        icon: "clock.fill",
                        title: "No Exercise History",
                        message: "Start logging exercises to see your history here!"
                    )
                    .padding(.horizontal, 20)
                    Spacer()
                } else if groupedLogs.isEmpty {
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
                } else {
                    ScrollView {
                        LazyVStack(spacing: 24) {
                            ForEach(groupedLogs, id: \.date) { group in
                                HistoryDaySection(
                                    date: group.date,
                                    logs: group.logs,
                                    appViewModel: appViewModel,
                                    authViewModel: authViewModel,
                                    getCategoryColor: getCategoryColor,
                                    getCategoryColorsForDay: getCategoryColorsForDay
                                )
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 100)
                    }
                }
            }
            .background(Color(UIColor.systemBackground))
            .navigationTitle("History")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Picker("Sort By", selection: $sortOrder) {
                            ForEach(SortOrder.allCases, id: \.self) { order in
                                Text(order.rawValue).tag(order)
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                            .foregroundColor(.brandTeal)
                    }
                }
            }
            .refreshable {
                if let userId = authViewModel.user?.id {
                    await appViewModel.fetchLogs(userId: userId)
                }
            }
        }
    }
    
    private func getCategoryColorsForDay(logs: [ExerciseLog]) -> [Color] {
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
    
    private func deleteLog(_ log: ExerciseLog) {
        guard let userId = authViewModel.user?.id else { return }
        Task {
            await appViewModel.deleteLog(id: log.id, userId: userId)
        }
    }
}

// MARK: - History Log Card
struct HistoryLogCard: View {
    let exerciseName: String
    let weight: Double
    let timestamp: Date
    let note: String?
    let categoryColor: Color
    
    var body: some View {
        HStack(spacing: 14) {
            // Category indicator line
            RoundedRectangle(cornerRadius: 2)
                .fill(categoryColor)
                .frame(width: 4, height: 50)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(exerciseName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                
                HStack(spacing: 8) {
                    Text(timestamp.formattedTime())
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                    
                    if let note = note, !note.isEmpty {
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
                Text(weight.formatted())
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundColor(.brandTeal)
                Text("lbs")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
            
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.secondary.opacity(0.6))
        }
        .padding(14)
        .background(Color(UIColor.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - History Day Section
struct HistoryDaySection: View {
    let date: Date
    let logs: [ExerciseLog]
    let appViewModel: AppViewModel
    let authViewModel: AuthViewModel
    let getCategoryColor: (UUID) -> Color
    let getCategoryColorsForDay: ([ExerciseLog]) -> [Color]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Date header
            dateHeader
            
            // Log cards
            ForEach(logs) { log in
                logCard(for: log)
            }
            
            // Day summary
            daySummary
        }
    }
    
    private var dateHeader: some View {
        HStack {
            Text(date.formattedRelative())
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.primary)
            
            Spacer()
            
            categoryBadges
        }
    }
    
    @ViewBuilder
    private var categoryBadges: some View {
        let categoryColors = getCategoryColorsForDay(logs)
        if !categoryColors.isEmpty {
            HStack(spacing: -4) {
                ForEach(Array(categoryColors.prefix(3).enumerated()), id: \.offset) { _, color in
                    Circle()
                        .fill(color)
                        .frame(width: 12, height: 12)
                        .overlay(
                            Circle()
                                .stroke(Color(UIColor.systemBackground), lineWidth: 1)
                        )
                }
                if categoryColors.count > 3 {
                    Text("+\(categoryColors.count - 3)")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.secondary)
                        .padding(.leading, 6)
                }
            }
        }
    }
    
    private func logCard(for log: ExerciseLog) -> some View {
        let color = getCategoryColor(log.exerciseId)
        let exerciseName = appViewModel.getExerciseName(id: log.exerciseId)
        
        return NavigationLink(destination: ExerciseDetailView()) {
            HistoryLogCard(
                exerciseName: exerciseName,
                weight: log.weight,
                timestamp: log.timestamp,
                note: log.note,
                categoryColor: color
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(role: .destructive) {
                deleteLog(log)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }
    
    private var daySummary: some View {
        Text("\(logs.count) exercise\(logs.count != 1 ? "s" : "")")
            .font(.system(size: 12))
            .foregroundColor(.secondary)
            .frame(maxWidth: .infinity, alignment: .center)
    }
    
    private func deleteLog(_ log: ExerciseLog) {
        guard let userId = authViewModel.user?.id else { return }
        Task {
            await appViewModel.deleteLog(id: log.id, userId: userId)
        }
    }
}
