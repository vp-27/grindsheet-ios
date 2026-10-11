//
//  GrindSheet_SwiftApp.swift
//  GrindSheet_Swift
//
//  Created by Vandan Patel on 11/21/25.
//

import SwiftUI

@main
struct GrindSheet_SwiftApp: App {
    @StateObject private var authViewModel = AuthViewModel()
    @StateObject private var appViewModel = AppViewModel()
    @StateObject private var healthViewModel = HealthViewModel()
    @AppStorage("preferredColorScheme") private var preferredColorScheme: String = "system"
    
    init() {
        Appearance.configure()
    }
    
    var colorScheme: ColorScheme? {
        switch preferredColorScheme {
        case "light":
            return .light
        case "dark":
            return .dark
        default:
            return nil
        }
    }
    
    var body: some Scene {
        WindowGroup {
            Group {
                if authViewModel.isRestoringSession {
                    SplashView()
                } else if authViewModel.isAuthenticated {
                    AppRootView()
                } else {
                    LoginView()
                }
            }
            .animation(.easeInOut(duration: 0.2), value: authViewModel.isRestoringSession)
            .animation(.easeInOut(duration: 0.2), value: authViewModel.isAuthenticated)
            .onChange(of: authViewModel.isAuthenticated) { _, isAuthenticated in
                // Don't leak the previous user's data into the next session.
                if !isAuthenticated {
                    appViewModel.reset()
                    healthViewModel.reset()
                }
            }
            .environmentObject(authViewModel)
            .environmentObject(appViewModel)
            .environmentObject(healthViewModel)
            .preferredColorScheme(colorScheme)
            // Honour the user's text size, but stop before the accessibility sizes where the
            // dense custom layouts (calendar cells, ring stats, chips) would break.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
    }
}
