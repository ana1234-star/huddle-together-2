import PhotosUI
import SwiftUI
import UIKit

/// A visual forum preview. Counts and activity come from saved rows.
struct ForumPreviewCard: View {
    let forum: CampusForum
    let onOpen: () -> Void
    let onJoin: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            cover
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            HStack(alignment: .center, spacing: 12) {
                Button(action: onOpen) {
                    Text(forum.name)
                        .font(.system(size: 28, weight: .regular, design: .serif))
                        .foregroundStyle(HuddleTheme.ink)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                Button(forum.joined ? "Joined" : "Join Forum", action: onJoin)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(HuddleTheme.orange)
                    .foregroundStyle(Color.white)
                    .clipShape(Capsule())
            }
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(forum.identifier)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(HuddleTheme.orange)
                    Text("\(forum.joined ? "Joined" : "Open to join") · \(forum.category)")
                        .font(.subheadline)
                        .foregroundStyle(HuddleTheme.muted)
                    if !forum.featuredPrompt.isEmpty {
                        Text(forum.featuredPrompt)
                            .font(.body)
                            .foregroundStyle(HuddleTheme.ink)
                            .padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(HuddleTheme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    @ViewBuilder
    private var cover: some View {
        if let coverURL = forum.coverURL {
            AsyncImage(url: coverURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                coverPlaceholder
            }
            .frame(height: 156)
            .frame(maxWidth: .infinity)
            .clipped()
        } else {
            coverPlaceholder
        }
    }

    private var coverPlaceholder: some View {
        LinearGradient(
            colors: [
                Color(red: 0.76, green: 0.58, blue: 0.34),
                Color(red: 0.55, green: 0.38, blue: 0.20)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: 156)
        .frame(maxWidth: .infinity)
    }
}

/// One anonymous forum post with working like, comment, share, and menu actions.
struct ForumPostCard: View {
    @EnvironmentObject private var communities: CommunityDirectory
    let post: ForumPost
    @State private var showingMenu = false
    @State private var showingComments = false
    @State private var showingReport = false
    @State private var showingEdit = false
    @State private var confirmDelete = false
    @State private var confirmBlock = false
    @State private var showingShare = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Anonymous student")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(HuddleTheme.orange)
                Spacer()
                Button {
                    showingMenu = true
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(HuddleTheme.ink)
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel("Post menu")
            }
            if !post.forumName.isEmpty {
                Text(post.forumName)
                    .font(.caption)
                    .foregroundStyle(HuddleTheme.muted)
            }
            Text(post.body)
                .font(HuddleTheme.body)
            if let createdAt = post.createdAt {
                Text(createdAt, style: .relative)
                    .font(.caption)
                    .foregroundStyle(HuddleTheme.muted)
            }
            HStack(spacing: 18) {
                Button {
                    Task { await communities.setLiked(!post.likedByMe, postID: post.id) }
                } label: {
                    actionIcon(post.likedByMe ? "heart.fill" : "heart", count: post.likeCount, tint: post.likedByMe)
                }
                .accessibilityLabel(post.likedByMe ? "Unlike" : "Like")
                Button {
                    showingComments = true
                } label: {
                    actionIcon("bubble.right", count: post.commentCount, tint: false)
                }
                .accessibilityLabel("Comments")
                Button {
                    showingShare = true
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .foregroundStyle(HuddleTheme.muted)
                }
                .accessibilityLabel("Share")
            }
            .font(.body)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HuddleTheme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .blockConfirmation(
            isPresented: $confirmBlock,
            userID: post.authorID,
            subject: "forum_post:\(post.id.uuidString)"
        )
        .confirmationDialog("Post", isPresented: $showingMenu, titleVisibility: .hidden) {
            Button("Report post") { showingReport = true }
            if !post.isMine {
                Button("Block") { confirmBlock = true }
            }
            Button("Share post") { showingShare = true }
            if post.isMine {
                Button("Edit post") { showingEdit = true }
                Button("Delete post", role: .destructive) { confirmDelete = true }
            }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $showingComments) {
            ForumCommentsView(post: post)
        }
        .sheet(isPresented: $showingReport) {
            ReportSheet(subject: "forum_post:\(post.id.uuidString)", title: "Report post")
        }
        .sheet(isPresented: $showingEdit) {
            EditPostSheet(post: post)
        }
        .sheet(isPresented: $showingShare) {
            HuddleShareSheet(text: sharedPostText)
        }
        .alert("Delete post", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete post", role: .destructive) {
                Task { await communities.deletePost(id: post.id) }
            }
        } message: {
            Text("This removes your post from the forum.")
        }
    }

    private func actionIcon(_ name: String, count: Int, tint: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: name)
            if count > 0 {
                Text("\(count)")
                    .font(.caption.weight(.semibold))
            }
        }
        .foregroundStyle(tint ? HuddleTheme.orange : HuddleTheme.muted)
    }

