import SwiftUI

enum Tab: String, CaseIterable {
    case dashboard = "chart.bar.fill"
    case history = "clock.fill"
    case compete = "trophy.fill"
    case settings = "gear"
}

struct MainTabView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @State private var selectedTab: Tab = .dashboard
    @State private var showAddLogSheet = false
    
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
            .padding(.bottom, 80) // Space for tab bar
            
            // Custom Tab Bar
            HStack {
                TabButton(tab: .dashboard, selectedTab: $selectedTab)
                Spacer()
                TabButton(tab: .history, selectedTab: $selectedTab)
                
                // Central Add Button
                Spacer()
                Button(action: {
                    showAddLogSheet = true
                }) {
                    ZStack {
                        Circle()
                            .fill(Color(hex: "00ddc4"))
                            .frame(width: 60, height: 60)
                            .shadow(color: Color(hex: "00ddc4").opacity(0.4), radius: 10, x: 0, y: 5)
                        
                        Image(systemName: "plus")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(.black)
                    }
                }
                .offset(y: -20)
                Spacer()
                
                TabButton(tab: .compete, selectedTab: $selectedTab)
                Spacer()
                TabButton(tab: .settings, selectedTab: $selectedTab)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20) // Safe area padding
            .background(Color(UIColor.systemBackground).opacity(0.95))
            .overlay(
                Rectangle()
                    .frame(height: 1)
                    .foregroundColor(Color(UIColor.separator))
                    .padding(.bottom, 80) // Align with top of tab bar
                , alignment: .top
            )
        }
        .ignoresSafeArea(.keyboard)
        .onAppear {
            Task {
                await appViewModel.fetchData()
            }
        }
        .sheet(isPresented: $showAddLogSheet) {
            // Placeholder for Exercise Selection / Log View
            NavigationView {
                Text("Select Exercise to Log")
                    .navigationTitle("Log Workout")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { showAddLogSheet = false }
                        }
                    }
            }
        }
    }
}

struct TabButton: View {
    let tab: Tab
    @Binding var selectedTab: Tab
    
    var body: some View {
        Button(action: {
            selectedTab = tab
        }) {
            VStack(spacing: 4) {
                Image(systemName: tab.rawValue)
                    .font(.system(size: 24))
                    .foregroundColor(selectedTab == tab ? Color(hex: "00ddc4") : .gray)
                
                Text(tab == .compete ? "Compete" : tab.rawValue.capitalized) // Simple mapping, can be improved
                    .font(.caption2)
                    .foregroundColor(selectedTab == tab ? Color(hex: "00ddc4") : .gray)
            }
        }
    }
}
