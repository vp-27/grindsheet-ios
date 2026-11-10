import SwiftUI
import Supabase

// MARK: - Error Alert
extension View {
    /// Presents a standard error alert whenever `message` is non-nil, and clears it on dismiss.
    func errorAlert(_ title: String = "Something went wrong", message: Binding<String?>) -> some View {
        alert(
            title,
            isPresented: Binding(
                get: { message.wrappedValue != nil },
                set: { if !$0 { message.wrappedValue = nil } }
            )
        ) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}

// MARK: - Weight input parsing
extension String {
    /// Parses user-typed weight, accepting both "52.5" and "52,5" (comma-decimal locales).
    var parsedWeight: Double? {
        let normalized = trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value >= 0, value.isFinite else { return nil }
        return value
    }
}

// MARK: - Sets & Reps
/// Parsing for the optional sets/reps fields. Limits match the database check constraints.
enum SetsReps {
    static func sets(from text: String) -> Int? { value(text, in: 1...99) }
    static func reps(from text: String) -> Int? { value(text, in: 1...999) }

    private static func value(_ text: String, in range: ClosedRange<Int>) -> Int? {
        guard let number = Int(text.trimmingCharacters(in: .whitespaces)), range.contains(number) else { return nil }
        return number
    }

    static func text(_ value: Int?) -> String { value.map(String.init) ?? "" }
}

/// Optional "Sets" and "Reps" rows for a log form. Placeholders can hint the last values used.
struct SetsRepsSection: View {
    @Binding var sets: String
    @Binding var reps: String
    var setsPlaceholder = "–"
    var repsPlaceholder = "–"

    var body: some View {
        Section {
            field("Sets", text: $sets, placeholder: setsPlaceholder, maxDigits: 2)
            field("Reps", text: $reps, placeholder: repsPlaceholder, maxDigits: 3)
        } header: {
            Text("Sets & Reps")
        } footer: {
            Text("Optional. Used to estimate your training load; without them it assumes 3 × 10.")
        }
    }

    private func field(_ title: String, text: Binding<String>, placeholder: String, maxDigits: Int) -> some View {
        HStack {
            Text(title)
                .foregroundColor(.secondary)
            Spacer()
            TextField(placeholder, text: text)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .font(.system(.body, design: .rounded, weight: .semibold))
                .frame(width: 70)
                .onChange(of: text.wrappedValue) { _, newValue in
                    let digits = String(newValue.filter(\.isNumber).prefix(maxDigits))
                    if digits != newValue { text.wrappedValue = digits }
                }
        }
    }
}

// MARK: - Log Entry Row
/// One logged set: title + time, big weight, optional note chip.
/// Shared by History (title = exercise name) and Exercise Detail (title = date).
struct LogEntryRow: View {
    @EnvironmentObject var appViewModel: AppViewModel
    let log: ExerciseLog
    let title: String
    let accent: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(accent)
                
                Spacer()
                
                Text(log.timestamp.formattedTime())
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
            
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(appViewModel.weightUnit.format(log.weight))
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .foregroundColor(.primary)
                Text(appViewModel.weightUnit.symbol)
                    .font(.footnote.weight(.medium))
                    .foregroundColor(.secondary)

                if let setsReps = log.setsRepsText {
                    Text(setsReps)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .foregroundColor(.secondary)
                        .padding(.leading, 8)
                }
            }
            
            if let note = log.note, !note.isEmpty {
                Text(note)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
                            .fill(Color(UIColor.tertiarySystemFill))
                    )
            }
        }
    }
}

// MARK: - Edit Log Sheet
struct EditLogSheet: View {
    let log: ExerciseLog
    let exerciseName: String
    let categoryColor: Color
    /// Readable-as-text variant of `categoryColor`, for the exercise name.
    let categoryTextColor: Color
    let unit: WeightUnit
    /// Receives the weight in pounds (storage unit), the note, sets, reps, and whether sets/reps changed.
    let onSave: (Double, String?, Int?, Int?, Bool) -> Void
    
    @Environment(\.dismiss) private var dismiss
    private let initialWeightText: String
    @State private var weight: String
    @State private var note: String
    @State private var sets: String
    @State private var reps: String
    @FocusState private var focusedField: Field?
    
    enum Field {
        case weight, note
    }
    
