import SwiftUI

@main
struct CineSubApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}

struct RootView: View {
    private var settings = AppSettings.shared
    @State private var showSettings = false
    @State private var showHistory = false
    @State private var showOnboarding = !AppSettings.shared.onboarded

    var body: some View {
        NavigationStack {
            HomeView(showOnboarding: $showOnboarding)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { showHistory = true } label: { Image(systemName: "clock.arrow.circlepath") }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showSettings = true } label: { Image(systemName: "gearshape") }
                    }
                }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: $showHistory) { HistoryView() }
        .fullScreenCover(isPresented: $showOnboarding) { OnboardingView() }
        // 界面语言跟随翻译语言（还没翻译的语言回落到简体中文）
        .environment(\.locale, settings.targetLanguage.uiLocale)
    }
}
