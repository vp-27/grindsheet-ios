import SwiftUI
import Auth

enum Tab: String, CaseIterable {
    case dashboard
    case history
    case compete
    case settings
    
    var icon: String {
        switch self {
        case .dashboard: return "chart.line.uptrend.xyaxis"
        case .history: return "clock.arrow.circlepath"
        case .compete: return "trophy"
        case .settings: return "gearshape"
        }
    }
    
    var selectedIcon: String {
        switch self {
        case .dashboard: return "chart.line.uptrend.xyaxis"
        case .history: return "clock.arrow.circlepath"
        case .compete: return "trophy.fill"
        case .settings: return "gearshape.fill"
        }
    }
    
    var label: String {
        switch self {
        case .dashboard: return "Progress"
        case .history: return "History"
        case .compete: return "Compete"
        case .settings: return "Settings"
        }
    }
}

struct MainTabView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.colorScheme) var colorScheme
    
    @State private var selectedTab: Tab = .dashboard
    @State private var showAddLogSheet = false
    @State private var isAddButtonPressed = false
    @Namespace private var tabAnimation
    
    var body: some View {
        ZStack(alignment: .bottom) {
            // Main Content
            Group {
                switch selectedTab {
                case .dashboard:
                    DashboardView()
                case .history:
                    HistoryView()
                case .compete:
                    TournamentView()
                case .settings:
                    SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            
            // iOS 26 Floating Glass Tab Bar
            floatingTabBar
        }
        .ignoresSafeArea(.keyboard)
        .onAppear {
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
    
    // MARK: - Floating Tab Bar
    private var floatingTabBar: some View {
        HStack(spacing: 0) {
            // Left tabs
            ForEach([Tab.dashboard, Tab.history], id: \.self) { tab in
                iOS26TabButton(
                    tab: tab,
                    isSelected: selectedTab == tab,
                    namespace: tabAnimation
                ) {
                    selectTab(tab)
                }
            }
            
            // Center Add Button
            addButton
                .padding(.horizontal, 4)
            
            // Right tabs
            ForEach([Tab.compete, Tab.settings], id: \.self) { tab in
                iOS26TabButton(
                    tab: tab,
                    isSelected: selectedTab == tab,
                    namespace: tabAnimation
                ) {
                    selectTab(tab)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(
            // Liquid Glass Background
            ZStack {
                // Base blur
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(.ultraThinMaterial)
                
                // Inner glow
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(colorScheme == .dark ? 0.08 : 0.4),
                                Color.white.opacity(colorScheme == .dark ? 0.02 : 0.1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                
                // Border
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(colorScheme == .dark ? 0.2 : 0.5),
                                Color.white.opacity(colorScheme == .dark ? 0.05 : 0.2)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.5
                    )
            }
        )
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.4 : 0.12),
            radius: 20,
            x: 0,
            y: 10
        )
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.2 : 0.06),
            radius: 4,
            x: 0,
            y: 2
        )
        .padding(.horizontal, 24)
        .padding(.bottom, 8)
    }
    
    // MARK: - Add Button
    private var addButton: some View {
        Button(action: {
            triggerAddHaptic()
            showAddLogSheet = true
        }) {
            ZStack {
                // Outer glow ring
                Circle()
                    .fill(Color.brandTeal.opacity(0.2))
                    .frame(width: 56, height: 56)
                    .blur(radius: 4)
                
                // Main button
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.brandTeal,
                                Color.brandTeal.opacity(0.85)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 52, height: 52)
                    .overlay(
                        // Glossy highlight
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.4),
                                        Color.white.opacity(0)
                                    ],
                                    startPoint: .top,
                                    endPoint: .center
                                )
                            )
                            .padding(2)
                    )
                    .overlay(
                        // Border
                        Circle()
                            .stroke(Color.white.opacity(0.3), lineWidth: 0.5)
                    )
                
                // Plus icon
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(.black)
                    .rotationEffect(.degrees(isAddButtonPressed ? 45 : 0))
            }
            .scaleEffect(isAddButtonPressed ? 0.92 : 1.0)
        }
        .buttonStyle(AddButtonStyle(isPressed: $isAddButtonPressed))
        .shadow(color: Color.brandTeal.opacity(0.4), radius: 12, x: 0, y: 6)
    }
    
    // MARK: - Actions
    private func selectTab(_ tab: Tab) {
        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.impactOccurred()
        
        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
            selectedTab = tab
        }
    }
    
    private func triggerAddHaptic() {
        let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
        impactFeedback.impactOccurred()
    }
}

// MARK: - iOS 26 Tab Button
struct iOS26TabButton: View {
    let tab: Tab
    let isSelected: Bool
    let namespace: Namespace.ID
    let action: () -> Void
    
