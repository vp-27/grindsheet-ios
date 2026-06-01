import SwiftUI

struct SearchView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var healthViewModel: HealthViewModel

    @State private var query: String = ""
    @AppStorage("search.recentQueries") private var recentQueriesStorage: String = ""
    @AppStorage("search.queryHistory") private var queryHistoryStorage: String = ""
    @State private var showProfileSheet = false
    @State private var isSearchPresented = false
    @State private var selectedExerciseForSheet: Exercise?
    @State private var hasAppeared = false

    // MARK: - Pre-computed caches (updated when data changes, not on every body eval)
    @State private var cachedCategoryQuickFilters: [(name: String, count: Int, color: Color)] = []
    @State private var cachedRecentExercises: [Exercise] = []
    @State private var cachedFrequentlyLogged: [FrequentLoggedItem] = []
    @State private var cachedLogsByExercise: [UUID: [ExerciseLog]] = [:]

    private struct FrequentLoggedItem: Identifiable {
        let exercise: Exercise
        let count: Int

        var id: UUID { exercise.id }
    }

    private var normalizedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var filteredExercises: [Exercise] {
        guard !normalizedQuery.isEmpty else { return [] }

        return appViewModel.exercises.filter { exercise in
            // Fast path: check name first (most common match)
            if exercise.name.localizedCaseInsensitiveContains(normalizedQuery) {
                return true
            }
            // Then category
            let categoryName = appViewModel.categories.first(where: { $0.id == exercise.categoryId })?.name ?? ""
            if categoryName.localizedCaseInsensitiveContains(normalizedQuery) {
                return true
            }
            // Then description (least common)
            return exercise.description?.localizedCaseInsensitiveContains(normalizedQuery) ?? false
        }
    }

    private var recentQueries: [String] {
        recentQueriesStorage
            .split(separator: "\n")
            .map(String.init)
            .filter { !$0.isEmpty }
    }

    private var queryHistory: [String] {
        queryHistoryStorage
            .split(separator: "\n")
            .map(String.init)
            .filter { !$0.isEmpty }
    }

    private var frequentlySearched: [(query: String, count: Int)] {
        let counts = queryHistory.reduce(into: [String: Int]()) { partialResult, item in
            partialResult[item, default: 0] += 1
        }

        return counts
            .map { (query: $0.key, count: $0.value) }
            .sorted {
                if $0.count == $1.count {
                    return $0.query < $1.query
                }
                return $0.count > $1.count
            }
            .prefix(3)
            .map { $0 }
    }

    var body: some View {
        Group {
            if normalizedQuery.isEmpty {
                emptySearchState
            } else {
                resultsList
            }
        }
        .navigationTitle("Search")
        .searchable(text: $query, isPresented: $isSearchPresented, prompt: "Search exercises")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showProfileSheet = true
                } label: {
                    Image(systemName: "person.crop.circle")
                        .font(.system(size: 20, weight: .semibold))
                }
                .accessibilityLabel("Open profile")
            }
        }
        .onAppear {
            if !hasAppeared {
                hasAppeared = true
                // Activate search immediately on first appearance only
                isSearchPresented = true
            }
            rebuildCaches()
        }
        .onChange(of: appViewModel.exerciseLogs.count) { _, _ in
            rebuildCaches()
        }
        .onChange(of: appViewModel.exercises.count) { _, _ in
            rebuildCaches()
        }
        .onSubmit(of: .search) {
            saveRecentQuery(query)
        }
        .sheet(isPresented: $showProfileSheet) {
            ProfileView()
                .environmentObject(authViewModel)
                .environmentObject(appViewModel)
                .environmentObject(healthViewModel)
        }
        .sheet(item: $selectedExerciseForSheet) { exercise in
            NavigationStack {
                ExerciseSpecificView(exercise: exercise)
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }

    // MARK: - Cache Rebuilding (runs off body evaluation)
    private func rebuildCaches() {
        // Build log index by exercise ID once
        let logIndex = Dictionary(grouping: appViewModel.exerciseLogs, by: { $0.exerciseId })
        cachedLogsByExercise = logIndex

        // Category quick filters
        cachedCategoryQuickFilters = appViewModel.categories.enumerated().compactMap { index, category in
            let count = appViewModel.exercises.filter { $0.categoryId == category.id }.count
            guard count > 0 else { return nil }
            return (category.name, count, Color.categoryColor(for: index))
        }

        // Recent exercises (from logs)
        let recentIds = appViewModel.exerciseLogs
            .sorted { $0.timestamp > $1.timestamp }
            .map { $0.exerciseId }

        var seen = Set<UUID>()
        var recentResults: [Exercise] = []
        for id in recentIds where !seen.contains(id) {
            if let exercise = appViewModel.exercises.first(where: { $0.id == id }) {
                recentResults.append(exercise)
                seen.insert(id)
            }
            if recentResults.count >= 6 { break }
        }
        cachedRecentExercises = recentResults

        // Frequently logged
        cachedFrequentlyLogged = logIndex.compactMap { exerciseId, logs -> FrequentLoggedItem? in
            guard let exercise = appViewModel.exercises.first(where: { $0.id == exerciseId }) else {
                return nil
            }
            return FrequentLoggedItem(exercise: exercise, count: logs.count)
        }
        .sorted {
            if $0.count == $1.count {
                return $0.exercise.name < $1.exercise.name
            }
            return $0.count > $1.count
        }
        .prefix(3)
        .map { $0 }
    }

    private var emptySearchState: some View {
        List {
            if !frequentlySearched.isEmpty {
                Section("Frequently Searched") {
                    ForEach(frequentlySearched, id: \.query) { item in
                        Button {
                            query = item.query
                            isSearchPresented = true
                        } label: {
                            HStack {
                                Text(item.query)
                                    .foregroundColor(.primary)

                                Spacer()

                                Text("\(item.count)x")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if !cachedFrequentlyLogged.isEmpty {
                Section("Frequently Logged") {
                    ForEach(cachedFrequentlyLogged) { item in
                        Button {
                            selectedExerciseForSheet = item.exercise
                        } label: {
                            HStack {
                                Text(item.exercise.name)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(categoryColor(for: item.exercise.categoryId))

                                Spacer()

                                Text("\(item.count)")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if !recentQueries.isEmpty {
                Section("Recent Searches") {
                    ForEach(recentQueries, id: \.self) { item in
                        HStack(spacing: 10) {
                            Image(systemName: "clock.arrow.circlepath")
                                .foregroundColor(.secondary)

                            Text(item)
                                .foregroundColor(.primary)

                            Spacer()

                            Button {
                                removeRecentQuery(item)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            query = item
                            isSearchPresented = true
                        }
                    }

                    Button("Clear Search History") {
                        recentQueriesStorage = ""
                        queryHistoryStorage = ""
                    }
                    .foregroundColor(.red)
                }
            }

            if !cachedCategoryQuickFilters.isEmpty {
                Section("Browse Categories") {
                    ForEach(Array(cachedCategoryQuickFilters.prefix(6)), id: \.name) { item in
                        Button {
                            query = item.name
                            isSearchPresented = true
                        } label: {
                            HStack {
                                Text(item.name)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(item.color)

                                Spacer()

                                Text("\(item.count)")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if !cachedRecentExercises.isEmpty {
                Section("Recently Logged") {
                    ForEach(cachedRecentExercises) { exercise in
                        Button {
                            selectedExerciseForSheet = exercise
                        } label: {
                            HStack {
                                Text(exercise.name)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(categoryColor(for: exercise.categoryId))

                                Spacer()

                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.secondary.opacity(0.5))
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Section("How Search Works") {
                Label("Type exercise name or category", systemImage: "magnifyingglass")
                Label("Tap a result to open exercise details", systemImage: "arrow.up.right.square")
            }

            Section("Available Data") {
                infoRow(title: "Exercises", value: "\(appViewModel.exercises.count)")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .themeBackground(.brandColor)
    }

    private var resultsList: some View {
        List {
            if filteredExercises.isEmpty {
                Section {
                    EmptyStateView(
                        icon: "magnifyingglass",
                        title: "No Results",
                        message: "No exercises match \"\(query)\""
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                    .listRowBackground(Color.clear)
                }
            } else {
                Section("Exercises") {
                    ForEach(Array(filteredExercises.prefix(40))) { exercise in
                        Button {
                            let impactFeedback = UIImpactFeedbackGenerator(style: .light)
                            impactFeedback.impactOccurred()
                            saveRecentQuery(query)
                            selectedExerciseForSheet = exercise
                        } label: {
                            exerciseResultRow(exercise)
                        }
                        .buttonStyle(.plain)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .themeBackground(.brandColor)
    }

    private func exerciseResultRow(_ exercise: Exercise) -> some View {
        let color = categoryColor(for: exercise.categoryId)
        let category = appViewModel.categories.first(where: { $0.id == exercise.categoryId })
        let logs = cachedLogsByExercise[exercise.id]?.sorted { $0.timestamp > $1.timestamp } ?? []
        let latestLog = logs.first
        let miniChartData = Array(logs.prefix(5).reversed().map { $0.weight })
        let latestNote = latestNoteForExercise(logs)

        return VStack(alignment: .leading, spacing: 0) {
            if let latestLog {
                ExerciseCardIsland(
                    exerciseName: exercise.name,
                    weight: latestLog.weight,
                    categoryColor: color,
                    percentGain: percentGainForExercise(logs),
                    isPR: isPersonalRecord(logs),
                    timestamp: latestLog.timestamp,
                    miniChartData: miniChartData.count > 1 ? miniChartData : nil
                )
            } else {
                VStack(spacing: 0) {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(exercise.name)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(color)
                                .lineLimit(2)

                            VStack(alignment: .leading, spacing: 2) {
                                if let category {
                                    Text(category.name)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(.secondary)
                                }

                                Text("No logs yet")
                                    .font(.system(size: 13))
                                    .foregroundColor(.secondary)
                            }
                        }

                        Spacer(minLength: 8)

                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(color.opacity(0.6))
                    }
                    .padding(.vertical, 14)
                    .padding(.horizontal, 16)

                    Divider()
                        .padding(.leading, 16)
                }
            }

            if let latestNote {
                Text(latestNote)
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(UIColor.tertiarySystemFill))
                    )
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(color.opacity(0.14), lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }

    private func percentGainForExercise(_ logs: [ExerciseLog]) -> Double? {
        guard logs.count >= 2 else { return nil }

        let currentWeight = logs[0].weight
        let previousWeight = logs[1].weight
        guard previousWeight > 0 else { return nil }

        return ((currentWeight - previousWeight) / previousWeight) * 100
    }

    private func isPersonalRecord(_ logs: [ExerciseLog]) -> Bool {
        guard logs.count >= 2 else { return false }

        let currentWeight = logs[0].weight
        let previousWeight = logs[1].weight
        let personalRecord = logs.map(\.weight).max() ?? currentWeight

        return currentWeight == personalRecord && currentWeight > previousWeight
    }

    private func latestNoteForExercise(_ logs: [ExerciseLog]) -> String? {
        guard let rawNote = logs.first?.note?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawNote.isEmpty else {
            return nil
        }

        return rawNote
    }

    private func categoryColor(for categoryId: UUID) -> Color {
        let index = appViewModel.categories.firstIndex(where: { $0.id == categoryId }) ?? 0
        return Color.categoryColor(for: index)
    }

    private func saveRecentQuery(_ rawQuery: String) {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        var updated = recentQueries.filter { $0.caseInsensitiveCompare(trimmed) != .orderedSame }
        updated.insert(trimmed, at: 0)
        updated = Array(updated.prefix(8))
        recentQueriesStorage = updated.joined(separator: "\n")

        var history = queryHistory
        history.append(trimmed)
        history = Array(history.suffix(100))
        queryHistoryStorage = history.joined(separator: "\n")
    }

    private func removeRecentQuery(_ item: String) {
        let updated = recentQueries.filter { $0 != item }
        recentQueriesStorage = updated.joined(separator: "\n")
    }

    private func infoRow(title: String, value: String) -> some View {
        HStack {
            Text(title)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.primary)
        }
    }
}
