import SwiftUI
import FamilyControls

/// Name, crew, what to block, auto-unlock time. Used in onboarding and settings.
struct SettingsForm: View {
    @EnvironmentObject var model: AppModel
    @State private var newName = ""
    @State private var newPhone = ""
    @State private var showAppPicker = false
    @State private var showAllowPicker = false

    var body: some View {
        Form {
            Section("You") {
                TextField("Your name (friends see this)", text: $model.profile.userName)
                    .textContentType(.givenName)
            }

            Section {
                ForEach(model.profile.friends) { friend in
                    HStack {
                        Text(friend.name)
                        Spacer()
                        Text(friend.phone).foregroundColor(.secondary)
                    }
                }
                .onDelete { model.profile.friends.remove(atOffsets: $0) }

                if model.profile.friends.count < 5 {
                    TextField("Friend's name", text: $newName)
                    TextField("Friend's phone", text: $newPhone)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                    Button("Add to crew") {
                        model.addFriend(name: newName, phone: newPhone)
                        newName = ""
                        newPhone = ""
                    }
                    .disabled(newName.isEmpty || newPhone.isEmpty)
                }
            } header: {
                Text("Your crew")
            } footer: {
                Text("Everyone here gets your unlock PIN by text. To get your phone back, you have to ask one of them.")
            }

            Section {
                Picker("Block", selection: $model.profile.mode) {
                    Text("Everything").tag(BlockMode.everything)
                    Text("Apps I pick").tag(BlockMode.selected)
                }
                .pickerStyle(.segmented)

                if model.profile.mode == .everything {
                    Button {
                        showAllowPicker = true
                    } label: {
                        let n = model.profile.allowList.applicationTokens.count
                        Label(n == 0 ? "Always allowed: none (add Messages!)" : "Always allowed: \(n) app\(n == 1 ? "" : "s")",
                              systemImage: "checkmark.shield")
                    }
                    .familyActivityPicker(isPresented: $showAllowPicker, selection: $model.profile.allowList)
                }

                if model.profile.mode == .selected {
                    Button {
                        showAppPicker = true
                    } label: {
                        let s = model.profile.selection
                        let n = s.applicationTokens.count + s.categoryTokens.count + s.webDomainTokens.count
                        Label(n == 0 ? "Choose apps" : "\(n) apps/categories selected", systemImage: "square.grid.2x2")
                    }
                    .familyActivityPicker(isPresented: $showAppPicker, selection: $model.profile.selection)
                }

                Toggle("Block deleting apps while bricked", isOn: $model.profile.blockAppDeletion)
            } header: {
                Text("What gets bricked")
            } footer: {
                Text("Calls and emergency features always work. In “Everything” mode, add Messages to Always allowed so you can text your crew for the PIN.")
            }

            Section {
                Picker("Auto-unlock after", selection: $model.profile.autoUnlockHours) {
                    Text("12 hours").tag(12)
                    Text("24 hours").tag(24)
                    Text("48 hours").tag(48)
                }
            } footer: {
                Text("If nobody in your crew answers, your phone unlocks on its own after this long. They'll be told.")
            }

            Section {
                if model.authorized {
                    Label("Screen Time access allowed", systemImage: "checkmark.circle.fill")
                        .foregroundColor(.green)
                } else {
                    Button {
                        Task { await model.requestAuthorization() }
                    } label: {
                        Label("Allow Screen Time access", systemImage: "hourglass")
                    }
                }
            } footer: {
                Text("Untethered uses Apple's Screen Time to block apps. If you turn this off to escape, your crew gets a text.")
            }
        }
    }
}

struct OnboardingView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Untethered")
                        .font(.system(size: 40, weight: .heavy, design: .rounded))
                    Text("Brick your phone. Your friends hold the key.")
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()

                SettingsForm()

                Button("Let's go") { model.profile.onboarded = true }
                    .buttonStyle(BigButtonStyle())
                    .disabled(!(model.isSetUp && model.authorized))
                    .opacity(model.isSetUp && model.authorized ? 1 : 0.4)
                    .padding()
            }
        }
    }
}
