import SwiftUI

/// Introduces Huddle: Together before account creation or sign-in.
struct WelcomeView: View {
    @EnvironmentObject private var session: HuddleSession

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("huddle: together")
                    .font(HuddleTheme.title)
                    .padding(.top, 28)
                Text("SMALL GROUPS. REAL CONNECTIONS.")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(HuddleTheme.orange)
                Text("Find your\npeople.")
                    .font(.system(size: 44, weight: .regular, design: .serif))
                Image("HuddleTogetherLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 260, height: 240)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("Huddle Together")
                HuddleButton(title: "Create Account") {
                    session.showAuth(creating: true)
                }
                .padding(.top, 8)
                HuddleButton(title: "Log In", filled: false) {
                    session.showAuth(creating: false)
                }
            }
            .padding(24)
        }
        .huddleScreen()
    }
}
