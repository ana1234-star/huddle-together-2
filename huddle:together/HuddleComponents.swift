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
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(HuddleTheme.muted)
            TextField(prompt, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
        .huddleField()
    }
}

/// A short heading with an optional explanation under it.
struct HuddleSectionHeader: View {
    let title: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.title3.weight(.semibold))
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
            Text(huddleMeta)
                .font(.caption)
                .foregroundStyle(HuddleTheme.muted)
            Text(huddle.description)
                .font(.subheadline)
            HStack(spacing: 16) {
                if let onOpen {
                    Button("Open", action: onOpen)
                } else if !huddle.joined {
                    Button("Open") {}
                        .disabled(true)
                        .opacity(0.45)
                }
                Button(huddle.joined ? "Leave" : "Join", action: onMembership)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(HuddleTheme.orange)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(highlighted ? HuddleTheme.card : HuddleTheme.beige, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            if highlighted {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(HuddleTheme.orange, lineWidth: 2)
            }
        }
    }

    private var huddleMeta: String {
        let topic = huddle.interests.first ?? "Huddle"
        let status = huddle.joined ? huddle.memberLabel : "Open to join"
        return "\(topic) · \(status)"
    }
}

/// An editorial prompt card. The reply count includes only saved student replies.
struct StarterPromptCard: View {
    let prompt: StarterPrompt
    let onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Campus prompt")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(HuddleTheme.orange)
                Spacer()
                Button(action: onOpen) {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(HuddleTheme.ink)
                }
                .accessibilityLabel("Open prompt")
            }
            Text(prompt.category)
                .font(.subheadline)
                .foregroundStyle(HuddleTheme.muted)
            Text(prompt.body)
                .font(HuddleTheme.body)
            HStack(spacing: 18) {
                Button(action: onOpen) {
                    Image(systemName: "heart")
                }
                .accessibilityLabel("Respond")
                Button(action: onOpen) {
                    Image(systemName: "bubble.right")
                }
                .accessibilityLabel(prompt.replyLabel)
                ShareLink(item: "\(prompt.body)\n\(prompt.hashtag)") {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("Share")
            }
            .font(.body)
            .foregroundStyle(HuddleTheme.muted)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HuddleTheme.beige, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
