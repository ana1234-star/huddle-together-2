# Huddlein complete Swift code

All files below are already installed in the Xcode project. No copying or duplicate files are needed.

The four onboarding screens retain their layouts. Profile Setup, Interests, and Goals use the shared cream background and color palette. Home.swift opens the main tab container; HomeScreen.swift supplies its Home tab. The ContentView preview uses the complete app root so finishing onboarding opens Home.

Flow: Welcome → Profile Setup → Interests → Connection Goals → main Home. From Home or Discover, Find My Huddle opens the match screen. The bottom navigation stays visible on matches, group details, and conversations.

The app keeps one local profile, memberships, and practice messages in UserDefaults. Sample groups and member counts are fictional. There is no authentication, server, or messaging between devices yet. Swift Observation requires iOS 17 or later.

Run the app, complete onboarding, join a sample group, and open Huddles to try a practice conversation. Relaunching restores the local profile and memberships. To repeat onboarding with a clean profile, delete the app from the simulator and reinstall it (this also removes its local messages).

## File map

| Swift file | Purpose |
| --- | --- |
| `HuddleStore.swift` | Shared profile, sample groups, matching, joining, and local persistence. |
| `HuddleTheme.swift` | Shared colors, buttons, cards, spacing, avatar, and interest tags. |
| `MainAppView.swift` | Root onboarding switch, four navigation stacks, and persistent bottom navigation. |
| `HomeScreen.swift` | Personal greeting, Find My Huddle, and recommendations. |
| `DiscoverView.swift` | Search, interest filters, group details, and joining. |
| `RandomHuddleMatchView.swift` | Suggested Huddle, shared interests and goals, and Shuffle. |
| `JoinedHuddlesView.swift` | Joined groups and links to their conversations. |
| `HuddleProfileView.swift` | The current user’s avatar, username, bio, interests, and goals. |
| `HuddleCard.swift` | Reusable group heading, card, and Join/Open button. |
| `HuddleDetailView.swift` | Group information and membership action. |
| `HuddleConversationView.swift` | Local practice conversation and message composer. |
| `huddle_togetherApp.swift` | Updated app entry point. |
| `ContentView.swift` | Existing Welcome screen; preview now supplies shared state. |
| `Profile Set Up .swift` | Existing layout; Continue saves the profile. |
| `Interests.swift` | Existing layout; Continue saves interests. |
| `Goals.swift` | Existing layout; Find my huddle saves goals and opens the main app. |

## HuddleStore.swift

```swift
import Foundation
import Observation

struct HuddleProfile: Codable, Equatable {
    var username = ""
    var bio = ""
    var avatar = 1
    var interests: Set<String> = []
    var goals: Set<String> = []
}

struct Huddle: Identifiable, Hashable {
    let id: String
    let name: String
    let symbol: String
    let description: String
    let interests: [String]
    let goals: Set<String>
    let members: Int
    let capacity: Int

    // Fictional groups for testing. These are not real members.
    static let samples: [Huddle] = [
        Huddle(id: "after-class", name: "After Class Club", symbol: "cup.and.saucer",
               description: "Music, games & snacks after class.",
               interests: ["Music", "Gaming", "Food"],
               goals: ["Make new friends", "Find hobby partners"], members: 5, capacity: 8),
        Huddle(id: "weekend", name: "Weekend Wanderers", symbol: "tree",
               description: "Walks, fresh air & food stops.",
               interests: ["Outdoors", "Food", "Travel"],
               goals: ["Make new friends", "Meet similar people"], members: 7, capacity: 10),
        Huddle(id: "game-night", name: "Game Night Nook", symbol: "gamecontroller",
               description: "Cozy games and friendly competition.",
               interests: ["Gaming", "Film & TV", "Music"],
               goals: ["Find hobby partners", "Meet similar people"], members: 4, capacity: 6),
        Huddle(id: "creative", name: "Creative Corner", symbol: "paintpalette",
               description: "Bring a book, a sketch, or a new idea.",
               interests: ["Art & making", "Books", "Music"],
               goals: ["Find hobby partners", "Meet similar people"], members: 3, capacity: 8),
        Huddle(id: "sports", name: "Campus Play", symbol: "basketball",
               description: "Casual games and a bite afterward.",
               interests: ["Sports", "Outdoors", "Food"],
               goals: ["Make new friends", "Find hobby partners"], members: 6, capacity: 10)
    ]
}

struct HuddleMessage: Identifiable, Codable, Equatable {
    var id = UUID()
    let text: String
    let date: Date
}

private struct SavedHuddleData: Codable {
    var profile = HuddleProfile()
    var completedOnboarding = false
    var joinedIDs: Set<String> = []
    var messages: [String: [HuddleMessage]] = [:]
}

@MainActor
@Observable
final class HuddleStore {
    var profile = HuddleProfile()
    var completedOnboarding = false
    private(set) var joinedIDs: Set<String> = []
    private(set) var messages: [String: [HuddleMessage]] = [:]
    private let defaults: UserDefaults
    private let storageKey = "huddlein.localDemo.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: storageKey),
           let saved = try? JSONDecoder().decode(SavedHuddleData.self, from: data) {
            profile = saved.profile
            completedOnboarding = saved.completedOnboarding
            joinedIDs = saved.joinedIDs
            messages = saved.messages
        }
    }

    var greeting: String {
        let name = profile.username.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "Welcome to Huddlein." : "Hi, \(name)"
    }

    var recommended: [Huddle] {
        Huddle.samples.sorted {
            let left = score($0)
            let right = score($1)
            return left == right ? $0.id < $1.id : left > right
        }
    }

    var available: [Huddle] {
        recommended.filter { !joinedIDs.contains($0.id) && $0.members < $0.capacity }
    }

    var suggestions: [Huddle] {
        let matches = available.filter { score($0) > 0 }
        return matches.isEmpty ? available : matches
    }

    var joined: [Huddle] {
        Huddle.samples.filter { joinedIDs.contains($0.id) }
    }

    func score(_ huddle: Huddle) -> Int {
        profile.interests.intersection(huddle.interests).count * 2
            + profile.goals.intersection(huddle.goals).count
    }

    func memberCount(_ huddle: Huddle) -> Int {
        huddle.members + (joinedIDs.contains(huddle.id) ? 1 : 0)
    }

    func join(_ huddle: Huddle) {
        guard huddle.members < huddle.capacity, !joinedIDs.contains(huddle.id) else { return }
        joinedIDs.insert(huddle.id)
        save()
    }

    func send(_ text: String, to huddle: Huddle) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard joinedIDs.contains(huddle.id), !trimmed.isEmpty else { return }
        messages[huddle.id, default: []].append(HuddleMessage(text: trimmed, date: Date()))
        save()
    }

    func finishOnboarding(goals: Set<String>) {
        profile.goals = goals
        completedOnboarding = true
        save()
    }

    func save() {
        let saved = SavedHuddleData(profile: profile, completedOnboarding: completedOnboarding,
                                    joinedIDs: joinedIDs, messages: messages)
        if let data = try? JSONEncoder().encode(saved) {
            defaults.set(data, forKey: storageKey)
        }
    }
}

```

