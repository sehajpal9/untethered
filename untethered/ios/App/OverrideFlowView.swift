import SwiftUI

/// override → are you sure → asked your friend? → responded? → emergency? → why? → math test
struct OverrideFlowView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    enum Step: Equatable {
        case sure, asked, goAsk, responded, respectIt, emergency, confirmEmergency, why, math
    }

    @State private var step: Step = .sure
    @State private var reason = ""
    private let minReasonLength = 40

    private var crew: String { model.profile.friendNames }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()

            VStack {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.headline).padding(10)
                    }
                    .foregroundColor(.secondary)
                }

                content
                    .id(step)
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                            removal: .opacity))
            }
            .padding()
        }
        .animation(.easeInOut(duration: 0.25), value: step)
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .sure:
            question("Override?", "Are you sure? You set this up for a reason.",
                     yes: ("Yes, I'm sure", { step = .asked }),
                     no: ("No, I'll stay strong 💪", { dismiss() }))

        case .asked:
            question("Have you asked \(crew) for the PIN?", nil,
                     yes: ("Yes", { step = .responded }),
                     no: ("No", { step = .goAsk }))

        case .goAsk:
            VStack(spacing: 16) {
                Spacer()
                title("Then go ask.", "That's literally the whole point of this app.")
                Spacer()
                ForEach(model.profile.friends) { friend in
                    Button {
                        if let url = friend.askForPinURL { openURL(url) }
                    } label: {
                        Label("Text \(friend.name)", systemImage: "message.fill")
                    }
                    .buttonStyle(BigButtonStyle())
                }
                Button("Close") { dismiss() }.buttonStyle(SecondaryButtonStyle())
            }

        case .responded:
            question("Have they responded?", nil,
                     yes: ("Yes", { step = .respectIt }),
                     no: ("No", { step = .emergency }))

        case .respectIt:
            VStack(spacing: 16) {
                Spacer()
                title("Then you have your answer.",
                      "If they sent the PIN, go type it in. If they said no… respect it.")
                Spacer()
                Button("OK 😔") { dismiss() }.buttonStyle(BigButtonStyle())
            }

        case .emergency:
            question("Is it an emergency?", "Like, a real one.",
                     yes: ("Yes", { step = .confirmEmergency }),
                     no: ("No", { step = .why }))

        case .confirmEmergency:
            VStack(spacing: 16) {
                Spacer()
                title("Emergency unlock",
                      "Your phone unlocks right now, and \(crew) get a text saying you used an emergency unlock. If you're lying, they'll know.")
                Spacer()
                Button("Unlock now") {
                    Task {
                        await model.emergencyUnlock()
                        dismiss()
                    }
                }
                .buttonStyle(BigButtonStyle(color: .red, textColor: .white))
                Button("Never mind") { step = .emergency }.buttonStyle(SecondaryButtonStyle())
            }

        case .why:
            VStack(alignment: .leading, spacing: 16) {
                title("Then why do you need to unbrick?", "\(crew) will see exactly what you write here.")
                    .frame(maxWidth: .infinity, alignment: .leading)
                TextEditor(text: $reason)
                    .scrollContentBackground(.hidden)
                    .padding(12)
                    .background(Theme.card)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .frame(minHeight: 160)
                let remaining = minReasonLength - reason.trimmingCharacters(in: .whitespacesAndNewlines).count
                Text(remaining > 0 ? "\(remaining) more characters. Really explain yourself." : "Fine.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                Spacer()
                Button("Submit my excuse") { step = .math }
                    .buttonStyle(BigButtonStyle())
                    .disabled(remaining > 0)
                    .opacity(remaining > 0 ? 0.4 : 1)
            }

        case .math:
            MathTestView(startingCount: 10 + 5 * min(model.profile.recentOverrides, 6)) { solved in
                Task {
                    await model.overrideUnlock(reason: reason, problemsSolved: solved)
                    dismiss()
                }
            }
        }
    }

    private func title(_ t: String, _ subtitle: String?) -> some View {
        VStack(spacing: 10) {
            Text(t)
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .multilineTextAlignment(.center)
            if let subtitle {
                Text(subtitle)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private func question(_ t: String, _ subtitle: String?,
                          yes: (String, () -> Void), no: (String, () -> Void)) -> some View {
        VStack(spacing: 16) {
            Spacer()
            title(t, subtitle)
            Spacer()
            Button(yes.0, action: yes.1).buttonStyle(BigButtonStyle())
            Button(no.0, action: no.1).buttonStyle(SecondaryButtonStyle())
        }
    }
}
