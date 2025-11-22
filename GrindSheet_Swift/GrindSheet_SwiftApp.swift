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
    
    var body: some Scene {
        WindowGroup {
            if authViewModel.isAuthenticated {
                MainTabView()
                    .environmentObject(authViewModel)
                    .environmentObject(appViewModel)
            } else {
                LoginView()
                    .environmentObject(authViewModel)
            }
        }
    }
}
