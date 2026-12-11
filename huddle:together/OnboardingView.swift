import PhotosUI
import SwiftUI

/// Collects the profile, interests, and connection goals, then saves them.
struct OnboardingView: View {
    @EnvironmentObject private var session: HuddleSession
    @State private var draft = StudentProfile()
    @State private var step = 1
    @State private var photoItem: PhotosPickerItem?
    @State private var photoData: Data?
    @State private var photoError: String?
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(stepTitle)
                        .font(HuddleTheme.title)
                    Text(stepDetail)
                        .font(HuddleTheme.body)
                        .foregroundStyle(HuddleTheme.muted)
                    if step == 1 {
                        profileFields
                    } else if step == 2 {
                        choiceList(HuddleInterest.all, selection: $draft.interests)
                    } else {
                        choiceList(ConnectionGoal.all, selection: $draft.goals)
                    }
                }
                .padding(24)
            }
            VStack(spacing: 10) {
                HuddleButton(title: step == 3 ? "Finish" : "Continue") {
                    advance()
                }
                .opacity(canContinue && !busy ? 1 : 0.45)
                .disabled(!canContinue || busy)
                if step > 1 {
                    Button("Back") { step -= 1 }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(HuddleTheme.muted)
                }
            }
            .padding(24)
            .background(HuddleTheme.cream)
        }
        .huddleScreen()
        .onAppear {
            if draft.username.isEmpty {
                draft = session.profile
            }
        }
        .onChange(of: photoItem) { _, item in
            Task { await loadPhoto(item) }
        }
    }

    private var stepTitle: String {
        switch step {
        case 1: "Create your profile"
        case 2: "What do you like?"
        default: "What are you here for?"
        }
    }

    private var stepDetail: String {
        switch step {
        case 1: "Add your first name, username, a short bio, and a photo if you want one."
        case 2: "Pick one or more interests. You can change these later."
        default: "Select every reason that fits. Friendship only."
        }
    }

    private var canContinue: Bool {
        switch step {
        case 1: !draft.firstName.trimmingCharacters(in: .whitespaces).isEmpty && draft.isUsernameValid
        case 2: !draft.interests.isEmpty
        default: !draft.goals.isEmpty
        }
    }

    private var profileFields: some View {
        VStack(alignment: .leading, spacing: 12) {
            PhotosPicker(selection: $photoItem, matching: .images) {
                profilePhoto
            }
            if let photoError {
                Text(photoError)
                    .font(.caption)
                    .foregroundStyle(HuddleTheme.orange)
            }
            TextField("First name", text: $draft.firstName)
                .huddleField()
            TextField("Username", text: $draft.username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .huddleField()
            TextField("Bio", text: $draft.bio, axis: .vertical)
                .lineLimit(3...5)
                .huddleField()
        }
    }

    private var profilePhoto: some View {
        Group {
            if let photoData, let image = UIImage(data: photoData) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .foregroundStyle(HuddleTheme.orange)
            }
        }
        .frame(width: 88, height: 88)
        .clipShape(Circle())
    }

    /// Shows selectable chips for one onboarding question.
    /// - Parameters:
    ///   - options: The choices to show.
    ///   - selection: The chosen values.
    /// - Returns: A wrapping list of chips.
    private func choiceList(_ options: [String], selection: Binding<Set<String>>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(options, id: \.self) { option in
                Button {
                    if selection.wrappedValue.contains(option) {
                        selection.wrappedValue.remove(option)
                    } else {
                        selection.wrappedValue.insert(option)
                    }
                } label: {
                    Text(option)
                        .font(.headline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(selection.wrappedValue.contains(option) ? HuddleTheme.orange : HuddleTheme.beige)
                        .foregroundStyle(selection.wrappedValue.contains(option) ? Color.white : HuddleTheme.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// Moves to the next question, or saves the finished profile.
    private func advance() {
        if step < 3 {
            step += 1
            return
        }
        busy = true
        Task {
            let saved = await session.saveProfile(draft, photoData: photoData)
            busy = false
            if !saved { return }
        }
    }

    /// Reads the chosen library photo into memory.
    /// - Parameter item: The photo picker selection.
    private func loadPhoto(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                photoError = "That photo could not be opened. Try another one."
                return
            }
            photoData = data
            photoError = nil
        } catch {
            photoError = "That photo could not be opened. Try another one."
        }
    }
}
