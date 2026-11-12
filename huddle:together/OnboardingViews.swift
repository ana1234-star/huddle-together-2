import SwiftUI

struct WelcomeView: View {
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Label("huddle: together", systemImage: "person.3.sequence")
                        .font(.title3.bold()).padding(.top, 24)
                    Spacer(minLength: 55)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("SMALL GROUPS. REAL CONNECTIONS.")
                            .font(.system(size: 10, weight: .semibold)).foregroundStyle(HuddleTheme.orange)
                        Text("Find your\npeople.").font(.system(size: 44, weight: .regular))
                    }
                    WelcomeIllustration()
                    HStack {
                        Text("✓ 3–15 in a huddle")
                        Spacer()
                        Text("✓ No real names")
                        Spacer()
                        Text("✓ Just friends")
                    }.font(.system(size: 10))
                    Spacer(minLength: 50)
                    NavigationLink(value: 1) { PrimaryLabel(title: "Get started") }
                    Text("A little more space to get to know each other.\nLocal demo · Your information stays on this device.")
                        .font(.caption2).foregroundStyle(HuddleTheme.muted)
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                }
                .padding(24)
                .frame(minHeight: geometry.size.height)
            }
        }
        .huddleScreen()
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct OnboardingView: View {
    let step: Int
    @Binding var data: LocalData
    @Binding var path: [Int]

    var canContinue: Bool {
        switch step {
        case 1: return data.profile.isUsernameValid && data.profile.avatar != nil
        case 2: return !data.profile.interests.isEmpty
        default: return data.profile.isValid
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                StepProgress(step: step)
                if step == 1 {
                    Text("Create your profile").font(.title2)
                    Text("Choose a username and avatar.").font(.subheadline).foregroundStyle(HuddleTheme.muted)
                    ProfileFields(profile: $data.profile)
                    NoteView(text: "Keep your real name, school, contact details and exact location private.")
                } else if step == 2 {
                    Text("What do you like?").font(.title2.bold())
                    Text("Pick one or more interests.").font(.subheadline).foregroundStyle(HuddleTheme.muted)
                    InterestPicker(selection: $data.profile.interests)
                    NoteView(text: "Edit your interests anytime.")
                } else {
                    Text("What are you here for?").font(.title2)
                    Text("Select all that apply.").font(.subheadline).foregroundStyle(HuddleTheme.muted)
                    GoalPicker(selection: $data.profile.goals)
                    NoteView(text: "Friendship only. No swiping or follower counts.")
                }
            }.padding(24)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                if step > 1 {
                    Text("\(step == 2 ? data.profile.interests.count : data.profile.goals.count) selected")
                        .font(.caption).foregroundStyle(HuddleTheme.orange)
                }
                Button {
                    if step < 3 {
                        path.append(step + 1)
                    } else {
                        data.profile.username = data.profile.username.trimmingCharacters(in: .whitespacesAndNewlines)
                        data.completedOnboarding = true
                    }
                } label: {
                    PrimaryLabel(title: step == 3 ? "Find my huddle" : "Continue")
                        .opacity(canContinue ? 1 : 0.45)
                }.disabled(!canContinue)
            }.padding(24).background(HuddleTheme.cream)
        }
        .toolbar(.visible, for: .navigationBar)
        .navigationTitle(step == 1 ? "Profile setup" : step == 2 ? "Interests" : "Connection goals")
        .huddleScreen()
    }
}

struct StepProgress: View {
    let step: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(1...3, id: \.self) { number in
                    Capsule().fill(number <= step ? HuddleTheme.orange : HuddleTheme.border)
                        .frame(height: 4)
                }
            }
            Text("STEP \(step) OF 3").font(.system(size: 10, weight: .semibold))
                .foregroundStyle(HuddleTheme.orange)
        }
    }
}

