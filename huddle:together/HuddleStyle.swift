import SwiftUI

// Shared colors and components keep every screen in the same visual family.
enum HuddleTheme {
    static let cream = Color(red: 255 / 255, green: 247 / 255, blue: 237 / 255)
    static let forest = Color(red: 46 / 255, green: 59 / 255, blue: 51 / 255)
    static let orange = Color(red: 202 / 255, green: 122 / 255, blue: 31 / 255)
    static let pale = Color(red: 255 / 255, green: 241 / 255, blue: 220 / 255)
    static let yellow = Color(red: 247 / 255, green: 204 / 255, blue: 105 / 255)
    static let border = Color(red: 0.93, green: 0.80, blue: 0.63)
    static let muted = Color(red: 0.44, green: 0.48, blue: 0.44)
}

extension View {
    func huddleCard(fill: Color = .white) -> some View {
        self.padding(18)
            .background(fill, in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(HuddleTheme.border.opacity(0.65), lineWidth: 1))
    }

    func huddleScreen() -> some View {
        self.frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(HuddleTheme.cream.ignoresSafeArea())
            .foregroundStyle(HuddleTheme.forest)
            .toolbarBackground(HuddleTheme.cream, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
    }
}

struct PrimaryLabel: View {
    let title: String
    var icon = "arrow.right"
    var yellow = false

    var body: some View {
        HStack(spacing: 12) {
            Text(title).fontWeight(.semibold)
            Image(systemName: icon)
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 17)
        .foregroundStyle(yellow ? HuddleTheme.forest : .white)
        .background(yellow ? HuddleTheme.yellow : HuddleTheme.orange, in: RoundedRectangle(cornerRadius: 18))
    }
}

struct NoteView: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "checkmark.shield")
            .font(.caption)
            .foregroundStyle(HuddleTheme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(HuddleTheme.pale, in: RoundedRectangle(cornerRadius: 12))
    }
}

// Simple vector faces stay crisp at every size and need no image downloads.
struct AvatarView: View {
    let index: Int
    var size: CGFloat = 52
    private let backgrounds: [Color] = [
        Color(red: 0.98, green: 0.88, blue: 0.83),
        Color(red: 0.96, green: 0.89, blue: 0.67),
        Color(red: 0.85, green: 0.91, blue: 0.91),
        Color(red: 0.89, green: 0.86, blue: 0.94)
    ]

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.4).fill(backgrounds[abs(index % 4)])
            Ellipse()
                .fill(index % 2 == 0 ? Color(red: 0.88, green: 0.49, blue: 0.39) : Color(red: 0.39, green: 0.56, blue: 0.51))
                .frame(width: size * 0.63, height: size * 0.73)
            HStack(spacing: size * 0.17) {
                Circle().frame(width: size * 0.045, height: size * 0.045)
                Circle().frame(width: size * 0.045, height: size * 0.045)
            }.offset(y: -size * 0.04)
            Path { path in
                path.move(to: CGPoint(x: size * 0.40, y: size * 0.57))
                path.addQuadCurve(to: CGPoint(x: size * 0.60, y: size * 0.57), control: CGPoint(x: size * 0.50, y: size * 0.76))
            }.stroke(HuddleTheme.forest, style: StrokeStyle(lineWidth: size * 0.025, lineCap: .round))
            if index == 2 {
                Image(systemName: "heart.fill")
                    .font(.system(size: size * 0.22))
                    .offset(y: -size * 0.36)
            }
        }
        .foregroundStyle(HuddleTheme.forest)
        .frame(width: size, height: size)
        .accessibilityLabel("Avatar \(index + 1)")
    }
}

struct WelcomeIllustration: View {
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                HuddleTheme.pale
                Circle().fill(HuddleTheme.yellow)
                    .frame(width: 55, height: 55)
                    .position(x: geometry.size.width * 0.79, y: 45)
                Image(systemName: "sparkles").foregroundStyle(HuddleTheme.orange)
                    .position(x: geometry.size.width * 0.16, y: 50)
                UnevenRoundedRectangle(topLeadingRadius: 85, topTrailingRadius: 85)
                    .fill(HuddleTheme.orange)
                    .frame(width: 155, height: 145)
                    .position(x: geometry.size.width * 0.51, y: 155)
                Text("huddle in").font(.caption.bold())
                    .position(x: geometry.size.width * 0.51, y: 115)
                Text("hey!").font(.headline)
                    .position(x: geometry.size.width * 0.84, y: 123)
                Ellipse().fill(HuddleTheme.border.opacity(0.5))
                    .frame(width: geometry.size.width + 30, height: 65)
                    .position(x: geometry.size.width / 2, y: 230)
                AvatarView(index: 0, size: 68)
                    .position(x: geometry.size.width * 0.24, y: 204)
                AvatarView(index: 2, size: 73)
                    .position(x: geometry.size.width * 0.52, y: 193)
                AvatarView(index: 1, size: 68)
                    .position(x: geometry.size.width * 0.78, y: 197)
            }
        }
        .frame(height: 235)
        .clipShape(RoundedRectangle(cornerRadius: 30))
        .overlay(RoundedRectangle(cornerRadius: 30).stroke(HuddleTheme.border, lineWidth: 1))
        .accessibilityLabel("Three smiling friends welcoming you into a huddle")
    }
}

struct InterestTags: View {
    let interests: [String]
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                ForEach(interests, id: \.self) { interest in
                    Text(interest).font(.caption2).padding(.horizontal, 9).padding(.vertical, 6)
                        .background(HuddleTheme.pale, in: Capsule())
                }
            }
            Text(interests.joined(separator: " · ")).font(.caption)
        }
        .foregroundStyle(HuddleTheme.orange)
    }
}
