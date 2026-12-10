import PhotosUI
import SwiftUI

/// A joined forum: anonymous posts, a composer, and a way to leave or report.
struct ForumDetailView: View {
    @Environment(CampusStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var forumID: UUID

    @State private var draft = ""
    @State private var imageData: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var openedPost: OpenedConversation?
    @State private var formError: String?
    @State private var showsForumReport = false
    @State private var sharePostID: UUID?
    @State private var reportPostID: UUID?

    private var forum: CampusForum? { store.forums.first { $0.id == forumID } }

    var body: some View {
        Group {
        ScrollView {
            if let forum {
                VStack(alignment: .leading, spacing: 14) {
                    Button { dismiss() } label: {
                        Label("Discover", systemImage: "chevron.left")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(CampusTheme.ink)
                    }
                    .buttonStyle(.plain)
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(forum.name).font(CampusTheme.screenTitle).foregroundStyle(CampusTheme.ink)
                            Text("\(forum.hashtag) · \(store.memberCount(forumID: forum.id) == 0 ? "Open to join" : "\(store.memberCount(forumID: forum.id)) members")")
                                .foregroundStyle(CampusTheme.secondary)
                        }
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 8) {
                            Button {
                                joinOrLeave(forum)
                            } label: {
                                Text(store.isForumMember(forum.id) ? "Leave" : "Join Forum")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(store.isForumMember(forum.id) ? CampusTheme.ink : Color.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(store.isForumMember(forum.id) ? CampusTheme.input : CampusTheme.orange)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            Button {
                                showsForumReport = true
                            } label: {
                                Text("Report")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(CampusTheme.ink)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 6)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text("Campus prompts start the conversation. Posts from students stay anonymous.")
                        .font(.system(size: 13))
                        .foregroundStyle(CampusTheme.secondary)
                    ForumArtwork(assetName: forum.coverAssetName, imageData: forum.coverImageData, height: 160)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    if store.isForumMember(forum.id) { composer }
                    if let formError { Text(formError).foregroundStyle(CampusTheme.danger) }
                    ForEach(store.posts(in: forum.id)) { post in
                        postRow(post)
                    }
                }
                .padding(20)
            }
        }
        .background(CampusTheme.background)
        .sheet(isPresented: $showsForumReport) {
            ReportSheet(draft: ReportDraft(target: .forum, id: forumID))
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                do {
                    if let picked = try await item.loadTransferable(type: PickedPhoto.self) {
                        imageData = picked.data
                    }
                } catch {
                    formError = error.localizedDescription
                }
            }
        }
        }
        .toolbar(.hidden, for: .navigationBar)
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
    }

    /// Joins the forum, or leaves it when the student is already a member.
    /// - Parameter forum: The forum shown on this screen.
    private func joinOrLeave(_ forum: CampusForum) {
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

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("", text: $draft, prompt: Text("Start an anonymous post").foregroundStyle(CampusTheme.secondary), axis: .vertical)
                .lineLimit(2...4)
                .beigeField()
            PhotosPicker(selection: $photoItem, matching: .images) {
                Text(imageData == nil ? "+ photo" : "+ photo added")
                    .foregroundStyle(CampusTheme.secondary)
            }
            .buttonStyle(.plain)
            Button("Post") {
                do {
                    try store.publishPost(body: draft, imageData: imageData, forumID: forumID, huddleID: nil)
                    draft = ""
                    imageData = nil
                    formError = nil
                } catch {
                    formError = error.localizedDescription
                }
            }
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(CampusTheme.orange)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .buttonStyle(.plain)
        }
    }

    private func postRow(_ post: CommunityPost) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                Text(store.displayName(for: post))
                    .font(.system(size: 12))
                    .foregroundStyle(CampusTheme.secondary)
                Spacer(minLength: 8)
                postMenu(post)
            }
            Text(post.body)
                .font(CampusTheme.body)
                .foregroundStyle(CampusTheme.ink)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { openedPost = OpenedConversation(postID: post.id, startEditing: false) }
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
        .background(CampusTheme.paper)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// Report, share, and the author's edit or delete actions for one forum post.
    /// - Parameter post: The post whose menu is shown.
    /// - Returns: The three-dot menu.
    private func postMenu(_ post: CommunityPost) -> some View {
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
}

/// Likes, comments, replies, share-into-huddle, and delete-your-own.
struct PostThreadView: View {
    @Environment(CampusStore.self) private var store
    var postID: UUID
    var startEditing = false
    @State private var draft = ""
    @State private var replyParent: UUID?
    @State private var formError: String?
    @State private var shareHuddle = false
    @State private var reportTarget: ReportDraft?
    @State private var isEditingPost = false
    @State private var postEdit = ""
    @State private var editingCommentID: UUID?
    @FocusState private var commentFocused: Bool