## HuddleTheme.swift

```swift
import SwiftUI

enum HuddleTheme {
    static let cream = Color(red: 1, green: 0.97, blue: 0.93)
    static let orange = Color(red: 0.79, green: 0.48, blue: 0.12)
    static let green = Color(red: 0.18, green: 0.23, blue: 0.20)
    static let muted = Color(red: 0.44, green: 0.48, blue: 0.45)
    static let pale = Color(red: 1, green: 0.95, blue: 0.88)
    static let border = Color(red: 0.94, green: 0.85, blue: 0.72)
    static let yellow = Color(red: 0.98, green: 0.81, blue: 0.42)
    static let avatars: [Color] = [
        Color(red: 0.87, green: 0.50, blue: 0.42),
        Color(red: 0.40, green: 0.55, blue: 0.52),
        Color(red: 0.95, green: 0.90, blue: 0.73),
        Color(red: 0.86, green: 0.91, blue: 0.93),
        orange
    ]
}

struct HuddleButtonStyle: ButtonStyle {
    var yellow = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(yellow ? HuddleTheme.green : .white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .padding(.horizontal, 12)
            .background(yellow ? HuddleTheme.yellow : HuddleTheme.orange,
                        in: RoundedRectangle(cornerRadius: 18))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

struct HuddlePage<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) { content }
                .padding(24)
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
        }
        .background(HuddleTheme.cream)
        .foregroundStyle(HuddleTheme.green)
    }
}

extension View {
    func huddleCard(tinted: Bool = false) -> some View {
        self.padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tinted ? HuddleTheme.pale : .white,
                        in: RoundedRectangle(cornerRadius: 24))
            .overlay {
                RoundedRectangle(cornerRadius: 24)
                    .stroke(HuddleTheme.border, lineWidth: 1)
            }
    }
}

struct HuddleAvatar: View {
    let selection: Int
    var size: CGFloat = 48
    var body: some View {
        Image(systemName: "person.fill")
            .font(.system(size: size * 0.48))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(HuddleTheme.avatars[min(max(selection, 0), HuddleTheme.avatars.count - 1)],
                        in: RoundedRectangle(cornerRadius: size * 0.38))
            .accessibilityLabel("Your selected avatar")
    }
}

struct InterestTags: View {
    let values: [String]
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 80), alignment: .leading)], alignment: .leading) {
            ForEach(values, id: \.self) { value in
                Text(value)
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(HuddleTheme.pale, in: Capsule())
            }
        }
    }
}

struct SampleNotice: View {
    var body: some View {
        Text("Sample Huddles · For testing only")
            .font(.caption)
            .foregroundStyle(HuddleTheme.muted)
    }
}

```

## MainAppView.swift

