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
    let onMembership: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(HuddleTheme.orange)
                    .frame(width: 44, height: 44)
                    .background(HuddleTheme.beige, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(huddle.name)
                        .font(.headline)
                    Text(huddle.memberLabel)
                        .font(.caption)
                        .foregroundStyle(HuddleTheme.muted)
                }
                Spacer()
            }
            Text(huddle.description)
                .font(.subheadline)
                .foregroundStyle(HuddleTheme.muted)
            if !huddle.interests.isEmpty {
                Text(huddle.interests.joined(separator: " · "))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(HuddleTheme.orange)
            }
            Button(huddle.joined ? "Leave" : "Join") {
                onMembership()
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(huddle.joined ? HuddleTheme.beige : HuddleTheme.orange)
            .foregroundStyle(huddle.joined ? HuddleTheme.ink : Color.white)
            .clipShape(Capsule())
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

    private var symbol: String {
        UIImage(systemName: huddle.icon) == nil ? "person.3" : huddle.icon
    }
}

/// An editorial prompt card. The reply count includes only saved student replies.
struct StarterPromptCard: View {
    @EnvironmentObject private var communities: CommunityDirectory
    let prompt: StarterPrompt
    let onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("From Huddle")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(HuddleTheme.beige, in: Capsule())
            Text(prompt.title)
                .font(.headline)
            Text(prompt.body)
                .font(.subheadline)
            HStack {
                Text(prompt.hashtag)
                    .foregroundStyle(HuddleTheme.orange)
                Spacer()
                Text(prompt.replyLabel)
            }
            .font(.caption.weight(.semibold))
            Button(communities.promptsAreLocal ? "Read" : "Respond", action: onOpen)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(HuddleTheme.orange)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HuddleTheme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
