import Foundation
import Combine
import Supabase

class AuthService: ObservableObject {
    static let shared = AuthService()
    private let client = SupabaseService.shared.client
    
    @Published var session: Session?
    @Published var user: Supabase.User?
    /// False until the SDK has told us whether a stored session exists. Lets the UI show a
    /// splash instead of flashing the login screen for returning users.
    @Published var hasResolvedInitialSession = false
    
    private init() {
        // The SDK always emits `.initialSession` first (with the keychain session, or nil).
        // An expired initial session is refreshed by the SDK, which emits `.tokenRefreshed` next.
        Task {
            for await event in client.auth.authStateChanges {
                self.session = event.session
                self.user = event.session?.user
                self.hasResolvedInitialSession = true
            }
        }
        
        // Safety net so a stalled stream can never trap the user on the splash screen.
        Task {
            try? await Task.sleep(for: .seconds(4))
            self.hasResolvedInitialSession = true
        }
    }
    
    func signIn(email: String, password: String) async throws {
        try await client.auth.signIn(email: email, password: password)
    }
    
    @discardableResult
    func signUp(email: String, password: String, data: [String: AnyJSON]) async throws -> AuthResponse {
        try await client.auth.signUp(email: email, password: password, data: data)
    }
    
    func signOut() async throws {
        try await client.auth.signOut()
    }
    
    func getCurrentSession() async throws -> Session? {
        return try await client.auth.session
    }
}
