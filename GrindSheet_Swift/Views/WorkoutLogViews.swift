import SwiftUI
import Auth

struct AddLogSheet: View {
    @Binding var isPresented: Bool
    let preselectedExercise: Exercise?

    @EnvironmentObject private var appViewModel: AppViewModel
    @State private var path: [Destination] = []
    /// One box for everything: words search, numbers log ("bench 185x5"), a paste imports.
    @State private var input = ""
    @State private var categoryFilterID: UUID?
    @State private var isSaving = false
    @FocusState private var isInputFocused: Bool
    /// The first-run tip about typing or pasting a workout; once dismissed it stays gone.
    @AppStorage("hasDismissedWorkoutTip") private var hasDismissedTip = false

    private enum Destination: Hashable {
        case log(Exercise, prefill: LogPrefill?)
        case create(name: String, categoryID: UUID?, prefill: LogPrefill?)
        case reviewImport(String)
    }

    init(isPresented: Binding<Bool>, preselectedExercise: Exercise? = nil) {
        _isPresented = isPresented
        self.preselectedExercise = preselectedExercise
    }

    private var classified: SmartLogInput { SmartLogInput.classify(input) }

    /// The text to search the exercise list with (empty while the box holds a workout).
    private var query: String {
        if case .search(let text) = classified { return text }
        return ""
    }

    var body: some View {
        NavigationStack(path: $path) {
            if let preselectedExercise {
                WorkoutLogForm(exercise: preselectedExercise, isSheetPresented: $isPresented, isSaving: $isSaving, isQuickLog: true)
            } else {
                exercisePicker
                    .navigationDestination(for: Destination.self) { destination in
                        switch destination {
                        case .log(let exercise, let prefill):
                            WorkoutLogForm(exercise: exercise, isSheetPresented: $isPresented, isSaving: $isSaving, prefill: prefill)
                        case .create(let name, let categoryID, let prefill):
                            CreateExerciseForm(name: name, categoryID: categoryID, isSaving: $isSaving) { exercise in
                                path = [.log(exercise, prefill: prefill)]
                            }
                        case .reviewImport(let text):
                            let entries = ImportEntry.make(
                                from: WorkoutTextParser.parse(text),
                                exercises: appViewModel.exercises,
                                defaultUnit: appViewModel.weightUnit
                            )
                            ImportReviewView(entries: entries, isSheetPresented: $isPresented)
                        }
                    }
            }
        }
        .tint(.brandColor)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(isSaving)
    }

