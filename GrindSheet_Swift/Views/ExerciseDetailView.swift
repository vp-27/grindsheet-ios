import SwiftUI
import Supabase

struct ExerciseDetailView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    
    @State private var selectedCategory: Category?
    @State private var selectedExercise: Exercise?
    @State private var weight = ""
    @State private var note = ""
    @State private var showSuccess = false
    
    @State private var timeframe: AppViewModel.Timeframe = .twoWeeks
    
    var filteredExercises: [Exercise] {
        guard let category = selectedCategory else { return [] }
        return appViewModel.exercises.filter { $0.categoryId == category.id }
    }
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Select Exercise")) {
                    Picker("Category", selection: $selectedCategory) {
                        Text("Select Category").tag(nil as Category?)
                        ForEach(appViewModel.categories) { category in
                            Text(category.name).tag(category as Category?)
                        }
                    }
                    
                    if selectedCategory != nil {
                        Picker("Exercise", selection: $selectedExercise) {
                            Text("Select Exercise").tag(nil as Exercise?)
                            ForEach(filteredExercises) { exercise in
                                Text(exercise.name).tag(exercise as Exercise?)
                            }
                        }
                    }
                }
                
                if let exercise = selectedExercise {
                    Section(header: Text("Progress")) {
                        VStack(alignment: .leading) {
                            Picker("Timeframe", selection: $timeframe) {
                                ForEach(AppViewModel.Timeframe.allCases, id: \.self) { tf in
                                    Text(tf.rawValue).tag(tf)
                                }
                            }
                            .pickerStyle(.segmented)
                            .padding(.bottom, 5)
                            
                            let data = appViewModel.getExerciseProgressChartData(exerciseId: exercise.id, timeframe: timeframe)
                            ProgressChart(
                                data: data,
                                yAxisLabel: "Weight (lbs)",
                                isPercentage: false
                            )
                            .frame(height: 200)
                        }
                        .padding(.vertical)
                    }
                    
                    Section(header: Text("Log Details")) {
                        HStack {
                            TextField("Weight", text: $weight)
                                .keyboardType(.decimalPad)
                            Text("lbs")
                        }
                        
                        TextField("Note (Optional)", text: $note)
                    }
                    
                    Section {
                        Button(action: {
                            submitLog()
                        }) {
                            if appViewModel.isLoading {
                                ProgressView()
                            } else {
                                Text("Log Workout")
                                    .bold()
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(Color(hex: "00ddc4"))
                                    .cornerRadius(10)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Log Workout")
            .alert(isPresented: $showSuccess) {
                Alert(title: Text("Success"), message: Text("Workout logged successfully!"), dismissButton: .default(Text("OK")))
            }
        }
    }
    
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
            
            // Reset form
            weight = ""
            note = ""
            showSuccess = true
        }
    }
}
