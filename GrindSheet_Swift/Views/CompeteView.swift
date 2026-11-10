import SwiftUI

struct CompeteView: View {
    var body: some View {
        NavigationStack {
            Text("Coming Soon")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .appBackground()
                .toolbar(.hidden, for: .navigationBar)
        }
    }
}
