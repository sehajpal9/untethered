import Foundation
import FamilyControls
import ManagedSettings

// Data shared between the app and its extensions through the App Group.

struct Friend: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var phone: String
}

enum BlockMode: String, Codable, CaseIterable {
    case everything   // every app category + websites (Phone still works)
    case selected     // only the apps/sites you pick
}

struct Profile: Codable {
    var userName: String = ""
    var friends: [Friend] = []
    var mode: BlockMode = .everything
    var selection = FamilyActivitySelection()
    /// In "everything" mode, apps that stay usable (Messages, so you can beg; Maps; etc.).
    var allowList = FamilyActivitySelection()
    var autoUnlockHours: Int = 24
    var blockAppDeletion: Bool = true
    var overrideHistory: [Date] = []
    var onboarded: Bool = false

    /// Overrides in the last 7 days, used to make the math test harder each time.
    var recentOverrides: Int {
        let weekAgo = Date().addingTimeInterval(-7 * 86400)
        return overrideHistory.filter { $0 > weekAgo }.count
    }

    var friendNames: String {
        let names = friends.map(\.name)
        switch names.count {
        case 0: return "your friend"
        case 1: return names[0]
        case 2: return "\(names[0]) or \(names[1])"
        default: return names.dropLast().joined(separator: ", ") + ", or " + names.last!
        }
    }
}

struct BrickState: Codable {
    var brickId: String
    var token: String
    var startedAt: Date
    var autoUnlockAt: Date
    /// Set by the monitor extension when the timer ran out while the app was closed.
    var autoUnlockedInBackground = false
}

enum SharedStore {
    static let appGroup: String =
        Bundle.main.object(forInfoDictionaryKey: "UntetheredAppGroup") as? String ?? "group.com.yourname.untethered"

    static var defaults: UserDefaults { UserDefaults(suiteName: appGroup) ?? .standard }

    private static let profileKey = "profile"
    private static let brickKey = "brick"

    static func loadProfile() -> Profile { load(profileKey) ?? Profile() }
    static func save(_ profile: Profile) { store(profile, profileKey) }

    static func loadBrick() -> BrickState? { load(brickKey) }
    static func save(_ brick: BrickState?) {
        if let brick { store(brick, brickKey) } else { defaults.removeObject(forKey: brickKey) }
    }

    private static func load<T: Decodable>(_ key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
    private static func store<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }
}

extension ManagedSettingsStore.Name {
    static let untethered = Self("untethered")
}

/// Turns the block on and off. Used by the app and the monitor extension.
enum Blocker {
    static let deviceActivityName = "untethered.brick"

    static func apply(_ profile: Profile) {
        let store = ManagedSettingsStore(named: .untethered)
        switch profile.mode {
        case .everything:
            store.shield.applications = nil
            store.shield.webDomains = nil
            store.shield.applicationCategories = .all(except: profile.allowList.applicationTokens)
            store.shield.webDomainCategories = .all(except: profile.allowList.webDomainTokens)
        case .selected:
            let s = profile.selection
            store.shield.applications = s.applicationTokens.isEmpty ? nil : s.applicationTokens
            store.shield.applicationCategories = s.categoryTokens.isEmpty ? nil : .specific(s.categoryTokens)
            store.shield.webDomains = s.webDomainTokens.isEmpty ? nil : s.webDomainTokens
            store.shield.webDomainCategories = s.categoryTokens.isEmpty ? nil : .specific(s.categoryTokens)
        }
        // Stops you deleting apps (including Untethered) while bricked.
        store.application.denyAppRemoval = profile.blockAppDeletion
    }

    static func clear() {
        ManagedSettingsStore(named: .untethered).clearAllSettings()
    }
}
