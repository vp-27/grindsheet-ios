import SwiftUI
import Auth

enum Tab: Int {
    case home = 0
    case compete = 1
    case spacer = 2  // Invisible spacer for center button
    case history = 3
    case settings = 4
    
    var icon: String {
        switch self {
        case .home: return "house"
        case .compete: return "trophy"
        case .spacer: return "circle.fill" // Invisible placeholder
        case .history: return "clock.arrow.circlepath"
        case .settings: return "gearshape"
        }
    }
    
    var selectedIcon: String {
        switch self {
        case .home: return "house.fill"
        case .compete: return "trophy.fill"
        case .spacer: return "circle.fill"
        case .history: return "clock.arrow.circlepath"
        case .settings: return "gearshape.fill"
        }
    }
    
    var label: String {
        switch self {
        case .home: return "Home"
        case .compete: return "Compete"
        case .spacer: return ""
        case .history: return "History"
        case .settings: return "Settings"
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
    @State private var isKeyboardVisible = false
    @State private var loadError: String?
    
    /// Hidden while the keyboard is up (e.g. searching History) so it never floats above it.
    private var shouldShowCenterAddButton: Bool {
        !isKeyboardVisible
    }
    
    var body: some View {
        ZStack(alignment: .bottom) {
            // Native TabView with 5 tabs (center is invisible spacer for + button)
            TabView(selection: $selectedTab) {
                HomeView()
                    .environment(\.selectedTab, $selectedTab)
                    .tabItem {
                        Label(Tab.home.label, systemImage: selectedTab == .home ? Tab.home.selectedIcon : Tab.home.icon)
                    }
                    .tag(Tab.home)
                
                CompeteView()
                    .tabItem {
                        Label(Tab.compete.label, systemImage: selectedTab == .compete ? Tab.compete.selectedIcon : Tab.compete.icon)
                    }
                    .tag(Tab.compete)
                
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
                        Label(Tab.settings.label, systemImage: selectedTab == .settings ? Tab.settings.selectedIcon : Tab.settings.icon)
                    }
                    .tag(Tab.settings)
            }
            .tint(.brandColor)
            .onChange(of: selectedTab) { oldValue, newValue in
                // If spacer tab is somehow selected, revert to previous
                if newValue == .spacer {
                    selectedTab = oldValue
                }
            }
            
            // Hide while typing in Search so it does not float above the keyboard.
            if shouldShowCenterAddButton {
                centerAddButton
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: shouldShowCenterAddButton)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            isKeyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isKeyboardVisible = false
        }
        .task(id: authViewModel.user?.id) {
            // Loads on first appearance and again if a different user signs in
            let loaded = await appViewModel.fetchData()
            if let userId = authViewModel.user?.id {
                await appViewModel.fetchLogs(userId: userId)
            }
            if !loaded { loadError = appViewModel.errorMessage }
        }
        .errorAlert("Couldn't load your data", message: $loadError)
        .sheet(isPresented: $showAddLogSheet) {
            AddLogSheet(isPresented: $showAddLogSheet)
                .environmentObject(appViewModel)
                .environmentObject(authViewModel)
        }
    }
    
    // MARK: - Center Add Button (looks like it's in the tab bar)
    private var centerAddButton: some View {
        Button(action: {
            Haptics.primary()
            showAddLogSheet = true
        }) {
            Image(systemName: "plus")
                .font(.system(size: 22, weight: .semibold))
                .frame(width: 50, height: 50)
        }
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.circle)
        .tint(.brandColor)
        .accessibilityLabel("Log workout")
        .offset(y: 5) // Align with tab bar items
    }
}

// MARK: - Add Log Sheet (One-Stop Shop for Logging)
struct AddLogSheet: View {
    @Binding var isPresented: Bool
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    // Mode control
    @State private var mode: SheetMode = .log

    enum SheetMode {
        case log
        case createExercise
    }
    
    /// How a workout gets into the app: typed in by hand, or pasted as text and reviewed.
    enum InputMethod {
        case manual
        case paste
    }
    @State private var inputMethod: InputMethod = .manual
    @State private var reviewEntries: [ImportEntry] = []
    @State private var showImportReview = false
    
    // For existing exercise logging
    @State private var selectedCategory: Category?
    @State private var selectedExercise: Exercise?
    @State private var weight: String = ""
    @State private var note: String = ""
    @State private var isSubmitting = false
    @State private var submitError: String?
    
    // For new exercise creation
    @State private var newExerciseName: String = ""
    @State private var newExerciseDescription: String = ""
    @State private var newExerciseCategory: Category?
    @State private var isCreatingExercise = false
    
