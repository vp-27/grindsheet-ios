import SwiftUI
import Supabase

struct DashboardView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var appViewModel: AppViewModel
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let user = authViewModel.user {
                        Text("Welcome back, \(user.userMetadata["name"] as? String ?? "Lifter")")
                            .font(.title)
                            .bold()
                            .padding(.top)
                    }
                    
                    // Stats Cards
                    HStack(spacing: 15) {
                        StatCard(title: "Workouts", value: "\(appViewModel.exerciseLogs.count)", icon: "dumbbell.fill")
                        StatCard(title: "Exercises", value: "\(appViewModel.exercises.count)", icon: "figure.strengthtraining.traditional")
                    }
                    
                    Text("Recent Activity")
                        .font(.headline)
                        .padding(.top)
                    
                    if appViewModel.exerciseLogs.isEmpty {
                        Text("No recent activity. Start grinding!")
                            .foregroundColor(.gray)
                            .padding()
                    } else {
                        ForEach(appViewModel.exerciseLogs.prefix(5)) { log in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(appViewModel.getExerciseName(id: log.exerciseId))
                                        .font(.headline)
                                    Text(log.timestamp.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                }
                                Spacer()
                                Text("\(String(format: "%.1f", log.weight)) lbs")
                                    .bold()
                                    .foregroundColor(Color(hex: "00ddc4"))
                            }
                            .padding()
                            .background(Color(UIColor.secondarySystemBackground))
                            .cornerRadius(10)
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Dashboard")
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
}

struct StatCard: View {
    let title: String
    let value: String
    let icon: String
    
    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Image(systemName: icon)
                    .foregroundColor(Color(hex: "00ddc4"))
                Spacer()
            }
            .padding(.bottom, 5)
            
            Text(value)
                .font(.largeTitle)
                .bold()
            
            Text(title)
                .font(.caption)
                .foregroundColor(.gray)
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(Color(UIColor.secondarySystemBackground))
        .cornerRadius(10)
    }
}