```swift
import SwiftUI

struct HuddleinRootView: View {
    @State private var store = HuddleStore()
    var body: some View {
        Group {
            if store.completedOnboarding {
                Home()
            } else {
                ContentView()
            }
        }
        .environment(store)
        .tint(HuddleTheme.orange)
        .preferredColorScheme(.light)
    }
}

#Preview("Main app") {
    MainAppView()
        .environment(HuddleStore())
        .preferredColorScheme(.light)
}

enum HuddleTab: String, CaseIterable, Identifiable {
    case home = "Home", discover = "Discover", huddles = "Huddles", profile = "Profile"
    var id: Self { self }
    var symbol: String {
        switch self {
        case .home: "house"
        case .discover: "safari"
        case .huddles: "bubble.left.and.bubble.right"
        case .profile: "person"
        }
    }
}

struct MainAppView: View {
    @State private var tab: HuddleTab = .home
    var body: some View {
        // Each tab owns its navigation stack. The bar sits outside all stacks,
        // so it remains visible on matches, details, and conversations.
        ZStack {
            TabNavigation(tab: .home, selection: $tab)
                .opacity(tab == .home ? 1 : 0).allowsHitTesting(tab == .home)
                .accessibilityHidden(tab != .home)
            TabNavigation(tab: .discover, selection: $tab)
                .opacity(tab == .discover ? 1 : 0).allowsHitTesting(tab == .discover)
                .accessibilityHidden(tab != .discover)
            TabNavigation(tab: .huddles, selection: $tab)
                .opacity(tab == .huddles ? 1 : 0).allowsHitTesting(tab == .huddles)
                .accessibilityHidden(tab != .huddles)
            TabNavigation(tab: .profile, selection: $tab)
                .opacity(tab == .profile ? 1 : 0).allowsHitTesting(tab == .profile)
                .accessibilityHidden(tab != .profile)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HuddleBottomBar(selection: $tab)
        }
        .tint(HuddleTheme.orange)
    }
}

private struct TabNavigation: View {
    let tab: HuddleTab
    @Binding var selection: HuddleTab
    var body: some View {
        NavigationStack {
            Group {
                switch tab {
                case .home: HomeScreen(selection: $selection)
                case .discover: DiscoverView()
                case .huddles: JoinedHuddlesView(selection: $selection)
                case .profile: HuddleProfileView()
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}

private struct HuddleBottomBar: View {
    @Binding var selection: HuddleTab
    var body: some View {
        HStack(spacing: 0) {
            ForEach(HuddleTab.allCases) { tab in
                Button {
                    selection = tab
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: tab.symbol)
                            .font(.title3)
                            .frame(width: 50, height: 30)
                            .background(selection == tab ? HuddleTheme.yellow : .clear, in: Capsule())
                        Text(tab.rawValue).font(.caption2)
                    }
                    .foregroundStyle(selection == tab ? HuddleTheme.orange : HuddleTheme.muted)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == tab ? .isSelected : [])
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 4)
        .background(HuddleTheme.cream)
        .overlay(alignment: .top) { HuddleTheme.border.frame(height: 1) }
    }
}

```

## HomeScreen.swift

```swift
import SwiftUI

struct HomeScreen: View {
    @Environment(HuddleStore.self) private var store
    @Binding var selection: HuddleTab
    var body: some View {
        HuddlePage {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("HUDDLE IN").font(.caption.weight(.bold)).foregroundStyle(HuddleTheme.orange)
                    Text(store.greeting).font(.title2)
                }
                Spacer()
                HuddleAvatar(selection: store.profile.avatar)
            }
            FindHuddleCard()
            HStack {
                Text("Recommended").font(.title3)
                Spacer()
                Button("See all") { selection = .discover }
                    .font(.subheadline.weight(.semibold))
            }
            SampleNotice()
            ForEach(Array(store.recommended.prefix(3))) { huddle in
                HuddleCard(huddle: huddle)
            }
        }
    }
}

private struct FindHuddleCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Your next huddle.").font(.title2.bold())
                    Text("Groups based on your interests.")
                        .font(.subheadline).foregroundStyle(HuddleTheme.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: "face.smiling")
                    .font(.largeTitle)
                    .padding(12)
                    .background(HuddleTheme.yellow, in: RoundedRectangle(cornerRadius: 26))
                    .accessibilityHidden(true)
            }
            NavigationLink {
                RandomHuddleMatchView()
            } label: {
                Label("Find My Huddle", systemImage: "shuffle")
            }
            .buttonStyle(HuddleButtonStyle())
            Text("You choose when to join.")
                .font(.caption).foregroundStyle(HuddleTheme.muted)
                .frame(maxWidth: .infinity)
        }
        .padding(.vertical, 10)
        .huddleCard(tinted: true)
    }
}

```

## DiscoverView.swift

```swift
import SwiftUI

struct DiscoverView: View {
    @Environment(HuddleStore.self) private var store
    @State private var search = ""
    @State private var category = "For you"
    private let categories = ["For you", "Music", "Gaming", "Food", "Outdoors", "Sports", "Travel", "Art & making", "Books", "Film & TV"]
    private var results: [Huddle] {
        store.recommended.filter {
            (category == "For you" || $0.interests.contains(category)) &&
            (search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
             ($0.name + " " + $0.description + " " + $0.interests.joined(separator: " "))
                .localizedCaseInsensitiveContains(search.trimmingCharacters(in: .whitespacesAndNewlines)))
        }
    }
    var body: some View {
        HuddlePage {
            Text("Discover").font(.title2.bold())
            Text("Small groups for college life.").foregroundStyle(HuddleTheme.muted)
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(HuddleTheme.orange)
                TextField("Search groups", text: $search)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
            }
            .padding(14)
            .background(.white, in: RoundedRectangle(cornerRadius: 18))
            .overlay { RoundedRectangle(cornerRadius: 18).stroke(HuddleTheme.border) }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(categories, id: \.self) { value in
                        Button { category = value } label: {
                            Text(value).font(.caption.weight(.semibold))
                                .padding(.horizontal, 14).padding(.vertical, 10)
                                .background(category == value ? HuddleTheme.orange : HuddleTheme.pale, in: Capsule())
                                .foregroundStyle(category == value ? .white : HuddleTheme.green)
                        }
                        .accessibilityAddTraits(category == value ? .isSelected : [])
                    }
                }
            }
            SampleNotice()
            if results.isEmpty {
                Text("No Huddles found. Try another interest or search.")
            }
            ForEach(results) { HuddleCard(huddle: $0) }
            NavigationLink {
                RandomHuddleMatchView()
            } label: {
                Label("Try a random match →", systemImage: "shuffle").font(.subheadline.bold())
            }
        }
    }
}

```

## RandomHuddleMatchView.swift

