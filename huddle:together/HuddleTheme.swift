import SwiftUI

/// Cream, orange, and brown styling shared by the new screens.
enum HuddleTheme {
    static let cream = Color(red: 1.0, green: 0.969, blue: 0.929)
    static let beige = Color(red: 0.961, green: 0.910, blue: 0.835)
    static let orange = Color(red: 0.855, green: 0.420, blue: 0.145)
    static let ink = Color(red: 0.275, green: 0.165, blue: 0.090)
    static let muted = Color(red: 0.45, green: 0.35, blue: 0.27)
    static let card = Color(red: 0.965, green: 0.933, blue: 0.875)

    static let title = Font.system(size: 36, weight: .medium, design: .serif)
    static let section = Font.system(size: 22, weight: .semibold, design: .serif)
    static let body = Font.system(size: 16, weight: .regular, design: .default)
}

extension View {
    /// Fills the screen with the cream background and brown text.
    /// - Returns: The styled screen.
    func huddleScreen() -> some View {
        self.frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(HuddleTheme.cream.ignoresSafeArea())
            .foregroundStyle(HuddleTheme.ink)
    }
}

/// A rounded orange or beige button used across the foundation screens.
struct HuddleButton: View {
    let title: String
    var filled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .foregroundStyle(filled ? Color.white : HuddleTheme.ink)
                .background(filled ? HuddleTheme.orange : HuddleTheme.beige)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
