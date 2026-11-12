# Huddle: Together

A SwiftUI iPhone demo inspired by the supplied cream-and-orange designs. All profiles, memberships, and messages stay on this device. Sample members are fictional; there is no server, account registration, message delivery, or automatic reply.

## Open and run

The complete code is already installed in the Xcode app target. No copy-and-paste is required. Select an iPhone simulator in Xcode and press Command-R.

All Swift files are in the `huddle:together` folder beside the existing app entry point:

| File | Purpose |
| --- | --- |
| `huddle_togetherApp.swift` | The only `@main` App; opens ContentView. |
| `ContentView.swift` | Loads and saves local data; switches onboarding to the four main tabs. |
| `HuddleData.swift` | Empty user profile, sample groups, matching scores, and saved message models. |
| `HuddleStyle.swift` | Shared colors, rounded components, vector avatars, and Welcome illustration. |
| `OnboardingViews.swift` | Welcome, profile setup, interests, and connection goals. |
| `DiscoveryViews.swift` | Personalized Home, search and filters, group cards, and shuffle matching. |
| `GroupViews.swift` | Group details, guidelines, members, joined groups, and demo conversations. |
| `ProfileViews.swift` | Profile display and editing with Save and Cancel. |

If transferring to another project, create Swift files with these exact names under its app target and copy each entire file. Replace the existing app entry point rather than adding a second `@main` structure. No external packages or image assets are needed.

## Try the flow

1. Tap Get started. Choose an avatar, enter your own username, and optionally write a bio.
2. Select at least three interests and at least one connection goal. Nothing is preselected.
3. Finish onboarding to see your personalized Home.
4. Search Discover, select an interest filter, or use Find My Huddle and Shuffle.
5. Open a group, read its guidelines, and tap Agree & join.
6. Send a local demo message. Visit Huddles to reopen the conversation.
7. Edit your profile, save changes, and relaunch the app to check persistence.
8. Use Leave in a conversation to remove membership and that group's local message history.

Joining the same group twice cannot duplicate membership. Matching excludes joined groups and ranks shared interests above shared goals. Shuffle selects another available group, preferring groups with a shared interest or goal. Empty searches and joining all sample groups have dedicated empty states.

## Local storage

ContentView encodes LocalData as JSON in `@AppStorage("huddle.localData.v1")`. This includes onboarding completion, profile, joined group IDs, and messages. To try a completely new user in the simulator, delete the app and run it again. Canceling profile edits leaves the saved profile unchanged.

The UI deliberately uses a light palette on every screen to preserve the reference design. Avatars and the Welcome artwork are recreated using SwiftUI shapes. Conversation member counts and names are sample data, not connected people.