    @Environment(\.colorScheme) var colorScheme
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                ZStack {
                    // Selection indicator - pill shape behind icon
                    if isSelected {
                        Capsule()
                            .fill(Color.brandTeal.opacity(colorScheme == .dark ? 0.25 : 0.18))
                            .frame(width: 56, height: 32)
                            .matchedGeometryEffect(id: "tabIndicator", in: namespace)
                    }
                    
                    // Icon
                    Image(systemName: isSelected ? tab.selectedIcon : tab.icon)
                        .font(.system(size: 20, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(
                            isSelected ?
                            AnyShapeStyle(Color.brandTeal) :
                            AnyShapeStyle(Color.secondary.opacity(0.7))
                        )
                        .symbolRenderingMode(.hierarchical)
                        .contentTransition(.symbolEffect(.replace))
                }
                .frame(height: 32)
                
                // Label
                Text(tab.label)
                    .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(isSelected ? .brandTeal : .secondary.opacity(0.7))
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(TabButtonStyle())
    }
}

// MARK: - Tab Button Style
struct TabButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1.0)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Add Button Style
struct AddButtonStyle: ButtonStyle {
    @Binding var isPressed: Bool
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onChange(of: configuration.isPressed) { _, newValue in
                withAnimation(.spring(response: 0.2, dampingFraction: 0.6)) {
                    isPressed = newValue
                }
            }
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
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Mode switcher (only when not preselected)
                    if preselectedExercise == nil {
                        modeSwitcher
                    }
                    
                    switch mode {
                    case .log:
                        // Quick Log Card (if exercise is preselected)
                        if let exercise = preselectedExercise ?? selectedExercise {
                            quickLogCard(for: exercise)
                        } else {
                            // Category Selection
                            categorySelectionSection
                            
                            // Exercise Selection
                            if selectedCategory != nil {
                                exerciseSelectionSection
                            }
                        }
                        
                    case .createExercise:
                        createExerciseSection
                    }
                    
