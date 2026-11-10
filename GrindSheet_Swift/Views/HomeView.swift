import SwiftUI
import Auth

struct HomeView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var healthViewModel: HealthViewModel

    let onOpenHistory: () -> Void

    /// `nil` = every lift. The chart and the list both follow this.
    @State private var selectedCategoryId: UUID?
    @State private var chartTimeframe: AppViewModel.Timeframe = .twoWeeks
    @State private var showStreakPopover = false
    @State private var openHistoryAfterPopover = false
    @State private var showTrainingLoadDetails = false
    @State private var selectedExerciseForSheet: Exercise?
    @State private var searchQuery = ""
    @State private var isSearching = false
    @State private var scrollPosition = ScrollPosition()

    // Streak across strength logs AND Apple Health workouts (Apple Watch, etc.)
    private var streakInfo: (streak: Int, hasLoggedToday: Bool) {
        appViewModel.streakInfo(healthDates: healthViewModel.workoutDatesForStreak)
    }

    private var selectedCategory: Category? {
        selectedCategoryId.flatMap { appViewModel.categoryById[$0] }
    }

    private var categoryColor: Color? {
        selectedCategory.map { appViewModel.categoryColor(forCategoryId: $0.id) }
    }

    private var pageSurface: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground)
            if let categoryColor, !isSearching {
                categoryColor.opacity(0.08)
            }
        }
    }

    /// Exercise rows for the list, honouring the selected category. While searching, every
    /// category is searched (the category chips are about browsing).
    private var exerciseProgressItems: [ExerciseProgressItem] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)

        if isSearching && !query.isEmpty {
            return appViewModel.progressItems.filter { item in
                item.exercise.name.localizedCaseInsensitiveContains(query)
                    || appViewModel.getCategoryName(id: item.exercise.categoryId).localizedCaseInsensitiveContains(query)
            }
        }

        guard let categoryId = selectedCategoryId else { return appViewModel.progressItems }
        return appViewModel.progressItems.filter { $0.exercise.categoryId == categoryId }
    }

    private var hasTrainingLoad: Bool {
        healthViewModel.trainingLoad.dailyLoadHistory.contains { $0.totalLoad > 0 }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16, pinnedViews: [.sectionHeaders]) {
                    if isSearching {
                        exerciseCard
                    } else {
                        mainVisual
                            .padding(.horizontal, 16)

                        Section {
                            exerciseCard
                        } header: {
                            selectorBar
                        }
                    }
                }
                .padding(.bottom, 100)
            }
            .scrollPosition($scrollPosition)
            .onChange(of: selectedCategoryId) { _, _ in
                scrollPosition.scrollTo(edge: .top)
            }
            .background { pageSurface.ignoresSafeArea() }
            .refreshable {
                if let userId = authViewModel.user?.id {
                    await appViewModel.fetchLogs(userId: userId)
                }
                await healthViewModel.fetchWorkouts()
            }
            .task { await healthViewModel.fetchWorkouts() }
            .onChange(of: appViewModel.logRevision, initial: true) { _, _ in
                healthViewModel.updateExerciseLogs(appViewModel.exerciseLogs)
            }
            .sheet(isPresented: $showTrainingLoadDetails) {
                NavigationStack {
                    TrainingLoadDetailView(data: healthViewModel.trainingLoad)
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .sheet(item: $selectedExerciseForSheet) { exercise in
                NavigationStack {
                    ExerciseDetailView(exercise: exercise, initialTimeframe: chartTimeframe)
                }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
            .navigationTitle(isSearching ? "Search" : (selectedCategory?.name ?? "Strength"))
            // Large title sharing the toolbar row with the buttons, so there's no empty band above it
            .toolbarTitleDisplayMode(isSearching ? .inline : .inlineLarge)
            .safeAreaInset(edge: .top, spacing: 0) {
                if isSearching {
                    InlineSearchField(text: $searchQuery, prompt: "Search exercises", onClose: closeSearch)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                        .background(Color(uiColor: .systemGroupedBackground))
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if hasTrainingLoad {
                        trainingLoadButton
                    }
                    streakButton
                }
            }
        }
    }

    // MARK: - Toolbar buttons

    private var trainingLoadButton: some View {
        let load = healthViewModel.trainingLoad

        return Button {
            Haptics.tap()
            showTrainingLoadDetails = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: load.trend.icon)
                Text(load.currentLoad.rounded(), format: .number.precision(.fractionLength(0)))
                    .monospacedDigit()
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(load.loadLevel.color)
        }
        .accessibilityLabel("Training load \(Int(load.currentLoad.rounded())), \(load.loadLevel.title), \(load.trend.rawValue.lowercased())")
        .accessibilityHint("Shows how hard you've trained this week and what to do next")
    }

    private var streakButton: some View {
        let info = streakInfo

        return Button {
            Haptics.tap()
            showStreakPopover = true
        } label: {
            StreakBadge(streak: info.streak, hasLoggedToday: info.hasLoggedToday)
        }
        .accessibilityLabel("Workout streak")
        .accessibilityValue("\(info.streak) \(info.streak == 1 ? "day" : "days"), \(info.hasLoggedToday ? "trained today" : "no workout today")")
        .popover(isPresented: $showStreakPopover, arrowEdge: .top) {
            VStack(alignment: .leading, spacing: 14) {
                Text(info.streak == 1 ? "1-day streak" : "\(info.streak)-day streak")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)

                StreakWeekView(
                    workoutDates: appViewModel.workoutDays(including: healthViewModel.workoutDatesForStreak)
                )

                Button("See calendar in History", systemImage: "calendar") {
                    openHistoryAfterPopover = true
                    showStreakPopover = false
                }
                .buttonStyle(.bordered)
            }
            .padding(16)
            .frame(idealWidth: 270)
            .presentationCompactAdaptation(.popover)
            .onDisappear {
                if openHistoryAfterPopover {
                    openHistoryAfterPopover = false
                    onOpenHistory()
                }
            }
        }
    }

    // MARK: - Main visual

    /// "Am I getting stronger?" for everything, or for the selected category. The navigation
    /// title says which.
    private var mainVisual: some View {
        StrengthLensView(
            categoryId: selectedCategoryId,
            color: categoryColor ?? .brandColor,
            timeframe: $chartTimeframe
        )
    }

    // MARK: - Category row (stays pinned while the list scrolls)

    private var selectorBar: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                categoryFilterBar

                Button {
                    Haptics.tap()
                    withAnimation(.smooth(duration: 0.3)) { isSearching = true }
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .capsule)
                .accessibilityLabel("Search exercises")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background { pageSurface }
    }

    private var categoryFilterBar: some View {
        let categoryItems: [ScrollableSegmentPicker<UUID>.SegmentItem] = appViewModel.categories.map { category in
            ScrollableSegmentPicker<UUID>.SegmentItem(
                id: category.id,
                title: category.name,
                color: appViewModel.categoryColor(forCategoryId: category.id),
                textColor: appViewModel.categoryTextColor(forCategoryId: category.id)
            )
        }

        return ScrollableSegmentPicker<UUID>(
            items: categoryItems,
            selection: $selectedCategoryId,
            showAllOption: true,
            allOptionTitle: "All",
            showBackground: false
        )
        .accessibilityLabel("Category filter")
        .accessibilityHint("Select a category to filter the list and see its strength trend")
    }

    private func closeSearch() {
        withAnimation(.smooth(duration: 0.3)) {
            isSearching = false
            searchQuery = ""
        }
    }

    // MARK: - Exercise list

    private var exerciseCard: some View {
        exerciseFeed
            .padding(.vertical, 4)
            .appCard(cornerRadius: Radius.xl)
            .clipShape(RoundedRectangle(cornerRadius: Radius.xl))
            .padding(.horizontal, 16)
    }

    private var exerciseFeed: some View {
        let rows = exerciseProgressItems

        return LazyVStack(spacing: 0) {
            if rows.isEmpty {
                Group {
                    if isSearching && !searchQuery.isEmpty {
                        EmptyStateView(
                            icon: "magnifyingglass",
                            title: "No Matches",
                            message: "No logged exercises match \"\(searchQuery)\""
                        )
                    } else {
                        EmptyStateView(
                            icon: "dumbbell.fill",
                            title: "No Progress Data Yet",
                            message: "Start logging your workouts to see progress!"
                        )
                    }
                }
                .padding(.vertical, 40)
            } else {
                ForEach(rows) { item in
                    Button {
                        Haptics.tap()
                        selectedExerciseForSheet = item.exercise
                    } label: {
                        ExerciseCardIsland(
                            exerciseName: item.exercise.name,
                            weight: item.currentWeight,
                            categoryColor: appViewModel.categoryColor(forCategoryId: item.exercise.categoryId),
                            categoryTextColor: appViewModel.categoryTextColor(forCategoryId: item.exercise.categoryId),
                            percentGain: item.percentGain,
                            isPR: item.isPR,
                            miniChartData: item.miniChartData.isEmpty ? nil : item.miniChartData
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens this lift's history")
                }
            }
        }
    }
}
