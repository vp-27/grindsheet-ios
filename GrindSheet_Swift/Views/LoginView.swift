import SwiftUI

struct LoginView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var email = ""
    @State private var password = ""
    @State private var name = ""
    @State private var username = ""
    @State private var isSignUp = false
    @FocusState private var focusedField: Field?
    
    enum Field {
        case name, username, email, password
    }
    
    // MARK: - Validation
    // Mirrors Supabase's defaults (6+ character passwords) so users get feedback before a round trip.
    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespaces) }
    
    private var isEmailValid: Bool {
        let parts = trimmedEmail.split(separator: "@", omittingEmptySubsequences: false)
        return parts.count == 2 && !parts[0].isEmpty && parts[1].contains(".") && !parts[1].hasSuffix(".")
    }
    
    private var isUsernameValid: Bool {
        let value = username.trimmingCharacters(in: .whitespaces).lowercased()
        return value.range(of: "^[a-z0-9_]{3,20}$", options: .regularExpression) != nil
    }
    
    private var isPasswordValid: Bool {
        isSignUp ? password.count >= 6 : !password.isEmpty
    }
    
    private var isFormValid: Bool {
        if isSignUp {
            return isEmailValid && isPasswordValid && isUsernameValid
                && !name.trimmingCharacters(in: .whitespaces).isEmpty
        }
        return isEmailValid && isPasswordValid
    }
    
    // Hints only appear once a field has content, so an empty form isn't covered in red.
    private var emailHint: String? {
        (!email.isEmpty && !isEmailValid) ? "Enter a valid email address" : nil
    }
    
    private var usernameHint: String? {
        (!username.isEmpty && !isUsernameValid) ? "3–20 letters, numbers or underscores" : nil
    }
    
    private var passwordHint: String? {
        (isSignUp && !password.isEmpty && !isPasswordValid) ? "At least 6 characters" : nil
    }
    
    var body: some View {
        ZStack {
            Color.clear
                .themeBackground(.brandColor)
            
            ScrollView {
                VStack(spacing: 28) {
                    header
                        .padding(.top, 48)
                    
                    form
                    
                    feedback
                    
                    submitButton
                    
                    toggleModeButton
                }
                .frame(maxWidth: 480)
                .padding(.horizontal, Spacing.xxl)
                .padding(.bottom, 40)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onChange(of: authViewModel.errorMessage) { _, newValue in
            if newValue != nil { Haptics.error() }
        }
    }
    
    // MARK: - Sections
    private var header: some View {
        VStack(spacing: 16) {
            BrandMark(size: 130)
            
            VStack(spacing: 6) {
                Text("GrindSheet")
                    .font(.brandTitle(size: 36))
                    .foregroundColor(.primary)
                
                Text(isSignUp ? "Create your account" : "Track your gains")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .contentTransition(.opacity)
            }
        }
    }
    
    private var form: some View {
        VStack(spacing: 14) {
            if isSignUp {
                AuthTextField(
                    icon: "person.fill",
                    placeholder: "Full Name",
                    text: $name
                )
                .focused($focusedField, equals: .name)
                .textContentType(.name)
                .textInputAutocapitalization(.words)
                .submitLabel(.next)
                .onSubmit { focusedField = .username }
                .transition(.opacity.combined(with: .move(edge: .top)))
                
                AuthTextField(
                    icon: "at",
                    placeholder: "Username",
                    text: $username,
                    hint: usernameHint
                )
                .focused($focusedField, equals: .username)
                .textContentType(.nickname)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.next)
                .onSubmit { focusedField = .email }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            
            AuthTextField(
                icon: "envelope.fill",
                placeholder: "Email",
                text: $email,
                hint: emailHint
            )
            .focused($focusedField, equals: .email)
            .textContentType(isSignUp ? .emailAddress : .username)
            .keyboardType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.next)
            .onSubmit { focusedField = .password }
            
            AuthTextField(
                icon: "lock.fill",
                placeholder: "Password",
                text: $password,
                isSecure: true,
                hint: passwordHint
            )
            .focused($focusedField, equals: .password)
            .textContentType(isSignUp ? .newPassword : .password)
            .submitLabel(.go)
            .onSubmit { submitForm() }
        }
    }
    
    @ViewBuilder
    private var feedback: some View {
        if let errorMessage = authViewModel.errorMessage {
            Label(errorMessage, systemImage: "exclamationmark.circle.fill")
                .font(.footnote)
                .foregroundColor(.red)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isStaticText)
        } else if let infoMessage = authViewModel.infoMessage {
            Label(infoMessage, systemImage: "envelope.badge.fill")
                .font(.footnote)
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    
    private var submitButton: some View {
        Button(action: submitForm) {
            HStack(spacing: 10) {
                if authViewModel.isLoading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .black))
                } else {
                    Text(isSignUp ? "Create Account" : "Sign In")
                        .font(.headline)
                    
                    Image(systemName: "arrow.right")
                        .font(.headline)
                }
            }
            .foregroundColor(.black)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
                    .fill(LinearGradient.brandGradient)
                    .shadow(color: Color.brandColor.opacity(0.35), radius: 12, y: 6)
            )
        }
        .buttonStyle(ScaleButtonStyle())
        .disabled(authViewModel.isLoading || !isFormValid)
        .opacity(isFormValid ? 1 : 0.5)
    }
    
    private var toggleModeButton: some View {
        Button {
            Haptics.selection()
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                isSignUp.toggle()
                authViewModel.errorMessage = nil
                authViewModel.infoMessage = nil
                password = ""
            }
        } label: {
            HStack(spacing: 4) {
                Text(isSignUp ? "Already have an account?" : "Don't have an account?")
                    .foregroundColor(.secondary)
                Text(isSignUp ? "Sign In" : "Sign Up")
                    .foregroundColor(.brandColor)
                    .fontWeight(.semibold)
            }
            .font(.subheadline)
        }
    }
    
    // MARK: - Actions
    private func submitForm() {
        guard isFormValid, !authViewModel.isLoading else { return }
        focusedField = nil
        Haptics.primary()
        
        Task {
            if isSignUp {
                let needsConfirmation = await authViewModel.signUp(
                    email: email, password: password, name: name, username: username
                )
                // Account exists but must be confirmed by email: send them to sign-in.
                if needsConfirmation {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                        isSignUp = false
                        password = ""
                    }
                }
            } else {
                await authViewModel.signIn(email: email, password: password)
            }
        }
    }
}

