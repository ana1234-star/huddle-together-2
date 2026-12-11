import PhotosUI
import SwiftUI

/// Collects the profile, interests, and the three campus questions.
struct OnboardingView: View {
    @Environment(CampusStore.self) private var store
    @State private var step = 0
    @State private var firstName = ""
    @State private var username = ""
    @State private var bio = ""
    @State private var interests: Set<String> = []
    @State private var answers: [String: String] = [:]
    @State private var imageData: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var formError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(step == 0 ? "Your profile" : step == 1 ? "Your interests" : "A few questions")
                    .font(CampusTheme.screenTitle)
                    .foregroundStyle(CampusTheme.ink)
                Text("This shapes Discover and the huddles we suggest. Nothing is joined for you.")
                    .font(CampusTheme.body)
                    .foregroundStyle(CampusTheme.secondary)
                if step == 0 { profileStep }
                if step == 1 { interestStep }
                if step == 2 { questionStep }
                if let formError {
                    Text(formError).foregroundStyle(CampusTheme.danger)
                }
                Button(action: advance) {
                    Text(step == 2 ? "Enter campus" : "Continue")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(CampusTheme.orange)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                if step > 0 {
                    Button("Back") {
                        step -= 1
                        formError = nil
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(CampusTheme.ink)
                    .buttonStyle(.plain)
                }
            }
            .padding(24)
        }
        .background(CampusTheme.background)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task { await loadPhoto(item) }
        }
    }

    private func loadPhoto(_ item: PhotosPickerItem) async {
        do {
            if let picked = try await item.loadTransferable(type: PickedPhoto.self) {
                imageData = picked.data
            }
        } catch {
            formError = error.localizedDescription
        }
    }

    private var profileStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            PhotosPicker(selection: $photoItem, matching: .images) {
                HStack {
                    if let imageData {
                        ForumArtwork(assetName: nil, imageData: imageData, height: 64)
                            .frame(width: 64)
                            .clipShape(Circle())
                    }
                    Text(imageData == nil ? "Add a profile picture" : "Photo added")
                        .foregroundStyle(CampusTheme.secondary)
                }
                .beigeField()
            }
            .buttonStyle(.plain)
            TextField("", text: $firstName, prompt: Text("First name").foregroundStyle(CampusTheme.secondary)).beigeField()
            TextField("", text: $username, prompt: Text("Username").foregroundStyle(CampusTheme.secondary))
                .textInputAutocapitalization(.never)
                .beigeField()
            TextField("", text: $bio, prompt: Text("Short bio").foregroundStyle(CampusTheme.secondary), axis: .vertical)
                .lineLimit(2...4)
                .beigeField()
        }
    }

    private var interestStep: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(CampusInterests.all, id: \.self) { interest in
                Button {
                    if interests.contains(interest) { interests.remove(interest) } else { interests.insert(interest) }
                } label: {
                    Text(interest)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(interests.contains(interest) ? Color.white : CampusTheme.ink)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity)
                        .background(interests.contains(interest) ? CampusTheme.orange : CampusTheme.input)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var questionStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(CampusInterests.questions, id: \.id) { question in
                VStack(alignment: .leading, spacing: 8) {
                    Text(question.prompt)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(CampusTheme.ink)
                    ForEach(question.choices, id: \.self) { choice in
                        Button {
                            answers[question.id] = choice
                        } label: {
                            HStack {
                                Text(choice)
                                Spacer()
                                if answers[question.id] == choice { Image(systemName: "checkmark") }
                            }
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(CampusTheme.ink)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(answers[question.id] == choice ? CampusTheme.card : CampusTheme.input)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func advance() {
        if step < 2 {
            step += 1
            return
        }
        do {
            try store.finishOnboarding(
                firstName: firstName,
                username: username,
                bio: bio,
                interests: interests.sorted(),
                answers: answers,
                imageData: imageData
            )
            formError = nil
        } catch let error as CampusStoreError {
            if case .missingName = error { step = 0 }
            if case .usernameTaken = error { step = 0 }
            formError = error.localizedDescription
        } catch {
            formError = error.localizedDescription
        }
    }
}