    private var post: CommunityPost? { store.posts.first { $0.id == postID } }

    var body: some View {
        ScrollView {
            if let post {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .center) {
                        Text(store.displayName(for: post))
                            .font(.system(size: 13))
                            .foregroundStyle(CampusTheme.secondary)
                        Spacer(minLength: 8)
                        PostOverflowMenu(
                            isAuthor: post.authorID == store.sessionStudentID,
                            canEdit: store.canEditPost(post),
                            onReport: { reportTarget = ReportDraft(target: .post, id: post.id) },
                            onShare: { shareHuddle = true },
                            onEdit: {
                                isEditingPost = true
                                postEdit = post.body
                            },
                            onDelete: {
                                do { try store.deleteOwnPost(post.id) } catch { formError = error.localizedDescription }
                            }
                        )
                    }
                    if post.imageData != nil || post.imageAssetName != nil {
                        ForumArtwork(assetName: post.imageAssetName, imageData: post.imageData, height: 180)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    if isEditingPost {
                        TextField("", text: $postEdit, axis: .vertical)
                            .lineLimit(2...6)
                            .beigeField()
                        Button("Save edit") { savePostEdit(post) }
                            .buttonStyle(.plain)
                            .foregroundStyle(CampusTheme.orange)
                    } else {
                        Text(post.body).font(CampusTheme.body).foregroundStyle(CampusTheme.ink)
                    }
                    PostIconBar(
                        liked: store.liked(post.id),
                        likeCount: store.likeCount(post.id),
                        commentCount: store.comments(on: post.id, parentID: nil).count,
                        onLike: { store.toggleLike(postID: post.id) },
                        onComment: { commentFocused = true },
                        onShare: { shareHuddle = true }
                    )
                    ForEach(store.comments(on: post.id, parentID: nil)) { comment in
                        commentBlock(comment, post: post)
                    }
                    TextField("", text: $draft, prompt: Text(replyParent == nil ? "Comment anonymously" : "Write a reply").foregroundStyle(CampusTheme.secondary))
                        .beigeField()
                        .focused($commentFocused)
                    if let formError { Text(formError).foregroundStyle(CampusTheme.danger) }
                    Button("Send") { send(on: post.id) }
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(CampusTheme.orange)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .buttonStyle(.plain)
                }
                .padding(20)
            }
        }
        .background(CampusTheme.background)
        .navigationTitle("Conversation")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $shareHuddle) {
            HuddleDestinationSheet { huddleID in
                try store.sharePost(postID, to: huddleID)
            }
        }
        .sheet(item: $reportTarget) { draft in
            ReportSheet(draft: draft)
        }
        .onAppear {
            guard startEditing, let post, post.authorID == store.sessionStudentID, store.canEditPost(post) else { return }
            isEditingPost = true
            postEdit = post.body
        }
    }

    private func commentBlock(_ comment: PostComment, post: CommunityPost) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(store.displayName(for: comment.authorID, anonymous: comment.isAnonymous))
                .font(.system(size: 12))
                .foregroundStyle(CampusTheme.secondary)
            if editingCommentID == comment.id {
                TextField("", text: $postEdit, axis: .vertical).beigeField()
                Button("Save edit") { saveCommentEdit(comment.id) }.buttonStyle(.plain).foregroundStyle(CampusTheme.orange)
            } else {
                Text(comment.body).foregroundStyle(CampusTheme.ink)
            }
            HStack {
                Button("Reply") { replyParent = comment.id }.buttonStyle(.plain)
                if comment.authorID == store.sessionStudentID {
                    if store.canEditComment(comment) {
                        Button("Edit") {
                            editingCommentID = comment.id
                            postEdit = comment.body
                        }
                        .buttonStyle(.plain)
                    }
                    Button("Delete") {
                        do { try store.deleteOwnComment(comment.id) } catch { formError = error.localizedDescription }
                    }
                    .foregroundStyle(CampusTheme.danger)
                    .buttonStyle(.plain)
                }
            }
            .font(.system(size: 13, weight: .semibold))
            ForEach(store.comments(on: post.id, parentID: comment.id)) { reply in
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.displayName(for: reply.authorID, anonymous: reply.isAnonymous))
                        .font(.system(size: 12))
                        .foregroundStyle(CampusTheme.secondary)
                    if editingCommentID == reply.id {
                        TextField("", text: $postEdit, axis: .vertical).beigeField()
                        Button("Save edit") { saveCommentEdit(reply.id) }
                            .buttonStyle(.plain)
                            .foregroundStyle(CampusTheme.orange)
                    } else {
                        Text(reply.body).foregroundStyle(CampusTheme.ink)
                    }
                    if reply.authorID == store.sessionStudentID {
                        HStack {
                            if store.canEditComment(reply) {
                                Button("Edit") {
                                    editingCommentID = reply.id
                                    postEdit = reply.body
                                }
                            }
                            Button("Delete") {
                                do { try store.deleteOwnComment(reply.id) } catch { formError = error.localizedDescription }
                            }
                            .foregroundStyle(CampusTheme.danger)
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .buttonStyle(.plain)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(CampusTheme.input)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CampusTheme.paper)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func send(on postID: UUID) {
        do {
            try store.addComment(postID: postID, parentID: replyParent, body: draft)
            draft = ""
            replyParent = nil
            formError = nil
        } catch {
            formError = error.localizedDescription
        }
    }

    /// Saves the author's post. Huddle notes must still be inside the edit window.
    private func savePostEdit(_ post: CommunityPost) {
        do {
            try store.updateOwnPost(id: post.id, body: postEdit)
            isEditingPost = false
            formError = nil
        } catch {
            formError = error.localizedDescription
        }
    }

    /// Saves the author's comment. Comments on huddle notes must still be inside the edit window.
    private func saveCommentEdit(_ commentID: UUID) {
        do {
            try store.updateOwnComment(id: commentID, body: postEdit)
            editingCommentID = nil
            formError = nil
        } catch {
            formError = error.localizedDescription
        }
    }
}