    init(log: ExerciseLog, exerciseName: String, categoryColor: Color, categoryTextColor: Color, unit: WeightUnit = .lbs, onSave: @escaping (Double, String?, Int?, Int?, Bool) -> Void) {
        self.log = log
        self.exerciseName = exerciseName
        self.categoryColor = categoryColor
        self.categoryTextColor = categoryTextColor
        self.unit = unit
        self.onSave = onSave
        // Keep decimals (52.5 must not become "52") but drop a trailing ".0"
        let text = unit.editableText(log.weight)
        initialWeightText = text
        _weight = State(initialValue: text)
        _note = State(initialValue: log.note ?? "")
        _sets = State(initialValue: SetsReps.text(log.sets))
        _reps = State(initialValue: SetsReps.text(log.reps))
    }
    
    private var parsedWeight: Double? { weight.parsedWeight }
    
    var body: some View {
        NavigationStack {
            Form {
                // Exercise header with category color accent
                Section {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(exerciseName)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(categoryTextColor)
                            
                            Text(log.timestamp, format: .dateTime.weekday(.wide).month(.abbreviated).day())
                                .font(.footnote)
                                .foregroundColor(.secondary)
                        }
                        
                        Spacer()
                        
                        Text(log.timestamp.formattedTime())
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(.secondary)
                    }
                }
                
                Section {
                    HStack {
                        Text("Weight")
                            .foregroundColor(.secondary)
                        Spacer()
                        HStack(spacing: 4) {
                            TextField("0", text: $weight)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .font(.system(.body, design: .rounded, weight: .semibold))
                                .focused($focusedField, equals: .weight)
                                .frame(width: 80)
                            Text(unit.symbol)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                SetsRepsSection(sets: $sets, reps: $reps)

                Section("Note") {
                    TextField("How did it feel?", text: $note, axis: .vertical)
                        .lineLimit(3...6)
                        .focused($focusedField, equals: .note)
                }
            }
            .scrollContentBackground(.hidden)
            .categoryBackground(categoryColor)
            .navigationTitle("Edit Log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let typed = parsedWeight else { return }
                        // Untouched weight keeps the exact stored value (kg round-trips are lossy)
                        let weightInLbs = weight == initialWeightText ? log.weight : unit.toLbs(typed)
                        Haptics.primary()
                        let newSets = SetsReps.sets(from: sets)
                        let newReps = SetsReps.reps(from: reps)
                        onSave(weightInLbs, note.isEmpty ? nil : note, newSets, newReps,
                               newSets != log.sets || newReps != log.reps)
                        dismiss()
                    }
                    .disabled(parsedWeight == nil)
                }
            }
        }
    }
}

// MARK: - Edit / Delete wiring
/// Attaches the edit sheet, delete confirmation and failure alert for logs.
/// Both History and Exercise Detail use this so the behaviour can't drift apart.
private struct LogActionsModifier: ViewModifier {
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    
    @Binding var editingLog: ExerciseLog?
    @Binding var logToDelete: ExerciseLog?
    @State private var errorMessage: String?
    
    func body(content: Content) -> some View {
        content
            .sheet(item: $editingLog) { log in
                EditLogSheet(
                    log: log,
                    exerciseName: appViewModel.getExerciseName(id: log.exerciseId),
                    categoryColor: appViewModel.categoryColor(forExerciseId: log.exerciseId),
                    categoryTextColor: appViewModel.categoryTextColor(forExerciseId: log.exerciseId),
                    unit: appViewModel.weightUnit,
                    onSave: { weight, note, sets, reps, setsRepsChanged in
                        guard let userId = authViewModel.user?.id else { return }
                        Task {
                            let ok = await appViewModel.updateLog(
                                id: log.id, userId: userId, weight: weight, note: note,
                                sets: sets, reps: reps, updatesSetsReps: setsRepsChanged
                            )
                            if !ok { errorMessage = appViewModel.errorMessage ?? "Your changes couldn't be saved." }
                        }
                    }
                )
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
            }
            .alert(
                "Delete Log",
                isPresented: Binding(
                    get: { logToDelete != nil },
                    set: { if !$0 { logToDelete = nil } }
                ),
                presenting: logToDelete
            ) { log in
                Button("Cancel", role: .cancel) { }
                Button("Delete", role: .destructive) {
                    guard let userId = authViewModel.user?.id else { return }
                    Task {
                        let ok = await appViewModel.deleteLog(id: log.id, userId: userId)
                        if ok {
                            Haptics.success()
                        } else {
                            Haptics.error()
                            errorMessage = appViewModel.errorMessage ?? "The log couldn't be deleted."
                        }
                    }
                }
            } message: { _ in
                Text("Are you sure you want to delete this log? This action cannot be undone.")
            }
            .errorAlert(message: $errorMessage)
    }
}

extension View {
    func logActions(editing: Binding<ExerciseLog?>, deleting: Binding<ExerciseLog?>) -> some View {
        modifier(LogActionsModifier(editingLog: editing, logToDelete: deleting))
    }
}
