import SwiftUI

/// Sign up, .edu check, and the on-device verification step.
struct AuthFlowView: View {
    @Environment(CampusStore.self) private var store
    @State private var mode: Mode = .create
    @State private var email = ""
    @State private var password = ""
    @State private var code = ""
    @State private var previewCode: String?
    @State private var pendingEmail: String?
    @State private var formError: String?

    private enum Mode { case create, verify, signIn }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(title)
                    .font(CampusTheme.screenTitle)
                    .foregroundStyle(CampusTheme.ink)
                Text(subtitle)
                    .font(CampusTheme.body)
                    .foregroundStyle(CampusTheme.secondary)
                if mode == .verify {
                    Text("Campus mail is not connected yet. Enter this code to continue: \(previewCode ?? "------")")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(CampusTheme.ink)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(CampusTheme.card)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    field("Verification code", text: $code)
                } else {
                    field("University email", text: $email)
                    SecureField("", text: $password, prompt: Text("Password").foregroundStyle(CampusTheme.secondary))
                        .beigeField()
                }
                if let formError {
                    Text(formError).foregroundStyle(CampusTheme.danger)
                }
                Button(action: submit) {
                    Text(buttonTitle)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(CampusTheme.orange)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                if mode == .verify {
                    Button("Back") {
                        mode = .create
                        formError = nil
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(CampusTheme.ink)
                    .buttonStyle(.plain)
                }
                Button(mode == .signIn ? "Need an account?" : "Already verified? Sign in") {
                    mode = mode == .signIn ? .create : .signIn
                    formError = nil
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(CampusTheme.ink)
                .buttonStyle(.plain)
            }
            .padding(24)
        }
        .background(CampusTheme.background)
    }

    private var title: String {
        switch mode {
        case .create: "Join campus."
        case .verify: "Check your email."
        case .signIn: "Welcome back."
        }
    }

    private var subtitle: String {
        switch mode {
        case .create: "Use a .edu address. Forums and huddles stay on your campus."
        case .verify: "Verify the address before the rest of campus opens."
        case .signIn: "Your session stays on this device after you sign in."
        }
    }

    private var buttonTitle: String {
        switch mode {
        case .create: "Create account"
        case .verify: "Verify"
        case .signIn: "Sign in"
        }
    }

    private func field(_ prompt: String, text: Binding<String>) -> some View {
        TextField("", text: text, prompt: Text(prompt).foregroundStyle(CampusTheme.secondary))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .beigeField()
    }

    private func submit() {
        do {
            switch mode {
            case .create:
                let normalized = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if let pendingEmail, pendingEmail != normalized {
                    store.discardUnverifiedAccount(email: pendingEmail)
                }
                previewCode = try store.signUp(email: email, password: password)
                pendingEmail = normalized
                mode = .verify
            case .verify:
                try store.verify(email: email, code: code)
            case .signIn:
                try store.signIn(email: email, password: password)
            }
            formError = nil
        } catch CampusStoreError.unverified {
            mode = .verify
            previewCode = store.students.first { $0.email == email.lowercased() }?.verificationCode
            formError = CampusStoreError.unverified.errorDescription
        } catch {
            formError = error.localizedDescription
        }
    }
}
