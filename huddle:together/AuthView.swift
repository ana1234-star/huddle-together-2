import SwiftUI

/// Creates an account or signs in through the existing Supabase auth.
struct AuthView: View {
    @EnvironmentObject private var session: HuddleSession
    @State private var email = ""
    @State private var password = ""
    @State private var busy = false

    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSubmit: Bool {
        let emailIsReady = session.creatingAccount
            ? UniversityEmail.isSupported(trimmedEmail)
            : trimmedEmail.contains("@") && trimmedEmail.contains(".")
        return emailIsReady && password.count >= 8 && !busy
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(session.creatingAccount ? "Create your account" : "Welcome back")
                    .font(HuddleTheme.title)
                    .padding(.top, 12)
                Text("Use the email from your university. Addresses ending in .edu are accepted, along with other supported university domains.")
                    .font(HuddleTheme.body)
                    .foregroundStyle(HuddleTheme.muted)
                field("University email", text: $email)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.emailAddress)
                    .autocorrectionDisabled()
                SecureField("Password", text: $password)
                    .textContentType(session.creatingAccount ? .newPassword : .password)
                    .huddleField()
                Text("Use at least 8 characters.")
                    .font(.caption)
                    .foregroundStyle(HuddleTheme.muted)
                HuddleButton(title: session.creatingAccount ? "Create Account" : "Log In") {
                    submit()
                }
                .opacity(canSubmit ? 1 : 0.45)
                .disabled(!canSubmit)
                Button(session.creatingAccount ? "I already have an account" : "Need an account?") {
                    session.creatingAccount.toggle()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(HuddleTheme.orange)
                Button("Back") { session.showWelcome() }
                    .font(.subheadline)
                    .foregroundStyle(HuddleTheme.muted)
            }
            .padding(24)
        }
        .huddleScreen()
    }

    /// Sends the form to Supabase sign-up or sign-in.
    private func submit() {
        busy = true
        Task {
            if session.creatingAccount {
                await session.createAccount(email: trimmedEmail, password: password)
            } else {
                await session.signIn(email: trimmedEmail, password: password)
            }
            busy = false
        }
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        TextField(title, text: text)
            .huddleField()
    }
}

/// Tells a new student to open the verification email before signing in.
struct VerifyEmailView: View {
    @EnvironmentObject private var session: HuddleSession
    @State private var password = ""
    @State private var busy = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Check your email")
                    .font(HuddleTheme.title)
                    .padding(.top, 12)
                Text("We sent a verification link to \(session.pendingEmail). Open it, then sign in with the same password.")
                    .font(HuddleTheme.body)
                    .foregroundStyle(HuddleTheme.muted)
                SecureField("Password", text: $password)
                    .huddleField()
                HuddleButton(title: "I've verified my email") {
                    busy = true
                    Task {
                        await session.signIn(email: session.pendingEmail, password: password)
                        busy = false
                    }
                }
                .disabled(password.count < 8 || busy)
                Button("Back") { session.showWelcome() }
                    .foregroundStyle(HuddleTheme.muted)
            }
            .padding(24)
        }
        .huddleScreen()
    }
}

extension View {
    /// Styles a text field as a rounded beige card.
    /// - Returns: The padded field.
    func huddleField() -> some View {
        self.padding(16)
            .background(HuddleTheme.beige, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
