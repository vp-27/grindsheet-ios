import SwiftUI
import Supabase

struct ExerciseDetailView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) var dismiss
    
    @State private var selectedCategory: Category?
    @State private var selectedExercise: Exercise?
    @State private var weight = ""
    @State private var note = ""
    @State private var showSuccess = false
    @State private var timeframe: AppViewModel.Timeframe = .twoWeeks
    @State private var animateSuccess = false
    
    private let brandColor = Color(hex: "00ddc4")
    
    var filteredExercises: [Exercise] {
        guard let category = selectedCategory else { return [] }
        return appViewModel.exercises.filter { $0.categoryId == category.id }
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                // Background
                Color(UIColor.systemBackground)
                    .ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 20) {
                        // Category Selection
                        categorySelectionSection
                        
                        // Exercise Selection (shown after category selected)
                        if selectedCategory != nil {
                            exerciseSelectionSection
                        }
                        
                        // Progress Chart & Log Form (shown after exercise selected)
                        if let exercise = selectedExercise {
                            progressSection(exercise: exercise)
                            logFormSection
                            submitButton
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                    .padding(.bottom, 100)
                }
                
                // Success overlay
                if showSuccess {
                    successOverlay
                }
            }
            .navigationTitle("Log Workout")
            .navigationBarTitleDisplayMode(.large)
        }
    }
    
    // MARK: - Category Selection
    private var categorySelectionSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Select Category")
                .font(.headline)
                .foregroundColor(.primary)
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(appViewModel.categories) { category in
                        CategoryChip(
                            category: category,
                            isSelected: selectedCategory?.id == category.id,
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
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(UIColor.secondarySystemBackground))
        )
    }
    
    // MARK: - Exercise Selection
    private var exerciseSelectionSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Select Exercise")
                    .font(.headline)
                    .foregroundColor(.primary)
                
                Spacer()
                
                if selectedCategory != nil {
                    Text("\(filteredExercises.count) exercises")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            
            LazyVGrid(columns: [
                GridItem(.flexible()),
                GridItem(.flexible())
            ], spacing: 12) {
                ForEach(filteredExercises) { exercise in
                    ExerciseChip(
                        exercise: exercise,
                        category: selectedCategory,
                        isSelected: selectedExercise?.id == exercise.id,
                        action: {
                            withAnimation(.spring(response: 0.3)) {
                                selectedExercise = exercise
                            }
                        }
                    )
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(UIColor.secondarySystemBackground))
        )
        .transition(.move(edge: .top).combined(with: .opacity))
    }
    
    // MARK: - Progress Section
    private func progressSection(exercise: Exercise) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(exercise.name)
                        .font(.title3.bold())
                        .foregroundColor(.primary)
                    
                    if let category = selectedCategory {
                        Text(category.name)
                            .font(.subheadline)
                            .foregroundColor(Color.categoryColor(for: category.name))
                    }
                }
                
                Spacer()
                
                // PR Badge if exists
                if let pr = getPRForExercise(exerciseId: exercise.id) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("PR")
                            .font(.caption.bold())
                            .foregroundColor(.orange)
                        Text("\(pr, specifier: "%.0f") lbs")
                            .font(.subheadline.bold())
                            .foregroundColor(.primary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color.orange.opacity(0.15))
                    )
                }
            }
            
            // Timeframe Picker
            Picker("Timeframe", selection: $timeframe) {
                ForEach(AppViewModel.Timeframe.allCases, id: \.self) { tf in
                    Text(tf.rawValue).tag(tf)
                }
            }
            .pickerStyle(.segmented)
            
            // Progress Chart
            let data = appViewModel.getExerciseProgressChartData(exerciseId: exercise.id, timeframe: timeframe)
            ProgressChart(
                data: data,
                title: "Progress",
                yAxisLabel: "Weight (lbs)",
                isPercentage: false,
                accentColor: selectedCategory.map { Color.categoryColor(for: $0.name) } ?? brandColor
            )
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(UIColor.secondarySystemBackground))
        )
        .transition(.move(edge: .top).combined(with: .opacity))
    }
    
    // MARK: - Log Form Section
    private var logFormSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Log Details")
                .font(.headline)
                .foregroundColor(.primary)
            
            // Weight Input
            HStack(spacing: 12) {
                ZStack(alignment: .leading) {
                    if weight.isEmpty {
                        Text("Enter weight")
                            .foregroundColor(.gray.opacity(0.5))
                            .padding(.leading, 16)
                    }
                    
                    TextField("", text: $weight)
                        .keyboardType(.decimalPad)
                        .font(.title2.bold())
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                }
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color(UIColor.tertiarySystemBackground))
                )
                
                Text("lbs")
                    .font(.headline)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color(UIColor.tertiarySystemBackground))
                    )
            }
            
            // Note Input
            ZStack(alignment: .topLeading) {
                if note.isEmpty {
                    Text("Add a note (optional)")
                        .foregroundColor(.gray.opacity(0.5))
                        .padding(.horizontal, 16)
                        .padding(.top, 14)
                }
                
                TextEditor(text: $note)
                    .font(.body)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(minHeight: 80)
                    .scrollContentBackground(.hidden)
            }
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(UIColor.tertiarySystemBackground))
            )
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(UIColor.secondarySystemBackground))
        )
        .transition(.move(edge: .top).combined(with: .opacity))
    }
    
    // MARK: - Submit Button
    private var submitButton: some View {
        Button(action: submitLog) {
            HStack(spacing: 12) {
                if appViewModel.isLoading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .black))
                } else {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                    Text("Log Workout")
                        .font(.headline)
                }
            }
            .foregroundColor(.black)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(brandColor)
                    .shadow(color: brandColor.opacity(0.4), radius: 12, x: 0, y: 6)
            )
        }
        .disabled(weight.isEmpty || appViewModel.isLoading)
        .opacity(weight.isEmpty ? 0.6 : 1)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
    
    // MARK: - Success Overlay
    private var successOverlay: some View {
        ZStack {
            Color.black.opacity(0.6)
                .ignoresSafeArea()
            
            VStack(spacing: 24) {
                ZStack {
                    Circle()
                        .fill(brandColor)
                        .frame(width: 100, height: 100)
                        .scaleEffect(animateSuccess ? 1 : 0.5)
                        .opacity(animateSuccess ? 1 : 0)
                    
                    Image(systemName: "checkmark")
                        .font(.system(size: 50, weight: .bold))
                        .foregroundColor(.black)
                        .scaleEffect(animateSuccess ? 1 : 0)
                }
                
                VStack(spacing: 8) {
                    Text("Workout Logged!")
                        .font(.title2.bold())
                        .foregroundColor(.white)
                    
                    if let exercise = selectedExercise {
                        Text("\(exercise.name) • \(weight) lbs")
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.8))
                    }
                }
                .opacity(animateSuccess ? 1 : 0)
                .offset(y: animateSuccess ? 0 : 20)
                
                Button("Done") {
                    withAnimation {
                        showSuccess = false
                        animateSuccess = false
                    }
                }
                .font(.headline)
                .foregroundColor(.black)
                .padding(.horizontal, 40)
                .padding(.vertical, 14)
                .background(brandColor)
                .cornerRadius(12)
                .opacity(animateSuccess ? 1 : 0)
            }
            .padding(40)
        }
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                animateSuccess = true
            }
        }
    }
    
    // MARK: - Helper Functions
    
    /// Get the personal record weight for a specific exercise
    private func getPRForExercise(exerciseId: UUID) -> Double? {
        let exerciseLogs = appViewModel.exerciseLogs.filter { $0.exerciseId == exerciseId }
        guard !exerciseLogs.isEmpty else { return nil }
        return exerciseLogs.map { $0.weight }.max()
    }
    
    // MARK: - Submit Logic
    func submitLog() {
        guard let user = authViewModel.user,
              let exercise = selectedExercise,
              let weightVal = Double(weight) else { return }
        
        Task {
            await appViewModel.addLog(
                userId: user.id,
                exerciseId: exercise.id,
                weight: weightVal,
                note: note.isEmpty ? nil : note,
                weightUnit: "lbs"
            )
            
            // Show success
            withAnimation {
                showSuccess = true
            }
            
            // Reset form after delay
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                weight = ""
                note = ""
            }
        }
    }
}

