import PhotosUI
import SwiftUI

/// The text field currently being edited on the profile step.
private enum ProfileField {
    case firstName
    case username
    case bio
}

/// Collects the profile, interests, and connection goals, then saves them.
struct OnboardingView: View {
    @EnvironmentObject private var session: HuddleSession
    @State private var draft = StudentProfile()
    @State private var step = 1
    @State private var photoItem: PhotosPickerItem?
    @State private var photoData: Data?
    @State private var photoError: String?
    @State private var busy = false
    @State private var timePlace = "Both"
    @State private var lookingFor: Set<String> = []
    @State private var joinStyle = ""
    @State private var formNote = ""
    @FocusState private var focusedField: ProfileField?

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
                        continueButton
                    } else if step == 2 {
                        interestGrid
                        continueButton
                        Button("Back") { step -= 1 }
                            .font(.body)
                            .foregroundStyle(HuddleTheme.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        questions
                    }
                }
                .padding(24)
            }
            .scrollDismissesKeyboard(.never)
            if step == 3 {
                VStack(spacing: 10) {
                    HuddleButton(title: "Enter campus") {
                        advance()
                    }
                    .opacity(canContinue && !busy ? 1 : 0.45)
                    .disabled(!canContinue || busy)
                    Button("Back") { step -= 1 }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(HuddleTheme.muted)
                }
                .padding(24)
                .background(HuddleTheme.cream)
            }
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
        case 1: "Your profile"
        case 2: "Your interests"
        default: "A few questions"
        }
    }

    private var stepDetail: String {
        "This shapes Discover and the huddles we suggest. Nothing is joined for you."
    }

    private var canContinue: Bool {
        switch step {
        case 1: !draft.firstName.trimmingCharacters(in: .whitespaces).isEmpty && draft.isUsernameValid
        case 2: !draft.interests.isEmpty
        default: !timePlace.isEmpty && !lookingFor.isEmpty && !joinStyle.isEmpty
        }
    }

    private var profileFields: some View {
        VStack(alignment: .leading, spacing: 12) {
            PhotosPicker(selection: $photoItem, matching: .images) {
                HStack(spacing: 12) {
                    if let photoData, let image = UIImage(data: photoData) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 28, height: 28)
                            .clipShape(Circle())
                    }
                    Text(photoData == nil ? "Add a profile picture" : "Change profile picture")
                        .foregroundStyle(HuddleTheme.muted)
                    Spacer()
                }
                .huddleField()
            }
            if let photoError {
                Text(photoError)
                    .font(.caption)
                    .foregroundStyle(HuddleTheme.orange)
            }
            TextField("First name", text: $draft.firstName)
                .focused($focusedField, equals: .firstName)
                .submitLabel(.next)
                .onSubmit { focusedField = .username }
                .huddleField()
            TextField("Username", text: $draft.username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focusedField, equals: .username)
                .submitLabel(.next)
                .onSubmit { focusedField = .bio }
                .huddleField()
            TextField("Short bio", text: $draft.bio)
                .focused($focusedField, equals: .bio)
                .submitLabel(.continue)
                .onSubmit { continueForward() }
                .huddleField()
        }
    }

    private var continueButton: some View {
        VStack(alignment: .leading, spacing: 8) {
            HuddleButton(title: "Continue") {
                continueForward()
            }
            .disabled(busy)
            if !formNote.isEmpty {
                Text(formNote)
                    .font(.subheadline)
                    .foregroundStyle(HuddleTheme.orange)
            }
        }
        .padding(.top, 8)
    }

    private var interestGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(HuddleInterest.all, id: \.self) { option in
                let selected = draft.interests.contains(option)
                Button(option) {
                    if selected {
                        draft.interests.remove(option)
                    } else {
                        draft.interests.insert(option)
                    }
                }
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(selected ? HuddleTheme.orange : HuddleTheme.beige)
                .foregroundStyle(selected ? Color.white : HuddleTheme.ink)
                .clipShape(Capsule())
                .buttonStyle(.plain)
            }
        }
    }

    private var questions: some View {
        VStack(alignment: .leading, spacing: 22) {
            questionGroup(
                title: "Where do you want to spend your time?",
                options: ["Big campus forums", "Small huddles", "Both"],
                selected: { timePlace == $0 },
                choose: { timePlace = $0 }
            )
            questionGroup(
                title: "What are you looking for this semester?",
                options: ["Friends", "Study partners", "Events", "A creative outlet"],
                selected: { lookingFor.contains($0) },
                choose: { option in
                    if lookingFor.contains(option) {
                        lookingFor.remove(option)
                    } else {
                        lookingFor.insert(option)
                    }
                }
            )
            questionGroup(
                title: "How do you like to join in?",
                options: ["Listen first", "Jump into the conversation", "A mix"],
                selected: { joinStyle == $0 },
                choose: { joinStyle = $0 }
            )
        }
    }

    /// One question with beige rows. The chosen row keeps a check on the right.
    /// - Parameters:
    ///   - title: The question shown above the rows.
    ///   - options: The answers a new student can pick.
    ///   - selected: Whether that answer is currently chosen.
    ///   - choose: Stores the tapped answer.
    /// - Returns: The question and its rows.
    private func questionGroup(
        title: String,
        options: [String],
        selected: @escaping (String) -> Bool,
        choose: @escaping (String) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.body.weight(.semibold))
            ForEach(options, id: \.self) { option in
                Button {
                    choose(option)
                } label: {
                    HStack {
                        Text(option)
                        Spacer()
                        if selected(option) {
                            Image(systemName: "checkmark")
                                .font(.body.weight(.semibold))
                        }
                    }
                    .font(.body)
                    .foregroundStyle(HuddleTheme.ink)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .background(HuddleTheme.beige, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// Closes the keyboard first so the typed name and username are saved, then moves on.
    private func continueForward() {
        focusedField = nil
        DispatchQueue.main.async {
            advance()
        }
    }

    /// Moves through profile, interests, and questions, then saves them.
    private func advance() {
        draft.firstName = draft.firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.username = draft.username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canContinue else {
            formNote = missingAnswer
            return
        }
        formNote = ""
        if step < 3 {
            step += 1
            return
        }
        applyAnswers()
        busy = true
        Task {
            let saved = await session.saveProfile(draft, photoData: photoData)
            busy = false
            if !saved { return }
        }
    }

    /// Explains which answer is still needed on this step.
    private var missingAnswer: String {
        switch step {
        case 1:
            draft.firstName.isEmpty
                ? "Add your first name to continue."
                : "Use a username with 3 to 24 letters or numbers."
        case 2:
            "Pick at least one interest to continue."
        default:
            "Answer each question to enter campus."
        }
    }

    /// Copies the three answers onto the profile so suggestions can use them.
    private func applyAnswers() {
        draft.goals = lookingFor.union([timePlace, joinStyle])
        if lookingFor.contains("Study partners") {
            draft.interests.insert("Study")
        }
        if lookingFor.contains("Events") {
            draft.interests.insert("Campus life")
        }
        if lookingFor.contains("A creative outlet") {
            draft.interests.insert("Art")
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
