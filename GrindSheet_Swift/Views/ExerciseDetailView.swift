import SwiftUI
import Supabase

// MARK: - ExerciseDetailView (Deprecated - Use ExerciseSpecificView instead)
// This view is kept for backwards compatibility but redirects to ExerciseSpecificView
// The AddLogSheet in MainTabView is now the one-stop shop for logging workouts

struct ExerciseDetailView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            
            Image(systemName: "arrow.left.circle.fill")
                .font(.system(size: 60))
                .foregroundColor(.brandTeal)
            
            Text("Select an Exercise")
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(.primary)
            
            Text("Use the + button to log a workout, or tap an exercise from the dashboard to view its progress.")
                .font(.system(size: 16))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            
            Button(action: { dismiss() }) {
                Text("Go Back")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 32)
                    .padding(.vertical, 14)
                    .background(Color.brandTeal)
                    .clipShape(Capsule())
            }
            .padding(.top, 16)
            
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(UIColor.systemBackground))
        .navigationTitle("Log Workout")
        .navigationBarTitleDisplayMode(.inline)
    }
}
