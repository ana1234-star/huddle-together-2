import Combine
import SwiftUI
import UIKit

/// Which main tab is selected.
enum AppTab: Hashable {
    case home
    case discover
    case huddles
    case profile
}

/// Shares the selected tab so a button on one screen can open another.
@MainActor
final class TabRouter: ObservableObject {
    @Published var tab: AppTab = .home
}

/// A cream search field used on Discover and Huddles.
struct HuddleSearchField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        TextField(prompt, text: $text)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .huddleField()
    }
}

/// Wraps chips onto as many rows as they need, sized to their text.
struct ChipFlow: Layout {
    var spacing: CGFloat = 8

    /// Measures the wrapped rows.
    /// - Parameters:
    ///   - proposal: The width offered by the parent.
    ///   - subviews: The chips to place.
    ///   - cache: Unused layout cache.
    /// - Returns: The size of every row stacked together.
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        let rows = rows(for: subviews, maxWidth: width)
        let height = rows.reduce(CGFloat(0)) { total, row in
            total + (row.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0)
        } + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    /// Places each chip on the next open row.
    /// - Parameters:
    ///   - bounds: The rectangle assigned to the flow.
    ///   - proposal: The width offered by the parent.
    ///   - subviews: The chips to place.
    ///   - cache: Unused layout cache.
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(for: subviews, maxWidth: bounds.width) {
            var x = bounds.minX
            let rowHeight = row.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
            for subview in row {
                let size = subview.sizeThatFits(.unspecified)
                subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: size.width, height: size.height))
                x += size.width + spacing
            }
            y += rowHeight + spacing
        }
    }

    private func rows(for subviews: Subviews, maxWidth: CGFloat) -> [[LayoutSubview]] {
        var rows: [[LayoutSubview]] = [[]]
        var used: CGFloat = 0
        for subview in subviews {
            let width = subview.sizeThatFits(.unspecified).width
            if used > 0, used + width > maxWidth {
                rows.append([])
                used = 0
            }
            rows[rows.count - 1].append(subview)
            used += width + spacing
        }
        return rows
    }
}

/// A short heading with an optional explanation under it.
struct HuddleSectionHeader: View {
    let title: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(HuddleTheme.section)
            if let detail {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(HuddleTheme.muted)
            }
        }
    }
}

/// An inviting empty area with one working action.
struct HuddleEmptyState: View {
    let title: String
    let message: String
    var buttonTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)
            Text(message)
                .font(HuddleTheme.body)
                .foregroundStyle(HuddleTheme.muted)
            if let buttonTitle, let action {
                HuddleButton(title: buttonTitle, action: action)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HuddleTheme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// A rounded card for one real Huddle.
struct HuddleCommunityCard: View {
    let huddle: CampusHuddle
    var highlighted = false
    var onOpen: (() -> Void)?
    let onMembership: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(huddle.name)
                .font(.system(size: 28, weight: .regular, design: .serif))
            Text("\(huddle.interests.first ?? "Huddle") · \(huddle.joined ? "Joined" : "Open to join")")
                .font(.subheadline)
                .foregroundStyle(HuddleTheme.muted)
            Text(huddle.description)
                .font(.body)
            HStack(spacing: 16) {
                if let onOpen {
                    Button("Open", action: onOpen)
                }
                Button(huddle.joined ? "Leave" : "Join", action: onMembership)
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(HuddleTheme.orange)
            .buttonStyle(.plain)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HuddleTheme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            if highlighted {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(HuddleTheme.orange, lineWidth: 2)
            }
        }
    }
}

/// Remembers which campus prompts this phone has liked. The heart stays on this device.
private enum PromptLikeStore {
    /// Whether this prompt's heart is filled.
    /// - Parameter promptID: The campus prompt id.
    /// - Returns: True when the heart was turned on.
    static func isLiked(_ promptID: String) -> Bool {
        UserDefaults.standard.bool(forKey: key(promptID))
    }

    /// Saves or clears the red heart for one prompt.
    /// - Parameters:
    ///   - liked: True to fill the heart.
    ///   - promptID: The campus prompt id.
    static func set(_ liked: Bool, promptID: String) {
        UserDefaults.standard.set(liked, forKey: key(promptID))
    }

    private static func key(_ promptID: String) -> String {
        "huddle.promptLike.\(promptID)"
    }
}

/// An editorial prompt card. The reply count includes only saved student replies.
struct StarterPromptCard: View {
    let prompt: StarterPrompt
    let onOpen: () -> Void
    @State private var showingShare = false
    @State private var showingReport = false
    @State private var showingMenu = false
    @State private var liked = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Campus prompt")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(HuddleTheme.orange)
                Spacer()
                Button {
                    showingMenu = true
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(HuddleTheme.ink.opacity(0.7))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Prompt menu")
            }
            Text(prompt.category)
                .font(.subheadline)
                .foregroundStyle(HuddleTheme.muted)
            Text(prompt.body)
                .font(.body)
            HStack(spacing: 22) {
                Button {
                    liked.toggle()
                    PromptLikeStore.set(liked, promptID: prompt.id)
                } label: {
                    Image(systemName: liked ? "heart.fill" : "heart")
                        .foregroundStyle(liked ? Color.red : HuddleTheme.ink.opacity(0.75))
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(liked ? "Unlike" : "Like")
                Button(action: onOpen) {
                    Image(systemName: "bubble.right")
                        .foregroundStyle(HuddleTheme.ink.opacity(0.75))
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(prompt.replyLabel)
                Button {
                    showingShare = true
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .foregroundStyle(HuddleTheme.ink.opacity(0.75))
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Share into a Huddle or invite")
            }
            .font(.body)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HuddleTheme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onAppear { liked = PromptLikeStore.isLiked(prompt.id) }
        .confirmationDialog("Prompt", isPresented: $showingMenu, titleVisibility: .hidden) {
            Button("Report") { showingReport = true }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $showingShare) {
            HuddleShareSheet(text: "\(prompt.title)\n\(prompt.body)")
        }
        .sheet(isPresented: $showingReport) {
            ReportSheet(subject: "prompt:\(prompt.id)", title: "Report prompt")
        }
    }
}

private struct BlockConfirmation: ViewModifier {
    @EnvironmentObject private var communities: CommunityDirectory
    @Binding var isPresented: Bool
    let userID: UUID?
    let subject: String

    func body(content: Content) -> some View {
        content.alert("Block this person?", isPresented: $isPresented) {
            Button("Cancel", role: .cancel) {}
            Button("Block", role: .destructive) {
                Task {
                    if let userID {
                        _ = await communities.block(userID: userID)
                    } else {
                        _ = await communities.blockAuthor(subject: subject)
                    }
                }
            }
        } message: {
            Text("You will stop seeing what they post. They are not told.")
        }
    }
}

extension View {
    /// Confirms, then hides posts from the author of one item.
    /// - Parameters:
    ///   - isPresented: Whether the confirmation is showing.
    ///   - userID: The author, when the screen already knows it.
    ///   - subject: A kind and id used when the author id is still on the server.
    /// - Returns: The view with the block confirmation attached.
    func blockConfirmation(isPresented: Binding<Bool>, userID: UUID?, subject: String) -> some View {
        modifier(BlockConfirmation(isPresented: isPresented, userID: userID, subject: subject))
    }
}
