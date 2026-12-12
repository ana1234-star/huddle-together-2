import SwiftUI

/// Shows real activity from Huddles the student has joined.
struct HomeView: View {
    @EnvironmentObject private var session: HuddleSession
    @EnvironmentObject private var communities: CommunityDirectory
    @EnvironmentObject private var tabs: TabRouter
    @State private var openPromptID: String?
    @State private var openForumID: UUID?
    @State private var openHuddleID: String?

    var body: some View {
        NavigationStack {
            homeFeed
                .navigationDestination(item: $openForumID) { forumID in
                    ForumDetailView(forumID: forumID)
                }
                .navigationDestination(item: $openHuddleID) { huddleID in
                    HuddleConversationView(huddleID: huddleID)
                }
                .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var homeFeed: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 12) {
                    Text("Welcome back.")
                        .font(HuddleTheme.title)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 8)
                    ProfileCornerButton()
                    Button {
                        tabs.tab = .profile
                    } label: {
                        Image(systemName: "bell")
                            .font(.title3)
                            .foregroundStyle(HuddleTheme.ink)
                    }
                    .accessibilityLabel("Notification settings")
                }
                if !session.profile.username.isEmpty {
                    Text(session.profile.username)
                        .font(.subheadline)
                        .foregroundStyle(HuddleTheme.muted)
                        .padding(.top, -6)
                }
                Text("Posts in forums and huddles stay anonymous on Discover. Names stay inside a huddle when you allow it.")
                    .font(.subheadline)
                    .foregroundStyle(HuddleTheme.ink.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
                starterSection
                if wantsForums {
                    let forums = suggestedForums
                    if !forums.isEmpty {
                        HuddleSectionHeader(title: "Forums for you")
                        ForEach(forums) { forum in
                            ForumPreviewCard(forum: forum) {
                                openForumID = forum.id
                            } onJoin: {
                                Task {
                                    if forum.joined {
                                        await communities.leaveForum(id: forum.id)
                                    } else {
                                        await communities.joinForum(id: forum.id)
                                    }
                                }
                            }
                        }
                    }
                }
                if wantsHuddles {
                    let huddles = suggestedHuddles
                    if !huddles.isEmpty {
                        HuddleSectionHeader(title: "Huddles for you")
                        ForEach(huddles) { huddle in
                            HuddleCommunityCard(
                                huddle: huddle,
                                onOpen: { openHuddleID = huddle.id },
                                onMembership: {
                                    Task {
                                        if huddle.joined {
                                            await communities.leave(id: huddle.id)
                                        } else {
                                            await communities.join(id: huddle.id)
                                        }
                                    }
                                }
                            )
                        }
                    }
                }
                if !communities.updates.isEmpty {
                    HuddleSectionHeader(title: "Huddle updates")
                    ForEach(communities.updates) { update in
                        updateCard(update)
                    }
                }
                if !communities.releasedResponses.isEmpty {
                    HuddleSectionHeader(title: "Anonymous Huddle responses")
                    ForEach(communities.releasedResponses) { response in
                        ReleasedResponseCard(response: response)
                    }
                }
                if !communities.homeForumPosts.isEmpty {
                    HuddleSectionHeader(title: "Forum posts")
                    ForEach(communities.homeForumPosts) { post in
                        ForumPostCard(post: post)
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
        }
        .huddleScreen()
        .refreshable { await communities.refresh() }
        .sheet(isPresented: promptSheetPresented) {
            if let openPromptID {
                StarterPromptDetail(promptID: openPromptID)
            }
        }
    }

    private var promptSheetPresented: Binding<Bool> {
        Binding(
            get: { openPromptID != nil },
            set: { if !$0 { openPromptID = nil } }
        )
    }

    @ViewBuilder
    private var starterSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            if communities.prompts.isEmpty {
                Text(communities.promptStatus ?? "Campus prompts will show here.")
                    .font(.subheadline)
                    .foregroundStyle(HuddleTheme.muted)
            } else if chosenPrompts.isEmpty {
                Text("Prompts for the interests you picked will show here.")
                    .font(.subheadline)
                    .foregroundStyle(HuddleTheme.muted)
            } else {
                ForEach(chosenPrompts) { prompt in
                    StarterPromptCard(prompt: prompt) {
                        openPromptID = prompt.id
                    }
                }
            }
        }
    }

    /// Prompts that match the interests saved during setup.
    private var chosenPrompts: [StarterPrompt] {
        let interests = session.profile.interests
        guard !interests.isEmpty else { return communities.prompts }
        return communities.prompts.filter { prompt in
            interests.contains { interest in
                prompt.category.localizedCaseInsensitiveContains(interest)
                    || relatedCategories(for: interest).contains { prompt.category.localizedCaseInsensitiveContains($0) }
            }
        }
    }

    /// Forums that match the interests saved during setup.
    private var suggestedForums: [CampusForum] {
        let matched = communities.recommendedForums(matching: session.profile.interests)
        let source = matched.isEmpty ? [] : matched
        return Array(source.prefix(3))
    }

    /// Huddles that match the interests saved during setup.
    private var suggestedHuddles: [CampusHuddle] {
        let matched = communities.recommendedHuddles(matching: session.profile.interests)
        return Array(matched.prefix(3))
    }

    private var wantsForums: Bool {
        let goals = session.profile.goals
        return goals.isEmpty || goals.contains("Big campus forums") || goals.contains("Both")
    }

    private var wantsHuddles: Bool {
        let goals = session.profile.goals
        return goals.isEmpty || goals.contains("Small huddles") || goals.contains("Both")
    }

    /// Categories a saved interest should also match.
    /// - Parameter interest: An interest chosen on the setup screen.
    /// - Returns: Category words used by campus prompts.
    private func relatedCategories(for interest: String) -> [String] {
        switch interest {
        case "Art": ["Art", "Hobbies"]
        case "Study": ["Study", "College"]
        case "Campus life": ["Campus"]
        default: [interest]
        }
    }

    /// One real Huddle message.
    /// - Parameter update: The message loaded from Supabase.
    /// - Returns: A rounded card.
    private func updateCard(_ update: HuddleUpdate) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(update.huddleName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(HuddleTheme.orange)
            Text(update.text)
                .font(HuddleTheme.body)
            HStack {
                if !update.authorName.isEmpty {
                    Text(update.authorName)
                }
                Spacer()
                if let createdAt = update.createdAt {
                    Text(createdAt, style: .relative)
                }
            }
            .font(.caption)
            .foregroundStyle(HuddleTheme.muted)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HuddleTheme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
