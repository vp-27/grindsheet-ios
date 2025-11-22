import SwiftUI

struct TournamentView: View {
    var body: some View {
        NavigationView {
            VStack {
                Image(systemName: "trophy.fill")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 100, height: 100)
                    .foregroundColor(Color(hex: "00ddc4"))
                    .padding()
                
                Text("Tournaments")
                    .font(.title)
                    .bold()
                
                Text("Compete with others and track your progress!")
                    .multilineTextAlignment(.center)
                    .padding()
                    .foregroundColor(.gray)
                
                Spacer()
                
                Text("Coming Soon")
                    .font(.headline)
                    .padding()
                    .background(Color.gray.opacity(0.2))
                    .cornerRadius(10)
                
                Spacer()
            }
            .navigationTitle("Tournament")
        }
    }
}
