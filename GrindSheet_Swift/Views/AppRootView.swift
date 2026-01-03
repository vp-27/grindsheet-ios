import SwiftUI
import Auth

enum Tab: Int {
    case home = 0
    case analyze = 1
    case spacer = 2  // Invisible spacer for center button
    case history = 3
    case profile = 4
    
    var icon: String {
        switch self {
        case .home: return "house"
        case .analyze: return "chart.xyaxis.line"
        case .spacer: return "circle.fill" // Invisible placeholder
        case .history: return "clock.arrow.circlepath"
        case .profile: return "person.circle"
        }
    }
    
    var selectedIcon: String {
        switch self {
        case .home: return "house.fill"
        case .analyze: return "chart.xyaxis.line"
        case .spacer: return "circle.fill"
        case .history: return "clock.arrow.circlepath"
        case .profile: return "person.circle.fill"
        }
    }
    
    var label: String {
        switch self {
        case .home: return "Home"
        case .analyze: return "Analyze"
        case .spacer: return ""
        case .history: return "History"
        case .profile: return "Profile"
        }
    }
}

// MARK: - Tab Selection Environment Key
struct SelectedTabKey: EnvironmentKey {
    static let defaultValue: Binding<Tab> = .constant(.home)
}

extension EnvironmentValues {
    var selectedTab: Binding<Tab> {
        get { self[SelectedTabKey.self] }
        set { self[SelectedTabKey.self] = newValue }
    }
}

struct AppRootView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    
    @State private var selectedTab: Tab = .home
    @State private var showAddLogSheet = false
    
    var body: some View {
        ZStack(alignment: .bottom) {
            // Native TabView with 5 tabs (center is invisible spacer for + button)
            TabView(selection: $selectedTab) {
                ProgressView()
                    .environment(\.selectedTab, $selectedTab)
                    .tabItem {
                        Label(Tab.home.label, systemImage: selectedTab == .home ? Tab.home.selectedIcon : Tab.home.icon)
                    }
                    .tag(Tab.home)
                
                AnalyzePlaceholderView()
                    .tabItem {
                        Label(Tab.analyze.label, systemImage: selectedTab == .analyze ? Tab.analyze.selectedIcon : Tab.analyze.icon)
                    }
                    .tag(Tab.analyze)
                
                // Invisible spacer tab - creates gap for custom button
                Color.clear
                    .tabItem {
                        Text("") // Empty to create space
                    }
                    .tag(Tab.spacer)
                
                HistoryView()
                    .tabItem {
                        Label(Tab.history.label, systemImage: selectedTab == .history ? Tab.history.selectedIcon : Tab.history.icon)
                    }
                    .tag(Tab.history)
                
                ProfileView()
                    .tabItem {
                        Label(Tab.profile.label, systemImage: selectedTab == .profile ? Tab.profile.selectedIcon : Tab.profile.icon)
                    }
                    .tag(Tab.profile)
            }
            .tint(.primary)
            .onChange(of: selectedTab) { oldValue, newValue in
                // If spacer tab is somehow selected, revert to previous
                if newValue == .spacer {
                    selectedTab = oldValue
                }
            }
            
            // Custom center add button - positioned to look like part of tab bar
            centerAddButton
        }
        .onAppear {
            let appearance = UITabBarAppearance()
            appearance.configureWithDefaultBackground()
            UITabBar.appearance().standardAppearance = appearance
            UITabBar.appearance().scrollEdgeAppearance = appearance
            
            Task {
                await appViewModel.fetchData()
                if let userId = authViewModel.user?.id {
                    await appViewModel.fetchLogs(userId: userId)
                }
            }
        }
        .sheet(isPresented: $showAddLogSheet) {
            AddLogSheet(isPresented: $showAddLogSheet)
                .environmentObject(appViewModel)
                .environmentObject(authViewModel)
        }
    }
    
    // MARK: - Center Add Button (looks like it's in the tab bar)
    private var centerAddButton: some View {
        Button(action: {
            let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
            impactFeedback.impactOccurred()
            showAddLogSheet = true
        }) {
            ZStack {
                Circle()
                    .fill(Color.brandTeal)
                    .frame(width: 50, height: 50)
                    .shadow(color: Color.brandTeal.opacity(0.3), radius: 6, x: 0, y: 3)
                
                Image(systemName: "plus")
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(.black)
            }
        }
        .buttonStyle(AddButtonPressStyle())
        .offset(y: 5) // Align with tab bar items
    }
}

