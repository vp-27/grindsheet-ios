import SwiftUI
import Supabase

// MARK: - Review step

struct ImportReviewView: View {
    @EnvironmentObject private var appViewModel: AppViewModel
    @EnvironmentObject private var authViewModel: AuthViewModel
    
    @Binding var isSheetPresented: Bool
    @State private var entries: [ImportEntry]
    @State private var isSaving = false
    @State private var errorMessage: String?
    
    init(entries: [ImportEntry], isSheetPresented: Binding<Bool>) {
        _entries = State(initialValue: entries)
        _isSheetPresented = isSheetPresented
    }
    
    /// Lines with no exercise and no numbers are headings ("Push Day"), not workouts.
    private func isSkippedLine(_ entry: ImportEntry) -> Bool {
        entry.exercise == nil && entry.line.weight == nil && entry.weightText.isEmpty
    }
    
    private var savableCount: Int {
        entries.filter { $0.isIncluded && $0.isSavable }.count
    }
    
    var body: some View {
        List {
            if entries.isEmpty {
                Section {
                    EmptyStateView(
                        icon: "text.magnifyingglass",
                        title: "Nothing Found",
                        message: "Couldn't find any exercises in that text. Put one exercise per line, with its weight."
                    )
                    .listRowBackground(Color.clear)
                }
            } else {
                Section {
                    ForEach($entries) { $entry in
                        if !isSkippedLine(entry) {
                            ImportEntryRow(entry: $entry)
                        }
                    }
                } header: {
                    HStack {
                        Text("\(savableCount) selected")
                        Spacer()
                        Button("Select all valid") {
                            Haptics.selection()
                            for index in entries.indices where entries[index].isSavable {
                                entries[index].isIncluded = true
                            }
                        }
                        .textCase(nil)
                        .font(.footnote)
                    }
                } footer: {
                    Text("Logged with today's date, like a manual log. Tap an exercise name to change the match.")
                }
                
                let skipped = entries.filter(isSkippedLine)
                if !skipped.isEmpty {
                    Section("Skipped — nothing to log") {
                        ForEach(skipped) { entry in
                            Text(entry.line.rawLine)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Review Import")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(isSaving ? "Saving…" : "Log \(savableCount)") { save() }
                    .disabled(savableCount == 0 || isSaving)
            }
        }
        .errorAlert("Couldn't save", message: $errorMessage)
    }
    
    private func save() {
        guard let userId = authViewModel.user?.id else { return }
        
        let items = entries
            .filter { $0.isIncluded && $0.isSavable }
            .compactMap { entry -> (exerciseId: UUID, weightInLbs: Double, note: String?, sets: Int?, reps: Int?)? in
                guard let exercise = entry.exercise, let weight = entry.weightInLbs else { return nil }
                return (exercise.id, weight, entry.storedNote, entry.storedSets, entry.storedReps)
            }
        guard !items.isEmpty else { return }
        
        isSaving = true
        Haptics.primary()
        Task {
            let saved = await appViewModel.addLogs(userId: userId, items: items)
            isSaving = false
            if saved {
                Haptics.success()
                isSheetPresented = false
            } else {
                Haptics.error()
                errorMessage = appViewModel.errorMessage ?? "The workout couldn't be saved."
            }
        }
    }
}

// MARK: - One review row

private struct ImportEntryRow: View {
    @EnvironmentObject private var appViewModel: AppViewModel
    @Binding var entry: ImportEntry
    
    private var accent: Color {
        entry.exercise.map { appViewModel.categoryTextColor(forCategoryId: $0.categoryId) } ?? .secondary
    }
    
    private var status: (text: String, color: Color)? {
        if entry.exercise == nil { return ("No match — choose an exercise", .red) }
        if entry.weightInLbs == nil { return ("Add a weight", .red) }
        if entry.isAmbiguous { return ("Could be more than one — check the match", .orange) }
        if entry.confidence == .medium { return ("Check the match", .orange) }
        return nil
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Button {
                    entry.isIncluded.toggle()
                    Haptics.selection()
                } label: {
                    Image(systemName: entry.isIncluded && entry.isSavable ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(entry.isIncluded && entry.isSavable ? accent : Color.secondary)
                }
                .buttonStyle(.borderless)
                .disabled(!entry.isSavable)
                .accessibilityLabel(entry.isIncluded ? "Selected" : "Not selected")
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("“\(entry.line.rawLine)”")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    
                    exerciseMenu
                    
                    if let status {
                        Label(status.text, systemImage: "exclamationmark.circle.fill")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(status.color)
                    }
                }
            }
            
            HStack(spacing: 8) {
                numberField("Weight", text: $entry.weightText, width: 76, decimal: true)
                Text(entry.unit.symbol)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                
                Spacer()
                
                numberField("Sets", text: $entry.setsText, width: 44, decimal: false)
                Text("×").foregroundStyle(.secondary)
                numberField("Reps", text: $entry.repsText, width: 44, decimal: false)
            }
            .padding(.leading, 36)
        }
        .padding(.vertical, 4)
        .opacity(entry.isIncluded && entry.isSavable ? 1 : 0.85)
    }
    
    // MARK: Exercise picker
    
    private var exerciseMenu: some View {
        Menu {
            if !entry.candidates.isEmpty {
                Section("Suggestions") {
                    ForEach(entry.candidates) { candidate in
                        Button(candidate.exercise.name) { choose(candidate.exercise) }
                    }
                }
            }
            Menu("All exercises") {
                ForEach(appViewModel.categories) { category in
                    Menu(category.name) {
                        ForEach(appViewModel.exercises.filter { $0.categoryId == category.id }) { exercise in
                            Button(exercise.name) { choose(exercise) }
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(entry.exercise?.name ?? "Choose exercise")
                    .font(.body.weight(.semibold))
                    .foregroundColor(entry.exercise == nil ? .secondary : accent)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Exercise: \(entry.exercise?.name ?? "none chosen")")
        .accessibilityHint("Opens a menu to change the exercise")
    }
    
    private func choose(_ exercise: Exercise) {
        entry.exercise = exercise
        entry.confidence = nil          // chosen by hand, so no matcher doubt remains
        entry.isAmbiguous = false
        if entry.isSavable { entry.isIncluded = true }
        Haptics.selection()
    }
    
    private func numberField(_ title: String, text: Binding<String>, width: CGFloat, decimal: Bool) -> some View {
        TextField(title, text: text)
            .keyboardType(decimal ? .decimalPad : .numberPad)
            .multilineTextAlignment(.center)
            .font(.system(.subheadline, design: .rounded, weight: .semibold))
            .frame(width: width)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
                    .fill(Color(UIColor.tertiarySystemFill))
            )
    }
}
