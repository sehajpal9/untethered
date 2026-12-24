import SwiftUI

enum Theme {
    static let amber = Color(red: 0.98, green: 0.75, blue: 0.25)
    static let bg = Color(red: 0.07, green: 0.07, blue: 0.09)
    static let card = Color(white: 0.13)
}

struct BigButtonStyle: ButtonStyle {
    var color: Color = Theme.amber
    var textColor: Color = .black

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(color.opacity(configuration.isPressed ? 0.7 : 1))
            .foregroundColor(textColor)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(Theme.card.opacity(configuration.isPressed ? 0.6 : 1))
            .foregroundColor(.white)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

extension Friend {
    /// Opens Messages with a pre-written (humiliating) request.
    var askForPinURL: URL? {
        let body = "can you send me my Untethered PIN 🥺"
        let digits = phone.filter { $0.isNumber || $0 == "+" }
        let encoded = body.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: "sms:\(digits)&body=\(encoded)")
    }
}

func formatDuration(_ seconds: TimeInterval) -> String {
    let s = max(0, Int(seconds))
    let h = s / 3600, m = (s % 3600) / 60
    if h > 0 { return "\(h)h \(m)m" }
    if m > 0 { return "\(m)m \(s % 60)s" }
    return "\(s)s"
}
