import ManagedSettings
import ManagedSettingsUI
import UIKit

/// The screen you see when you open a blocked app.
class ShieldConfigurationExtension: ShieldConfigurationDataSource {

    private func makeShield() -> ShieldConfiguration {
        let profile = SharedStore.loadProfile()
        let quips = [
            "Ask \(profile.friendNames) for your PIN. Yes, you have to actually ask.",
            "\(profile.friendNames) has your PIN. Go beg.",
            "You did this to yourself. \(profile.friendNames) has the PIN.",
            "Is this really worth texting \(profile.friendNames) about?",
        ]
        return ShieldConfiguration(
            backgroundBlurStyle: .systemUltraThinMaterialDark,
            backgroundColor: UIColor(red: 0.07, green: 0.07, blue: 0.09, alpha: 1),
            icon: UIImage(systemName: "link"),
            title: ShieldConfiguration.Label(text: "You're tethered 🧱", color: .white),
            subtitle: ShieldConfiguration.Label(text: quips.randomElement()!, color: .lightGray),
            primaryButtonLabel: ShieldConfiguration.Label(text: "Fine", color: .black),
            primaryButtonBackgroundColor: UIColor(red: 0.98, green: 0.75, blue: 0.25, alpha: 1)
        )
    }

    override func configuration(shielding application: Application) -> ShieldConfiguration {
        makeShield()
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        makeShield()
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        makeShield()
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        makeShield()
    }
}
