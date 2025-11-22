import SwiftUI

struct MainTabView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    
    var body: some View {
        TabView {
            DashboardView()
                .tabItem {
                    Label("Dashboard", systemImage: "chart.bar.fill")
                }
            
            HistoryView()
                .tabItem {
                    Label("History", systemImage: "clock.fill")
                }
            
            ExerciseDetailView()
                .tabItem {
                    Label("Log", systemImage: "plus.circle.fill")
                }
            
            TournamentView()
                .tabItem {
                    Label("Tournament", systemImage: "trophy.fill")
                }
            
            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gear")
                }
        }
        .accentColor(Color(hex: "00ddc4"))
        .onAppear {
            Task {
                await appViewModel.fetchData()
            }
        }
    }
}