    private var sharedPostText: String {
        let source = post.forumName.isEmpty ? "a forum" : post.forumName
        return "Shared from \(source):\n\(post.body)"
    }
}

/// The inside of one forum: membership, posts, and a composer.
struct ForumDetailView: View {
    @EnvironmentObject private var communities: CommunityDirectory
    let forumID: UUID
    @State private var composing = false
    @State private var reporting = false
    @State private var posts: [ForumPost] = []
    @State private var loadError: String?

    private var forum: CampusForum? {
        communities.forums.first { $0.id == forumID }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let forum {
                    Text(forum.identifier)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(HuddleTheme.orange)
                    Text(forum.description)
                        .foregroundStyle(HuddleTheme.muted)
                    Text(forum.memberLabel)
                        .font(.caption)
                        .foregroundStyle(HuddleTheme.muted)
                    HStack {
                        Button(forum.joined ? "Leave forum" : "Join Forum") {
                            Task {
                                if forum.joined {
                                    await communities.leaveForum(id: forum.id)
                                } else {
                                    await communities.joinForum(id: forum.id)
                                }
                                await loadPosts()
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        Button("Report forum") { reporting = true }
                            .font(.subheadline)
                            .foregroundStyle(HuddleTheme.muted)
                    }
                    if forum.joined {
                        HuddleButton(title: "New post") { composing = true }
                    } else {
                        Text("Join this forum to post. You can still read what is here.")
                            .font(.subheadline)
                            .foregroundStyle(HuddleTheme.muted)
                    }
                }
                if let loadError {
                    Text(loadError)
                        .foregroundStyle(HuddleTheme.orange)
                } else if posts.isEmpty {
                    HuddleEmptyState(
                        title: "No posts yet",
                        message: "Be the first to start a conversation. Posts are shown as anonymous."
                    )
                } else {
                    ForEach(posts) { post in
                        ForumPostCard(post: post)
                    }
                }
            }
            .padding(24)
        }
        .huddleScreen()
        .navigationTitle(forum?.name ?? "Forum")
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadPosts() }
        .onChange(of: communities.blockRevision) { _, _ in
            Task { await loadPosts() }
        }
        .sheet(isPresented: $composing) {
            NewPostSheet(forumID: forumID) {
                Task { await loadPosts() }
            }
        }
        .sheet(isPresented: $reporting) {
            ReportSheet(subject: "forum:\(forumID.uuidString)", title: "Report forum")
        }
    }

    /// Loads the anonymous posts for this forum.
    private func loadPosts() async {
        do {
            posts = try await communities.posts(in: forumID)
            loadError = nil
        } catch {
            loadError = "Posts could not be loaded."
        }
    }
}

/// Explains anonymity, then publishes a post.
struct NewPostSheet: View {
    @EnvironmentObject private var communities: CommunityDirectory
    @Environment(\.dismiss) private var dismiss
    let forumID: UUID
    let onPosted: () -> Void
    @State private var bodyText = ""
    @State private var sending = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Other students will see this as an anonymous post. Huddle still keeps your account on it so you can edit or delete it, and so a report can be reviewed. This is not complete anonymity.")
                        .font(.subheadline)
                        .foregroundStyle(HuddleTheme.muted)
                    TextField("Write a post", text: $bodyText, axis: .vertical)
                        .lineLimit(4...8)
                        .huddleField()
                    HuddleButton(title: "Publish") {
                        sending = true
                        Task {
                            let saved = await communities.publishPost(forumID: forumID, body: bodyText)
                            sending = false
                            if saved {
                                onPosted()
                                dismiss()
                            }
                        }
                    }
                    .disabled(bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || sending)
                }
                .padding(24)
            }
            .huddleScreen()
            .navigationTitle("New post")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}

