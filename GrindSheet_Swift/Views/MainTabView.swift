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

// MARK: - Add Log Sheet
struct AddLogSheet: View {
    @Binding var isPresented: Bool
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    
    @State private var selectedCategory: Category?
    @State private var selectedExercise: Exercise?
    @State private var weight: String = ""
    @State private var note: String = ""
    @State private var isSubmitting = false
    @State private var showSuccess = false
    
    var filteredExercises: [Exercise] {
        guard let category = selectedCategory else { return [] }
        return appViewModel.exercises.filter { $0.categoryId == category.id }
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Category Selection
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Select Category")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.secondary)
                            .textCase(.uppercase)
                        
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(Array(appViewModel.categories.enumerated()), id: \.element.id) { index, category in
                                    let color = Color.categoryColor(for: index)
                                    CategoryFilterChip(
                                        title: category.name,
                                        isSelected: selectedCategory?.id == category.id,
                                        color: color,
                                        action: {
                                            withAnimation(.spring(response: 0.3)) {
                                                selectedCategory = category
                                                selectedExercise = nil
                                            }
                                        }
                                    )
                                }
                            }
                        }
                    }
                    .padding(.horizontal)
                    
                    // Exercise Selection
                    if let category = selectedCategory {
                        let categoryIndex = appViewModel.categories.firstIndex(where: { $0.id == category.id }) ?? 0
                        let color = Color.categoryColor(for: categoryIndex)
                        
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Select Exercise")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.secondary)
                                .textCase(.uppercase)
                            
                            LazyVGrid(columns: [
                                GridItem(.flexible()),
                                GridItem(.flexible())
                            ], spacing: 10) {
                                ForEach(filteredExercises) { exercise in
                                    ExerciseSelectionCard(
                                        exercise: exercise,
                                        isSelected: selectedExercise?.id == exercise.id,
                                        color: color,
                                        action: {
                                            withAnimation(.spring(response: 0.3)) {
                                                selectedExercise = exercise
                                            }
                                        }
                                    )
                                }
                            }
                        }
                        .padding(.horizontal)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                    
                    // Weight & Note Input
                    if selectedExercise != nil {
                        let categoryIndex = appViewModel.categories.firstIndex(where: { $0.id == selectedCategory?.id }) ?? 0
                        let _ = Color.categoryColor(for: categoryIndex)
                        
                        VStack(spacing: 20) {
                            // Weight Input
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Weight")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.secondary)
                                    .textCase(.uppercase)
                                
                                HStack(spacing: 12) {
                                    TextField("0", text: $weight)
                                        .font(.system(size: 32, weight: .bold, design: .rounded))
                                        .keyboardType(.decimalPad)
                                        .multilineTextAlignment(.center)
                                        .frame(maxWidth: .infinity)
                                        .padding()
                                        .background(Color(UIColor.secondarySystemBackground))
                                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    
                                    Text("lbs")
                                        .font(.system(size: 18, weight: .medium))
                                        .foregroundColor(.secondary)
                                }
                            }
                            
                            // Note Input
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Note (Optional)")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.secondary)
                                    .textCase(.uppercase)
                                
                                TextField("How did it feel?", text: $note)
                                    .font(.system(size: 16))
                                    .padding()
                                    .background(Color(UIColor.secondarySystemBackground))
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            
                            // Submit Button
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
                                .padding(.vertical, 16)
                                .background(
                                    LinearGradient(
                                        colors: [Color.brandTeal, Color.brandTeal.opacity(0.9)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .shadow(color: Color.brandTeal.opacity(0.3), radius: 8, x: 0, y: 4)
                            }
                            .disabled(weight.isEmpty || isSubmitting)
                            .opacity(weight.isEmpty ? 0.6 : 1)
                            .padding(.top, 8)
                        }
                        .padding(.horizontal)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                    
                    Spacer(minLength: 100)
                }
                .padding(.top, 20)
            }
            .navigationTitle("Log Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        isPresented = false
                    }
                    .foregroundColor(.brandTeal)
                }
            }
            .alert("Success!", isPresented: $showSuccess) {
                Button("OK") {
                    resetForm()
                }
            } message: {
                Text("Your workout has been logged successfully.")
            }
        }
    }
    
    private func submitLog() {
        guard let user = authViewModel.user,
              let exercise = selectedExercise,
              let weightVal = Double(weight) else { return }
        
        isSubmitting = true
        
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
                showSuccess = true
            }
        }
    }
    
    private func resetForm() {
        selectedExercise = nil
        weight = ""
        note = ""
    }
}

// MARK: - Exercise Selection Card
struct ExerciseSelectionCard: View {
    let exercise: Exercise
    let isSelected: Bool
    let color: Color
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(exercise.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(isSelected ? .white : .primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    
                    Spacer()
                    
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 18))
                            .foregroundColor(.white)
                    }
                }
                
                if let description = exercise.description, !description.isEmpty {
                    Text(description)
                        .font(.system(size: 11))
                        .foregroundColor(isSelected ? .white.opacity(0.8) : .secondary)
                        .lineLimit(1)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? color : Color(UIColor.secondarySystemBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isSelected ? Color.clear : color.opacity(0.3), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
