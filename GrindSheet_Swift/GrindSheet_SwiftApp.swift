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
    @AppStorage("preferredColorScheme") private var preferredColorScheme: String = "system"
    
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
                if authViewModel.isAuthenticated {
                    MainTabView()
                        .environmentObject(authViewModel)
                        .environmentObject(appViewModel)
                } else {
                    LoginView()
                        .environmentObject(authViewModel)
                }
            }
            .preferredColorScheme(colorScheme)
        }
    }
}
