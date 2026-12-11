import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS) || os(visionOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

struct PickedPhoto: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(importedContentType: .image) { data in
            PickedPhoto(data: data)
        }
    }
}

/// A round profile photo, or the first letter of a name when no photo is saved.
struct ProfileAvatar: View {
    var imageData: Data?
    var name: String
    var size: CGFloat

    var body: some View {
        Group {
            if let image = profileImage {
                image.resizable().scaledToFill()
            } else {
                Text(initial)
                    .font(.system(size: size * 0.42, weight: .semibold, design: .serif))
                    .foregroundStyle(CampusTheme.ink)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(CampusTheme.input)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }

    private var initial: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.first.map { String($0).uppercased() } ?? "?"
    }

    private var profileImage: Image? {
        guard let imageData else { return nil }
        #if os(iOS) || os(visionOS)
        guard let image = UIImage(data: imageData) else { return nil }
        return Image(uiImage: image)
        #elseif os(macOS)
        guard let image = NSImage(data: imageData) else { return nil }
        return Image(nsImage: image)
        #else
        return nil
        #endif
    }
}

/// Which conversation to open, and whether it should start in edit mode.
struct OpenedConversation: Identifiable, Hashable {
    var postID: UUID
    var startEditing: Bool
    var id: UUID { postID }
}

/// The top-right menu on a post: report, share, and edit or delete when the student wrote it.
struct PostOverflowMenu: View {
    var isAuthor: Bool
    var canEdit: Bool
    var onReport: () -> Void
    var onShare: () -> Void
    var onEdit: () -> Void
    var onDelete: () -> Void

    var body: some View {
        Menu {
            Button("Report post", action: onReport)
            Button("Share post", action: onShare)
            if isAuthor {
                if canEdit {
                    Button("Edit post", action: onEdit)
                }
                Button("Delete post", role: .destructive, action: onDelete)
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(CampusTheme.secondary)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Post options")
    }
}

/// Heart, comment, and share icons under a post.
struct PostIconBar: View {
    var liked: Bool
    var likeCount: Int
    var commentCount: Int
    var onLike: () -> Void
    var onComment: () -> Void
    var onShare: () -> Void

    var body: some View {
        HStack(spacing: 20) {
            iconButton(
                systemName: liked ? "heart.fill" : "heart",
                label: liked ? "Unlike" : "Like",
                count: likeCount,
                tint: liked ? CampusTheme.orange : CampusTheme.ink,
                action: onLike
            )
            iconButton(
                systemName: "bubble.right",
                label: "Comments",
                count: commentCount,
                tint: CampusTheme.ink,
                action: onComment
            )
            iconButton(
                systemName: "square.and.arrow.up",
                label: "Share",
                count: nil,
                tint: CampusTheme.ink,
                action: onShare
            )
            Spacer(minLength: 0)
        }
    }

    /// Draws one small icon, with a count when there is something to show.
    /// - Parameters:
    ///   - systemName: The SF Symbol name.
    ///   - label: The spoken name of the action.
    ///   - count: A number shown beside the icon, or nil when the icon stands alone.
    ///   - tint: The icon color.
    ///   - action: What happens on tap.
    /// - Returns: The icon button.
    private func iconButton(systemName: String, label: String, count: Int?, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemName)
                    .font(.system(size: 16, weight: .regular))
                if let count, count > 0 {
                    Text("\(count)")
                        .font(.system(size: 13, weight: .medium))
                }
            }
            .foregroundStyle(tint)
            .frame(minWidth: 28, minHeight: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct CampusTabBar: View {
    var selection: AppTab
    var onSelect: (AppTab) -> Void

    var body: some View {
        HStack {
            ForEach(AppTab.allCases, id: \.self) { tab in
                Button {
                    onSelect(tab)
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.symbolName)
                            .font(.system(size: 18, weight: .medium))
                            .frame(width: 46, height: 32)
                            .background(Capsule().fill(selection == tab ? CampusTheme.input : Color.clear))
                        Text(tab.title)
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(selection == tab ? CampusTheme.ink : CampusTheme.secondary)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 6)
        .background(CampusTheme.background)
    }
}

struct ForumArtwork: View {
    var assetName: String?
    var imageData: Data?
    var height: CGFloat

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.86, green: 0.72, blue: 0.52), Color(red: 0.55, green: 0.38, blue: 0.24)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            loadedImage
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipped()
        .contentShape(Rectangle())
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var loadedImage: some View {
        if let imageData, let image = platformImage(data: imageData) {
            image.resizable().scaledToFill()
        } else if let assetName {
            Image(assetName).resizable().scaledToFill()
        }
    }

    private func platformImage(data: Data) -> Image? {
        #if os(iOS) || os(visionOS)
        guard let image = UIImage(data: data) else { return nil }
        return Image(uiImage: image)
        #elseif os(macOS)
        guard let image = NSImage(data: data) else { return nil }
        return Image(nsImage: image)
        #else
        return nil
        #endif
    }
}

/// A visual forum card for Discover: cover, hashtag, members, and a featured line.
struct ForumPreviewCard: View {
    var forum: CampusForum
    var memberCount: Int
    var featured: String
    var isJoined: Bool
    var onJoin: () -> Void
    var onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 10) {
                ForumArtwork(assetName: forum.coverAssetName, imageData: forum.coverImageData, height: 132)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(forum.name)
                        .font(CampusTheme.forumTitle)
                        .foregroundStyle(CampusTheme.ink)
                    Text(forum.hashtag)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(CampusTheme.orange)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 110)
                Text(memberCount == 0 ? "Open to join · \(forum.category)" : "\(memberCount) members · \(forum.category)")
                    .font(.system(size: 13))
                    .foregroundStyle(CampusTheme.secondary)
                Text(featured)
                    .font(CampusTheme.body)
                    .foregroundStyle(CampusTheme.ink)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CampusTheme.card)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            Button(action: onJoin) {
                Text(isJoined ? "Joined" : "Join Forum")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isJoined ? CampusTheme.ink : Color.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(isJoined ? CampusTheme.input : CampusTheme.orange)
                    .clipShape(Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.borderless)
            .padding(.top, 154)
            .padding(.trailing, 14)
        }
    }
}