// MARK: - Auth Text Field
struct AuthTextField: View {
    let icon: String
    let placeholder: String
    @Binding var text: String
    var isSecure: Bool = false
    var hint: String? = nil
    
    @State private var isSecureTextHidden = true
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.body)
                    .foregroundColor(.secondary)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                
                if isSecure {
                    Group {
                        if isSecureTextHidden {
                            SecureField(placeholder, text: $text)
                        } else {
                            TextField(placeholder, text: $text)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                    }
                    .font(.body)
                    
                    Button {
                        isSecureTextHidden.toggle()
                    } label: {
                        Image(systemName: isSecureTextHidden ? "eye.slash.fill" : "eye.fill")
                            .font(.body)
                            .foregroundColor(.secondary)
                    }
                    .accessibilityLabel(isSecureTextHidden ? "Show password" : "Hide password")
                } else {
                    TextField(placeholder, text: $text)
                        .font(.body)
                }
            }
            .padding(16)
            .appCard(cornerRadius: Radius.md)
            .overlay(
                RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                    .strokeBorder(Color.red.opacity(hint == nil ? 0 : 0.6), lineWidth: 1)
            )
            
            if let hint {
                Text(hint)
                    .font(.caption)
                    .foregroundColor(.red)
                    .padding(.leading, 6)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.15), value: hint)
    }
}

#Preview {
    LoginView()
        .environmentObject(AuthViewModel())
}
