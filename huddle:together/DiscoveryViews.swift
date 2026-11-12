import SwiftUI

struct HomeView: View {
    @Binding var data: LocalData
    var recommendations: [Huddle] { Array(Huddle.recommended(for: data).prefix(3)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("HUDDLE IN").font(.caption2.bold()).foregroundStyle(HuddleTheme.orange)
                        Text("Hi, \(data.profile.username)").font(.title2)
                    }
                    Spacer()
                    AvatarView(index: data.profile.avatar ?? 0, size: 46)
                }
                if !data.profile.isValid {
                    NoteView(text: "Our interests and username rules have changed. Visit Profile → Edit profile to review your choices.")
                }
                HomeInvitation(data: $data)
                HStack {
                    Text("Recommended").font(.headline)
                    Spacer()
                    NavigationLink("See all") { DiscoverView(data: $data) }.font(.caption)
                }
                if recommendations.isEmpty {
                    NoteView(text: "You’ve joined every sample huddle! Open Huddles to start a demo conversation.")
                }
                ForEach(recommendations) { huddle in
                    HuddleCard(huddle: huddle, data: $data)
                }
            }.padding(24)
        }.huddleScreen()
    }
}

struct HomeInvitation: View {
    @Binding var data: LocalData
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Your next huddle.").font(.title2.weight(.semibold))
                    Text("Groups based on your interests.").font(.caption).foregroundStyle(HuddleTheme.muted)
                }
                Spacer()
                MascotView(theme: Huddle.recommended(for: data).first?.id ?? "exploring", size: 72)
            }
            NavigationLink { MatchView(data: $data) } label: {
                PrimaryLabel(title: "Find My Huddle", icon: "shuffle")
            }
            Text("You choose when to join.").font(.caption2).foregroundStyle(HuddleTheme.muted)
                .frame(maxWidth: .infinity)
        }.huddleCard(fill: HuddleTheme.pale)
    }
}

struct HuddleCard: View {
    let huddle: Huddle
    @Binding var data: LocalData

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            NavigationLink { HuddleDetailView(huddle: huddle, data: $data) } label: {
                HStack(spacing: 12) {
                    MascotView(theme: huddle.id, level: (data.growth[huddle.id] ?? GrowthState()).level, size: 66)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(huddle.name).font(.headline)
                        Text("\(huddle.memberCount + (data.joined.contains(huddle.id) ? 1 : 0)) of \(huddle.capacity) members")
                            .font(.caption).foregroundStyle(HuddleTheme.muted)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption)
                }
            }.buttonStyle(.plain)
            Text(huddle.description).font(.subheadline).foregroundStyle(HuddleTheme.muted)
            InterestTags(interests: huddle.interests)
            Text("Level \((data.growth[huddle.id] ?? GrowthState()).level) · \((data.growth[huddle.id] ?? GrowthState()).stage)")
                .font(.caption2).foregroundStyle(HuddleTheme.muted)
            HStack {
                HStack(spacing: -4) {
                    ForEach(0..<3, id: \.self) { index in AvatarView(index: index, size: 25) }
                }.accessibilityLabel("Sample members")
                Spacer()
                if data.joined.contains(huddle.id) {
                    NavigationLink("Open chat") { ConversationView(huddle: huddle, data: $data) }
                        .font(.caption.bold())
                } else {
                    NavigationLink { HuddleDetailView(huddle: huddle, data: $data) } label: {
                        Text("Join Huddle").font(.caption.bold()).foregroundStyle(.white)
                            .padding(.horizontal, 18).padding(.vertical, 10)
                            .background(HuddleTheme.orange, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
        }.huddleCard()
    }
}

struct DiscoverView: View {
    @Binding var data: LocalData
    @State private var search = ""
    @State private var filter = "For you"

    var results: [Huddle] {
        Huddle.samples.filter { huddle in
            let matchesSearch = search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || (huddle.name + " " + huddle.description + " " + huddle.interests.joined(separator: " "))
                    .localizedCaseInsensitiveContains(search.trimmingCharacters(in: .whitespacesAndNewlines))
            return matchesSearch && (filter == "For you" || huddle.interests.contains(filter))
        }.sorted {
            let first = $0.score(for: data.profile)
            let second = $1.score(for: data.profile)
            return first == second ? $0.id < $1.id : first > second
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Five little communities. Room to belong.").font(.subheadline).foregroundStyle(HuddleTheme.muted)
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(HuddleTheme.orange)
                    TextField("Search groups", text: $search).autocorrectionDisabled()
                        .accessibilityLabel("Search groups")
                    if !search.isEmpty {
                        Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .accessibilityLabel("Clear search")
                    }
                }.padding(14).background(.white, in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(HuddleTheme.border, lineWidth: 1))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(["For you"] + Interest.all.map(\.name), id: \.self) { name in
                            Button { filter = name } label: {
                                Text(name).font(.caption).padding(.horizontal, 13).padding(.vertical, 9)
                                    .foregroundStyle(filter == name ? .white : HuddleTheme.forest)
                                    .background(filter == name ? HuddleTheme.orange : HuddleTheme.pale, in: Capsule())
                            }.accessibilityAddTraits(filter == name ? .isSelected : [])
                        }
                    }
                }
                if results.isEmpty {
                    ContentUnavailableView("No huddles found", systemImage: "magnifyingglass", description: Text("Try another search or interest."))
                }
                ForEach(results) { huddle in HuddleCard(huddle: huddle, data: $data) }
                NavigationLink { MatchView(data: $data) } label: {
                    Label("Try a random match →", systemImage: "shuffle").font(.subheadline)
                }
            }.padding(24)
        }.navigationTitle("Discover").huddleScreen()
    }
}

