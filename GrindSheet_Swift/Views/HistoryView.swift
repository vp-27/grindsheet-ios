import SwiftUI
import Supabase

struct HistoryView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    
    var body: some View {
        NavigationView {
            List {
                if appViewModel.exerciseLogs.isEmpty {
                    Text("No logs found.")
                        .foregroundColor(.gray)
                } else {
                    ForEach(appViewModel.exerciseLogs) { log in
                        VStack(alignment: .leading) {
                            HStack {
                                Text(appViewModel.getExerciseName(id: log.exerciseId))
                                    .font(.headline)
                                Spacer()
                                Text("\(String(format: "%.1f", log.weight)) lbs")
                                    .bold()
                                    .foregroundColor(Color(hex: "00ddc4"))
                            }
                            
                            HStack {
                                Text(log.timestamp.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption)
                                    .foregroundColor(.gray)
                                
                                if let note = log.note, !note.isEmpty {
                                    Spacer()
                                    Text(note)
                                        .font(.caption)
                                        .italic()
                                        .foregroundColor(.gray)
                                }
                            }
                        }
                        .padding(.vertical, 5)
                    }
                    .onDelete(perform: deleteLog)
                }
            }
            .navigationTitle("History")
            .refreshable {
                if let userId = authViewModel.user?.id {
                    await appViewModel.fetchLogs(userId: userId)
                }
            }
        }
        .onAppear {
            if let userId = authViewModel.user?.id {
                Task {
                    await appViewModel.fetchLogs(userId: userId)
                }
            }
        }
    }
    
    func deleteLog(at offsets: IndexSet) {
        guard let userId = authViewModel.user?.id else { return }
        
        offsets.forEach { index in
            let log = appViewModel.exerciseLogs[index]
            Task {
                await appViewModel.deleteLog(id: log.id, userId: userId)
            }
        }
    }
}