struct ReportDraft: Identifiable {
    var target: ReportTarget
    var id: UUID
}

struct ReportSheet: View {
    @Environment(CampusStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var draft: ReportDraft
    private var reportMessage: String {
        if didSend == false {
            return draft.target == .huddle
                ? "Your name is saved with the report on this device. It is not shown on the huddle."
                : "The forum creator can review this. Your name is not shown on the report."
        }
        return draft.target == .huddle
            ? "Report sent. It is saved with your account on this device."
            : "Report sent. The student who created the forum can review it, and a notice was saved for you."
    }
    @State private var reason = "Harassment"
    @State private var formError: String?
    @State private var didSend = false
    private let reasons = ["Harassment", "Spam", "Not campus related"]

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("Report").font(CampusTheme.forumTitle).foregroundStyle(CampusTheme.ink)
                Text(reportMessage)
                    .foregroundStyle(CampusTheme.secondary)
                if didSend == false {
                    ForEach(reasons, id: \.self) { item in
                        Button { reason = item } label: {
                            HStack { Text(item); Spacer(); if reason == item { Image(systemName: "checkmark") } }
                                .foregroundStyle(CampusTheme.ink)
                                .beigeField()
                        }
                        .buttonStyle(.plain)
                    }
                }
                if let formError { Text(formError).foregroundStyle(CampusTheme.danger) }
                Button(didSend ? "Close" : "Send report") {
                    if didSend {
                        dismiss()
                        return
                    }
                    do {
                        try store.report(target: draft.target, targetID: draft.id, reason: reason)
                        didSend = true
                        formError = nil
                    } catch {
                        formError = error.localizedDescription
                    }
                }
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(CampusTheme.orange)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .buttonStyle(.plain)
                Spacer()
            }
            .padding(20)
            .background(CampusTheme.background)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .presentationBackground(CampusTheme.background)
    }
}

struct HuddleDestinationSheet: View {
    @Environment(CampusStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var onShare: (UUID) throws -> Void
    @State private var formError: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Share to a huddle").font(CampusTheme.forumTitle).foregroundStyle(CampusTheme.ink)
                    Text("Only huddles you have joined are listed. Anonymous forum posts stay anonymous there, so your name is not attached.").foregroundStyle(CampusTheme.secondary)
                    if store.joinedHuddles().isEmpty {
                        Text("Join a huddle before you can share into one.").foregroundStyle(CampusTheme.ink)
                    }
                    ForEach(store.joinedHuddles()) { huddle in
                        Button {
                            do { try onShare(huddle.id); dismiss() } catch { formError = error.localizedDescription }
                        } label: {
                            Text(huddle.name)
                                .font(.system(size: 18, weight: .semibold, design: .serif))
                                .foregroundStyle(CampusTheme.ink)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(14)
                                .background(CampusTheme.card)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    if let formError { Text(formError).foregroundStyle(CampusTheme.danger) }
                }
                .padding(20)
            }
            .background(CampusTheme.background)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .presentationBackground(CampusTheme.background)
    }
}
