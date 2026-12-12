import SwiftUI

/// Browses campus forums and editorial prompts.
struct DiscoverView: View {
    @EnvironmentObject private var communities: CommunityDirectory
    @EnvironmentObject private var session: HuddleSession
    @State private var search = ""
    @State private var openForumID: UUID?
    @State private var creatingForum = false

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
                VStack(alignment: .leading, spacing: 16) {
                    header
                    forumSections
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 12)
            }
            .huddleScreen()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $openForumID) { forumID in
                ForumDetailView(forumID: forumID)
            }
        }
        .refreshable { await communities.refresh() }
        .sheet(isPresented: $creatingForum) {
            CreateForumView { createdID in
                openForumID = createdID
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                Text("Discover")
                    .font(HuddleTheme.title)
                Spacer()
                Button {
                    creatingForum = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(HuddleTheme.ink)
                }
                .accessibilityLabel("Create a forum")
            }
            Text("your campus, in conversation")
                .font(.subheadline)
                .foregroundStyle(HuddleTheme.ink.opacity(0.85))
            HuddleSearchField(prompt: "Search forums or huddle:music", text: $search)
                .padding(.top, 8)
            if let forumStatus = communities.forumStatus {
                Text(forumStatus)
                    .font(.subheadline)
                    .foregroundStyle(HuddleTheme.orange)
            }
        }
    }

    @ViewBuilder
    private var forumSections: some View {
        let matched = communities.recommendedForums(matching: session.profile.interests)
            .filter { visibleForums.contains($0) }
        let shown = matched.isEmpty ? visibleForums : matched
        if shown.isEmpty {
            Text(communities.forums.isEmpty ? "No forums yet. Use the plus to publish one." : "No matching forum.")
                .font(.subheadline)
                .foregroundStyle(HuddleTheme.muted)
        } else {
            HuddleSectionHeader(title: "Recommended")
                .padding(.top, 8)
            forumList(shown)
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
}
