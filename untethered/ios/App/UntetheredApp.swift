import SwiftUI

@main
struct UntetheredApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .tint(Theme.amber)
                .task { await model.refresh() }
                .onChange(of: scenePhase) { phase in
                    if phase == .active { Task { await model.refresh() } }
                }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Group {
            if model.isBricked {
                BrickedView()
            } else if !model.profile.onboarded || !model.isSetUp {
                OnboardingView()
            } else {
                HomeView()
            }
        }
        .animation(.easeInOut, value: model.isBricked)
        .alert("Hmm", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
        .alert("Bricked 🧱", isPresented: Binding(
            get: { model.devPinNotice != nil },
            set: { if !$0 { model.devPinNotice = nil } })
        ) {
            Button("Got it", role: .cancel) {}
        } message: {
            Text(model.devPinNotice ?? "")
        }
    }
}
