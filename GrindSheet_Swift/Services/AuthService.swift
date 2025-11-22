import Foundation
import Combine
import Supabase

class AuthService: ObservableObject {
    static let shared = AuthService()
    private let client = SupabaseService.shared.client
    
    @Published var session: Session?
    @Published var user: Supabase.User?
    
    private init() {
        Task {
            for await event in client.auth.authStateChanges {
                self.session = event.session
                self.user = event.session?.user
            }
        }
    }
    
    func signIn(email: String, password: String) async throws {
        try await client.auth.signIn(email: email, password: password)
    }
    
    func signUp(email: String, password: String, data: [String: AnyJSON]) async throws {
        try await client.auth.signUp(email: email, password: password, data: data)
    }
    
    func signOut() async throws {
        try await client.auth.signOut()
    }
    
    func getCurrentSession() async throws -> Session? {
        return try await client.auth.session
    }
}