```swift
import SwiftUI

struct RandomHuddleMatchView: View {
    @Environment(HuddleStore.self) private var store
    @State private var suggestedID: String?
    private var suggestion: Huddle? {
        if let suggestedID, let current = Huddle.samples.first(where: { $0.id == suggestedID }) {
            return current
        }
        return store.suggestions.first
    }
    private var alternatives: [Huddle] {
        store.suggestions.filter { $0.id != suggestion?.id }
    }
    var body: some View {
        HuddlePage {
            Text("Your match").font(.largeTitle)
            Text("Picked from groups sharing your interests and goals.")
                .foregroundStyle(HuddleTheme.muted)
            if let huddle = suggestion {
                VStack(alignment: .leading, spacing: 20) {
                    Label("SUGGESTED · SAMPLE HUDDLE", systemImage: "sparkles")
                        .font(.caption.weight(.semibold)).foregroundStyle(HuddleTheme.orange)
                    HuddleHeading(huddle: huddle, members: store.memberCount(huddle))
                    Text(huddle.description).foregroundStyle(HuddleTheme.muted)
                    InterestTags(values: huddle.interests)
                    Text("\(store.profile.interests.intersection(huddle.interests).count) shared interests · \(store.profile.goals.intersection(huddle.goals).count) shared goals")
                        .font(.subheadline)
                    if store.score(huddle) == 0 {
                        Text("Something new to explore.").font(.caption)
                    }
                }
                .huddleCard()
                JoinHuddleButton(huddle: huddle)
                Button {
                    suggestedID = alternatives.randomElement()?.id
                } label: {
                    Label("Shuffle", systemImage: "shuffle")
                }
                .buttonStyle(HuddleButtonStyle(yellow: true))
                .disabled(alternatives.isEmpty)
                .opacity(alternatives.isEmpty ? 0.5 : 1)
                if alternatives.isEmpty {
                    Text("No other available sample Huddles.").font(.caption)
                }
            } else {
                Text("You've joined all available sample Huddles. Open Huddles below to start a practice conversation.")
                    .huddleCard()
            }
            Label("Join when ready. These sample groups and conversations are stored only on this device.",
                  systemImage: "shield")
                .font(.caption).foregroundStyle(HuddleTheme.muted)
                .huddleCard(tinted: true)
        }
        .navigationTitle("Find My Huddle")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .onAppear {
            if suggestedID == nil { suggestedID = store.suggestions.first?.id }
        }
    }
}

```

## JoinedHuddlesView.swift

```swift
import SwiftUI

struct JoinedHuddlesView: View {
    @Environment(HuddleStore.self) private var store
    @Binding var selection: HuddleTab
    var body: some View {
        HuddlePage {
            Text("Your Huddles").font(.title2.bold())
            Text("Smaller circles. Space to be yourself.").foregroundStyle(HuddleTheme.muted)
            SampleNotice()
            if store.joined.isEmpty {
                VStack(alignment: .leading, spacing: 18) {
                    Image(systemName: "bubble.left.and.bubble.right").font(.largeTitle)
                    Text("Your circle starts here.").font(.title3)
                    Text("Join a sample Huddle to try a group conversation.")
                    Button("Discover Huddles") { selection = .discover }
                        .buttonStyle(HuddleButtonStyle())
                }
                .huddleCard()
            }
            ForEach(store.joined) { huddle in
                NavigationLink {
                    HuddleConversationView(huddle: huddle)
                } label: {
                    VStack(alignment: .leading, spacing: 16) {
                        HuddleHeading(huddle: huddle, members: store.memberCount(huddle))
                        Text("Open conversation →").font(.subheadline.bold())
                            .foregroundStyle(HuddleTheme.orange)
                    }
                    .huddleCard()
                }
                .buttonStyle(.plain)
            }
        }
    }
}

```

## HuddleProfileView.swift

```swift
import SwiftUI

struct HuddleProfileView: View {
    @Environment(HuddleStore.self) private var store
    var body: some View {
        HuddlePage {
            Text("Profile").font(.title2.bold())
            VStack(alignment: .leading, spacing: 18) {
                HuddleAvatar(selection: store.profile.avatar, size: 80)
                Text(store.profile.username.isEmpty ? "Your profile" : store.profile.username)
                    .font(.title2)
                Text(store.profile.bio.isEmpty ? "No bio added yet." : store.profile.bio)
                    .foregroundStyle(HuddleTheme.muted)
            }
            .huddleCard()
            Text("Your interests").font(.headline)
            InterestTags(values: store.profile.interests.sorted())
            Text("Connection goals").font(.headline)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(store.profile.goals.sorted(), id: \.self) { goal in
                    Label(goal, systemImage: "checkmark.circle")
                }
                if store.profile.goals.isEmpty {
                    Text("No connection goals selected.")
                }
            }
            .huddleCard()
            Text("\(store.joined.count) joined Huddles").font(.subheadline)
            Text("Your profile is saved on this device.").font(.caption).foregroundStyle(HuddleTheme.muted)
        }
    }
}

```

## HuddleCard.swift

