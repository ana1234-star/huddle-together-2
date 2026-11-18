import SwiftUI

// Hand-drawn vector artwork: every theme shares the same ears, body, paws and face.
// The themed sprout is present even at level 1, then grows with the community.
struct MascotView: View {
    let theme: String
    var level = 1
    var size: CGFloat = 140

    var body: some View {
        Canvas { context, canvasSize in
            context.scaleBy(x: canvasSize.width / 200, y: canvasSize.height / 200)
            let stage = CGFloat(max(1, min(level, 5)))
            let green = Color(red: 0.36, green: 0.56, blue: 0.39)
            let bodyColors: [String: Color] = [
                "sports": Color(red: 0.77, green: 0.85, blue: 0.60),
                "music": Color(red: 0.72, green: 0.83, blue: 0.78),
                "arts": Color(red: 0.94, green: 0.77, blue: 0.68),
                "dance": Color(red: 0.87, green: 0.76, blue: 0.87),
                "exploring": Color(red: 0.91, green: 0.84, blue: 0.59)
            ]
            let bodyColor = bodyColors[theme] ?? HuddleTheme.yellow
            func oval(_ rect: CGRect, _ color: Color) {
                context.fill(Path(ellipseIn: rect), with: .color(color))
            }
            func stroke(_ path: Path, _ color: Color, _ width: CGFloat = 3) {
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            }
            oval(CGRect(x: 39, y: 180, width: 122, height: 10), HuddleTheme.border.opacity(0.35))
            // Animal ears, paws and a soft round body.
            oval(CGRect(x: 48, y: 103, width: 29, height: 43), bodyColor)
            oval(CGRect(x: 125, y: 103, width: 29, height: 43), bodyColor)
            oval(CGRect(x: 53, y: 108, width: 15, height: 27), HuddleTheme.pale)
            oval(CGRect(x: 132, y: 108, width: 15, height: 27), HuddleTheme.pale)
            let bodyWidth: CGFloat = 93 + stage * 5
            oval(CGRect(x: 100 - bodyWidth / 2, y: 115 - stage, width: bodyWidth, height: 66 + stage * 2), bodyColor)
            oval(CGRect(x: 57, y: 170, width: 26, height: 15), bodyColor)
            oval(CGRect(x: 117, y: 170, width: 26, height: 15), bodyColor)
            oval(CGRect(x: 78, y: 139, width: 5, height: 7), HuddleTheme.forest)
            oval(CGRect(x: 117, y: 139, width: 5, height: 7), HuddleTheme.forest)
            oval(CGRect(x: 65, y: 150, width: 16, height: 8), Color.pink.opacity(0.22))
            oval(CGRect(x: 120, y: 150, width: 16, height: 8), Color.pink.opacity(0.22))
            var smile = Path()
            smile.move(to: CGPoint(x: 91, y: 151))
            smile.addQuadCurve(to: CGPoint(x: 109, y: 151), control: CGPoint(x: 100, y: 164))
            stroke(smile, HuddleTheme.forest, 2.5)

            // Grow the entire botanical crown around its root, maintaining theme identity.
            var crown = context
            let crownScale = 0.48 + stage * 0.104
            crown.translateBy(x: 100, y: 116)
            crown.scaleBy(x: crownScale, y: crownScale)
            crown.translateBy(x: -100, y: -116)
            // Dance grows the figure from this same root. The other themes keep the shared stem.
            if theme != "dance" {
                var stem = Path()
                stem.move(to: CGPoint(x: 100, y: 117))
                stem.addCurve(to: CGPoint(x: 103, y: 43), control1: CGPoint(x: 84, y: 88), control2: CGPoint(x: 113, y: 72))
                crown.stroke(stem, with: .color(green), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                var leaf = Path()
                leaf.move(to: CGPoint(x: 99, y: 94))
                leaf.addQuadCurve(to: CGPoint(x: 68, y: 72), control: CGPoint(x: 68, y: 99))
                leaf.addQuadCurve(to: CGPoint(x: 99, y: 94), control: CGPoint(x: 101, y: 67))
                crown.fill(leaf, with: .color(green.opacity(0.75)))
                if level >= 3 {
                    var otherLeaf = Path()
                    otherLeaf.move(to: CGPoint(x: 101, y: 80))
                    otherLeaf.addQuadCurve(to: CGPoint(x: 134, y: 64), control: CGPoint(x: 127, y: 86))
                    otherLeaf.addQuadCurve(to: CGPoint(x: 101, y: 80), control: CGPoint(x: 110, y: 56))
                    crown.fill(otherLeaf, with: .color(green.opacity(0.6)))
                }
            }
            switch theme {
            case "sports":
                let ball = CGRect(x: 84, y: 18, width: 39, height: 39)
                crown.fill(Path(ellipseIn: ball), with: .color(HuddleTheme.yellow))
                crown.stroke(Path(ellipseIn: ball), with: .color(green), lineWidth: 2)
                var seams = Path()
                seams.move(to: CGPoint(x: 104, y: 19)); seams.addLine(to: CGPoint(x: 104, y: 56))
                seams.move(to: CGPoint(x: 85, y: 37)); seams.addLine(to: CGPoint(x: 122, y: 37))
                seams.move(to: CGPoint(x: 92, y: 23))
                seams.addQuadCurve(to: CGPoint(x: 92, y: 51), control: CGPoint(x: 112, y: 37))
                crown.stroke(seams, with: .color(green), lineWidth: 2)
            case "music":
                // A continuous curled botanical treble clef, not a music-note SF Symbol.
                var clef = Path()
                clef.move(to: CGPoint(x: 100, y: 101))
                clef.addCurve(to: CGPoint(x: 111, y: 94), control1: CGPoint(x: 116, y: 108), control2: CGPoint(x: 116, y: 98))
                clef.addCurve(to: CGPoint(x: 100, y: 18), control1: CGPoint(x: 108, y: 76), control2: CGPoint(x: 91, y: 34))
                clef.addCurve(to: CGPoint(x: 111, y: 31), control1: CGPoint(x: 112, y: 2), control2: CGPoint(x: 121, y: 13))
                clef.addCurve(to: CGPoint(x: 82, y: 63), control1: CGPoint(x: 108, y: 43), control2: CGPoint(x: 83, y: 48))
                clef.addCurve(to: CGPoint(x: 121, y: 70), control1: CGPoint(x: 71, y: 86), control2: CGPoint(x: 117, y: 94))
                clef.addCurve(to: CGPoint(x: 96, y: 68), control1: CGPoint(x: 124, y: 49), control2: CGPoint(x: 88, y: 50))
                clef.addQuadCurve(to: CGPoint(x: 105, y: 75), control: CGPoint(x: 94, y: 76))
                crown.stroke(clef, with: .color(green), style: StrokeStyle(lineWidth: 5, lineCap: .round))
            case "arts":
                var brush = Path()
                brush.move(to: CGPoint(x: 99, y: 63)); brush.addLine(to: CGPoint(x: 112, y: 31))
                crown.stroke(brush, with: .color(HuddleTheme.orange), style: StrokeStyle(lineWidth: 9, lineCap: .round))
                var tip = Path()
                tip.move(to: CGPoint(x: 106, y: 34))
                tip.addQuadCurve(to: CGPoint(x: 124, y: 10), control: CGPoint(x: 101, y: 15))
                tip.addQuadCurve(to: CGPoint(x: 117, y: 38), control: CGPoint(x: 136, y: 38))
                tip.closeSubpath()
                crown.fill(tip, with: .color(Color(red: 0.71, green: 0.62, blue: 0.80)))
                crown.fill(Path(ellipseIn: CGRect(x: 73, y: 38, width: 9, height: 12)), with: .color(HuddleTheme.orange.opacity(0.6)))
            case "dance":
                // The vine is the body: it leaves the pet's head and ends inside the bud.
                var dancer = Path()
                dancer.move(to: CGPoint(x: 100, y: 117))
                dancer.addCurve(to: CGPoint(x: 96, y: 78), control1: CGPoint(x: 88, y: 104), control2: CGPoint(x: 108, y: 90))
                dancer.addCurve(to: CGPoint(x: 100, y: 46), control1: CGPoint(x: 88, y: 66), control2: CGPoint(x: 96, y: 52))
                crown.stroke(dancer, with: .color(green), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                var leftArm = Path()
                leftArm.move(to: CGPoint(x: 93, y: 65))
                leftArm.addCurve(to: CGPoint(x: 68, y: 32), control1: CGPoint(x: 74, y: 56), control2: CGPoint(x: 60, y: 44))
                crown.stroke(leftArm, with: .color(green), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                var rightArm = Path()
                rightArm.move(to: CGPoint(x: 95, y: 58))
                rightArm.addCurve(to: CGPoint(x: 132, y: 26), control1: CGPoint(x: 116, y: 46), control2: CGPoint(x: 136, y: 38))
                crown.stroke(rightArm, with: .color(green), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                crown.fill(Path(ellipseIn: CGRect(x: 92, y: 32, width: 16, height: 16)), with: .color(green))
                var leaf = Path()
                leaf.move(to: CGPoint(x: 97, y: 98))
                leaf.addQuadCurve(to: CGPoint(x: 78, y: 88), control: CGPoint(x: 80, y: 104))
                leaf.addQuadCurve(to: CGPoint(x: 97, y: 98), control: CGPoint(x: 90, y: 82))
                crown.fill(leaf, with: .color(green.opacity(0.75)))
            default:
                var star = Path()
                for point in 0..<10 {
                    let angle = Double(point) * .pi / 5 - .pi / 2
                    let radius: Double = point.isMultiple(of: 2) ? 25 : 11
                    let position = CGPoint(x: 104 + cos(angle) * radius, y: 30 + sin(angle) * radius)
                    if point == 0 { star.move(to: position) } else { star.addLine(to: position) }
                }
                star.closeSubpath()
                crown.fill(star, with: .color(HuddleTheme.yellow))
                crown.stroke(star, with: .color(green), lineWidth: 2)
            }
            if level >= 4 {
                for x in [CGFloat(49), CGFloat(148)] {
                    oval(CGRect(x: x, y: 87, width: level == 5 ? 9 : 6, height: level == 5 ? 9 : 6), HuddleTheme.yellow)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel("\(theme) plant-animal mascot, level \(level)")
    }
}

struct GrowthCard: View {
    let huddle: Huddle
    let growth: GrowthState
    var compact = false
    @State private var showRules = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                MascotView(theme: huddle.id, level: growth.level, size: compact ? 74 : 124)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Our shared sprout").font(.caption).foregroundStyle(HuddleTheme.muted)
                    Text("Level \(growth.level) · \(growth.stage)").font(.headline)
                    Text("\(growth.points) growth points").font(.caption)
                }
            }
            ProgressView(value: growth.progress).tint(HuddleTheme.orange)
                .accessibilityLabel("Progress to next growth stage")
            if let threshold = growth.nextThreshold {
                Text("\(threshold - growth.points) points to level \(growth.level + 1)")
                    .font(.caption).foregroundStyle(HuddleTheme.muted)
            } else {
                Text("Thriving together. Every contribution still matters.").font(.caption)
            }
            if !compact {
                Text("Small moments of connection help us grow. No rush, no lost levels.")
                    .font(.caption).foregroundStyle(HuddleTheme.muted)
                Button("How growth works") { showRules = true }.font(.caption)
            }
        }
        .huddleCard(fill: HuddleTheme.pale)
        .sheet(isPresented: $showRules) {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("Connection, not competition").font(.title2)
                        Text("Conversation: +2, up to three qualifying messages per member each week. A new participant after the first adds +3. Replies to a different member add +1 once per recipient each week.")
                        Text("Weekly challenge: +5 once per member per week. Share a Huddle activity: +3 once per member per week.")
                        Text("For this demo, qualifying text needs at least 12 characters and 3 different words. Repeated text earns no extra points. This simple check cannot judge meaning.")
                        Text("Weeks start Monday at 00:00 UTC. Time never adds points, and plants never lose progress. Points come from real messages and weekly contributions in the huddle.")
                    }.font(.subheadline).padding(24)
                }.navigationTitle("Growing together").huddleScreen()
                    .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { showRules = false } } }
            }.presentationDetents([.medium, .large])
        }
    }
}

#Preview("Five mascot families") {
    ScrollView {
        VStack {
            ForEach(Huddle.samples) { huddle in
                Text(huddle.name)
                HStack {
                    ForEach(1...5, id: \.self) { level in
                        MascotView(theme: huddle.id, level: level, size: 65)
                    }
                }
            }
        }.padding()
    }.huddleScreen()
}