    private var exercisePicker: some View {
        VStack(spacing: 0) {
            exercisePickerControls

            Form {
                switch classified {
                case .empty:
                    if !hasDismissedTip { workoutTip }
                    recommendedExercises
                case .search:
                    searchResults
                case .workout(let text):
                    workoutSection(for: text)
                }
            }
            .contentMargins(.top, Spacing.sm, for: .scrollContent)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Log Workout")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { isPresented = false }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    startCreatingExercise()
                } label: {
                    Label("Create Exercise", systemImage: "plus").labelStyle(.iconOnly)
                }
                .accessibilityLabel("Create Exercise")
            }
        }
    }

    private var exercisePickerControls: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            smartField

            if !appViewModel.categories.isEmpty {
                ScrollableSegmentPicker<UUID>(
                    items: appViewModel.workoutCategoryItems,
                    selection: $categoryFilterID,
                    showAllOption: true,
                    showBackground: false
                )
                .accessibilityLabel("Category filter")
                .accessibilityHint("Select a category to filter exercises")
            }
        }
        .padding(.horizontal, Spacing.xl)
        .padding(.vertical, Spacing.sm)
    }

    @ViewBuilder
    private var recommendedExercises: some View {
        let exercises = appViewModel.exercises.filter { categoryFilterID == nil || $0.categoryId == categoryFilterID }
        let recommendations = appViewModel.workoutExerciseHistory.recommendations(from: exercises.map(\.id))
            .compactMap { appViewModel.exerciseById[$0] }

        if !recommendations.isEmpty {
            Section {
                ForEach(recommendations) { exerciseRow(for: $0) }
            }
        } else if appViewModel.isLoading {
            Section { ProgressView("Loading exercises…") }
        } else if categoryFilterID != nil {
            Section { Text("No exercises in this category").foregroundStyle(.secondary) }
        }
    }

    @ViewBuilder
    private var searchResults: some View {
        let matches = appViewModel.exercises.filter { $0.name.localizedStandardContains(query) }
        let visible = matches.filter { categoryFilterID == nil || $0.categoryId == categoryFilterID }

        if !visible.isEmpty {
            Section {
                ForEach(visible) { exerciseRow(for: $0) }
            }
        } else {
            Section {
                if appViewModel.isLoading {
                    ProgressView("Loading exercises…")
                } else if matches.isEmpty {
                    Button {
                        startCreatingExercise(name: query)
                    } label: {
                        VStack(alignment: .leading, spacing: Spacing.xs) {
                            Label("Create Exercise", systemImage: "plus.circle")
                            Text("No matches for “\(query)”")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, Spacing.xs)
                    }
                } else {
                    Button("Search All Categories") { categoryFilterID = nil }
                }
            }
        }
    }

    private func exerciseRow(for exercise: Exercise) -> some View {
        let color = appViewModel.categoryTextColor(forCategoryId: exercise.categoryId)
        let category = appViewModel.getCategoryName(id: exercise.categoryId)
        let subtitle = [category, exercise.description].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        return NavigationLink(value: Destination.log(exercise, prefill: nil)) {
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(color)
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.vertical, Spacing.xs)
        }
    }

    private func startCreatingExercise(name: String = "", prefill: LogPrefill? = nil) {
        Haptics.tap()
        path.append(.create(name: name, categoryID: categoryFilterID, prefill: prefill))
    }

    // MARK: - Smart box

    /// Tells new users the box also takes a typed or pasted workout. A one-tap Paste button
    /// skips the system "Allow Paste" prompt.
    private var workoutTip: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Label("Log a whole workout at once", systemImage: "bolt.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.brandColor)
                    Spacer()
                    Button {
                        withAnimation { hasDismissedTip = true }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dismiss tip")
                }

                Text("Type or paste it in the box above: “bench 185x5”, “leg press for fifty for five”, or a whole list from your notes. We'll match the exercises for you.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                PasteButton(payloadType: String.self) { strings in
                    input = strings.joined(separator: "\n")
                    Haptics.tap()
                }
                .buttonBorderShape(.capsule)
                .controlSize(.small)
            }
            .padding(.vertical, 4)
        }
    }

    private var smartField: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .padding(.top, 2)
                .accessibilityHidden(true)

            TextField("Search, or type “bench 185x5”", text: $input, axis: .vertical)
                .lineLimit(1...5)
                .focused($isInputFocused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.return)
                .accessibilityLabel("Search exercises or enter a workout")
                .onChange(of: input) { _, newValue in
                    // Return on a single line means "go"; a multi-line paste stays as typed
                    if let line = SmartLogInput.submittedText(from: newValue) {
                        input = line
                        submit(line)
                    }
                }

            if !input.isEmpty {
                Button {
                    input = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.cardSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    /// Return (or tapping the action row) does the obvious thing for whatever is in the box.
    private func submit(_ text: String) {
        isInputFocused = false
        switch SmartLogInput.classify(text) {
        case .empty:
            break
        case .search(let name):
            let matches = appViewModel.exercises.filter { $0.name.localizedStandardContains(name) }
            if let top = matches.first {
                path.append(.log(top, prefill: nil))
            } else {
                startCreatingExercise(name: name)
            }
        case .workout(let workout):
            submitWorkout(workout)
        }
    }

    private func submitWorkout(_ text: String) {
        Haptics.primary()
        let lines = WorkoutTextParser.parse(text)

        // One clear line with a confident match goes straight to the form, filled in
        guard lines.count == 1, let entry = makeEntries(from: lines).first else {
            path.append(.reviewImport(text))
            return
        }
        if let exercise = entry.exercise, entry.confidence == .high, !entry.isAmbiguous, entry.weightInLbs != nil {
            path.append(.log(exercise, prefill: prefill(from: entry)))
        } else if entry.exercise == nil, entry.candidates.isEmpty {
            // Nothing in the library resembles it: create it, then carry on logging
            startCreatingExercise(name: displayName(for: entry.line.exerciseText), prefill: prefill(from: entry))
        } else {
            path.append(.reviewImport(text))
        }
    }

    private func makeEntries(from lines: [ParsedWorkoutLine]) -> [ImportEntry] {
        ImportEntry.make(from: lines, exercises: appViewModel.exercises, defaultUnit: appViewModel.weightUnit)
    }

    private func prefill(from entry: ImportEntry) -> LogPrefill {
        LogPrefill(
            weightText: entry.weightInLbs.map { appViewModel.weightUnit.editableText($0) } ?? "",
            sets: entry.setsText,
            reps: entry.repsText,
            note: entry.storedNote ?? ""
        )
    }

    /// "bb bench" -> "Bb Bench": a readable starting name the user can still edit.
    private func displayName(for text: String) -> String {
        text.trimmingCharacters(in: .whitespaces).capitalized
    }

    @ViewBuilder
    private func workoutSection(for text: String) -> some View {
        let lines = WorkoutTextParser.parse(text)
        let entry = lines.count == 1 ? makeEntries(from: lines).first : nil

        Section {
            Button {
                submitWorkout(text)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: lines.count > 1 ? "list.bullet.clipboard" : "bolt.fill")
                        .foregroundStyle(Color.brandColor)
                        .frame(width: 28)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(workoutTitle(lines: lines, entry: entry))
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text(workoutSubtitle(lines: lines, entry: entry))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()
                    Image(systemName: "return")
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 4)
            }
        } footer: {
            Text("Press return to continue. You can still change everything before it's saved.")
        }
    }

    private func workoutTitle(lines: [ParsedWorkoutLine], entry: ImportEntry?) -> String {
        guard let entry else { return "Review \(lines.count) lines" }
        if let exercise = entry.exercise, entry.confidence == .high, !entry.isAmbiguous { return "Log \(exercise.name)" }
        if entry.exercise == nil, entry.candidates.isEmpty { return "Create “\(displayName(for: entry.line.exerciseText))” and log it" }
        return "Check the match for “\(entry.line.exerciseText.trimmingCharacters(in: .whitespaces))”"
    }

    private func workoutSubtitle(lines: [ParsedWorkoutLine], entry: ImportEntry?) -> String {
        guard let entry else { return "Matches each line to an exercise for you to confirm" }
        let sets = [entry.setsText.isEmpty ? nil : "\(entry.setsText) sets", entry.repsText.isEmpty ? nil : "\(entry.repsText) reps"]
            .compactMap { $0 }.joined(separator: " · ")
        let weight = entry.weightText.isEmpty ? nil : "\(entry.weightText) \(entry.unit.symbol)"
        return [weight, sets.isEmpty ? nil : sets].compactMap { $0 }.joined(separator: " · ")
    }
}

