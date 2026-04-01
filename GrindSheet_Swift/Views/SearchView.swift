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
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .themeBackground(.brandTeal)
    }

    private func exerciseResultRow(_ exercise: Exercise) -> some View {
        let color = categoryColor(for: exercise.categoryId)
        let category = appViewModel.categories.first(where: { $0.id == exercise.categoryId })
        let latestLog = appViewModel.exerciseLogs
            .filter { $0.exerciseId == exercise.id }
            .sorted { $0.timestamp > $1.timestamp }
            .first

        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(color)

                if let category {
                    Text(category.name)
                        .font(.system(size: 12))
                        .foregroundColor(color.opacity(0.8))
                }

                if let latestLog {
                    Text("Last: \(latestLog.weight.formatted()) lbs")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.secondary.opacity(0.5))
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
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
