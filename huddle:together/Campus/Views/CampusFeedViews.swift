import SwiftUI

/// Home shows the communities a student has joined, plus yesterday's anonymous prompt answers.
struct HomeFeedView: View {
    @Environment(CampusStore.self) private var store
    @State private var openedForumID: UUID?
    @State private var openedPost: OpenedConversation?
    @State private var showsNotices = false
    @State private var sharePostID: UUID?
    @State private var reportPostID: UUID?
    @State private var formError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Welcome back.")
                            .font(CampusTheme.screenTitle)
                            .foregroundStyle(CampusTheme.ink)
                        Text(store.currentStudent?.firstName ?? "your campus, in conversation")
                            .font(CampusTheme.body)
                            .foregroundStyle(CampusTheme.secondary)
                    }
                    Spacer()
                    Button { store.select(tab: .profile) } label: {
                        ProfileAvatar(
                            imageData: store.currentStudent?.profileImageData,
                            name: store.currentStudent?.firstName ?? "",
                            size: 36
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open profile")
                    Button { showsNotices = true } label: {
                        Image(systemName: "bell")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(CampusTheme.ink)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Notifications")
                }
                Text("Posts in forums and huddles stay anonymous on Discover. Names stay inside a huddle when you allow it.")
                    .font(.system(size: 13))
                    .foregroundStyle(CampusTheme.secondary)
                if store.homePosts().isEmpty {
                    Text("Join a forum or huddle and this feed fills with their conversations.")
                        .font(CampusTheme.body)
                        .foregroundStyle(CampusTheme.ink)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(CampusTheme.card)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                if let formError { Text(formError).foregroundStyle(CampusTheme.danger) }
                ForEach(store.homePosts()) { post in
                    feedCard(post)
                }
            }
            .padding(20)
        }
        .background(CampusTheme.background)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $openedForumID) { forumID in
            ForumDetailView(forumID: forumID)
        }
        .navigationDestination(item: $openedPost) { conversation in
            PostThreadView(postID: conversation.postID, startEditing: conversation.startEditing)
        }
        .sheet(isPresented: Binding(get: { sharePostID != nil }, set: { if $0 == false { sharePostID = nil } })) {
            if let sharePostID {
                HuddleDestinationSheet { huddleID in
                    try store.sharePost(sharePostID, to: huddleID)
                }
            }
        }
        .sheet(isPresented: Binding(get: { reportPostID != nil }, set: { if $0 == false { reportPostID = nil } })) {
            if let reportPostID {
                ReportSheet(draft: ReportDraft(target: .post, id: reportPostID))
            }
        }
        .sheet(isPresented: $showsNotices) {
            NoticeListView()
        }
        .onAppear {
            store.releasePromptResponses()
            store.refreshReminders()
        }
    }

    private func feedCard(_ post: CommunityPost) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                Text(label(for: post))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CampusTheme.orange)
                Spacer(minLength: 8)
                PostOverflowMenu(
                    isAuthor: post.authorID == store.sessionStudentID,
                    canEdit: store.canEditPost(post),
                    onReport: { reportPostID = post.id },
                    onShare: { sharePostID = post.id },
                    onEdit: { openedPost = OpenedConversation(postID: post.id, startEditing: true) },
                    onDelete: {
                        do {
                            try store.deleteOwnPost(post.id)
                            formError = nil
                        } catch {
                            formError = error.localizedDescription
                        }
                    }
                )
            }
            Text(store.displayName(for: post))
                .font(.system(size: 13))
                .foregroundStyle(CampusTheme.secondary)
            if post.imageAssetName != nil || post.imageData != nil {
                ForumArtwork(assetName: post.imageAssetName, imageData: post.imageData, height: 140)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            Text(post.body)
                .font(CampusTheme.body)
                .foregroundStyle(CampusTheme.ink)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture {
                    if let forumID = post.forumID {
                        openedForumID = forumID
                    } else {
                        openedPost = OpenedConversation(postID: post.id, startEditing: false)
                    }
                }
            PostIconBar(
                liked: store.liked(post.id),
                likeCount: store.likeCount(post.id),
                commentCount: store.comments(on: post.id, parentID: nil).count,
                onLike: { store.toggleLike(postID: post.id) },
                onComment: { openedPost = OpenedConversation(postID: post.id, startEditing: false) },
                onShare: { sharePostID = post.id }
            )
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CampusTheme.card)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func label(for post: CommunityPost) -> String {
        if post.isEditorial { return "Campus prompt" }
        if post.origin == .promptShare { return "Anonymous daily prompt" }
        if post.isAnnouncement { return "Announcement" }
        if let forumID = post.forumID, let forum = store.forums.first(where: { $0.id == forumID }) {
            return forum.hashtag
        }
        if let huddleID = post.huddleID, let huddle = store.huddles.first(where: { $0.id == huddleID }) {
            return huddle.name
        }
        return "Campus"
    }
}