struct ProfileFields: View {
    @Binding var profile: UserProfile
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(spacing: 14) {
                if let avatar = profile.avatar {
                    AvatarView(index: avatar, size: 78)
                } else {
                    Image(systemName: "person.crop.circle.badge.plus")
                        .font(.system(size: 56, weight: .ultraLight))
                        .foregroundStyle(HuddleTheme.orange).frame(height: 78)
                }
                HStack(spacing: 16) {
                    ForEach(0..<4, id: \.self) { index in
                        Button { profile.avatar = index } label: {
                            AvatarView(index: index, size: 43)
                                .padding(4)
                                .overlay(RoundedRectangle(cornerRadius: 20)
                                    .stroke(profile.avatar == index ? HuddleTheme.orange : .clear, lineWidth: 2))
                        }
                        .accessibilityLabel("Choose avatar \(index + 1)")
                        .accessibilityAddTraits(profile.avatar == index ? .isSelected : [])
                    }
                }
                Text("Choose an avatar").font(.caption).foregroundStyle(HuddleTheme.muted)
            }.frame(maxWidth: .infinity)
            Text("Creative username").font(.subheadline)
            Text("Choose a creative username, not your real name.").font(.caption).foregroundStyle(HuddleTheme.muted)
            Text("Try a combination like CozySprout or MelodyFox.").font(.caption).foregroundStyle(HuddleTheme.muted)
            TextField("Your username", text: $profile.username)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .padding(14).background(.white, in: RoundedRectangle(cornerRadius: 13))
                .overlay(RoundedRectangle(cornerRadius: 13).stroke(HuddleTheme.border, lineWidth: 1))
                .onChange(of: profile.username) { _, value in
                    if value.count > 24 { profile.username = String(value.prefix(24)) }
                }
            Text("3–24 letters, numbers, or underscores. No spaces.")
                .font(.caption).foregroundStyle(HuddleTheme.muted)
            if !profile.username.isEmpty && !profile.isUsernameValid {
                Text("Use 3–24 characters: A–Z, a–z, 0–9, or _.")
                    .font(.caption).foregroundStyle(HuddleTheme.orange)
            }
            Text("Bio · optional").font(.subheadline)
            TextField("A little about you", text: $profile.bio, axis: .vertical)
                .lineLimit(3...5).padding(14)
                .background(.white, in: RoundedRectangle(cornerRadius: 13))
                .overlay(RoundedRectangle(cornerRadius: 13).stroke(HuddleTheme.border, lineWidth: 1))
                .onChange(of: profile.bio) { _, value in
                    if value.count > 300 { profile.bio = String(value.prefix(300)) }
                }
        }
    }
}

struct InterestPicker: View {
    @Binding var selection: Set<String>
    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            ForEach(Interest.all) { interest in
                let selected = selection.contains(interest.name)
                Button {
                    if selected { selection.remove(interest.name) } else { selection.insert(interest.name) }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: interest.icon).foregroundStyle(HuddleTheme.orange)
                        Text(interest.name).font(.caption)
                        Spacer(minLength: 0)
                        if selected { Image(systemName: "checkmark").font(.caption2).foregroundStyle(HuddleTheme.orange) }
                    }
                    .frame(minHeight: 34).padding(12)
                    .background(selected ? HuddleTheme.pale : HuddleTheme.cream, in: RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(selected ? HuddleTheme.orange : HuddleTheme.border, lineWidth: 1))
                }.buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

struct GoalPicker: View {
    @Binding var selection: Set<String>
    var body: some View {
        VStack(spacing: 12) {
            ForEach(ConnectionGoal.all) { goal in
                let selected = selection.contains(goal.name)
                Button {
                    if selected { selection.remove(goal.name) } else { selection.insert(goal.name) }
                } label: {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: goal.icon).foregroundStyle(HuddleTheme.orange)
                            Text(goal.name).font(.subheadline.weight(.medium))
                            Spacer()
                            Image(systemName: selected ? "checkmark.square.fill" : "square")
                                .foregroundStyle(selected ? HuddleTheme.orange : HuddleTheme.border)
                        }
                        Text(goal.subtitle).font(.caption).foregroundStyle(HuddleTheme.muted)
                    }
                    .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                    .background(selected ? HuddleTheme.pale : .white, in: RoundedRectangle(cornerRadius: 20))
                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(selected ? HuddleTheme.orange : HuddleTheme.border, lineWidth: 1))
                }.buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}