/// Values read from a typed line ("bench 185x5") to fill the log form, in the display unit.
private struct LogPrefill: Hashable {
    let weightText: String
    let sets: String
    let reps: String
    let note: String
}

private struct WorkoutLogForm: View {
    let exercise: Exercise
    @Binding var isSheetPresented: Bool
    @Binding var isSaving: Bool
    var isQuickLog = false

    @EnvironmentObject private var appViewModel: AppViewModel
    @EnvironmentObject private var authViewModel: AuthViewModel
    @State private var weight: String
    @State private var sets: String
    @State private var reps: String
    @State private var note: String
    @State private var errorMessage: String?

    init(exercise: Exercise, isSheetPresented: Binding<Bool>, isSaving: Binding<Bool>, isQuickLog: Bool = false, prefill: LogPrefill? = nil) {
        self.exercise = exercise
        _isSheetPresented = isSheetPresented
        _isSaving = isSaving
        self.isQuickLog = isQuickLog
        _weight = State(initialValue: prefill?.weightText ?? "")
        _sets = State(initialValue: prefill?.sets ?? "")
        _reps = State(initialValue: prefill?.reps ?? "")
        _note = State(initialValue: prefill?.note ?? "")
    }

    private var categoryColor: Color {
        appViewModel.categoryColor(forCategoryId: exercise.categoryId)
    }

