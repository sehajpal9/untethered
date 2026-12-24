import SwiftUI

struct BrickedView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.openURL) private var openURL
    @State private var pin = ""
    @State private var showOverride = false
    @FocusState private var pinFocused: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                Text("🧱")
                    .font(.system(size: 80))
                    .padding(.top, 40)

                VStack(spacing: 6) {
                    Text("You're tethered")
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                    if let brick = model.brick {
                        TimelineView(.periodic(from: .now, by: 1)) { ctx in
                            VStack(spacing: 4) {
                                Text("Bricked for \(formatDuration(ctx.date.timeIntervalSince(brick.startedAt)))")
                                Text("Auto-unlocks in \(formatDuration(brick.autoUnlockAt.timeIntervalSince(ctx.date)))")
                                    .foregroundColor(.secondary)
                            }
                            .font(.subheadline.monospacedDigit())
                        }
                    }
                }

                // Step 1: the embarrassing part.
                VStack(alignment: .leading, spacing: 12) {
                    Text("Want out? Ask for your PIN.")
                        .font(.headline)
                    ForEach(model.profile.friends) { friend in
                        Button {
                            if let url = friend.askForPinURL { openURL(url) }
                        } label: {
                            Label("Text \(friend.name)", systemImage: "message.fill")
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                }

                // Step 2: type it in.
                VStack(alignment: .leading, spacing: 12) {
                    Text("Got it? Enter it here.")
                        .font(.headline)
                    TextField("6-digit PIN", text: $pin)
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                        .font(.system(size: 28, weight: .bold, design: .monospaced))
                        .multilineTextAlignment(.center)
                        .padding()
                        .background(Theme.card)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .focused($pinFocused)
                        .onChange(of: pin) { value in
                            pin = String(value.filter(\.isNumber).prefix(6))
                        }

                    Button {
                        Task {
                            pinFocused = false
                            if await model.unlock(pin: pin) == false { pin = "" }
                        }
                    } label: {
                        if model.busy { ProgressView().tint(.black) } else { Text("Unlock") }
                    }
                    .buttonStyle(BigButtonStyle())
                    .disabled(pin.count != 6 || model.busy)
                    .opacity(pin.count == 6 ? 1 : 0.4)
                }

                Button("Override") { showOverride = true }
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .padding(.top, 20)
            }
            .padding()
        }
        .scrollDismissesKeyboard(.interactively)
        .fullScreenCover(isPresented: $showOverride) {
            OverrideFlowView()
                .environmentObject(model)
        }
    }
}