```swift
import SwiftUI

struct HuddleCard: View {
    @Environment(HuddleStore.self) private var store
    let huddle: Huddle
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            NavigationLink {
                HuddleDetailView(huddle: huddle)
            } label: {
                HuddleHeading(huddle: huddle, members: store.memberCount(huddle))
            }
            .buttonStyle(.plain)
            Text(huddle.description).font(.subheadline).foregroundStyle(HuddleTheme.muted)
            InterestTags(values: huddle.interests)
            HStack {
                Text("SAMPLE HUDDLE").font(.caption2.weight(.semibold))
                    .foregroundStyle(HuddleTheme.orange)
                Spacer()
                JoinHuddleButton(huddle: huddle, compact: true)
            }
        }
        .huddleCard()
    }
}

struct HuddleHeading: View {
    let huddle: Huddle
    let members: Int
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: huddle.symbol)
                .font(.title2)
                .frame(width: 54, height: 54)
                .background(HuddleTheme.yellow, in: RoundedRectangle(cornerRadius: 18))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(huddle.name).font(.headline)
                Text("\(members) of \(huddle.capacity) members")
                    .font(.caption).foregroundStyle(HuddleTheme.muted)
            }
            Spacer(minLength: 0)
        }
    }
}

struct JoinHuddleButton: View {
    @Environment(HuddleStore.self) private var store
    let huddle: Huddle
    var compact = false
    var body: some View {
        if store.joinedIDs.contains(huddle.id) {
            NavigationLink {
                HuddleConversationView(huddle: huddle)
            } label: {
                Label(compact ? "Open" : "Open conversation", systemImage: "bubble.left")
            }
            .buttonStyle(HuddleButtonStyle())
        } else {
            Button {
                store.join(huddle)
            } label: {
                Text(huddle.members >= huddle.capacity ? "Full" : (compact ? "Join" : "Join huddle →"))
            }
            .buttonStyle(HuddleButtonStyle())
            .disabled(huddle.members >= huddle.capacity)
            .frame(maxWidth: compact ? 100 : .infinity)
        }
    }
}

```

## HuddleDetailView.swift

```swift
import SwiftUI

struct HuddleDetailView: View {
    @Environment(HuddleStore.self) private var store
    let huddle: Huddle
    var body: some View {
        HuddlePage {
            SampleNotice()
            VStack(alignment: .leading, spacing: 20) {
                HuddleHeading(huddle: huddle, members: store.memberCount(huddle))
                Text(huddle.description)
                InterestTags(values: huddle.interests)
                Text("Connection goals").font(.headline)
                ForEach(huddle.goals.sorted(), id: \.self) { Text($0).font(.subheadline) }
                Text("\(max(0, huddle.capacity - store.memberCount(huddle))) spots open")
                    .foregroundStyle(HuddleTheme.muted)
            }
            .huddleCard()
            JoinHuddleButton(huddle: huddle)
        }
        .navigationTitle("Huddle")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}

```

## HuddleConversationView.swift

```swift
import SwiftUI

struct HuddleConversationView: View {
    @Environment(HuddleStore.self) private var store
    let huddle: Huddle
    @State private var draft = ""
    var body: some View {
        VStack(spacing: 0) {
            Text("Practice conversation · Only you can see these messages.")
                .font(.caption).foregroundStyle(HuddleTheme.muted)
                .padding()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .trailing, spacing: 14) {
                        if (store.messages[huddle.id] ?? []).isEmpty {
                            Text("Say hello to try the conversation. Sample members won't reply.")
                                .foregroundStyle(HuddleTheme.muted).huddleCard()
                        }
                        ForEach(store.messages[huddle.id] ?? []) { message in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(store.profile.username.isEmpty ? "You" : store.profile.username)
                                    .font(.caption.bold())
                                Text(message.text)
                                Text(message.date, format: .dateTime.hour().minute())
                                    .font(.caption2).foregroundStyle(HuddleTheme.muted)
                            }
                            .padding(14)
                            .background(HuddleTheme.pale, in: RoundedRectangle(cornerRadius: 18))
                            .id(message.id)
                        }
                    }
                    .padding()
                }
                .onChange(of: store.messages[huddle.id]?.count) {
                    if let last = store.messages[huddle.id]?.last {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
            HStack(alignment: .bottom) {
                TextField("Message your Huddle", text: $draft, axis: .vertical)
                    .lineLimit(1...5).padding(12)
                    .background(.white, in: RoundedRectangle(cornerRadius: 16))
                Button {
                    store.send(draft, to: huddle)
                    draft = ""
                } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.largeTitle)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Send message")
            }
            .padding()
        }
        .background(HuddleTheme.cream)
        .foregroundStyle(HuddleTheme.green)
        .navigationTitle(huddle.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}

```

## huddle_togetherApp.swift

```swift
//
//  huddle_togetherApp.swift
//  huddle:together
//
//  Created by 36 BGCC Loan Library on 11/3/26.
//

import SwiftUI

@main
struct huddle_togetherApp: App {
    var body: some Scene {
        WindowGroup {
            HuddleinRootView()
        }
    }
}

```

## ContentView.swift

