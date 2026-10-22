import SwiftUI

struct CompeteView: View {
    var body: some View {
        NavigationStack {
            Text("Coming Soon")
                .font(.brandTitle(size: 28))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .themeBackground(.brandColor)
                .toolbar(.hidden, for: .navigationBar)
        }
    }
}
