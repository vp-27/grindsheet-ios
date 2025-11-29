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
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Background gradient
                LinearGradient(
                    colors: [
                        Color(hex: "0a0a0a"),
                        Color(hex: "111111"),
                        Color(hex: "0a0a0a")
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
                
                // Decorative circles
                Circle()
                    .fill(Color.brandTeal.opacity(0.15))
                    .blur(radius: 80)
                    .frame(width: 300, height: 300)
                    .offset(x: -100, y: -200)
                
                Circle()
                    .fill(Color.brandTeal.opacity(0.1))
                    .blur(radius: 60)
                    .frame(width: 200, height: 200)
                    .offset(x: 150, y: 300)
                
                ScrollView {
                    VStack(spacing: 32) {
                        Spacer()
                            .frame(height: geometry.safeAreaInsets.top + 40)
                        
                        // Logo Section
                        VStack(spacing: 16) {
                            // App Icon
                            ZStack {
                                RoundedRectangle(cornerRadius: 24, style: .continuous)
                                    .fill(
                                        LinearGradient(
                                            colors: [Color.brandTeal, Color.brandTeal.opacity(0.7)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .frame(width: 80, height: 80)
                                    .shadow(color: Color.brandTeal.opacity(0.4), radius: 20)
                                
                                Image(systemName: "figure.strengthtraining.traditional")
                                    .font(.system(size: 36, weight: .medium))
                                    .foregroundColor(.black)
                            }
                            
                            VStack(spacing: 8) {
                                Text("GrindSheet")
                                    .font(.system(size: 36, weight: .bold, design: .rounded))
                                    .foregroundColor(.white)
                                
                                Text("Track your gains")
                                    .font(.system(size: 16))
                                    .foregroundColor(.gray)
                            }
                        }
                        .padding(.bottom, 20)
                        
                        // Form Section
                        VStack(spacing: 16) {
                            if isSignUp {
                                // Name Field
                                AuthTextField(
                                    icon: "person.fill",
                                    placeholder: "Full Name",
                                    text: $name,
                                    isSecure: false
                                )
                                .focused($focusedField, equals: .name)
                                .submitLabel(.next)
                                .onSubmit { focusedField = .username }
                                .transition(.opacity.combined(with: .move(edge: .top)))
                                
                                // Username Field
                                AuthTextField(
                                    icon: "at",
                                    placeholder: "Username",
                                    text: $username,
                                    isSecure: false
                                )
                                .focused($focusedField, equals: .username)
                                .textInputAutocapitalization(.never)
                                .submitLabel(.next)
                                .onSubmit { focusedField = .email }
                                .transition(.opacity.combined(with: .move(edge: .top)))
                            }
                            
                            // Email Field
                            AuthTextField(
                                icon: "envelope.fill",
                                placeholder: "Email",
                                text: $email,
                                isSecure: false
                            )
                            .focused($focusedField, equals: .email)
                            .textInputAutocapitalization(.never)
                            .keyboardType(.emailAddress)
                            .submitLabel(.next)
                            .onSubmit { focusedField = .password }
                            
                            // Password Field
                            AuthTextField(
                                icon: "lock.fill",
                                placeholder: "Password",
                                text: $password,
                                isSecure: true
                            )
                            .focused($focusedField, equals: .password)
                            .submitLabel(.done)
                            .onSubmit { submitForm() }
                        }
                        .padding(.horizontal, 24)
                        
                        // Error Message
                        if let errorMessage = authViewModel.errorMessage {
                            HStack(spacing: 8) {
                                Image(systemName: "exclamationmark.circle.fill")
                                    .font(.system(size: 14))
                                Text(errorMessage)
                                    .font(.system(size: 14))
                            }
                            .foregroundColor(.red)
                            .padding(.horizontal, 24)
                        }
                        
                        // Submit Button
                        Button(action: submitForm) {
                            HStack(spacing: 10) {
                                if authViewModel.isLoading {
                                    ProgressView()
                                        .progressViewStyle(CircularProgressViewStyle(tint: .black))
                                } else {
                                    Text(isSignUp ? "Create Account" : "Sign In")
                                        .font(.system(size: 17, weight: .bold))
                                    
                                    Image(systemName: "arrow.right")
                                        .font(.system(size: 16, weight: .bold))
                                }
                            }
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 18)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(
                                        LinearGradient(
                                            colors: [Color.brandTeal, Color.brandTeal.opacity(0.85)],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .shadow(color: Color.brandTeal.opacity(0.4), radius: 12, y: 6)
                            )
                        }
                        .disabled(authViewModel.isLoading || !isFormValid)
                        .opacity(isFormValid ? 1 : 0.6)
                        .padding(.horizontal, 24)
                        
                        // Toggle Sign Up / Sign In
                        Button(action: {
                            withAnimation(.spring(response: 0.4)) {
                                isSignUp.toggle()
                                authViewModel.errorMessage = nil
                            }
                        }) {
                            HStack(spacing: 4) {
                                Text(isSignUp ? "Already have an account?" : "Don't have an account?")
                                    .foregroundColor(.gray)
                                Text(isSignUp ? "Sign In" : "Sign Up")
                                    .foregroundColor(.brandTeal)
                                    .fontWeight(.semibold)
                            }
                            .font(.system(size: 15))
                        }
                        .padding(.top, 8)
                        
                        Spacer()
                            .frame(height: 50)
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
    
    var isFormValid: Bool {
        if isSignUp {
            return !email.isEmpty && !password.isEmpty && !name.isEmpty && !username.isEmpty
        }
        return !email.isEmpty && !password.isEmpty
    }
    
    func submitForm() {
        focusedField = nil
        
        Task {
            if isSignUp {
                await authViewModel.signUp(email: email, password: password, name: name, username: username)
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
    let isSecure: Bool
    
    @State private var isSecureTextHidden = true
    
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundColor(.gray)
                .frame(width: 24)
            
            if isSecure {
                Group {
                    if isSecureTextHidden {
                        SecureField(placeholder, text: $text)
                    } else {
                        TextField(placeholder, text: $text)
                    }
                }
                .font(.system(size: 16))
                .foregroundColor(.white)
                
                Button(action: { isSecureTextHidden.toggle() }) {
                    Image(systemName: isSecureTextHidden ? "eye.slash.fill" : "eye.fill")
                        .font(.system(size: 16))
                        .foregroundColor(.gray)
                }
            } else {
                TextField(placeholder, text: $text)
                    .font(.system(size: 16))
                    .foregroundColor(.white)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )
        )
    }
}


