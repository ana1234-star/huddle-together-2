import SwiftUI

struct WeeklyChallengeView: View {
    let huddle: Huddle
    @Binding var data: LocalData
    @EnvironmentObject private var session: HuddleSession
    @State private var contribution = ""
    @State private var activity = ""
    @State private var feedback = ""
    @State private var weekID = GrowthRules.weekID()
    @Environment(\.scenePhase) private var scenePhase

    var week: WeeklyParticipation {
        data.growth[huddle.id]?.weeks[weekID] ?? WeeklyParticipation()
    }
    var didContribute: Bool { week.challenges[LocalData.localMemberID] != nil }
    var didActivity: Bool { week.activities[LocalData.localMemberID] != nil }
    var isJoined: Bool { data.joined.contains(huddle.id) }
    var challengePeople: [PublicMember] { session.members(for: huddle.id) }
    var sharedContributionCount: Int {
        challengePeople.isEmpty ? week.challenges.count : challengePeople.filter(\.contributedThisWeek).count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text(huddle.name).font(.caption.bold()).foregroundStyle(HuddleTheme.orange)
                Text(huddle.challengeTitle).font(.title2)
                Text(huddle.challengeDescription).font(.subheadline).foregroundStyle(HuddleTheme.muted)
                Text("This week · \(weekID) · Resets Monday (UTC)").font(.caption2)
                GrowthCard(huddle: huddle, growth: data.growth[huddle.id] ?? GrowthState())
                ChallengeParticipationView(count: sharedContributionCount,
                                           total: max(data.displayedCount(for: huddle), 1),
                                           contributed: didContribute, avatar: data.profile.avatar ?? 0,
                                           people: challengePeople)
                if isJoined {
                    ContributionForm(title: "Your weekly contribution", placeholder: "Share your experience…",
                                     submitted: week.challenges[LocalData.localMemberID],
                                     text: $contribution, buttonTitle: "Share contribution · +5") {
                        let text = contribution
                        Task {
                            let earned = await session.contribute(text, in: huddle, challenge: true)
                            weekID = GrowthRules.weekID()
                            feedback = earned > 0 ? "Thanks for sharing! Our sprout earned \(earned) points." : "Try a new contribution. Repeated text cannot earn points."
                            if earned > 0 { contribution = "" }
                        }
                    }
                    ContributionForm(title: "A little activity together",
                                     placeholder: "Tell us about a related activity you tried…",
                                     submitted: week.activities[LocalData.localMemberID],
                                     text: $activity, buttonTitle: "Share an activity · +3") {
                        let text = activity
                        Task {
                            let earned = await session.contribute(text, in: huddle, challenge: false)
                            weekID = GrowthRules.weekID()
                            feedback = earned > 0 ? "Your activity added \(earned) growth points." : "Try a different reflection. Repeated text cannot earn points."
                            if earned > 0 { activity = "" }
                        }
                    }
                } else {
                    NoteView(text: "Join this Huddle to share a contribution.")
                    NavigationLink { HuddleDetailView(huddle: huddle, data: $data) } label: {
                        PrimaryLabel(title: "View Huddle & join")
                    }
                }
                if !feedback.isEmpty { Text(feedback).font(.caption).foregroundStyle(HuddleTheme.orange) }
                NoteView(text: "Contributions are shared with this huddle. Regular conversations also help the mascot grow. Never share contact details or exact locations.")
            }.padding(24)
        }
        .navigationTitle("Weekly challenge").huddleScreen()
        .onAppear { weekID = GrowthRules.weekID() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { weekID = GrowthRules.weekID() }
        }
    }
}

struct ChallengeParticipationView: View {
    let count: Int
    let total: Int
    let contributed: Bool
    let avatar: Int
    var people: [PublicMember] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Growing together").font(.headline)
            ProgressView(value: Double(count), total: Double(max(total, 1))).tint(HuddleTheme.orange)
            Text("\(count) of \(total) members contributed this week").font(.caption)
            HStack(spacing: 6) {
                ForEach(people) { person in
                    AvatarView(index: person.avatar, size: 32)
                        .opacity(person.contributedThisWeek ? 1 : 0.45)
                }
                if contributed { AvatarView(index: avatar, size: 32) }
            }
            Text("Faded avatars have not shared a challenge this week.")
                .font(.caption2).foregroundStyle(HuddleTheme.muted)
        }.huddleCard()
    }
}

struct ContributionForm: View {
    let title: String
    let placeholder: String
    let submitted: String?
    @Binding var text: String
    let buttonTitle: String
    let submit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.headline)
            if let submitted {
                Label("Shared this week", systemImage: "checkmark.circle").foregroundStyle(HuddleTheme.orange)
                Text(submitted).font(.subheadline)
                Text("Thank you. There’s no need to do more to belong.").font(.caption)
            } else {
                TextField(placeholder, text: $text, axis: .vertical).lineLimit(3...6)
                    .padding(14).background(HuddleTheme.cream, in: RoundedRectangle(cornerRadius: 14))
                    .onChange(of: text) { _, value in
                        if value.count > 2000 { text = String(value.prefix(2000)) }
                    }
                Text("At least 12 characters and 3 different words. One reward per week.")
                    .font(.caption2).foregroundStyle(HuddleTheme.muted)
                Button(action: submit) { PrimaryLabel(title: buttonTitle, icon: "leaf") }
                    .disabled(!GrowthRules.qualifies(text)).opacity(GrowthRules.qualifies(text) ? 1 : 0.45)
            }
        }.huddleCard()
    }
}

struct ChallengePreview: View {
    let huddle: Huddle
    @Binding var data: LocalData

    var body: some View {
        NavigationLink { WeeklyChallengeView(huddle: huddle, data: $data) } label: {
            VStack(alignment: .leading, spacing: 10) {
                Label("Weekly Huddle Challenge", systemImage: "calendar").font(.caption.bold())
                    .foregroundStyle(HuddleTheme.orange)
                Text(huddle.challengeTitle).font(.headline)
                Text(huddle.challengeDescription).font(.caption).foregroundStyle(HuddleTheme.muted)
                Label("View challenge", systemImage: "arrow.right").font(.caption)
            }.frame(maxWidth: .infinity, alignment: .leading).huddleCard(fill: HuddleTheme.pale)
        }.buttonStyle(.plain)
    }
}