                    Spacer(minLength: 100)
                }
                .padding(.top, 20)
            }
            .background(Color(UIColor.systemBackground))
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        isPresented = false
                    }
                    .foregroundColor(.brandTeal)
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
    
    // MARK: - Mode Switcher
    private var modeSwitcher: some View {
        Picker("Mode", selection: $mode) {
            Text("Log Workout").tag(SheetMode.log)
            Text("Create Exercise").tag(SheetMode.createExercise)
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 20)
    }
    
    // MARK: - Create Exercise Section
    private var createExerciseSection: some View {
        VStack(spacing: 24) {
            // Category Selection for new exercise
            VStack(alignment: .leading, spacing: 12) {
                Text("Category")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.secondary)
                    .textCase(.uppercase)
                    .padding(.horizontal, 20)
                
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(appViewModel.categories.enumerated()), id: \.element.id) { index, category in
                            let color = Color.categoryColor(for: index)
                            CategoryFilterChip(
                                title: category.name,
                                isSelected: newExerciseCategory?.id == category.id,
                                color: color
                            ) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                    newExerciseCategory = category
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
            
            // Exercise Name
            VStack(alignment: .leading, spacing: 8) {
                Text("Exercise Name")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.secondary)
                    .textCase(.uppercase)
                
                TextField("e.g., Incline Bench Press", text: $newExerciseName)
                    .font(.system(size: 16))
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(UIColor.secondarySystemBackground))
                    )
            }
            .padding(.horizontal, 20)
            
            // Exercise Description (Optional)
            VStack(alignment: .leading, spacing: 8) {
                Text("Description (Optional)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.secondary)
                    .textCase(.uppercase)
                
                TextField("Brief description or notes", text: $newExerciseDescription)
                    .font(.system(size: 16))
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(UIColor.secondarySystemBackground))
                    )
            }
            .padding(.horizontal, 20)
            
            // Create Button
            Button(action: createExercise) {
                HStack(spacing: 8) {
                    if isCreatingExercise {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .black))
                    } else {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 18))
                        Text("Create Exercise")
                            .font(.system(size: 17, weight: .semibold))
                    }
                }
                .foregroundColor(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.brandTeal)
                )
                .shadow(color: Color.brandTeal.opacity(0.3), radius: 12, x: 0, y: 6)
            }
            .disabled(newExerciseName.isEmpty || newExerciseCategory == nil || isCreatingExercise)
            .opacity(newExerciseName.isEmpty || newExerciseCategory == nil ? 0.5 : 1)
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
        .transition(.opacity.combined(with: .move(edge: .trailing)))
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
    
    // MARK: - Category Selection Section
    private var categorySelectionSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Category")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.secondary)
                .textCase(.uppercase)
                .padding(.horizontal, 20)
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(appViewModel.categories.enumerated()), id: \.element.id) { index, category in
                        let color = Color.categoryColor(for: index)
                        CategoryFilterChip(
                            title: category.name,
                            isSelected: selectedCategory?.id == category.id,
                            color: color
                        ) {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                selectedCategory = category
                                selectedExercise = nil
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }
    
    // MARK: - Exercise Selection Section
    private var exerciseSelectionSection: some View {
        let categoryIndex = appViewModel.categories.firstIndex(where: { $0.id == selectedCategory?.id }) ?? 0
        let categoryColor = Color.categoryColor(for: categoryIndex)
        
        return VStack(alignment: .leading, spacing: 12) {
            Text("Exercise")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.secondary)
                .textCase(.uppercase)
                .padding(.horizontal, 20)
            
            if filteredExercises.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "dumbbell")
                        .font(.system(size: 36))
                        .foregroundColor(.secondary.opacity(0.5))
                    
                    Text("No exercises in this category")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)
            } else {
                LazyVGrid(columns: [
                    GridItem(.flexible(), spacing: 10),
                    GridItem(.flexible(), spacing: 10)
                ], spacing: 10) {
                    ForEach(filteredExercises) { exercise in
                        ExerciseSelectionCard(
                            exercise: exercise,
                            isSelected: selectedExercise?.id == exercise.id,
                            color: categoryColor
                        ) {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                selectedExercise = exercise
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
            
            // Weight & Note Input (shown after exercise selected)
            if selectedExercise != nil {
                weightInputSection(color: categoryColor)
            }
        }
        .transition(.opacity.combined(with: .move(edge: .bottom)))
    }
    
    // MARK: - Quick Log Card
    private func quickLogCard(for exercise: Exercise) -> some View {
        let categoryIndex = appViewModel.categories.firstIndex(where: { $0.id == exercise.categoryId }) ?? 0
        let categoryColor = Color.categoryColor(for: categoryIndex)
        let categoryName = appViewModel.getCategoryName(id: exercise.categoryId)
        
        let lastLog = appViewModel.exerciseLogs
            .filter { $0.exerciseId == exercise.id }
            .sorted { $0.timestamp > $1.timestamp }
            .first
        
        return VStack(spacing: 20) {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(categoryColor)
                        .frame(width: 10, height: 10)
                    Text(categoryName)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(categoryColor)
                }
                
                Text(exercise.name)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.primary)
                    .multilineTextAlignment(.center)
                
                if let lastLog = lastLog {
                    Text("Last: \(lastLog.weight.formatted()) lbs")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(UIColor.secondarySystemBackground))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [categoryColor.opacity(0.1), categoryColor.opacity(0.02)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )
            )
            .padding(.horizontal, 20)
            
            weightInputSection(color: categoryColor)
        }
    }
    
    // MARK: - Weight Input Section
    private func weightInputSection(color: Color) -> some View {
        VStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Weight")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.secondary)
                    .textCase(.uppercase)
                
                HStack(spacing: 12) {
                    TextField("0", text: $weight)
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 20)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color(UIColor.secondarySystemBackground))
                        )
                    
                    Text("lbs")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(.secondary)
                        .frame(width: 50)
                }
            }
            
            VStack(alignment: .leading, spacing: 8) {
                Text("Note (Optional)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.secondary)
                    .textCase(.uppercase)
                
                TextField("How did it feel?", text: $note)
                    .font(.system(size: 16))
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(UIColor.secondarySystemBackground))
                    )
            }
            
            Button(action: submitLog) {
                HStack(spacing: 8) {
                    if isSubmitting {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .black))
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 18))
                        Text("Log Workout")
                            .font(.system(size: 17, weight: .semibold))
                    }
                }
                .foregroundColor(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(color)
                )
                .shadow(color: color.opacity(0.3), radius: 12, x: 0, y: 6)
            }
            .disabled(weight.isEmpty || isSubmitting)
            .opacity(weight.isEmpty ? 0.5 : 1)
            .padding(.top, 8)
        }
        .padding(.horizontal, 20)
        .transition(.opacity.combined(with: .move(edge: .bottom)))
    }
    
    // MARK: - Actions
    private func submitLog() {
        guard let user = authViewModel.user,
              let exercise = selectedExercise ?? preselectedExercise,
              let weightVal = Double(weight) else { return }
        
        isSubmitting = true
        
        let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
        impactFeedback.impactOccurred()
        
        Task {
            await appViewModel.addLog(
                userId: user.id,
                exerciseId: exercise.id,
                weight: weightVal,
                note: note.isEmpty ? nil : note,
                weightUnit: "lbs"
            )
            
            await MainActor.run {
                isSubmitting = false
                isPresented = false
            }
        }
    }
}

// MARK: - Exercise Selection Card
struct ExerciseSelectionCard: View {
    let exercise: Exercise
    let isSelected: Bool
    let color: Color
    let action: () -> Void
    
    var body: some View {
        Button(action: {
            let impactFeedback = UIImpactFeedbackGenerator(style: .light)
            impactFeedback.impactOccurred()
            action()
        }) {
            VStack(alignment: .leading, spacing: 6) {
                Text(exercise.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(isSelected ? .white : .primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                
                if let description = exercise.description, !description.isEmpty {
                    Text(description)
                        .font(.system(size: 11))
                        .foregroundColor(isSelected ? .white.opacity(0.7) : .secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isSelected ? color : Color(UIColor.secondarySystemBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(isSelected ? Color.clear : color.opacity(0.2), lineWidth: 1)
            )
            .overlay(
                Group {
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                            .padding(4)
                            .background(Circle().fill(Color.white.opacity(0.3)))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(8)
            )
        }
        .buttonStyle(.plain)
        .scaleEffect(isSelected ? 0.98 : 1)
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: isSelected)
    }
}
