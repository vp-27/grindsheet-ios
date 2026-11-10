import SwiftUI
import Auth

enum Tab: Int {
    case home = 0
    case compete = 1
    case spacer = 2  // Invisible spacer for center button
    case history = 3
    case settings = 4
    
    var icon: String {
        switch self {
        case .home: return "house"
        case .compete: return "trophy"
        case .spacer: return "circle.fill" // Invisible placeholder
        case .history: return "clock.arrow.circlepath"
        case .settings: return "gearshape"
        }
    }
    
    var selectedIcon: String {
        switch self {
        case .home: return "house.fill"
        case .compete: return "trophy.fill"
        case .spacer: return "circle.fill"
        case .history: return "clock.arrow.circlepath"
        case .settings: return "gearshape.fill"
        }
    }
    
    var label: String {
        switch self {
        case .home: return "Home"
        case .compete: return "Compete"
        case .spacer: return ""
        case .history: return "History"
        case .settings: return "Settings"
        }
    }
}

struct AppRootView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    
    @State private var selectedTab: Tab = .home
    @State private var isHistoryCalendarExpanded = false
    @State private var showAddLogSheet = false
    @State private var isKeyboardVisible = false
    @State private var loadError: String?
    
    /// Hidden while the keyboard is up (e.g. searching History) so it never floats above it.
    private var shouldShowCenterAddButton: Bool {
        !isKeyboardVisible
    }
    
    var body: some View {
        ZStack(alignment: .bottom) {
            // Native TabView with 5 tabs (center is invisible spacer for + button)
            TabView(selection: $selectedTab) {
                HomeView {
                    isHistoryCalendarExpanded = true
                    selectedTab = .history
                }
                    .tabItem {
                        Label(Tab.home.label, systemImage: selectedTab == .home ? Tab.home.selectedIcon : Tab.home.icon)
                    }
                    .tag(Tab.home)
                
                CompeteView()
                    .tabItem {
                        Label(Tab.compete.label, systemImage: selectedTab == .compete ? Tab.compete.selectedIcon : Tab.compete.icon)
                    }
                    .tag(Tab.compete)
                
                // Invisible spacer tab - creates gap for custom button
                Color.clear
                    .tabItem {
                        Text("") // Empty to create space
                    }
                    .tag(Tab.spacer)
                
                HistoryView(isStreakCalendarExpanded: $isHistoryCalendarExpanded)
                    .tabItem {
                        Label(Tab.history.label, systemImage: selectedTab == .history ? Tab.history.selectedIcon : Tab.history.icon)
                    }
                    .tag(Tab.history)
                
                ProfileView()
                    .tabItem {
                        Label(Tab.settings.label, systemImage: selectedTab == .settings ? Tab.settings.selectedIcon : Tab.settings.icon)
                    }
                    .tag(Tab.settings)
            }
            .tint(.brandColor)
            .onChange(of: selectedTab) { oldValue, newValue in
                // If spacer tab is somehow selected, revert to previous
                if newValue == .spacer {
                    selectedTab = oldValue
                }
            }
            
            // Hide while typing in Search so it does not float above the keyboard.
            if shouldShowCenterAddButton {
                centerAddButton
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: shouldShowCenterAddButton)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            isKeyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isKeyboardVisible = false
        }
        .task(id: authViewModel.user?.id) {
            // Loads on first appearance and again if a different user signs in
            let loaded = await appViewModel.fetchData()
            if let userId = authViewModel.user?.id {
                await appViewModel.fetchLogs(userId: userId)
            }
            if !loaded { loadError = appViewModel.errorMessage }
        }
        .errorAlert("Couldn't load your data", message: $loadError)
        .sheet(isPresented: $showAddLogSheet) {
            AddLogSheet(isPresented: $showAddLogSheet)
                .environmentObject(appViewModel)
                .environmentObject(authViewModel)
        }
    }
    
    // MARK: - Center Add Button (looks like it's in the tab bar)
    private var centerAddButton: some View {
        Button(action: {
            Haptics.primary()
            showAddLogSheet = true
        }) {
            Image(systemName: "plus")
                .font(.system(size: 22, weight: .semibold))
                .frame(width: 50, height: 50)
        }
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.circle)
        .tint(.brandColor)
        .accessibilityLabel("Log workout")
        .offset(y: 5) // Align with tab bar items
    }
}
