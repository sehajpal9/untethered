import SwiftUI

struct HomeView: View {
    @EnvironmentObject var model: AppModel
    @State private var confirmBrick = false
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()

                Image(systemName: "link")
                    .font(.system(size: 64, weight: .bold))
                    .foregroundColor(Theme.amber)

                VStack(spacing: 8) {
                    Text("Untethered")
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                    Text("For now.")
                        .foregroundColor(.secondary)
                }

                VStack(alignment: .leading, spacing: 10) {
                    row("person.2.fill", "PIN goes to \(model.profile.friendNames)")
                    row("square.grid.2x2.fill",
                        model.profile.mode == .everything ? "Blocks everything" : "Blocks the apps you picked")
                    row("clock.fill", "Auto-unlocks after \(model.profile.autoUnlockHours)h if nobody answers")
                    if model.profile.recentOverrides > 0 {
                        row("exclamationmark.triangle.fill",
                            "\(model.profile.recentOverrides) override\(model.profile.recentOverrides == 1 ? "" : "s") this week. Next math test is longer.")
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.card)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                Spacer()

                if !model.authorized {
                    Button("Allow Screen Time access") {
                        Task { await model.requestAuthorization() }
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }

                Button {
                    confirmBrick = true
                } label: {
                    if model.busy {
                        ProgressView().tint(.black)
                    } else {
                        Text("Brick my phone 🧱")
                    }
                }
                .buttonStyle(BigButtonStyle())
                .disabled(model.busy || !model.authorized)
            }
            .padding()
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                }
            }
            .confirmationDialog(
                "Brick your phone?",
                isPresented: $confirmBrick,
                titleVisibility: .visible
            ) {
                Button("Brick it") { Task { await model.startBrick() } }
                Button("Not yet", role: .cancel) {}
            } message: {
                Text("\(model.profile.friendNames) will get your PIN. Auto-unlocks in \(model.profile.autoUnlockHours)h.")
            }
            .sheet(isPresented: $showSettings) {
                NavigationStack {
                    SettingsForm()
                        .navigationTitle("Settings")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { showSettings = false }
                            }
                        }
                }
                .environmentObject(model)
            }
        }
    }

    private func row(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundColor(Theme.amber).frame(width: 24)
            Text(text).font(.subheadline)
        }
    }
}
