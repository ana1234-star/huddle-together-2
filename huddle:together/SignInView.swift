import SwiftUI

/// Email and password sign-in. Creating an account uses the same fields.
struct SignInView: View {
    @EnvironmentObject private var session: HuddleSession
    /// Returns to the introduction.
    var onLeave: () -> Void
    @State private var email = ""
    @State private var password = ""
    @State private var creatingAccount: Bool
    @State private var busy = false

    /// Opens the existing Supabase account form.
    /// - Parameters:
    ///   - creatingAccount: Starts on create account when true, and sign-in when false.
    ///   - onLeave: Returns to the introduction.
    init(creatingAccount: Bool = false, onLeave: @escaping () -> Void = {}) {
        self.onLeave = onLeave
        _creatingAccount = State(initialValue: creatingAccount)
    }

    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSubmit: Bool { trimmedEmail.contains("@") && password.count >= 8 && !busy }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(creatingAccount ? "Create your account" : "Welcome back").font(.title2)
                Text("One account keeps your huddles and messages on every device.")
                    .font(.subheadline).foregroundStyle(HuddleTheme.muted)
                TextField("Email", text: $email)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.emailAddress)
                    .autocorrectionDisabled()
                    .padding(14)
                    .background(.white, in: RoundedRectangle(cornerRadius: 13))
                    .accessibilityLabel("Email")
                SecureField("Password", text: $password)
                    .textContentType(creatingAccount ? .newPassword : .password)
                    .padding(14)
                    .background(.white, in: RoundedRectangle(cornerRadius: 13))
                    .accessibilityLabel("Password")
                Text("Use at least 8 characters.")
                    .font(.caption).foregroundStyle(HuddleTheme.muted)
                Button {
                    busy = true
                    Task {
                        if creatingAccount {
                            await session.createAccount(email: trimmedEmail, password: password)
                        } else {
                            await session.signIn(email: trimmedEmail, password: password)
                        }
                        busy = false
                    }
                } label: {
                    PrimaryLabel(title: creatingAccount ? "Create account" : "Sign in")
                        .opacity(canSubmit ? 1 : 0.45)
                }
                .disabled(!canSubmit)
                Button(creatingAccount ? "I already have an account" : "Need an account?") {
                    creatingAccount.toggle()
                }
                .font(.caption)
                .foregroundStyle(HuddleTheme.orange)
                Button("Back", action: onLeave)
                    .font(.caption)
                    .foregroundStyle(HuddleTheme.muted)
            }
            .padding(24)
        }
        .huddleScreen()
    }
}