/// Edits a post the signed-in student wrote.
struct EditPostSheet: View {
    @EnvironmentObject private var communities: CommunityDirectory
    @Environment(\.dismiss) private var dismiss
    let post: ForumPost
    @State private var bodyText = ""
    @State private var sending = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                TextField("Post", text: $bodyText, axis: .vertical)
                    .lineLimit(4...8)
                    .huddleField()
                HuddleButton(title: "Save") {
                    sending = true
                    Task {
                        let saved = await communities.editPost(id: post.id, body: bodyText)
                        sending = false
                        if saved { dismiss() }
                    }
                }
                .disabled(sending)
                Spacer()
            }
            .padding(24)
            .huddleScreen()
            .navigationTitle("Edit post")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .onAppear { bodyText = post.body }
    }
}

/// Comments and replies for one post. Authors are not shown.
struct ForumCommentsView: View {
    @EnvironmentObject private var communities: CommunityDirectory
    let post: ForumPost
    @State private var comments: [ForumComment] = []
    @State private var draft = ""
    @State private var replyParent: UUID?
    @State private var reporting: ForumComment?
    @State private var blocking: ForumComment?
    @State private var editing: ForumComment?
    @State private var errorMessage: String?

    private var topLevel: [ForumComment] {
        comments.filter { $0.parentID == nil }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Comments are anonymous to other students. You can edit or delete a comment you wrote.")
                        .font(.caption)
                        .foregroundStyle(HuddleTheme.muted)
                    if topLevel.isEmpty {
                        HuddleEmptyState(title: "No comments yet", message: "Start the thread. Nobody's name is shown.")
                    }
                    ForEach(topLevel) { comment in
                        commentBlock(comment, nested: false)
                        ForEach(comments.filter { $0.parentID == comment.id }) { reply in
                            commentBlock(reply, nested: true)
                        }
                    }
                    if replyParent != nil {
                        Text("Replying to a comment")
                            .font(.caption)
                            .foregroundStyle(HuddleTheme.orange)
                        Button("Cancel reply") { self.replyParent = nil }
                            .font(.caption)
                    }
                    TextField(replyParent == nil ? "Write a comment" : "Write a reply", text: $draft, axis: .vertical)
                        .lineLimit(2...5)
                        .huddleField()
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(HuddleTheme.orange)
                    }
                    HuddleButton(title: "Post") {
                        Task { await send() }
                    }
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(24)
            }
            .huddleScreen()
            .navigationTitle("Comments")
            .task { await reload() }
            .onChange(of: communities.blockRevision) { _, _ in
                Task { await reload() }
            }
        }
        .blockConfirmation(
            isPresented: Binding(
                get: { blocking != nil },
                set: { if !$0 { blocking = nil } }
            ),
            userID: blocking?.authorID,
            subject: "forum_comment:\(blocking?.id.uuidString ?? "")"
        )
        .sheet(item: $reporting) { comment in
            ReportSheet(subject: "forum_comment:\(comment.id.uuidString)", title: "Report comment")
        }
        .sheet(item: $editing) { comment in
            HuddleTextEditor(title: "Edit comment", text: comment.body) { body in
                await communities.editComment(id: comment.id, body: body)
            } onSaved: {
                Task { await reload() }
            }
        }
    }

    private func commentBlock(_ comment: ForumComment, nested: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Anonymous student")
                .font(.caption.weight(.semibold))
                .foregroundStyle(HuddleTheme.orange)
            Text(comment.body)
            HStack {
                Button("Reply") { replyParent = comment.id }
                Button("Report") { reporting = comment }
                if !comment.isMine {
                    Button("Block") {
                        blocking = comment
                    }
                }
                if comment.isMine {
                    Button("Edit") { editing = comment }
                    Button("Delete") {
                        Task {
                            await communities.deleteComment(id: comment.id)
                            await reload()
                        }
                    }
                }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(HuddleTheme.muted)
        }
        .padding(14)
        .padding(.leading, nested ? 18 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HuddleTheme.beige, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func reload() async {
        do {
            comments = try await communities.comments(on: post.id)
            errorMessage = nil
        } catch {
            errorMessage = "Comments could not be loaded."
        }
    }

    private func send() async {
        let saved = await communities.addComment(postID: post.id, parentID: replyParent, body: draft)
        if saved {
            draft = ""
            replyParent = nil
            await reload()
        } else {
            errorMessage = communities.forumStatus ?? "That comment could not be posted."
        }
    }
}

/// Collects a report reason and saves it for review.
struct ReportSheet: View {
    @EnvironmentObject private var communities: CommunityDirectory
    @Environment(\.dismiss) private var dismiss
    let subject: String
    let title: String
    @State private var reason = "Harassment"
    @State private var details = ""
    @State private var sending = false
    @State private var submitted = false

    private let reasons = ["Spam", "Harassment", "Inappropriate content", "Other"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Tell Huddle what is wrong. The report is saved for review.")
                        .font(.subheadline)
                        .foregroundStyle(HuddleTheme.muted)
                    ForEach(reasons, id: \.self) { option in
                        Button(option) { reason = option }
                            .font(.headline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(reason == option ? HuddleTheme.orange : HuddleTheme.beige)
                            .foregroundStyle(reason == option ? Color.white : HuddleTheme.ink)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    TextField("Extra detail, if you want to add it", text: $details, axis: .vertical)
                        .lineLimit(3...5)
                        .huddleField()
                    if submitted {
                        Text(communities.lastReportEmailed
                            ? "Report submitted. An email was sent to Huddle for review."
                            : (communities.forumStatus ?? "Report submitted. Huddle will review it."))
                            .foregroundStyle(HuddleTheme.orange)
                    }
                    HuddleButton(title: "Submit report") {
                        sending = true
                        let combined = details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? reason
                            : "\(reason)\n\(details)"
                        Task {
                            submitted = await communities.report(subject: subject, reason: combined)
                            sending = false
                            if submitted {
                                try? await Task.sleep(for: .seconds(1))
                                dismiss()
                            }
                        }
                    }
                    .disabled(sending)
                }
                .padding(24)
            }
            .huddleScreen()
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}

/// Creates a forum and publishes it immediately.
struct CreateForumView: View {
    @EnvironmentObject private var communities: CommunityDirectory
    @Environment(\.dismiss) private var dismiss
    var onCreated: (UUID) -> Void
    @State private var name = ""
    @State private var details = ""
    @State private var category = ForumCategory.all[0]
    @State private var question = ""
    @State private var photoItem: PhotosPickerItem?
    @State private var coverData: Data?
    @State private var photoError: String?
    @State private var sending = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("The forum is published as soon as you create it. No one has to approve it.")
                        .font(.subheadline)
                        .foregroundStyle(HuddleTheme.muted)
                    TextField("Forum name", text: $name)
                        .huddleField()
                    if !ForumSlug.make(from: name).isEmpty {
                        Text("huddle:\(ForumSlug.make(from: name))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(HuddleTheme.orange)
                    }
                    TextField("Description", text: $details, axis: .vertical)
                        .lineLimit(3...5)
                        .huddleField()
                    Text("Category")
                        .font(.headline)
                    ForEach(ForumCategory.all, id: \.self) { option in
                        Button(option) { category = option }
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(category == option ? HuddleTheme.orange : HuddleTheme.beige)
                            .foregroundStyle(category == option ? Color.white : HuddleTheme.ink)
                            .clipShape(Capsule())
                    }
                    TextField("Opening question, optional", text: $question, axis: .vertical)
                        .lineLimit(2...4)
                        .huddleField()
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Text(coverData == nil ? "Add a cover image" : "Cover image selected")
                            .font(.headline)
                            .foregroundStyle(HuddleTheme.orange)
                    }
                    if let photoError {
                        Text(photoError)
                            .font(.caption)
                            .foregroundStyle(HuddleTheme.orange)
                    }
                    if let forumStatus = communities.forumStatus {
                        Text(forumStatus)
                            .font(.subheadline)
                            .foregroundStyle(HuddleTheme.orange)
                    }
                    HuddleButton(title: "Create forum") {
                        sending = true
                        Task {
                            let id = await communities.createForum(
                                name: name,
                                description: details,
                                category: category,
                                openingQuestion: question,
                                coverData: coverData
                            )
                            sending = false
                            if let id {
                                onCreated(id)
                                dismiss()
                            }
                        }
                    }
                    .disabled(ForumSlug.make(from: name).count < 2 || sending)
                }
                .padding(24)
            }
            .huddleScreen()
            .navigationTitle("New forum")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .onChange(of: photoItem) { _, item in
            Task { await loadCover(item) }
        }
    }

    /// Reads the chosen cover into memory. Permission is requested by the picker.
    /// - Parameter item: The photo the student selected.
    private func loadCover(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                photoError = "That image could not be opened."
                return
            }
            coverData = data
            photoError = nil
        } catch {
            photoError = "That image could not be opened."
        }
    }
}

