import Foundation
import Combine
import Supabase

@MainActor
class AuthViewModel: ObservableObject {
    @Published var session: Session?
    @Published var user: Supabase.User?
    @Published var isAuthenticated = false
    @Published var isLoading = false
    @Published var errorMessage: String?
    
    private let authService = AuthService.shared
    
    init() {
        setupSubscriptions()
    }
    
    private func setupSubscriptions() {
        authService.$session
            .receive(on: RunLoop.main)
            .assign(to: &$session)
        
        authService.$user
            .receive(on: RunLoop.main)
            .assign(to: &$user)
            
        // Update isAuthenticated based on session
        authService.$session
            .map { $0 != nil }
            .receive(on: RunLoop.main)
            .assign(to: &$isAuthenticated)
    }
    
    func signIn(email: String, password: String) async {
        isLoading = true
        errorMessage = nil
        do {
            try await authService.signIn(email: email, password: password)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
    
    func signUp(email: String, password: String, name: String, username: String) async {
        isLoading = true
        errorMessage = nil
        do {
            let data: [String: AnyJSON] = [
                "name": .string(name),
                "username": .string(username)
            ]
            try await authService.signUp(email: email, password: password, data: data)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
    
    func signOut() async {
        isLoading = true
        do {
            try await authService.signOut()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}
