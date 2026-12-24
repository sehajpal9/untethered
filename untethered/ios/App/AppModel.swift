import Foundation
import FamilyControls
import DeviceActivity
import SwiftUI

@MainActor
final class AppModel: ObservableObject {
    @Published var profile: Profile { didSet { SharedStore.save(profile) } }
    @Published private(set) var brick: BrickState?
    @Published var authorized = false
    @Published var busy = false
    @Published var errorMessage: String?
    /// Shown once after bricking in dev mode (no Twilio), so you can test.
    @Published var devPinNotice: String?

    var isBricked: Bool { brick != nil }
    var isSetUp: Bool { !profile.userName.isEmpty && !profile.friends.isEmpty }

    init() {
        profile = SharedStore.loadProfile()
        brick = SharedStore.loadBrick()
        authorized = AuthorizationCenter.shared.authorizationStatus == .approved
    }

    // MARK: Screen Time permission

    func requestAuthorization() async {
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
        } catch {
            errorMessage = "Untethered needs Screen Time access to block apps. (\(error.localizedDescription))"
        }
        authorized = AuthorizationCenter.shared.authorizationStatus == .approved
    }

    /// Called whenever the app comes to the foreground.
    func refresh() async {
        authorized = AuthorizationCenter.shared.authorizationStatus == .approved
        guard let current = SharedStore.loadBrick() else { brick = nil; return }
        brick = current

        if AuthorizationCenter.shared.authorizationStatus == .denied {
            // They turned off Screen Time access in Settings to escape. Snitch.
            try? await APIClient.shared.report(.tamper, brick: current)
            endBrick()
        } else if current.autoUnlockedInBackground || Date() >= current.autoUnlockAt {
            try? await APIClient.shared.report(.auto, brick: current)
            endBrick()
        } else {
            Blocker.apply(profile) // re-apply in case settings changed
        }
    }

    // MARK: Brick

    func startBrick() async {
        guard authorized else { errorMessage = "Allow Screen Time access first."; return }
        if profile.mode == .selected && profile.selection.applicationTokens.isEmpty
            && profile.selection.categoryTokens.isEmpty && profile.selection.webDomainTokens.isEmpty {
            errorMessage = "Pick at least one app to block, or switch to “Everything”."
            return
        }
        busy = true
        defer { busy = false }
        do {
            // PIN goes to friends first. If that fails, we don't lock you in with no way out.
            let res = try await APIClient.shared.brick(
                userName: profile.userName, friends: profile.friends, hours: profile.autoUnlockHours)
            let state = BrickState(
                brickId: res.brickId, token: res.token, startedAt: Date(),
                autoUnlockAt: Date(timeIntervalSince1970: res.autoUnlockAt / 1000))
            SharedStore.save(state)
            Blocker.apply(profile)
            scheduleAutoUnlock(at: state.autoUnlockAt)
            brick = state
            if let pin = res.devPin {
                devPinNotice = "Dev mode (no Twilio yet): your friends would have been texted PIN \(pin)."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func scheduleAutoUnlock(at date: Date) {
        let cal = Calendar.current
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        let schedule = DeviceActivitySchedule(
            intervalStart: cal.dateComponents(parts, from: Date()),
            intervalEnd: cal.dateComponents(parts, from: date),
            repeats: false)
        let center = DeviceActivityCenter()
        center.stopMonitoring()
        // If iOS refuses the schedule, the app still auto-unlocks the next time you open it.
        try? center.startMonitoring(DeviceActivityName(Blocker.deviceActivityName), during: schedule)
    }

    private func endBrick() {
        Blocker.clear()
        DeviceActivityCenter().stopMonitoring()
        SharedStore.save(nil as BrickState?)
        brick = nil
    }

    // MARK: Ways out

    /// The legit way: a friend gave you the PIN.
    func unlock(pin: String) async -> Bool {
        guard let brick else { return false }
        busy = true
        defer { busy = false }
        do {
            try await APIClient.shared.unlock(brick: brick, pin: pin)
            endBrick()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// Real emergency: unlock immediately, but friends get told.
    func emergencyUnlock() async {
        guard let brick else { return }
        try? await APIClient.shared.report(.emergency, brick: brick)
        endBrick()
    }

    /// Survived the gauntlet + math test. Friends get your excuse.
    func overrideUnlock(reason: String, problemsSolved: Int) async {
        guard let brick else { return }
        profile.overrideHistory.append(Date())
        try? await APIClient.shared.report(.override, brick: brick, reason: reason, problems: problemsSolved)
        endBrick()
    }

    // MARK: Crew

    func addFriend(name: String, phone: String) {
        let n = name.trimmingCharacters(in: .whitespaces)
        let p = phone.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, !p.isEmpty, profile.friends.count < 5 else { return }
        profile.friends.append(Friend(name: n, phone: p))
    }
}
