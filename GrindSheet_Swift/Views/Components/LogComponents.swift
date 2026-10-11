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
                    .scaledFont(size: 15, weight: .semibold)
                    .foregroundColor(accent)
                
                Spacer()
                
                Text(log.timestamp.formattedTime())
                    .scaledFont(size: 13)
                    .foregroundColor(.secondary)
            }
            
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(appViewModel.weightUnit.format(log.weight))
                    .scaledFont(size: 24, weight: .bold, design: .rounded)
                    .foregroundColor(.primary)
                Text(appViewModel.weightUnit.symbol)
                    .scaledFont(size: 13, weight: .medium)
                    .foregroundColor(.secondary)
            }
            
            if let note = log.note, !note.isEmpty {
                Text(note)
                    .scaledFont(size: 14)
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
    let unit: WeightUnit
    /// Receives the weight in pounds (storage unit) and the note.
    let onSave: (Double, String?) -> Void
    
    @Environment(\.dismiss) private var dismiss
    private let initialWeightText: String
    @State private var weight: String
    @State private var note: String
    @FocusState private var focusedField: Field?
    
    enum Field {
        case weight, note
    }
    
    init(log: ExerciseLog, exerciseName: String, categoryColor: Color, unit: WeightUnit = .lbs, onSave: @escaping (Double, String?) -> Void) {
        self.log = log
        self.exerciseName = exerciseName
        self.categoryColor = categoryColor
        self.unit = unit
        self.onSave = onSave
        // Keep decimals (52.5 must not become "52") but drop a trailing ".0"
        let text = unit.editableText(log.weight)
        initialWeightText = text
        _weight = State(initialValue: text)
        _note = State(initialValue: log.note ?? "")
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
                                .scaledFont(size: 17, weight: .semibold)
                                .foregroundColor(categoryColor)
                            
                            Text(log.timestamp, format: .dateTime.weekday(.wide).month(.abbreviated).day())
                                .scaledFont(size: 13)
                                .foregroundColor(.secondary)
                        }
                        
                        Spacer()
                        
                        Text(log.timestamp.formattedTime())
                            .scaledFont(size: 14, weight: .medium)
                            .foregroundColor(.secondary)
                    }
                    .listRowBackground(categoryColor.opacity(0.1))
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
                                .scaledFont(size: 17, weight: .semibold, design: .rounded)
                                .focused($focusedField, equals: .weight)
                                .frame(width: 80)
                            Text(unit.symbol)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                Section("Note") {
                    TextField("How did it feel?", text: $note, axis: .vertical)
                        .lineLimit(3...6)
                        .focused($focusedField, equals: .note)
                }
            }
            .scrollContentBackground(.hidden)
            .themeBackground(categoryColor)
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
                        onSave(weightInLbs, note.isEmpty ? nil : note)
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
                    unit: appViewModel.weightUnit,
                    onSave: { weight, note in
                        guard let userId = authViewModel.user?.id else { return }
                        Task {
                            let ok = await appViewModel.updateLog(id: log.id, userId: userId, weight: weight, note: note)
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