// MARK: - Category Chip
struct CategoryChip: View {
    let category: Category
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: categoryIcon)
                    .font(.subheadline)
                Text(category.name)
                    .font(.subheadline.weight(.medium))
            }
            .foregroundColor(isSelected ? .white : Color.categoryColor(for: category.name))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isSelected ? Color.categoryColor(for: category.name) : Color.categoryColor(for: category.name).opacity(0.15))
            )
        }
    }
    
    private var categoryIcon: String {
        switch category.name.lowercased() {
        case "arms": return "figure.arms.open"
        case "back": return "figure.walk"
        case "chest": return "heart.fill"
        case "core": return "circle.hexagonpath.fill"
        case "legs": return "figure.run"
        case "shoulders": return "figure.boxing"
        default: return "dumbbell.fill"
        }
    }
}

// MARK: - Exercise Chip
struct ExerciseChip: View {
    let exercise: Exercise
    let category: Category?
    let isSelected: Bool
    let action: () -> Void
    
    var categoryColor: Color {
        guard let category = category else { return .blue }
        return Color.categoryColor(for: category.name)
    }
    
    var body: some View {
        Button(action: action) {
            Text(exercise.name)
                .font(.subheadline.weight(.medium))
                .foregroundColor(isSelected ? .white : .primary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 12)
                .padding(.vertical, 14)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(isSelected ? categoryColor : Color(UIColor.tertiarySystemBackground))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(isSelected ? Color.clear : categoryColor.opacity(0.3), lineWidth: 1)
                )
        }
    }
}
