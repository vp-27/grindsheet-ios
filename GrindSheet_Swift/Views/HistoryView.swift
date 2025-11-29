import SwiftUI
import Supabase

struct HistoryView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    
    @State private var searchQuery: String = ""
    @State private var selectedCategory: UUID? = nil
    @State private var sortOrder: SortOrder = .newest
    
    // Edit sheet state
    @State private var editingLog: ExerciseLog? = nil
    @State private var editWeight: String = ""
    @State private var editNote: String = ""
    
    // Delete confirmation state
    @State private var logToDelete: ExerciseLog? = nil
    @State private var showDeleteConfirmation = false
    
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
            return .primary
        }
        return Color.categoryColor(for: categoryIndex)
    }
    
    func getExercise(for exerciseId: UUID) -> Exercise? {
        appViewModel.exercises.first(where: { $0.id == exerciseId })
    }
    
    var body: some View {
        NavigationStack {
            Group {
                if appViewModel.exerciseLogs.isEmpty {
                    emptyStateView
                } else if groupedLogs.isEmpty {
                    noResultsView
                } else {
                    historyListView
                }
            }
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
            .sheet(item: $editingLog) { log in
                EditLogSheet(
                    log: log,
                    exerciseName: appViewModel.getExerciseName(id: log.exerciseId),
                    categoryColor: getCategoryColor(for: log.exerciseId),
                    onSave: { weight, note in
                        Task {
                            if let userId = authViewModel.user?.id {
                                await appViewModel.updateLog(id: log.id, userId: userId, weight: weight, note: note)
                            }
                        }
                    }
                )
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
            }
            .alert("Delete Log", isPresented: $showDeleteConfirmation) {
                Button("Cancel", role: .cancel) {
                    logToDelete = nil
                }
                Button("Delete", role: .destructive) {
                    if let log = logToDelete {
                        Task {
                            if let userId = authViewModel.user?.id {
                                await appViewModel.deleteLog(id: log.id, userId: userId)
                            }
                        }
                    }
                    logToDelete = nil
                }
            } message: {
                Text("Are you sure you want to delete this log? This action cannot be undone.")
            }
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
                .foregroundColor(.primary)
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
    
    // MARK: - Category Filter Bar
    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                CategoryFilterChip(
                    title: "All",
                    isSelected: selectedCategory == nil,
                    color: .primary,
                    action: { 
                        withAnimation(.spring(response: 0.3)) {
                            selectedCategory = nil 
                        }
                    }
                )
                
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
        }
        .padding(.vertical, 8)
    }
    
    // MARK: - History List (Native iOS List with Swipe Actions)
    private var historyListView: some View {
        VStack(spacing: 0) {
            // Category filter outside the list
            categoryFilterBar
            
            List {
                ForEach(groupedLogs, id: \.date) { group in
                    Section {
                        ForEach(group.logs) { log in
                            let color = getCategoryColor(for: log.exerciseId)
                            let exerciseName = appViewModel.getExerciseName(id: log.exerciseId)
                            let exercise = getExercise(for: log.exerciseId)
                            
                            HistoryLogRow(
                                log: log,
                                exerciseName: exerciseName,
                                categoryColor: color,
                                exercise: exercise
                            )
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    logToDelete = log
                                    showDeleteConfirmation = true
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button {
                                    editingLog = log
                                } label: {
                                    Label("Edit", systemImage: "pencil")
                                }
                                .tint(color)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture {
                                editingLog = log
                            }
                        }
                    } header: {
                        HStack {
                            Text(group.date.formattedRelative())
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.primary)
                                .textCase(nil)
                            
                            Spacer()
                            
                            Text("\(group.logs.count) workout\(group.logs.count != 1 ? "s" : "")")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .listStyle(.insetGrouped)
        }
    }
}

// MARK: - History Log Row (Simplified for native List)
struct HistoryLogRow: View {
    let log: ExerciseLog
    let exerciseName: String
    let categoryColor: Color
    let exercise: Exercise?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Exercise name row
            HStack {
                Text(exerciseName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(categoryColor)
                
                Spacer()
                
                // Time
                Text(log.timestamp.formattedTime())
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
            }
            
            // Weight row
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(log.weight.formatted())
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                Text("lbs")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.secondary)
            }
            
            // Note (full display, not truncated)
            if let note = log.note, !note.isEmpty {
                Text(note)
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(UIColor.tertiarySystemFill))
                    )
            }
        }
        .padding(.vertical, 8)
    }
}

// MARK: - Edit Log Sheet
struct EditLogSheet: View {
    let log: ExerciseLog
    let exerciseName: String
    let categoryColor: Color
    let onSave: (Double, String?) -> Void
    
    @Environment(\.dismiss) private var dismiss
    @State private var weight: String
    @State private var note: String
    @FocusState private var focusedField: Field?
    
    enum Field {
        case weight, note
    }
    
    init(log: ExerciseLog, exerciseName: String, categoryColor: Color, onSave: @escaping (Double, String?) -> Void) {
        self.log = log
        self.exerciseName = exerciseName
        self.categoryColor = categoryColor
        self.onSave = onSave
        _weight = State(initialValue: "\(Int(log.weight))")
        _note = State(initialValue: log.note ?? "")
    }
    
    var body: some View {
        NavigationStack {
            Form {
                // Exercise header with category color accent
                Section {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(exerciseName)
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(categoryColor)
                            
                            Text(log.timestamp, format: .dateTime.weekday(.wide).month(.abbreviated).day())
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                        }
                        
                        Spacer()
                        
                        Text(log.timestamp, format: .dateTime.hour().minute())
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                    .listRowBackground(
                        categoryColor.opacity(0.1)
                    )
                }
                
                Section {
                    HStack {
                        Text("Weight")
                            .foregroundColor(.secondary)
                        Spacer()
                        HStack(spacing: 4) {
                            TextField("0", text: $weight)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .font(.system(size: 17, weight: .semibold, design: .rounded))
                                .focused($focusedField, equals: .weight)
                                .frame(width: 80)
                            Text("lbs")
                                .foregroundColor(.secondary)
                        }
                    }
                } header: {
                    Text("Weight")
                } footer: {
                    Text("Enter your weight for this exercise")
                }
                
                Section("Note") {
                    TextField("How did it feel?", text: $note, axis: .vertical)
                        .lineLimit(3...6)
                        .focused($focusedField, equals: .note)
                }
            }
            .scrollContentBackground(.hidden)
            .background(categoryColor.opacity(0.03))
            .navigationTitle("Edit Log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 14, weight: .semibold))
                            Text("Back")
                        }
                        .foregroundColor(categoryColor)
                    }
                }
                
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let weightValue = Double(weight) {
                            let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
                            impactFeedback.impactOccurred()
                            onSave(weightValue, note.isEmpty ? nil : note)
                            dismiss()
                        }
                    }
                    .disabled(Double(weight) == nil)
                    .fontWeight(.semibold)
                    .foregroundColor(categoryColor)
                }
            }
        }
    }
}
