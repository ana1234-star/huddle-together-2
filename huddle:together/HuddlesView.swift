import SwiftUI

/// Browses, joins, and leaves the Huddles stored in Supabase.
struct HuddlesView: View {
    @EnvironmentObject private var communities: CommunityDirectory
    @EnvironmentObject private var session: HuddleSession
    @State private var search = ""
    @State private var category: String?
    @State private var busyID: String?

    private var visibleHuddles: [CampusHuddle] {
        communities.filteredHuddles(search: search, category: category)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Huddles")
                    .font(HuddleTheme.title)
                Text("Smaller communities around a shared interest. Counts come from students who have actually joined.")
                    .font(HuddleTheme.body)
                    .foregroundStyle(HuddleTheme.muted)
                HuddleSearchField(prompt: "Search Huddles", text: $search)
                if let statusMessage = communities.statusMessage {
                    Text(statusMessage)
                        .font(.subheadline)
                        .foregroundStyle(HuddleTheme.orange)
                }
                HuddleButton(title: "Show me a Huddle", filled: false) {
                    communities.highlightRandomHuddle()
                }
                categoryChips
                if showingCurated {
                    curatedSections
                }
                if !communities.joinedHuddles.isEmpty {
                    HuddleSectionHeader(title: "Joined")
                    ForEach(communities.joinedHuddles) { huddle in
                        huddleCard(huddle)
                    }
                }
                HuddleSectionHeader(title: category ?? "All Huddles")
                if communities.isLoading && communities.huddles.isEmpty {
                    ProgressView("Loading Huddles")
                } else if visibleHuddles.isEmpty {
                    HuddleEmptyState(
                        title: "No Huddle in this list",
                        message: category == nil
                            ? "There are no matching Huddles in the database."
                            : "No \(category ?? "selected") Huddle exists yet. This category is only a filter, not a made-up group."
                    )
                } else {
                    ForEach(visibleHuddles) { huddle in
                        huddleCard(huddle)
                    }
                }
            }
            .padding(24)
        }
        .huddleScreen()
        .refreshable { await communities.refresh() }
    }

    private var showingCurated: Bool {
        search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && category == nil
    }

    @ViewBuilder
    private var curatedSections: some View {
        let recommended = communities.recommendedHuddles(matching: session.profile.interests)
        return VStack(alignment: .leading, spacing: 20) {
            if !communities.discoverableHuddles.isEmpty {
                HuddleSectionHeader(
                    title: "Discover a Huddle",
                    detail: "Three communities from the real list. Shuffle them with the button above."
                )
                ForEach(communities.discoverableHuddles) { huddle in
                    huddleCard(huddle)
                }
            }
            if !recommended.isEmpty {
                HuddleSectionHeader(
                    title: "Recommended for you",
                    detail: "Matched to the interests on your profile."
                )
                ForEach(recommended) { huddle in
                    huddleCard(huddle)
                }
            }
        }
    }

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                categoryChip("All", selected: category == nil) { category = nil }
                ForEach(HuddleCategory.all, id: \.self) { name in
                    categoryChip(name, selected: category == name) { category = name }
                }
            }
        }
    }

    /// One category filter.
    /// - Parameters:
    ///   - title: The category name.
    ///   - selected: Whether this chip is the active filter.
    ///   - action: Selects or clears the category.
    /// - Returns: A capsule button.
    private func categoryChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(selected ? HuddleTheme.orange : HuddleTheme.beige)
            .foregroundStyle(selected ? Color.white : HuddleTheme.ink)
            .clipShape(Capsule())
    }

    private func huddleCard(_ huddle: CampusHuddle) -> some View {
        HuddleCommunityCard(
            huddle: huddle,
            highlighted: communities.highlightedHuddleID == huddle.id
        ) {
            guard busyID == nil else { return }
            busyID = huddle.id
            Task {
                if huddle.joined {
                    await communities.leave(id: huddle.id)
                } else {
                    await communities.join(id: huddle.id)
                }
                busyID = nil
            }
        }
    }
}
