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
            let categoryName = appViewModel.categoryById[exercise.categoryId]?.name ?? ""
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
                .accessibilityLabel("Open settings")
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
        // Fires for any change to logs, exercises or categories (including edits that keep the
        // same count, which previously left these caches stale)
        .onChange(of: appViewModel.dataRevision) { _, _ in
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
                ExerciseDetailView(exercise: exercise)
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }

    // MARK: - Cache Rebuilding (runs off body evaluation)
    private func rebuildCaches() {
        // Category quick filters
        cachedCategoryQuickFilters = appViewModel.categories.compactMap { category in
            let count = appViewModel.exercises.filter { $0.categoryId == category.id }.count
            guard count > 0 else { return nil }
            return (category.name, count, appViewModel.categoryColor(forCategoryId: category.id))
        }

        // Recent exercises: progress items are already sorted by most recent log
        cachedRecentExercises = appViewModel.progressItems.prefix(6).map(\.exercise)

        // Frequently logged
        cachedFrequentlyLogged = appViewModel.logsByExercise
            .compactMap { exerciseId, logs -> FrequentLoggedItem? in
                guard let exercise = appViewModel.exerciseById[exerciseId] else { return nil }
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
                                    .scaledFont(size: 12, weight: .semibold)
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
                                    .scaledFont(size: 15, weight: .semibold)
                                    .foregroundColor(appViewModel.categoryColor(forCategoryId: item.exercise.categoryId))

                                Spacer()

                                Text("\(item.count)")
                                    .scaledFont(size: 12, weight: .semibold)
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
                            Button {
                                Haptics.tap()
                                query = item
                                isSearchPresented = true
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "clock.arrow.circlepath")
                                        .foregroundColor(.secondary)

                                    Text(item)
                                        .foregroundColor(.primary)

                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                removeRecentQuery(item)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(item) from recent searches")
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
                                    .scaledFont(size: 15, weight: .semibold)
                                    .foregroundColor(item.color)

                                Spacer()

                                Text("\(item.count)")
                                    .scaledFont(size: 12, weight: .semibold)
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
                                    .scaledFont(size: 15, weight: .semibold)
                                    .foregroundColor(appViewModel.categoryColor(forCategoryId: exercise.categoryId))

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
                            Haptics.tap()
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
        let color = appViewModel.categoryColor(forCategoryId: exercise.categoryId)
        let category = appViewModel.categoryById[exercise.categoryId]
        // Same numbers the dashboard shows (latest weight, gain vs previous, PR flag)
        let item = appViewModel.progressItemById[exercise.id]
        let latestNote = latestNoteForExercise(appViewModel.logsByExercise[exercise.id] ?? [])

        return VStack(alignment: .leading, spacing: 0) {
            if let item {
                ExerciseCardIsland(
                    exerciseName: exercise.name,
                    weight: item.currentWeight,
                    categoryColor: color,
                    percentGain: item.percentGain,
                    isPR: item.isPR,
                    timestamp: item.lastLogTimestamp,
                    miniChartData: item.miniChartData.count > 1 ? item.miniChartData : nil
                )
            } else {
                VStack(spacing: 0) {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(exercise.name)
                                .scaledFont(size: 15, weight: .semibold)
                                .foregroundColor(color)
                                .lineLimit(2)

                            VStack(alignment: .leading, spacing: 2) {
                                if let category {
                                    Text(category.name)
                                        .scaledFont(size: 12, weight: .medium)
                                        .foregroundColor(.secondary)
                                }

                                Text("No logs yet")
                                    .scaledFont(size: 13)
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
                    .scaledFont(size: 14)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
                            .fill(Color(UIColor.tertiarySystemFill))
                    )
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
            }
        }
        .appCard(tint: color)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }

    private func latestNoteForExercise(_ logs: [ExerciseLog]) -> String? {
        guard let rawNote = logs.first?.note?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawNote.isEmpty else {
            return nil
        }

        return rawNote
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
}
