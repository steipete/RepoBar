import RepoBarCore
import SwiftUI

struct ContributorMenuItemView: View {
    let summary: RepoContributorSummary
    let onOpen: () -> Void
    @Environment(\.menuItemHighlighted) private var isHighlighted

    var body: some View {
        RecentItemRowView(alignment: .top, onOpen: self.onOpen) {
            RecentItemAvatar(url: self.summary.avatarURL, symbol: "person.fill")
        } content: {
            VStack(alignment: .leading, spacing: 4) {
                Text(self.summary.login)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(MenuHighlightStyle.primary(self.isHighlighted))
                    .lineLimit(1)

                Text("\(self.summary.contributions) contributions")
                    .font(.caption)
                    .foregroundStyle(MenuHighlightStyle.secondary(self.isHighlighted))
                    .lineLimit(1)
            }
        }
    }
}