    // Pre-selected exercise (for quick logging from ExerciseDetailView)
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
        if mode == .createExercise, let category = newExerciseCategory {
            return appViewModel.categoryColor(forCategoryId: category.id)
        } else if let exercise = preselectedExercise ?? selectedExercise {
            return appViewModel.categoryColor(forCategoryId: exercise.categoryId)
        } else if let category = selectedCategory {
            return appViewModel.categoryColor(forCategoryId: category.id)
        }
        return .brandColor
    }
    
    /// Category chips shared by the "log" and "create exercise" flows.
    private var categoryPickerItems: [ScrollableSegmentPicker<UUID>.SegmentItem<UUID>] {
        appViewModel.categories.map { category in
            ScrollableSegmentPicker<UUID>.SegmentItem(
                id: category.id,
                title: category.name,
                color: appViewModel.categoryColor(forCategoryId: category.id)
            )
        }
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
            .themeBackground(currentCategoryColor)
            .navigationDestination(isPresented: $showImportReview) {
                ImportReviewView(entries: reviewEntries, isSheetPresented: $isPresented)
            }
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
        .errorAlert("Couldn't save", message: $submitError)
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
            Section {
                Picker("Input method", selection: $inputMethod) {
                    Text("Manual").tag(InputMethod.manual)
                    Text("Paste").tag(InputMethod.paste)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            }
            
            switch inputMethod {
            case .manual:
                // Category Selection
                categorySelectionFormSection
                
                // Exercise Selection
                if selectedCategory != nil {
                    exerciseSelectionFormSection
                }
            case .paste:
                WorkoutPasteSection { entries in
                    reviewEntries = entries
                    showImportReview = true
                }
            }
        }
    }
    
    // MARK: - Exercise Header Section (with category color)
    private func exerciseHeaderSection(for exercise: Exercise) -> some View {
        let categoryColor = appViewModel.categoryColor(forCategoryId: exercise.categoryId)
        let categoryName = appViewModel.getCategoryName(id: exercise.categoryId)
        let lastLog = appViewModel.logsByExercise[exercise.id]?.first
        
        return Section {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.name)
                        .scaledFont(size: 17, weight: .semibold)
                        .foregroundColor(categoryColor)
                    
                    Text(categoryName)
                        .scaledFont(size: 13)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                if let lastLog = lastLog {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Last")
                            .scaledFont(size: 11)
                            .foregroundColor(.secondary)
                        Text(appViewModel.weightUnit.display(lastLog.weight))
                            .scaledFont(size: 14, weight: .medium)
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
            ScrollableSegmentPicker<UUID>(
                items: categoryPickerItems,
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
        let categoryColor = appViewModel.categoryColor(forCategoryId: selectedCategory?.id)
        
        return Section {
            if filteredExercises.isEmpty {
                HStack {
                    Spacer()
                    VStack(spacing: 12) {
                        Image(systemName: "dumbbell")
                            .font(.system(size: 28))
                            .foregroundColor(.secondary.opacity(0.5))
                        Text("No exercises in this category")
                            .scaledFont(size: 14)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 24)
                    Spacer()
                }
            } else {
                ForEach(filteredExercises) { exercise in
                    Button {
                        Haptics.tap()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            selectedExercise = exercise
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(exercise.name)
                                    .scaledFont(size: 16, weight: .medium)
                                    .foregroundColor(.primary)
                                
                                if let description = exercise.description, !description.isEmpty {
                                    Text(description)
                                        .scaledFont(size: 13)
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
                        .scaledFont(size: 24, weight: .bold, design: .rounded)
                        .frame(width: 100)
                    Text(appViewModel.weightUnit.symbol)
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
                            .scaledFont(size: 17, weight: .semibold)
                    }
                    Spacer()
                }
                .foregroundColor(.white)
                .padding(.vertical, 4)
            }
            .listRowBackground(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(weight.parsedWeight == nil ? currentCategoryColor.opacity(0.5) : currentCategoryColor)
            )
            .disabled(weight.parsedWeight == nil || isSubmitting)
        }
    }
    
    // MARK: - Create Exercise Sections
    @ViewBuilder
    private var createExerciseSections: some View {
        // Category Selection for new exercise
        Section {
            ScrollableSegmentPicker<UUID>(
                items: categoryPickerItems,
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
            let createButtonColor: Color = newExerciseCategory.map { appViewModel.categoryColor(forCategoryId: $0.id) } ?? .brandColor
            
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
                            .scaledFont(size: 17, weight: .semibold)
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
        let name = newExerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let category = newExerciseCategory, !name.isEmpty else { return }
        
        isCreatingExercise = true
        Haptics.primary()
        
        Task {
            let created = await appViewModel.addExercise(
                name: name,
                categoryId: category.id,
                description: newExerciseDescription.isEmpty ? nil : newExerciseDescription
            )
            isCreatingExercise = false
            
            guard created else {
                Haptics.error()
                submitError = appViewModel.errorMessage ?? "The exercise couldn't be created."
                return
            }
            
            Haptics.success()
            // Jump straight into logging the new exercise
            if let exercise = appViewModel.exercises.first(where: { $0.name == name && $0.categoryId == category.id }) {
                selectedExercise = exercise
                selectedCategory = category
                mode = .log
                newExerciseName = ""
                newExerciseDescription = ""
                newExerciseCategory = nil
            } else {
                isPresented = false
            }
        }
    }
    
    // MARK: - Actions
    private func submitLog() {
        guard let user = authViewModel.user,
              let exercise = selectedExercise ?? preselectedExercise,
              let typedWeight = weight.parsedWeight else { return }
        // Typed in the display unit; stored in pounds
        let weightValue = appViewModel.weightUnit.toLbs(typedWeight)
        
        isSubmitting = true
        Haptics.primary()
        
        Task {
            let saved = await appViewModel.addLog(
                userId: user.id,
                exerciseId: exercise.id,
                weight: weightValue,
                note: note.isEmpty ? nil : note,
                weightUnit: "lbs"
            )
            isSubmitting = false
            
            if saved {
                Haptics.success()
                isPresented = false
            } else {
                // Keep the sheet open (and the typed values) so nothing is lost
                Haptics.error()
                submitError = appViewModel.errorMessage ?? "Your workout couldn't be saved."
            }
        }
    }
}
