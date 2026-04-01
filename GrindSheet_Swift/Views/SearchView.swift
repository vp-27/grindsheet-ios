import SwiftUI

struct SearchView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var healthViewModel: HealthViewModel

    @State private var query: String = ""
    @State private var selectedScope: SearchScope = .all
    @State private var showProfileSheet = false

    enum SearchScope: String, CaseIterable {
        case all = "All"
        case exercises = "Exercises"
        case logs = "Logs"
        case cardio = "Cardio"
    }

    private var normalizedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var filteredExercises: [Exercise] {
        guard !normalizedQuery.isEmpty else { return [] }

        return appViewModel.exercises.filter { exercise in
            let categoryName = appViewModel.categories.first(where: { $0.id == exercise.categoryId })?.name ?? ""
            return exercise.name.lowercased().contains(normalizedQuery)
                || categoryName.lowercased().contains(normalizedQuery)
                || (exercise.description?.lowercased().contains(normalizedQuery) ?? false)
        }
    }

    private var filteredLogs: [ExerciseLog] {
        guard !normalizedQuery.isEmpty else { return [] }

        return appViewModel.exerciseLogs
            .filter { log in
                let exerciseName = appViewModel.getExerciseName(id: log.exerciseId).lowercased()
                let categoryName = categoryName(for: log.exerciseId).lowercased()
                let note = log.note?.lowercased() ?? ""
                return exerciseName.contains(normalizedQuery)
                    || categoryName.contains(normalizedQuery)
                    || note.contains(normalizedQuery)
            }
            .sorted { $0.timestamp > $1.timestamp }
    }

    private var filteredWorkouts: [WorkoutSummary] {
        guard !normalizedQuery.isEmpty else { return [] }

        return healthViewModel.recentWorkouts
            .filter { workout in
                workout.type.lowercased().contains(normalizedQuery)
            }
            .sorted { $0.startDate > $1.startDate }
    }

    private var totalResultCount: Int {
        var count = 0
        if showExercisesSection { count += filteredExercises.count }
        if showLogsSection { count += filteredLogs.count }
        if showCardioSection { count += filteredWorkouts.count }
        return count
    }

    private var showExercisesSection: Bool {
        selectedScope == .all || selectedScope == .exercises
    }

    private var showLogsSection: Bool {
        selectedScope == .all || selectedScope == .logs
    }

    private var showCardioSection: Bool {
        selectedScope == .all || selectedScope == .cardio
    }

    var body: some View {
        NavigationStack {
            Group {
                if normalizedQuery.isEmpty {
                    emptySearchState
                } else {
                    resultsList
                }
            }
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.large)
            .searchable(text: $query, prompt: "Exercises, logs, workouts")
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
            .sheet(isPresented: $showProfileSheet) {
                ProfileView()
                    .environmentObject(authViewModel)
                    .environmentObject(appViewModel)
                    .environmentObject(healthViewModel)
            }
        }
    }

    private var emptySearchState: some View {
        List {
            Section {
                scopePicker
                    .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                    .listRowBackground(Color.clear)
            }

            Section {
                Label("Search exercises by name or category", systemImage: "dumbbell.fill")
                Label("Find logs by note, exercise, or muscle group", systemImage: "clock.arrow.circlepath")
                Label("Look up cardio workouts from Apple Health", systemImage: "figure.run")
            } header: {
                Text("Try Searching For")
            }

            Section {
                infoRow(title: "Exercises", value: "\(appViewModel.exercises.count)")
                infoRow(title: "Logs", value: "\(appViewModel.exerciseLogs.count)")
                infoRow(title: "Cardio Workouts", value: "\(healthViewModel.recentWorkouts.count)")
            } header: {
                Text("Available Data")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .themeBackground(.brandTeal)
    }

    private var resultsList: some View {
        List {
            Section {
                scopePicker
                    .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                    .listRowBackground(Color.clear)
            }

            if totalResultCount == 0 {
                Section {
                    EmptyStateView(
                        icon: "magnifyingglass",
                        title: "No Results",
                        message: "No matches for \"\(query)\""
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                    .listRowBackground(Color.clear)
                }
            }

            if showExercisesSection && !filteredExercises.isEmpty {
                Section("Exercises") {
                    ForEach(Array(filteredExercises.prefix(20))) { exercise in
                        exerciseResultRow(exercise)
                    }
                }
            }

            if showLogsSection && !filteredLogs.isEmpty {
                Section("Logs") {
                    ForEach(Array(filteredLogs.prefix(25))) { log in
                        logResultRow(log)
                    }
                }
            }

            if showCardioSection && !filteredWorkouts.isEmpty {
                Section("Cardio") {
                    ForEach(Array(filteredWorkouts.prefix(15))) { workout in
                        workoutResultRow(workout)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .themeBackground(.brandTeal)
    }

    private var scopePicker: some View {
        Picker("Scope", selection: $selectedScope) {
            ForEach(SearchScope.allCases, id: \.self) { scope in
                Text(scope.rawValue).tag(scope)
            }
        }
        .pickerStyle(.segmented)
    }

    private func exerciseResultRow(_ exercise: Exercise) -> some View {
        let color = categoryColor(for: exercise.categoryId)
        let category = appViewModel.categories.first(where: { $0.id == exercise.categoryId })

        return HStack(spacing: 12) {
            Image(systemName: "dumbbell.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(color)
                .frame(width: 30, height: 30)
                .background(
                    Circle()
                        .fill(color.opacity(0.15))
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name)
                    .font(.system(size: 15, weight: .semibold))

                if let category {
                    Text(category.name)
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
            }

            Spacer()
        }
        .padding(.vertical, 3)
    }

    private func logResultRow(_ log: ExerciseLog) -> some View {
        let exerciseName = appViewModel.getExerciseName(id: log.exerciseId)
        let category = categoryName(for: log.exerciseId)

        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(exerciseName)
                    .font(.system(size: 15, weight: .semibold))

                Text("\(log.weight.formatted()) lbs • \(category)")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)

                if let note = log.note, !note.isEmpty {
                    Text(note)
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            Text(log.timestamp.formattedRelative())
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 3)
    }

    private func workoutResultRow(_ workout: WorkoutSummary) -> some View {
        let color = Color(hex: workout.activityColor)

        return HStack(spacing: 12) {
            Image(systemName: workout.icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(color)
                .frame(width: 30, height: 30)
                .background(
                    Circle()
                        .fill(color.opacity(0.15))
                )

            VStack(alignment: .leading, spacing: 3) {
                Text(workout.type)
                    .font(.system(size: 15, weight: .semibold))

                Text("\(workout.durationFormatted) • \(Int(workout.calories)) cal")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }

            Spacer()

            Text(workout.startDate.formattedRelative())
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 3)
    }

    private func categoryName(for exerciseId: UUID) -> String {
        guard let exercise = appViewModel.exercises.first(where: { $0.id == exerciseId }),
              let category = appViewModel.categories.first(where: { $0.id == exercise.categoryId }) else {
            return "Uncategorized"
        }

        return category.name
    }

    private func categoryColor(for categoryId: UUID) -> Color {
        let index = appViewModel.categories.firstIndex(where: { $0.id == categoryId }) ?? 0
        return Color.categoryColor(for: index)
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
