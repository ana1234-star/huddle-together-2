import SwiftUI

/// The open and resolved reports a moderator can review.
struct ModeratorQueueView: View {
    @EnvironmentObject private var session: HuddleSession
    @State private var reports: [ReviewReport] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Reports stay in the conversation. Resolving one only closes the queue item.")
                    .font(.caption).foregroundStyle(HuddleTheme.muted)
                if reports.isEmpty {
                    Text("No reports yet.").font(.subheadline)
                }
                ForEach(reports) { report in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(report.subject).font(.subheadline.bold())
                        Text(report.reason).font(.caption)
                        Text(report.date, style: .date).font(.caption2).foregroundStyle(HuddleTheme.muted)
                        if report.status == "open" {
                            Button("Resolve") {
                                Task {
                                    if await session.resolve(report) {
                                        reports = await session.loadOpenReports()
                                    }
                                }
                            }
                            .font(.caption.bold())
                            .foregroundStyle(HuddleTheme.orange)
                        } else {
                            Text("Resolved").font(.caption).foregroundStyle(HuddleTheme.muted)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .huddleCard()
                }
            }
            .padding(24)
        }
        .navigationTitle("Moderator queue")
        .huddleScreen()
        .task { reports = await session.loadOpenReports() }
    }
}
