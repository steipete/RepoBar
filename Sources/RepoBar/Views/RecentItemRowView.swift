import Kingfisher
import SwiftUI

struct RecentItemRowView<Leading: View, Content: View>: View {
    let alignment: VerticalAlignment
    let onOpen: () -> Void
    let leading: Leading
    let content: Content

    init(
        alignment: VerticalAlignment = .top,
        onOpen: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder content: () -> Content
    ) {
        self.alignment = alignment
        self.onOpen = onOpen
        self.leading = leading()
        self.content = content()
    }

    var body: some View {
        HStack(alignment: self.alignment, spacing: 8) {
            self.leading
            self.content
            Spacer(minLength: 2)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture { self.onOpen() }
    }
}

struct RecentItemAvatar: View {
    let url: URL?
    let symbol: String

    var body: some View {
        #if DEBUG
            if let url, url.scheme == "repobar-avatar" {
                MenuScreenshot.avatar(url.lastPathComponent)
            } else {
                self.image
            }
        #else
            self.image
        #endif
    }

    @ViewBuilder private var image: some View {
        if let url {
            KFImage(url)
                .placeholder { self.avatarPlaceholder }
                .resizable()
                .scaledToFill()
                .frame(width: 20, height: 20)
                .clipShape(Circle())
        } else {
            self.avatarPlaceholder
                .frame(width: 20, height: 20)
        }
    }

    private var avatarPlaceholder: some View {
        Circle()
            .fill(Color(nsColor: .separatorColor))
            .overlay(
                Image(systemName: self.symbol)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            )
    }
}
