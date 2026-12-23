import RepoBarCore
import SwiftUI

struct IssueMenuItemView: View {
    let summary: RepoIssueSummary
    let onOpen: () -> Void
    @Environment(\.menuItemHighlighted) private var isHighlighted

    var body: some View {
        RecentItemRowView(alignment: .top, onOpen: self.onOpen) {
            RecentItemAvatar(url: self.summary.authorAvatarURL, symbol: "person.fill")
        } content: {
            VStack(alignment: .leading, spacing: 4) {
                Text(self.summary.title)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(MenuHighlightStyle.primary(self.isHighlighted))
                    .lineLimit(2)

                HStack(spacing: 6) {
                    Text(verbatim: "#\(self.summary.number)")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(MenuHighlightStyle.secondary(self.isHighlighted))
                        .lineLimit(1)

                    if let author = self.summary.authorLogin, author.isEmpty == false {
                        Text(author)
                            .font(.caption)
                            .foregroundStyle(MenuHighlightStyle.secondary(self.isHighlighted))
                            .lineLimit(1)
                    }

                    Text(RelativeFormatter.string(from: self.summary.updatedAt, relativeTo: Date()))
                        .font(.caption2)
                        .foregroundStyle(MenuHighlightStyle.secondary(self.isHighlighted))
                        .lineLimit(1)

                    Spacer(minLength: 2)

                    if self.summary.commentCount > 0 {
                        MenuStatBadge(label: nil, value: self.summary.commentCount, systemImage: "text.bubble")
                    }
                }

                if self.summary.labels.isEmpty == false {
                    MenuLabelChipsView(labels: self.summary.labels)
                }
            }
        }
    }
}
