import SwiftUI

/// Browses, joins, and leaves the Huddles stored in Supabase.
struct HuddlesView: View {
    @EnvironmentObject private var communities: CommunityDirectory
    @EnvironmentObject private var session: HuddleSession
    @State private var search = ""
    @State private var category: String?
    @State private var busyID: String?
    @State private var openHuddleID: String?
    @State private var inviteText = ""
    @State private var showingInvite = false

    private var visibleHuddles: [CampusHuddle] {
        communities.filteredHuddles(search: search, category: category)
    }

    var body: some View {
        NavigationStack {
            huddleList
                .navigationDestination(item: $openHuddleID) { huddleID in
                    HuddleConversationView(huddleID: huddleID)
                }
        }
        .task(id: communities.pendingInviteID) {
            await openPendingInvite()
        }
        .sheet(isPresented: $showingInvite) {
            inviteSheet
        }
    }

    private var huddleList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Huddles")
                    .font(HuddleTheme.title)
                Text("Smaller than a forum. Suggestions stay suggestions until you join.")
                    .font(HuddleTheme.body)
                    .foregroundStyle(HuddleTheme.muted)
                HuddleSearchField(prompt: "Invitation code", text: $inviteText)
                Button("Join with code") {
                    Task { await joinFromInvite() }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(HuddleTheme.ink)
                HuddleSearchField(prompt: "Search Huddles", text: $search)
                if let statusMessage = communities.statusMessage {
                    Text(statusMessage)
                        .font(.subheadline)
                        .foregroundStyle(HuddleTheme.orange)
                }
                HuddleSectionHeader(title: "Your huddles")
                if communities.joinedHuddles.isEmpty {
                    Text("You have not joined a huddle yet.")
                        .foregroundStyle(HuddleTheme.muted)
                } else {
                    ForEach(communities.joinedHuddles) { huddle in
                        huddleCard(huddle)
                    }
                }
                if showingCurated {
                    HuddleSectionHeader(title: "Suggested for you")
                    if communities.discoverableHuddles.isEmpty {
                        Text("Suggestions appear after Huddles load.")
                            .foregroundStyle(HuddleTheme.muted)
                    } else {
                        ForEach(communities.discoverableHuddles) { huddle in
                            huddleCard(huddle)
                        }
                    }
                    let recommended = communities.recommendedHuddles(matching: session.profile.interests)
                    if !recommended.isEmpty {
                        HuddleSectionHeader(title: "Matched to your interests")
                        ForEach(recommended) { huddle in
                            huddleCard(huddle)
                        }
                    }
                }
                Button("Show me another suggestion") {
                    communities.highlightRandomHuddle()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(HuddleTheme.orange)
                categoryChips
                if showingCurated && !communities.joinedHuddles.isEmpty {
                    weekSection
                }
                HuddleSectionHeader(title: category ?? "All Huddles")
                if communities.isLoading && communities.huddles.isEmpty {
                    ProgressView("Loading Huddles")
                } else if visibleHuddles.isEmpty {
                    HuddleEmptyState(
                        title: "No Huddle in this list",
                        message: category == nil
                            ? "There are no matching Huddles in the database."
                            : "No \(category ?? "selected") Huddle exists yet. This category is only a filter, not a made-up group."
                    )
                } else {
                    ForEach(visibleHuddles) { huddle in
                        huddleCard(huddle)
                    }
                }
            }
            .padding(24)
        }
        .huddleScreen()
        .refreshable { await communities.refresh() }
    }

    private var weekSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HuddleSectionHeader(
                title: "This week",
                detail: "One vote for a Huddle you joined. Totals are real votes, and no student is ranked."
            )
            ForEach(communities.joinedHuddles) { huddle in
                let total = communities.weekVotes.first { $0.huddleID == huddle.id }
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(huddle.name).font(.headline)
                        Text(voteLabel(total?.voteCount ?? 0))
                            .font(.caption)
                            .foregroundStyle(HuddleTheme.muted)
                    }
                    Spacer()
                    Button(total?.voted == true ? "Your vote" : "Vote") {
                        Task { _ = await communities.vote(for: huddle.id) }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(HuddleTheme.orange)
                }
                .padding(14)
                .background(HuddleTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }

    /// A count of real weekly votes.
    /// - Parameter count: Votes saved this week.
    /// - Returns: A short label.
    private func voteLabel(_ count: Int) -> String {
        switch count {
        case 0: "No votes yet"
        case 1: "1 vote"
        default: "\(count) votes"
        }
    }

    private var inviteSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("Paste a Huddle invite link, or type the Huddle name.")
                    .foregroundStyle(HuddleTheme.muted)
                TextField("Invite link", text: $inviteText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .huddleField()
                HuddleButton(title: "Join") {
                    Task { await joinFromInvite() }
                }
                .disabled(inviteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Spacer()
            }
            .padding(24)
            .huddleScreen()
            .navigationTitle("Invite")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { showingInvite = false }
                }
            }
        }
    }

    private func openPendingInvite() async {
        guard let huddleID = communities.pendingInviteID else { return }
        communities.pendingInviteID = nil
        await communities.join(id: huddleID)
        openHuddleID = huddleID
    }

    private func joinFromInvite() async {
        guard let huddleID = HuddleInvite.id(from: inviteText, huddles: communities.huddles) else {
            communities.statusMessage = "That invite does not match a Huddle."
            return
        }
        await communities.join(id: huddleID)
        inviteText = ""
        showingInvite = false
        openHuddleID = huddleID
    }

    private var showingCurated: Bool {
        search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && category == nil
    }

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                categoryChip("All", selected: category == nil) { category = nil }
                ForEach(HuddleCategory.all, id: \.self) { name in
                    categoryChip(name, selected: category == name) { category = name }
                }
            }
        }
    }

    /// One category filter.
    /// - Parameters:
    ///   - title: The category name.
    ///   - selected: Whether this chip is the active filter.
    ///   - action: Selects or clears the category.
    /// - Returns: A capsule button.
    private func categoryChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(selected ? HuddleTheme.orange : HuddleTheme.beige)
            .foregroundStyle(selected ? Color.white : HuddleTheme.ink)
            .clipShape(Capsule())
    }

    private func huddleCard(_ huddle: CampusHuddle) -> some View {
        HuddleCommunityCard(
            huddle: huddle,
            highlighted: communities.highlightedHuddleID == huddle.id,
            onOpen: { openHuddleID = huddle.id }
        ) {
            guard busyID == nil else { return }
            busyID = huddle.id
            Task {
                if huddle.joined {
                    await communities.leave(id: huddle.id)
                } else {
                    await communities.join(id: huddle.id)
                }
                busyID = nil
            }
        }
    }
}