struct NoticeListView: View {
    @Environment(CampusStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if store.myNotices().isEmpty {
                        Text("You're caught up. Comments, huddle activity, prompts, and invites show up here.")
                            .font(CampusTheme.body)
                            .foregroundStyle(CampusTheme.secondary)
                    }
                    ForEach(store.myNotices()) { notice in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(notice.title).font(.system(size: 16, weight: .semibold))
                            Text(notice.body).font(CampusTheme.body)
                        }
                        .foregroundStyle(CampusTheme.ink)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(notice.isRead ? CampusTheme.paper : CampusTheme.card)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
                .padding(20)
            }
            .background(CampusTheme.background)
            .navigationTitle("Notifications")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
        .presentationBackground(CampusTheme.background)
        .onAppear { store.markNoticesRead() }
    }
}

/// Discover is the campus forum browser: search, suggestions, and visual previews.
struct CampusDiscoverView: View {
    @Environment(CampusStore.self) private var store
    @State private var query = ""
    @State private var openedForumID: UUID?
    @State private var formError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Discover")
                            .font(CampusTheme.screenTitle)
                            .foregroundStyle(CampusTheme.ink)
                        Text("your campus, in conversation")
                            .font(CampusTheme.body)
                            .foregroundStyle(CampusTheme.secondary)
                    }
                    Spacer()
                    NavigationLink { NewForumView() } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 22, weight: .medium))
                            .foregroundStyle(CampusTheme.ink)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Create a forum")
                }
                TextField("", text: $query, prompt: Text("Search forums or huddle:music").foregroundStyle(CampusTheme.secondary))
                    .beigeField()
                if let formError { Text(formError).foregroundStyle(CampusTheme.danger) }
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    section("Recommended", forums: store.recommendedForums())
                    section("Popular", forums: Array(store.popularForums().prefix(3)))
                    section("Recently active", forums: Array(store.recentForums().prefix(3)))
                } else {
                    section("Results", forums: store.searchForums(query))
                }
            }
            .padding(20)
        }
        .background(CampusTheme.background)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $openedForumID) { forumID in
            ForumDetailView(forumID: forumID)
        }
    }

    private func section(_ title: String, forums: [CampusForum]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 22, weight: .medium, design: .serif))
                .foregroundStyle(CampusTheme.ink)
            if forums.isEmpty {
                Text("Nothing in this row yet.")
                    .foregroundStyle(CampusTheme.secondary)
            }
            ForEach(forums) { forum in
                ForumPreviewCard(
                    forum: forum,
                    memberCount: store.memberCount(forumID: forum.id),
                    featured: store.posts(in: forum.id).first?.body ?? forum.summary,
                    isJoined: store.isForumMember(forum.id),
                    onJoin: { toggle(forum) },
                    onOpen: { openedForumID = forum.id }
                )
            }
        }
    }

    private func toggle(_ forum: CampusForum) {
        do {
            if store.isForumMember(forum.id) {
                store.leaveForum(forum.id)
            } else {
                try store.joinForum(forum.id)
            }
            formError = nil
        } catch {
            formError = error.localizedDescription
        }
    }
}
