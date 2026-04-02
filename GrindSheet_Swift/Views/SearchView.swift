import SwiftUI

struct SearchView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var healthViewModel: HealthViewModel

    @State private var query: String = ""
    @State private var showProfileSheet = false
    @State private var isSearchPresented = false
    @State private var selectedExerciseForSheet: Exercise?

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
            .navigationBarTitleDisplayMode(.inline)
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
                DispatchQueue.main.async {
                    isSearchPresented = true
                }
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
    }

    private var emptySearchState: some View {
        List {
            Section {
                Label("Search exercises by name or category", systemImage: "magnifyingglass")
                Label("Tap a result to open exercise details", systemImage: "arrow.up.right.square")
            } header: {
                Text("How Search Works")
            }

            Section {
                infoRow(title: "Exercises", value: "\(appViewModel.exercises.count)")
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
        .themeBackground(.brandTeal)
    }

    private func exerciseResultRow(_ exercise: Exercise) -> some View {
        let color = categoryColor(for: exercise.categoryId)
        let category = appViewModel.categories.first(where: { $0.id == exercise.categoryId })
        let logs = logsForExercise(exercise.id)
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

    private func logsForExercise(_ exerciseId: UUID) -> [ExerciseLog] {
        appViewModel.exerciseLogs
            .filter { $0.exerciseId == exerciseId }
            .sorted { $0.timestamp > $1.timestamp }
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