/// The signed-in student's photo. Tapping it opens Profile.
struct ProfileCornerButton: View {
    @EnvironmentObject private var session: HuddleSession
    @EnvironmentObject private var tabs: TabRouter

    var body: some View {
        Button {
            tabs.tab = .profile
        } label: {
            photo
                .frame(width: 36, height: 36)
                .clipShape(Circle())
                .overlay(Circle().stroke(HuddleTheme.beige, lineWidth: 2))
        }
        .accessibilityLabel("Open profile")
    }

    private var photo: some View {
        Group {
            if let accountID = session.accountID, let image = ProfileExtrasStore.photo(for: accountID) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .foregroundStyle(HuddleTheme.orange)
            }
        }
    }
}

/// Sends text into a Huddle the student already joined, or shares that Huddle's invite.
struct HuddleShareSheet: View {
    @EnvironmentObject private var communities: CommunityDirectory
    @Environment(\.dismiss) private var dismiss
    let text: String
    @State private var status = ""
    @State private var invite: CampusHuddle?
    @State private var busyID: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Share into a Huddle")
                        .font(HuddleTheme.section)
                    Text("People who already joined that Huddle will see this.")
                        .font(.subheadline)
                        .foregroundStyle(HuddleTheme.muted)
                    huddleList(inviteOnly: false)
                    Text("Invite people")
                        .font(HuddleTheme.section)
                        .padding(.top, 8)
                    Text("Send a link so someone with the app can join.")
                        .font(.subheadline)
                        .foregroundStyle(HuddleTheme.muted)
                    huddleList(inviteOnly: true)
                    if !status.isEmpty {
                        Text(status)
                            .font(.subheadline)
                            .foregroundStyle(HuddleTheme.orange)
                    }
                }
                .padding(24)
            }
            .huddleScreen()
            .navigationTitle("Share")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .sheet(item: $invite) { huddle in
                ActivityShare(text: "Join \(huddle.name) in Huddle Together.\n\(HuddleInvite.link(for: huddle.id))")
            }
        }
    }

    /// Lists joined Huddles for sharing a message or sending an invite.
    /// - Parameter inviteOnly: True when each row should share an invite link.
    /// - Returns: The rows, or a short note when the student has not joined one.
    @ViewBuilder
    private func huddleList(inviteOnly: Bool) -> some View {
        if communities.joinedHuddles.isEmpty {
            Text("Join a Huddle first. Then you can share into it and invite people.")
                .foregroundStyle(HuddleTheme.muted)
        } else {
            ForEach(communities.joinedHuddles) { huddle in
                Button {
                    if inviteOnly {
                        invite = huddle
                    } else {
                        Task { await share(into: huddle) }
                    }
                } label: {
                    HStack {
                        Text(inviteOnly ? "Invite to \(huddle.name)" : huddle.name)
                        Spacer()
                        if !inviteOnly, busyID == huddle.id {
                            ProgressView()
                        } else if inviteOnly {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                    .foregroundStyle(HuddleTheme.ink)
                    .padding(16)
                    .background(HuddleTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(busyID != nil && !inviteOnly)
            }
        }
    }

    /// Posts the shared text into one joined Huddle.
    /// - Parameter huddle: The Huddle that should receive the message.
    private func share(into huddle: CampusHuddle) async {
        busyID = huddle.id
        let saved = await communities.sendMessage(huddleID: huddle.id, text: String(text.prefix(2000)))
        busyID = nil
        status = saved ? "Shared in \(huddle.name)." : "That could not be shared into \(huddle.name)."
    }
}

/// Presents the system share sheet for a post.
struct ActivityShare: UIViewControllerRepresentable {
    let text: String

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [text], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