struct MatchView: View {
    @Binding var data: LocalData
    @State private var suggestedID: String?
    var candidates: [Huddle] { Huddle.recommended(for: data) }
    var suggestion: Huddle? { candidates.first(where: { $0.id == suggestedID }) ?? candidates.first }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("Your match").font(.largeTitle)
                Text("Picked from groups sharing your interests and goals.")
                    .font(.subheadline).foregroundStyle(HuddleTheme.muted)
                if let huddle = suggestion {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("SUGGESTED HUDDLE").font(.caption2.bold()).foregroundStyle(HuddleTheme.orange)
                        HuddleCard(huddle: huddle, data: $data)
                        MatchExplanation(huddle: huddle, profile: data.profile)
                    }
                    NavigationLink { HuddleDetailView(huddle: huddle, data: $data) } label: {
                        PrimaryLabel(title: "Join Huddle")
                    }
                    Button {
                        // Prefer related groups, but always show a different option when possible.
                        let alternatives = candidates.filter { $0.id != huddle.id }
                        let related = alternatives.filter { $0.score(for: data.profile) > 0 }
                        suggestedID = (related.isEmpty ? alternatives : related).randomElement()?.id
                    } label: {
                        PrimaryLabel(title: "Shuffle", icon: "shuffle", yellow: true)
                    }.disabled(candidates.count < 2).opacity(candidates.count < 2 ? 0.45 : 1)
                } else {
                    ContentUnavailableView("You’re all caught up", systemImage: "person.3", description: Text("You’ve joined all the sample huddles. Visit Huddles to open a conversation."))
                }
                NoteView(text: "Join when ready. This is a local demo; no profile or message is sent to other people.")
            }.padding(24)
        }.navigationTitle("Find My Huddle").huddleScreen()
    }
}

struct MatchExplanation: View {
    let huddle: Huddle
    let profile: UserProfile
    var sharedInterests: [String] { huddle.interests.filter { profile.interests.contains($0) } }
    var sharedGoals: [String] { huddle.goals.filter { profile.goals.contains($0) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(sharedInterests.isEmpty ? "Something new to explore" : "You both enjoy " + sharedInterests.joined(separator: ", ") + ".")
            if !sharedGoals.isEmpty {
                Text("Shared goals: " + sharedGoals.joined(separator: " · "))
            } else {
                Text("A chance to connect beyond your usual circle.")
            }
        }.font(.subheadline).foregroundStyle(HuddleTheme.muted)
    }
}
