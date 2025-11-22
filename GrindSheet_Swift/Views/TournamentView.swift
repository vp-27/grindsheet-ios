import SwiftUI

struct TournamentView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Header
                    Text("Compete")
                        .font(.largeTitle)
                        .bold()
                        .padding(.horizontal)
                    
                    // PR Champion (Highlight)
                    if let topPR = appViewModel.getPersonalRecords().first {
                        VStack(alignment: .leading) {
                            HStack {
                                Image(systemName: "trophy.fill")
                                    .font(.largeTitle)
                                    .foregroundColor(.yellow)
                                Spacer()
                                Text("PR Champion")
                                    .font(.headline)
                                    .foregroundColor(.secondary)
                            }
                            .padding(.bottom, 5)
                            
                            Text(topPR.exerciseName)
                                .font(.title2)
                                .bold()
                            
                            Text("\(String(format: "%.1f", topPR.weight)) lbs")
                                .font(.title)
                                .bold()
                                .foregroundColor(Color(hex: "00ddc4"))
                            
                            Text(topPR.date.formatted(date: .long, time: .omitted))
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .padding()
                        .background(Color(UIColor.secondarySystemBackground))
                        .cornerRadius(12)
                        .padding(.horizontal)
                    }
                    
                    // Leaderboard
                    VStack(alignment: .leading) {
                        Text("Your Records")
                            .font(.headline)
                            .padding(.horizontal)
                        
                        LazyVStack(spacing: 10) {
                            ForEach(appViewModel.getPersonalRecords()) { pr in
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(pr.exerciseName)
                                            .font(.subheadline)
                                            .fontWeight(.medium)
                                        Text(pr.date.formatted(date: .abbreviated, time: .omitted))
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    Text("\(String(format: "%.1f", pr.weight)) lbs")
                                        .font(.headline)
                                        .foregroundColor(Color(hex: "00ddc4"))
                                }
                                .padding()
                                .background(Color(UIColor.secondarySystemBackground))
                                .cornerRadius(10)
                            }
                        }
                        .padding(.horizontal)
                    }
                    
                    // Friends Challenges (Placeholder)
                    VStack(alignment: .leading) {
                        Text("Friends' Challenges")
                            .font(.headline)
                            .padding(.horizontal)
                        
                        Text("Connect with friends to see their PRs!")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .center)
                            .background(Color(UIColor.secondarySystemBackground))
                            .cornerRadius(12)
                            .padding(.horizontal)
                    }
                }
                .padding(.bottom, 20)
            }
            .navigationBarHidden(true)
        }
    }
}
