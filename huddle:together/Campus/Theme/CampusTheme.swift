import SwiftUI

/// Cream, orange, and brown colors shared by the testrun screens.
enum CampusTheme {
    static let background = HuddleTheme.cream
    static let card = HuddleTheme.pale
    static let paper = Color.white
    static let input = HuddleTheme.pale
    static let orange = HuddleTheme.orange
    static let ink = HuddleTheme.forest
    static let secondary = HuddleTheme.muted
    static let danger = Color(red: 0.620, green: 0.220, blue: 0.150)

    static let screenTitle = Font.system(size: 36, weight: .medium, design: .serif)
    static let forumTitle = Font.system(size: 26, weight: .semibold, design: .serif)
    static let body = Font.system(size: 15, weight: .regular, design: .default)
}

/// Draws a control with the rounded beige field from the new-forum screen.
struct BeigeFieldModifier: ViewModifier {
    /// Applies the beige fill, padding, and corner radius.
    /// - Parameter content: The field or label to style.
    /// - Returns: The styled field.
    func body(content: Content) -> some View {
        content
            .font(CampusTheme.body)
            .foregroundStyle(CampusTheme.ink)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            .background(CampusTheme.input)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

extension View {
    /// Styles a field like the rounded inputs on the new-forum screen.
    /// - Returns: The view with beige field styling.
    func beigeField() -> some View {
        modifier(BeigeFieldModifier())
    }
}