// MARK: - Add Button Press Style
struct AddButtonPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1.0)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Add Log Sheet (One-Stop Shop for Logging)
struct AddLogSheet: View {
    @Binding var isPresented: Bool
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.colorScheme) var colorScheme
    
    // Mode control
    @State private var mode: SheetMode = .log
    
    enum SheetMode {
        case log
        case createExercise
    }
    
    // For existing exercise logging
    @State private var selectedCategory: Category?
    @State private var selectedExercise: Exercise?
    @State private var weight: String = ""
    @State private var note: String = ""
    @State private var isSubmitting = false
    
    // For new exercise creation
    @State private var newExerciseName: String = ""
    @State private var newExerciseDescription: String = ""
    @State private var newExerciseCategory: Category?
    @State private var isCreatingExercise = false
    
    // Pre-selected exercise (for quick logging from ExerciseSpecificView)
    var preselectedExercise: Exercise?
    
    init(isPresented: Binding<Bool>, preselectedExercise: Exercise? = nil) {
        self._isPresented = isPresented
        self.preselectedExercise = preselectedExercise
    }
    
    var filteredExercises: [Exercise] {
        guard let category = selectedCategory else { return [] }
        return appViewModel.exercises.filter { $0.categoryId == category.id }
    }
    
    // Get current category color
    private var currentCategoryColor: Color {
        if let exercise = preselectedExercise ?? selectedExercise {
            let index = appViewModel.categories.firstIndex(where: { $0.id == exercise.categoryId }) ?? 0
            return Color.categoryColor(for: index)
        } else if let category = selectedCategory {
            let index = appViewModel.categories.firstIndex(where: { $0.id == category.id }) ?? 0
            return Color.categoryColor(for: index)
        }
        return .brandTeal
    }
    
    var body: some View {
        NavigationStack {
            Form {
                // Mode switcher (only when not preselected and no exercise selected)
                if preselectedExercise == nil && selectedExercise == nil {
                    Section {
                        Picker("Mode", selection: $mode) {
                            Text("Log Workout").tag(SheetMode.log)
                            Text("Create Exercise").tag(SheetMode.createExercise)
                        }
                        .pickerStyle(.segmented)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                    }
                }
                
                switch mode {
                case .log:
                    logWorkoutSections
                case .createExercise:
                    createExerciseSections
                }
            }
            .scrollContentBackground(.hidden)
            .background(
                (selectedCategory != nil || selectedExercise != nil || preselectedExercise != nil)
                    ? currentCategoryColor.opacity(0.03)
                    : Color(UIColor.systemGroupedBackground)
            )
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if selectedExercise != nil && preselectedExercise == nil {
                        // Back button to change exercise
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                selectedExercise = nil
                                weight = ""
                                note = ""
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Back")
                            }
                            .foregroundColor(currentCategoryColor)
                        }
                    } else {
                        Button("Cancel") {
                            isPresented = false
                        }
                    }
                }
            }
            .onAppear {
                if let exercise = preselectedExercise {
                    selectedExercise = exercise
                    selectedCategory = appViewModel.categories.first { $0.id == exercise.categoryId }
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
    
    private var navigationTitle: String {
        if preselectedExercise != nil {
            return "Quick Log"
        }
        switch mode {
        case .log: return "Log Workout"
        case .createExercise: return "New Exercise"
        }
    }
    
    // MARK: - Log Workout Sections
    @ViewBuilder
    private var logWorkoutSections: some View {
        // Show exercise header if already selected
        if let exercise = preselectedExercise ?? selectedExercise {
            exerciseHeaderSection(for: exercise)
            weightInputFormSection
            noteInputSection
            submitButtonSection
        } else {
            // Category Selection
            categorySelectionFormSection
            
            // Exercise Selection
            if selectedCategory != nil {
                exerciseSelectionFormSection
            }
        }
    }
    
    // MARK: - Exercise Header Section (with category color)
    private func exerciseHeaderSection(for exercise: Exercise) -> some View {
        let categoryIndex = appViewModel.categories.firstIndex(where: { $0.id == exercise.categoryId }) ?? 0
        let categoryColor = Color.categoryColor(for: categoryIndex)
        let categoryName = appViewModel.getCategoryName(id: exercise.categoryId)
        
        let lastLog = appViewModel.exerciseLogs
            .filter { $0.exerciseId == exercise.id }
            .sorted { $0.timestamp > $1.timestamp }
            .first
        
        return Section {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.name)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(categoryColor)
                    
                    Text(categoryName)
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                if let lastLog = lastLog {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Last")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                        Text("\(lastLog.weight.formatted()) lbs")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.primary)
                    }
                }
            }
            .listRowBackground(
                categoryColor.opacity(0.1)
            )
        }
    }
    
    // MARK: - Category Selection Form Section
    private var categorySelectionFormSection: some View {
        Section {
            let categoryItems: [ScrollableSegmentPicker<UUID>.SegmentItem] = appViewModel.categories.enumerated().map { index, category in
                ScrollableSegmentPicker<UUID>.SegmentItem(
                    id: category.id,
                    title: category.name,
                    color: Color.categoryColor(for: index)
                )
            }
            
            ScrollableSegmentPicker<UUID>(
                items: categoryItems,
                selection: Binding(
                    get: { selectedCategory?.id },
                    set: { newId in
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            selectedCategory = appViewModel.categories.first { $0.id == newId }
                            selectedExercise = nil
                        }
                    }
                ),
                showBackground: false
            )
            .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
        } header: {
            Text("Category")
        }
    }
    
    // MARK: - Exercise Selection Form Section
    private var exerciseSelectionFormSection: some View {
        let categoryIndex = appViewModel.categories.firstIndex(where: { $0.id == selectedCategory?.id }) ?? 0
        let categoryColor = Color.categoryColor(for: categoryIndex)
        
        return Section {
            if filteredExercises.isEmpty {
                HStack {
                    Spacer()
                    VStack(spacing: 12) {
                        Image(systemName: "dumbbell")
                            .font(.system(size: 28))
                            .foregroundColor(.secondary.opacity(0.5))
                        Text("No exercises in this category")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 24)
                    Spacer()
                }
            } else {
                ForEach(filteredExercises) { exercise in
                    Button {
                        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
                        impactFeedback.impactOccurred()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            selectedExercise = exercise
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(exercise.name)
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.primary)
                                
                                if let description = exercise.description, !description.isEmpty {
                                    Text(description)
                                        .font(.system(size: 13))
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            
                            Spacer()
                            
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(categoryColor.opacity(0.6))
                        }
                    }
                }
            }
        } header: {
            Text("Exercise")
        }
    }
    
    // MARK: - Weight Input Form Section
    private var weightInputFormSection: some View {
        Section {
            HStack {
                Text("Weight")
                    .foregroundColor(.secondary)
                Spacer()
                HStack(spacing: 4) {
                    TextField("0", text: $weight)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .frame(width: 100)
                    Text("lbs")
                        .foregroundColor(.secondary)
                }
            }
        } header: {
            Text("Weight")
        }
    }
    
    // MARK: - Note Input Section
    private var noteInputSection: some View {
        Section("Note") {
            TextField("How did it feel?", text: $note, axis: .vertical)
                .lineLimit(3...6)
        }
    }
    
    // MARK: - Submit Button Section
    private var submitButtonSection: some View {
        Section {
            Button(action: submitLog) {
                HStack {
                    Spacer()
                    if isSubmitting {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle())
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 18))
                        Text("Log Workout")
                            .font(.system(size: 17, weight: .semibold))
                    }
                    Spacer()
                }
                .foregroundColor(.white)
                .padding(.vertical, 4)
            }
            .listRowBackground(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(weight.isEmpty ? currentCategoryColor.opacity(0.5) : currentCategoryColor)
            )
            .disabled(weight.isEmpty || isSubmitting)
        }
    }
    
    // MARK: - Create Exercise Sections
    @ViewBuilder
    private var createExerciseSections: some View {
        // Category Selection for new exercise
        Section {
            let categoryItems: [ScrollableSegmentPicker<UUID>.SegmentItem] = appViewModel.categories.enumerated().map { index, category in
                ScrollableSegmentPicker<UUID>.SegmentItem(
                    id: category.id,
                    title: category.name,
                    color: Color.categoryColor(for: index)
                )
            }
            
            ScrollableSegmentPicker<UUID>(
                items: categoryItems,
                selection: Binding(
                    get: { newExerciseCategory?.id },
                    set: { newId in
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            newExerciseCategory = appViewModel.categories.first { $0.id == newId }
                        }
                    }
                ),
                showBackground: false
            )
            .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
        } header: {
            Text("Category")
        }
        
        // Exercise Name
        Section {
            TextField("e.g., Incline Bench Press", text: $newExerciseName)
        } header: {
            Text("Exercise Name")
        }
        
        // Exercise Description (Optional)
        Section {
            TextField("Brief description or notes", text: $newExerciseDescription, axis: .vertical)
                .lineLimit(2...4)
        } header: {
            Text("Description")
        } footer: {
            Text("Optional - Add any notes about this exercise")
        }
        
        // Create Button
        Section {
            let createButtonColor: Color = {
                if let category = newExerciseCategory {
                    let index = appViewModel.categories.firstIndex(where: { $0.id == category.id }) ?? 0
                    return Color.categoryColor(for: index)
                }
                return .brandTeal
            }()
            
            Button(action: createExercise) {
                HStack {
                    Spacer()
                    if isCreatingExercise {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle())
                    } else {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 18))
                        Text("Create Exercise")
                            .font(.system(size: 17, weight: .semibold))
                    }
                    Spacer()
                }
                .foregroundColor(.white)
                .padding(.vertical, 4)
            }
            .listRowBackground(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill((newExerciseName.isEmpty || newExerciseCategory == nil) ? createButtonColor.opacity(0.5) : createButtonColor)
            )
            .disabled(newExerciseName.isEmpty || newExerciseCategory == nil || isCreatingExercise)
        }
    }
    
    // MARK: - Create Exercise Action
    private func createExercise() {
        guard let category = newExerciseCategory,
              !newExerciseName.isEmpty else { return }
        
        isCreatingExercise = true
        
        let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
        impactFeedback.impactOccurred()
        
        Task {
            await appViewModel.addExercise(
                name: newExerciseName,
                categoryId: category.id,
                description: newExerciseDescription.isEmpty ? nil : newExerciseDescription
            )
            
            await MainActor.run {
                isCreatingExercise = false
                // Switch to log mode and select the new exercise
                let newExercise = appViewModel.exercises.first { $0.name == newExerciseName && $0.categoryId == category.id }
                if let exercise = newExercise {
                    selectedExercise = exercise
                    selectedCategory = category
                    mode = .log
                    // Reset create form
                    newExerciseName = ""
                    newExerciseDescription = ""
                    newExerciseCategory = nil
                } else {
                    // If exercise creation succeeded, close the sheet
                    isPresented = false
                }
            }
        }
    }
    
    // MARK: - Actions
    private func submitLog() {
        // Debug: Check each guard condition
        print("🔍 [submitLog] Starting submission...")
        print("🔍 [submitLog] authViewModel.user: \(String(describing: authViewModel.user))")
        print("🔍 [submitLog] selectedExercise: \(String(describing: selectedExercise))")
        print("🔍 [submitLog] preselectedExercise: \(String(describing: preselectedExercise))")
        print("🔍 [submitLog] weight string: '\(weight)'")
        print("🔍 [submitLog] weight as Double: \(String(describing: Double(weight)))")
        
        guard let user = authViewModel.user else {
            print("❌ [submitLog] FAILED: authViewModel.user is nil")
            return
        }
        
        guard let exercise = selectedExercise ?? preselectedExercise else {
            print("❌ [submitLog] FAILED: No exercise selected (both selectedExercise and preselectedExercise are nil)")
            return
        }
        
        guard let weightVal = Double(weight) else {
            print("❌ [submitLog] FAILED: Could not parse weight '\(weight)' as Double")
            return
        }
        
        print("✅ [submitLog] All guards passed! user.id: \(user.id), exercise.id: \(exercise.id), weight: \(weightVal)")
        
        isSubmitting = true
        
        let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
        impactFeedback.impactOccurred()
        
        Task {
            print("🔍 [submitLog] Calling appViewModel.addLog...")
            await appViewModel.addLog(
                userId: user.id,
                exerciseId: exercise.id,
                weight: weightVal,
                note: note.isEmpty ? nil : note,
                weightUnit: "lbs"
            )
            print("✅ [submitLog] appViewModel.addLog completed")
            
            await MainActor.run {
                isSubmitting = false
                isPresented = false
            }
        }
    }
}

// MARK: - Analyze Placeholder View (Coming Soon)
struct AnalyzePlaceholderView: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()
                
                // Icon
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color.brandTeal.opacity(0.2), Color.brandTeal.opacity(0.05)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 120, height: 120)
                    
                    Image(systemName: "chart.xyaxis.line")
                        .font(.system(size: 48, weight: .medium))
                        .foregroundColor(.brandTeal)
                }
                
                // Text
                VStack(spacing: 8) {
                    Text("Deep Analytics")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(.primary)
                    
                    Text("Coming Soon")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(.brandTeal)
                }
                
                // Description
                Text("Track personal records, compare trends over time, and get insights into your training patterns.")
                    .font(.system(size: 15))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
                
                Spacer()
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(UIColor.systemBackground))
            .navigationTitle("Analyze")
            .navigationBarTitleDisplayMode(.large)
        }
    }
}
