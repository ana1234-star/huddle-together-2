import SwiftUI

/// Browses campus forums and editorial prompts.
struct DiscoverView: View {
    @EnvironmentObject private var communities: CommunityDirectory
    @EnvironmentObject private var session: HuddleSession
    @State private var search = ""
    @State private var openPromptID: String?
    @State private var openForumID: UUID?
    @State private var creatingForum = false

    private var prompts: [StarterPrompt] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return communities.prompts }
        return communities.prompts.filter {
            $0.title.lowercased().contains(query)
                || $0.body.lowercased().contains(query)
                || $0.hashtag.lowercased().contains(query)
                || $0.category.lowercased().contains(query)
        }
    }

    private var visibleForums: [CampusForum] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return communities.forums }
        return communities.forums.filter {
            $0.name.lowercased().contains(query)
                || $0.identifier.lowercased().contains(query)
                || $0.description.lowercased().contains(query)
                || $0.category.lowercased().contains(query)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    forumSections
                    starterSection
                }
                .padding(24)
            }
            .huddleScreen()
            .navigationDestination(item: $openForumID) { forumID in
                ForumDetailView(forumID: forumID)
            }
        }
        .refreshable { await communities.refresh() }
        .sheet(isPresented: promptSheetPresented) {
            if let openPromptID {
                StarterPromptDetail(promptID: openPromptID)
            }
        }
        .sheet(isPresented: $creatingForum) {
            CreateForumView { createdID in
                openForumID = createdID
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                Text("Discover")
                    .font(HuddleTheme.title)
                Spacer()
                Button {
                    creatingForum = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title)
                        .foregroundStyle(HuddleTheme.orange)
                }
                .accessibilityLabel("Create a forum")
            }
            Text("Campus forums you can join. Opening questions are labeled, and posts appear only after a student writes one.")
                .font(HuddleTheme.body)
                .foregroundStyle(HuddleTheme.muted)
            HuddleSearchField(prompt: "Search forums", text: $search)
            if let forumStatus = communities.forumStatus {
                Text(forumStatus)
                    .font(.subheadline)
                    .foregroundStyle(HuddleTheme.orange)
            }
        }
    }

    @ViewBuilder
    private var forumSections: some View {
        let recommended = communities.recommendedForums(matching: session.profile.interests)
            .filter { visibleForums.contains($0) }
        let active = visibleForums.filter { $0.lastActive != nil }.sorted {
            ($0.lastActive ?? .distantPast) > ($1.lastActive ?? .distantPast)
        }
        let popular = visibleForums.filter { $0.memberCount > 0 }.sorted { $0.memberCount > $1.memberCount }
        if visibleForums.isEmpty {
            HuddleEmptyState(
                title: communities.forums.isEmpty ? "No forums yet" : "No matching forum",
                message: communities.forums.isEmpty
                    ? "Use the plus button to publish a forum, or run the forums update so the starter forums appear."
                    : "Try another word."
            )
        } else {
            if search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !recommended.isEmpty {
                HuddleSectionHeader(title: "Recommended", detail: "Matched to your interests. Joining is up to you.")
                forumList(recommended)
            }
            if !popular.isEmpty {
                HuddleSectionHeader(title: "Popular", detail: "Sorted by students who have actually joined.")
                forumList(popular)
            }
            if !active.isEmpty {
                HuddleSectionHeader(title: "Recently active", detail: "Forums with a real post.")
                forumList(active)
            }
            HuddleSectionHeader(title: "All forums")
            forumList(visibleForums)
        }
    }

    private func forumList(_ forums: [CampusForum]) -> some View {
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

    @ViewBuilder
    private var starterSection: some View {
        HuddleSectionHeader(
            title: "Conversation starters",
            detail: "Editorial prompts from Huddle. Reply counts stay at zero until a student answers."
        )
        if prompts.isEmpty {
            HuddleEmptyState(
                title: communities.prompts.isEmpty ? "No starters right now" : "No matching topic",
                message: communities.prompts.isEmpty
                    ? (communities.promptStatus ?? "Active prompts from Supabase will show here.")
                    : "Try another word, or clear the search."
            )
        } else {
            ForEach(prompts) { prompt in
                StarterPromptCard(prompt: prompt) {
                    openPromptID = prompt.id
                }
            }
        }
    }

    private var promptSheetPresented: Binding<Bool> {
        Binding(
            get: { openPromptID != nil },
            set: { if !$0 { openPromptID = nil } }
        )
    }
}