    var body: some View {
        let lastLog = appViewModel.logsByExercise[exercise.id]?.first
        
        return Form {
            exerciseHeaderSection
            weightInputFormSection
            SetsRepsSection(
                sets: $sets,
                reps: $reps,
                setsPlaceholder: lastLog?.sets.map(String.init) ?? "–",
                repsPlaceholder: lastLog?.reps.map(String.init) ?? "–"
            )
            noteInputSection
            submitButtonSection
        }
        .scrollContentBackground(.hidden)
        .categoryBackground(categoryColor)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Log Exercise")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(isSaving)
        .toolbar {
            if isQuickLog {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { isSheetPresented = false }
                        .disabled(isSaving)
                }
            }
        }
        .errorAlert("Couldn't save", message: $errorMessage)
    }

    private var exerciseHeaderSection: some View {
        let categoryName = appViewModel.getCategoryName(id: exercise.categoryId)
        let lastLog = appViewModel.logsByExercise[exercise.id]?.first

        return Section {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.name)
                        .font(.headline)
                        .foregroundStyle(appViewModel.categoryTextColor(forCategoryId: exercise.categoryId))

                    Text(categoryName)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if let lastLog = lastLog {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Last")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text([appViewModel.weightUnit.display(lastLog.weight), lastLog.setsRepsText]
                            .compactMap { $0 }.joined(separator: " · "))
                            .font(.subheadline.weight(.medium))
                    }
                }
            }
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
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .frame(width: 110)
                    Text(appViewModel.weightUnit.symbol)
                        .foregroundColor(.secondary)
                }
            }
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
                Group {
                    if isSaving {
                        ProgressView()
                    } else {
                        Text("Save Log")
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(appViewModel.categorySolidColor(forCategoryId: exercise.categoryId))
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
            .disabled(weight.parsedWeight == nil || isSaving)
        }
    }

    private func submitLog() {
        guard let user = authViewModel.user,
              let typedWeight = weight.parsedWeight, !isSaving else { return }
        // Typed in the display unit; stored in pounds
        let weightValue = appViewModel.weightUnit.toLbs(typedWeight)

        isSaving = true
        Haptics.primary()

        Task {
            let saved = await appViewModel.addLog(
                userId: user.id,
                exerciseId: exercise.id,
                weight: weightValue,
                note: note.isEmpty ? nil : note,
                weightUnit: "lbs",
                sets: SetsReps.sets(from: sets),
                reps: SetsReps.reps(from: reps)
            )
            isSaving = false

            if saved {
                Haptics.success()
                isSheetPresented = false
            } else {
                // Keep the sheet open (and the typed values) so nothing is lost
                Haptics.error()
                errorMessage = appViewModel.errorMessage ?? "Your workout couldn't be saved."
            }
        }
    }
}

private struct CreateExerciseForm: View {
    @EnvironmentObject private var appViewModel: AppViewModel
    @Binding var isSaving: Bool
    @State private var name: String
    @State private var categoryID: UUID?
    @State private var details = ""
    @State private var errorMessage: String?
    let onCreated: (Exercise) -> Void

    init(name: String, categoryID: UUID?, isSaving: Binding<Bool>, onCreated: @escaping (Exercise) -> Void) {
        _name = State(initialValue: name)
        _categoryID = State(initialValue: categoryID)
        _isSaving = isSaving
        self.onCreated = onCreated
    }

    private var categoryColor: Color {
        categoryID.map { appViewModel.categoryColor(forCategoryId: $0) } ?? .brandColor
    }

    var body: some View {
        Form { createExerciseSections }
            .scrollContentBackground(.hidden)
            .categoryBackground(categoryID == nil ? nil : categoryColor)
            .navigationTitle("New Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(isSaving)
            .errorAlert("Couldn't save", message: $errorMessage)
    }

    // MARK: - Create Exercise Sections
    @ViewBuilder
    private var createExerciseSections: some View {
        // Category Selection for new exercise
        Section {
            ScrollableSegmentPicker<UUID>(
                items: appViewModel.workoutCategoryItems,
                selection: $categoryID,
                showBackground: false
            )
            .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
        } header: {
            Text("Category")
        }

        // Exercise Name
        Section {
            TextField("e.g., Incline Bench Press", text: $name)
        } header: {
            Text("Exercise Name")
        }

        // Exercise Description (Optional)
        Section {
            TextField("Brief description or notes", text: $details, axis: .vertical)
                .lineLimit(2...4)
        } header: {
            Text("Description")
        } footer: {
            Text("Optional - Add any notes about this exercise")
        }

        // Create Button
        Section {
            Button(action: createExercise) {
                Group {
                    if isSaving {
                        ProgressView()
                    } else {
                        Text("Create Exercise")
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(appViewModel.categorySolidColor(forCategoryId: categoryID))
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
            .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || categoryID == nil || isSaving)
        }
    }

    private func createExercise() {
        let name = self.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let categoryID, !name.isEmpty, !isSaving else { return }

        isSaving = true
        Haptics.primary()

        Task {
            let exercise = await appViewModel.addExercise(
                name: name,
                categoryId: categoryID,
                description: details.isEmpty ? nil : details
            )
            isSaving = false

            guard let exercise else {
                Haptics.error()
                errorMessage = appViewModel.errorMessage ?? "The exercise couldn't be created."
                return
            }

            Haptics.success()
            onCreated(exercise)
        }
    }
}

private extension AppViewModel {
    var workoutCategoryItems: [ScrollableSegmentPicker<UUID>.SegmentItem] {
        categories.map { category in
            .init(
                id: category.id,
                title: category.name,
                color: categoryColor(forCategoryId: category.id),
                textColor: categoryTextColor(forCategoryId: category.id)
            )
        }
    }
}
