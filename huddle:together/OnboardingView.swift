import SwiftUI

/// Collects the minimum profile details required before the campus opens.
struct CampusOnboardingView: View {
    @Environment(CampusStore.self) private var store

    @State private var firstName = ""
    @State private var username = ""
    @State private var bio = ""
    @State private var selectedInterests: Set<String> = []
    @State private var formError: String?

    private let interests = [
        "Academics",
        "Arts",
        "Fitness",
        "Gaming",
        "Music",
        "Outdoors",
        "Volunteering"
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Make your campus yours.")
                    .font(CampusTheme.screenTitle)
                    .foregroundStyle(CampusTheme.ink)

                Text("Set up a few details so people can find the right conversations and huddles.")
                    .font(CampusTheme.body)
                    .foregroundStyle(CampusTheme.secondary)

                TextField("First name", text: $firstName)
                    .beigeField()

                TextField("Username", text: $username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .beigeField()

                TextField("A short bio (optional)", text: $bio, axis: .vertical)
                    .lineLimit(3...5)
                    .beigeField()

                Text("What are you into?")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(CampusTheme.ink)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 10)], spacing: 10) {
                    ForEach(interests, id: \.self) { interest in
                        Button {
                            if selectedInterests.contains(interest) {
                                selectedInterests.remove(interest)
                            } else {
                                selectedInterests.insert(interest)
                            }
                        } label: {
                            Text(interest)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(selectedInterests.contains(interest) ? .white : CampusTheme.ink)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(selectedInterests.contains(interest) ? CampusTheme.orange : CampusTheme.input)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                if let formError {
                    Text(formError)
                        .font(.system(size: 14))
                        .foregroundStyle(CampusTheme.danger)
                }

                Button(action: finish) {
                    Text("Enter campus")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(CampusTheme.orange)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(24)
        }
        .background(CampusTheme.background)
    }

    private func finish() {
        do {
            try store.finishOnboarding(
                firstName: firstName,
                username: username,
                bio: bio,
                interests: Array(selectedInterests).sorted(),
                answers: [:],
                imageData: nil
            )
            formError = nil
        } catch {
            formError = error.localizedDescription
        }
    }
}