```swift
import SwiftUI

struct ContentView: View {

    let darkGreen = Color(red: 0.18, green: 0.23, blue: 0.20)
    let orange = Color(red: 0.79, green: 0.48, blue: 0.12)
    let cream = Color(red: 1, green: 0.97, blue: 0.93)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {

                    // Logo
                    HStack(spacing: 9) {
                        Image(systemName: "person.3.fill")
                            .font(.system(size: 24))

                        Text("huddle: together")
                            .font(.system(size: 24, weight: .bold))
                    }
                    .foregroundColor(darkGreen)

                    Spacer(minLength: 25)

                    // Main heading
                    VStack(alignment: .leading, spacing: 12) {
                        Text("SMALL GROUPS. REAL CONNECTIONS.")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(orange)

                        Text("Find your\npeople.")
                            .font(.system(size: 46, weight: .bold))
                            .foregroundColor(darkGreen)

                        Text("Meet new people, find your community, and build real friendships through small groups.")
                            .font(.system(size: 15))
                            .foregroundColor(.gray)
                    }

                    // Illustration
                    ZStack {
                        RoundedRectangle(cornerRadius: 30)
                            .fill(Color(red: 1, green: 0.93, blue: 0.84))

                        Circle()
                            .fill(Color(red: 0.94, green: 0.85, blue: 0.72))
                            .frame(width: 190, height: 190)
                            .offset(x: 65, y: -15)

                        // Three friends
                        HStack(alignment: .bottom, spacing: -12) {
                            friend(color: Color(red: 0.87, green: 0.50, blue: 0.42),
                                   height: 115)

                            friend(color: Color(red: 0.40, green: 0.55, blue: 0.52),
                                   height: 145)

                            friend(color: Color(red: 0.79, green: 0.48, blue: 0.12),
                                   height: 125)
                        }
                    }
                    .frame(height: 245)

                    // Features
                    VStack(alignment: .leading, spacing: 12) {
                        Text("✓ 3–15 in a huddle")
                        Text("✓ No real names")
                        Text("✓ Just friends")
                    }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(darkGreen)

                    // Next screen
                    NavigationLink(destination: Profile_Set_Up_()) {
                        HStack {
                            Spacer()
                            Text("Get started")
                            Image(systemName: "arrow.right")
                            Spacer()
                        }
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(height: 54)
                        .background(orange)
                        .cornerRadius(18)
                    }

                    Text("Your privacy matters. Connect at your own pace.")
                        .font(.system(size: 11))
                        .foregroundColor(.gray)
                        .frame(maxWidth: .infinity)
                }
                .padding(24)
            }
            .background(cream)
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    // Simple friend illustration
    func friend(color: Color, height: CGFloat) -> some View {
        VStack(spacing: 0) {
            Circle()
                .fill(Color(red: 0.96, green: 0.78, blue: 0.62))
                .frame(width: 55, height: 55)

            RoundedRectangle(cornerRadius: 22)
                .fill(color)
                .frame(width: 88, height: height)
        }
    }
}

#Preview("Complete app flow") {
    HuddleinRootView()
}

```

## Profile Set Up .swift

```swift
//
//  Profile Set Up .swift
//  huddle:together
//
//  Created by 36 BGCC Loan Library on 11/3/26.
//

import SwiftUI

struct Profile_Set_Up_: View {

    @Environment(HuddleStore.self) private var store
    @Environment(\.dismiss) var dismiss

    // User information
    @State var username = ""
    @State var bio = ""

    // Avatar selection
    @State var selectedAvatar = 1

    // Screen navigation
    @State var showNextScreen = false

    let orange = HuddleTheme.orange
    let darkGreen = HuddleTheme.green

    let avatarColors: [Color] = [
        Color(red: 0.87, green: 0.50, blue: 0.42),
        Color(red: 0.40, green: 0.55, blue: 0.52),
        Color(red: 0.95, green: 0.90, blue: 0.73),
        Color(red: 0.86, green: 0.91, blue: 0.93),
        Color(red: 0.79, green: 0.48, blue: 0.12)
    ]

    var body: some View {

        VStack(alignment: .leading, spacing: 20) {

            // Header
            HStack(spacing: 12) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "arrow.left")
                        .foregroundColor(darkGreen)
                }

                Text("Profile setup")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(darkGreen)

                Spacer()
            }
            .frame(height: 56)

            // Progress bar
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { number in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(number == 0
                              ? orange
                              : Color(red: 0.94, green: 0.85, blue: 0.72))
                        .frame(height: 4)
                }
            }

            Text("STEP 1 OF 3")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(orange)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {

                    // Title
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Create your profile")
                            .font(.system(size: 30, weight: .bold))
                            .foregroundColor(darkGreen)

                        Text("Let's start with a little about you.")
                            .font(.system(size: 14))
                            .foregroundColor(.gray)
                    }

                    // Avatar
                    VStack(alignment: .leading, spacing: 15) {
                        Text("Choose your avatar")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(darkGreen)

                        HStack {
                            Spacer()

                            ZStack {
                                Circle()
                                    .fill(avatarColors[selectedAvatar])
                                    .frame(width: 110, height: 110)

                                Image(systemName: "person.fill")
                                    .font(.system(size: 55))
                                    .foregroundColor(.white)
                            }

                            Spacer()
                        }

                        HStack(spacing: 12) {
                            ForEach(0..<avatarColors.count, id: \.self) { number in
                                Button {
                                    selectedAvatar = number
                                } label: {
                                    Circle()
                                        .fill(avatarColors[number])
                                        .frame(width: 45, height: 45)
                                        .overlay {
                                            if selectedAvatar == number {
                                                Circle()
                                                    .stroke(orange, lineWidth: 3)
                                                    .padding(-4)
                                            }
                                        }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }

                    // Username
                    VStack(alignment: .leading, spacing: 9) {
                        Text("Username")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(darkGreen)

                        TextField("Enter your username", text: $username)
                            .padding(15)
                            .background(Color(red: 1, green: 0.97, blue: 0.93))
                            .cornerRadius(14)

                        Text("You don't need to use your real name.")
                            .font(.system(size: 11))
                            .foregroundColor(.gray)
                    }

                    // Bio
                    VStack(alignment: .leading, spacing: 9) {
                        Text("Short bio")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(darkGreen)

                        TextField("Tell us a little about yourself", text: $bio)
                            .padding(15)
                            .background(Color(red: 1, green: 0.97, blue: 0.93))
                            .cornerRadius(14)
                    }

                    // Privacy reminder
                    HStack(spacing: 9) {
                        Image(systemName: "lock.shield")
                            .foregroundColor(orange)

                        Text("Keep personal information private.")
                            .font(.system(size: 12))
                            .foregroundColor(darkGreen)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(red: 1, green: 0.95, blue: 0.88))
                    .cornerRadius(12)
                }
                .padding(.vertical, 10)
            }

            // Continue
            Button {
                store.profile.username = username.trimmingCharacters(in: .whitespacesAndNewlines)
                store.profile.bio = bio
                store.profile.avatar = selectedAvatar
                store.save()
                showNextScreen = true
            } label: {
                HStack {
                    Spacer()
                    Text("Continue")
                    Image(systemName: "arrow.right")
                    Spacer()
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
                .frame(height: 52)
                .background(orange)
                .cornerRadius(18)
            }
            .disabled(username.trimmingCharacters(in: .whitespaces).isEmpty)
            .opacity(username.trimmingCharacters(in: .whitespaces).isEmpty ? 0.6 : 1)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 15)
        .background(HuddleTheme.cream)
        .navigationBarBackButtonHidden(true)
        .onAppear {
            username = store.profile.username
            bio = store.profile.bio
            selectedAvatar = min(max(store.profile.avatar, 0), avatarColors.count - 1)
        }
        .navigationDestination(isPresented: $showNextScreen) {
            Interests()
        }
    }
}

#Preview {
    NavigationStack {
        Profile_Set_Up_()
            .environment(HuddleStore())
    }
}

```

