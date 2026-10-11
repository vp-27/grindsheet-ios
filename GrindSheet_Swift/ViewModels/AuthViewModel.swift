import Foundation
import Combine
import Supabase

@MainActor
class AuthViewModel: ObservableObject {
    @Published var session: Session?
    @Published var user: Supabase.User?
    @Published var isAuthenticated = false
    @Published var isRestoringSession = true
    @Published var isLoading = false
    @Published var errorMessage: String?
    /// Non-error feedback for the login screen (e.g. "check your email to confirm").
    @Published var infoMessage: String?
    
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
        
        authService.$hasResolvedInitialSession
            .map { !$0 }
            .receive(on: RunLoop.main)
            .assign(to: &$isRestoringSession)
    }
    
    // MARK: - Profile helpers
    
    /// Name stored in the Supabase user metadata at sign-up.
    var displayName: String {
        user?.userMetadata["name"]?.stringValue ?? "User"
    }
    
    /// Up to two initials: first letters of the first and last words of the name.
    var initials: String {
        let words = displayName.split(separator: " ").filter { !$0.isEmpty }
        guard let first = words.first else { return "?" }
        let letters = words.count > 1 ? [first, words[words.count - 1]] : [first]
        return letters.compactMap { $0.first.map(String.init) }.joined().uppercased()
    }
    
    // MARK: - Actions
    
    func signIn(email: String, password: String) async {
        isLoading = true
        errorMessage = nil
        infoMessage = nil
        do {
            try await authService.signIn(email: email.trimmingCharacters(in: .whitespaces), password: password)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
    
    /// Returns true when the account was created but still needs email confirmation.
    @discardableResult
    func signUp(email: String, password: String, name: String, username: String) async -> Bool {
        isLoading = true
        errorMessage = nil
        infoMessage = nil
        defer { isLoading = false }
        do {
            let data: [String: AnyJSON] = [
                "name": .string(name.trimmingCharacters(in: .whitespaces)),
                "username": .string(username.trimmingCharacters(in: .whitespaces).lowercased())
            ]
            let response = try await authService.signUp(
                email: email.trimmingCharacters(in: .whitespaces),
                password: password,
                data: data
            )
            // A `.user` response (no session) means email confirmation is required.
            if case .user = response {
                infoMessage = "Account created. Check your email to confirm it, then sign in."
                return true
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        return false
    }
    
    func signOut() async {
        isLoading = true
        errorMessage = nil
        do {
            try await authService.signOut()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}