## Interests.swift

```swift
//
//  Interests.swift
//  huddle:together
//
//  Created by 36 BGCC Loan Library on 11/3/26.
//

import SwiftUI

struct Interests: View {

    @Environment(HuddleStore.self) private var store
    @Environment(\.dismiss) var dismiss

    // Keeps track of selected interests
    @State var selectedInterests: Set<String> = []

    // Next screen
    @State var showGoals = false

    let orange = HuddleTheme.orange
    let darkGreen = HuddleTheme.green

    // Available interests
    let interests = [
        "Music", "Gaming",
        "Food", "Sports",
        "Travel", "Art & making",
        "Books", "Outdoors",
        "Film & TV", "Just exploring"
    ]

    // Two columns
    let columns = [
        GridItem(.flexible()),
        GridItem(.flexible())
    ]

    var body: some View {

        VStack(spacing: 0) {

            // Header
            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "arrow.left")
                        .foregroundColor(.gray)
                }

                Text("Interests")
                    .font(.system(size: 18, weight: .semibold))

                Spacer()
            }
            .padding(.horizontal, 24)
            .frame(height: 56)

            // Progress bar
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { number in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(number < 2
                              ? orange
                              : Color(red: 0.94, green: 0.85, blue: 0.72))
                        .frame(height: 4)
                }
            }
            .padding(.horizontal, 24)

            Text("STEP 2 OF 3")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(orange)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.top, 10)

            // Main content
            ScrollView(showsIndicators: false) {

                VStack(alignment: .leading, spacing: 20) {

                    // Title
                    VStack(alignment: .leading, spacing: 8) {
                        Text("What do you like?")
                            .font(.system(size: 30, weight: .bold))
                            .foregroundColor(darkGreen)

                        Text("Pick at least 3 interests.")
                            .font(.system(size: 14))
                            .foregroundColor(.gray)
                    }

                    // Interest options
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(interests, id: \.self) { interest in
                            interestButton(interest)
                        }
                    }

                    // Edit message
                    HStack(spacing: 9) {
                        Image(systemName: "leaf")
                            .foregroundColor(orange)

                        Text("Edit your interests anytime.")
                            .font(.system(size: 11))
                            .foregroundColor(orange)
                    }
                    .padding(12)
                    .background(Color(red: 1, green: 0.95, blue: 0.88))
                    .cornerRadius(12)
                }
                .padding(.horizontal, 24)
                .padding(.top, 25)
                .padding(.bottom, 15)
            }

            Spacer(minLength: 5)

            // Bottom section
            VStack(spacing: 11) {

                Text("\(selectedInterests.count) selected")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(orange)

                Button {
                    store.profile.interests = selectedInterests
                    store.save()
                    showGoals = true
                } label: {
                    HStack {
                        Text("Continue")
                            .font(.system(size: 15, weight: .semibold))

                        Image(systemName: "arrow.right")
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(orange)
                    .cornerRadius(18)
                }
                .disabled(selectedInterests.count < 3)
                .opacity(selectedInterests.count < 3 ? 0.6 : 1)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 15)
        }
        .background(HuddleTheme.cream)
        .navigationBarBackButtonHidden(true)
        .onAppear { selectedInterests = store.profile.interests }
        .navigationDestination(isPresented: $showGoals) {
            Goals()
        }
    }

    // Interest button
    func interestButton(_ interest: String) -> some View {

        let isSelected = selectedInterests.contains(interest)

        return Button {
            if isSelected {
                selectedInterests.remove(interest)
            } else {
                selectedInterests.insert(interest)
            }
        } label: {

            HStack(spacing: 9) {
                Image(systemName: iconForInterest(interest))
                    .font(.system(size: 19))
                    .frame(width: 21, height: 21)

                Text(interest)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Spacer(minLength: 0)

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .semibold))
                }
            }
            .foregroundColor(darkGreen)
            .padding(13)
            .frame(maxWidth: .infinity)
            .frame(height: 65)
            .background(
                isSelected
                ? Color(red: 1, green: 0.95, blue: 0.88)
                : Color(red: 1, green: 0.97, blue: 0.93)
            )
            .cornerRadius(18)
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(
                        isSelected
                        ? orange
                        : Color(red: 0.94, green: 0.85, blue: 0.72),
                        lineWidth: isSelected ? 1.5 : 0.7
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // Icons for each interest
    func iconForInterest(_ interest: String) -> String {

        switch interest {
        case "Music":
            return "headphones"
        case "Gaming":
            return "gamecontroller"
        case "Food":
            return "fork.knife"
        case "Sports":
            return "volleyball"
        case "Travel":
            return "backpack"
        case "Art & making":
            return "paintpalette"
        case "Books":
            return "book"
        case "Outdoors":
            return "tree"
        case "Film & TV":
            return "movieclapper"
        default:
            return "sparkles"
        }
    }
}

#Preview {
    NavigationStack {
        Interests()
            .environment(HuddleStore())
    }
}

```

## Goals.swift

```swift
//
//  Goals.swift
//  huddle:together
//
//  Created by 36 BGCC Loan Library on 11/3/26.
//

import SwiftUI

struct Goals: View {

    @Environment(HuddleStore.self) private var store
    @Environment(\.dismiss) var dismiss

    // These start as false, so nothing is selected
    @State var makeFriends = false
    @State var hobbyPartners = false
    @State var similarPeople = false

    // Confirmation message
    @State var showMessage = false

    // Counts how many options are selected
    var selectedCount: Int {
        [makeFriends, hobbyPartners, similarPeople]
            .filter { $0 }.count
    }

    let orange = HuddleTheme.orange
    let darkGreen = HuddleTheme.green
    let gray = Color(red: 0.44, green: 0.48, blue: 0.45)

    var body: some View {

        VStack(alignment: .leading, spacing: 20) {

            // Header
            HStack(spacing: 12) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.title3)
                        .foregroundColor(darkGreen)
                }

                Text("Connection goals")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(darkGreen)
            }

            // Progress bars
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(orange)
                        .frame(height: 4)
                }
            }

            Text("STEP 3 OF 3")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(orange)

            // Title
            VStack(alignment: .leading, spacing: 10) {
                Text("What are you here for?")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundColor(darkGreen)

                Text("Select all that apply.")
                    .font(.system(size: 15))
                    .foregroundColor(gray)
            }

            // Options
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {

                    // Option 1
                    Button {
                        makeFriends.toggle()
                    } label: {
                        goalOption(
                            title: "Make new friends",
                            description: "Meet people to hang out with.",
                            icon: "bubble.left.and.bubble.right",
                            selected: makeFriends
                        )
                    }
                    .buttonStyle(.plain)

                    // Option 2
                    Button {
                        hobbyPartners.toggle()
                    } label: {
                        goalOption(
                            title: "Find hobby partners",
                            description: "Do more of what you enjoy.",
                            icon: "puzzlepiece",
                            selected: hobbyPartners
                        )
                    }
                    .buttonStyle(.plain)

                    // Option 3
                    Button {
                        similarPeople.toggle()
                    } label: {
                        goalOption(
                            title: "Meet similar people",
                            description: "Connect over shared interests.",
                            icon: "person.2",
                            selected: similarPeople
                        )
                    }
                    .buttonStyle(.plain)

                    // Friendship note
                    HStack(spacing: 9) {
                        Image(systemName: "person.2.fill")

                        Text("Friendship only. No swiping or follower counts.")
                            .font(.system(size: 11))
                    }
                    .foregroundColor(darkGreen)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            Spacer(minLength: 0)

            // Selected count
            Text("\(selectedCount) selected")
                .font(.system(size: 12))
                .foregroundColor(gray)
                .frame(maxWidth: .infinity)

            // Find my huddle button
            Button {
                var goals: Set<String> = []
                if makeFriends { goals.insert("Make new friends") }
                if hobbyPartners { goals.insert("Find hobby partners") }
                if similarPeople { goals.insert("Meet similar people") }
                store.finishOnboarding(goals: goals)
            } label: {
                HStack {
                    Spacer()

                    Text("Find my huddle")
                        .font(.system(size: 15, weight: .semibold))

                    Image(systemName: "arrow.right")

                    Spacer()
                }
                .foregroundColor(.white)
                .frame(height: 52)
                .background(orange)
                .cornerRadius(18)
            }
            .disabled(selectedCount == 0)
            .opacity(selectedCount == 0 ? 0.6 : 1)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 15)
        .background(HuddleTheme.cream)
        .navigationBarBackButtonHidden(true)
        .alert("You're all set!", isPresented: $showMessage) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Your profile setup is complete!")
        }
    }

    // Design for each goal option
    func goalOption(
        title: String,
        description: String,
        icon: String,
        selected: Bool
    ) -> some View {

        VStack(alignment: .leading, spacing: 12) {

            HStack {
                Image(systemName: icon)
                    .font(.title3)

                Text(title)
                    .font(.system(size: 16, weight: .semibold))

                Spacer()

                Image(systemName: selected ? "checkmark" : "")
                    .foregroundColor(.white)
                    .frame(width: 22, height: 22)
                    .background(selected ? orange : .white)
                    .cornerRadius(7)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7)
                            .stroke(orange, lineWidth: 0.7)
                    )
            }

            Text(description)
                .font(.system(size: 12))
                .foregroundColor(gray)
        }
        .foregroundColor(darkGreen)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            selected
            ? Color(red: 1, green: 0.95, blue: 0.88)
            : .white
        )
        .cornerRadius(22)
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .stroke(
                    selected ? orange : Color.gray.opacity(0.3),
                    lineWidth: 1
                )
        )
    }
}

#Preview("Goals layout only") {
    NavigationStack {
        Goals()
            .environment(HuddleStore())
    }
}

```

## Home.swift

```swift
//
//  Home.swift
//  huddle together
//
//  Created by 36 BGCC Loan Library on 11/4/26.
//

import SwiftUI

struct Home: View {
    var body: some View {
        MainAppView()
    }
}

#Preview {
    Home()
        .environment(HuddleStore())
}

```
