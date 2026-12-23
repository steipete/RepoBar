#if DEBUG
    import AppKit
    import RepoBarCore
    import SwiftUI

    @MainActor
    enum MenuScreenshot {
        static func avatar(_ login: String) -> some View {
            let hue = Double(login.utf8.reduce(0) { $0 + Int($1) } % 360) / 360
            return Circle().fill(Color(hue: hue, saturation: 0.58, brightness: 0.75).gradient)
                .overlay(Text(login.prefix(1).uppercased()).font(.system(size: 11, weight: .bold)).foregroundStyle(.white))
                .frame(width: 20, height: 20)
        }

        static func capture() throws {
            let app = NSApplication.shared
            app.setActivationPolicy(.prohibited)
            let data = ScreenshotData()
            for dark in [true, false] {
                app.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                let defaults = UserDefaults(suiteName: "com.steipete.repobar.screenshot.\(UUID())")!
                let state = AppState(screenshotDefaults: defaults)
                let manager = StatusBarMenuManager(appState: state)
                let menus = try self.menus(manager: manager, data: data)
                let image = try self.render(menus, dark: dark)
                try image.write(to: URL(filePath: dark ? "repobar.png" : "repobar-light.png"), options: .atomic)
            }
        }

        private static func menus(manager: StatusBarMenuManager, data: ScreenshotData) throws -> [NSMenu] {
            let session = manager.appState.session
            let username = "steipete"
            session.account = .loggedIn(UserIdentity(username: username, host: session.settings.githubHost))
            session.contributionUser = username
            session.contributionHeatmap = data.heatmap
            session.heatmapRange = HeatmapFilter.range(span: .twelveMonths, now: data.now, alignToWeek: false)
            session.settings.heatmap.display = .submenu
            session.settings.appearance.showContributionHeader = true
            session.settings.menuCustomization.hiddenMainMenuItems = [.rateLimits, .actionsLimits, .restartToUpdate]
            session.settings.menuCustomization.hiddenRepoSubmenuItems = [.changelog, .contributors, .tags, .discussions, .worktrees]
            session.hasLoadedRepositories = true
            let repositories = data.repositories
            session.repositories = repositories.map(\.source)
            manager.recentMenuService.seedScreenshotCommits(data.commits, fullName: data.selected)

            // Build the actual menus but never run the live menu delegates or accept clicks.
            let builder = manager.menuBuilder
            let main = builder.makeMainMenu()
            builder.populateMainMenu(main, repos: repositories)
            guard let repoItem = main.items.first(where: { $0.representedObject as? String == data.selected }),
                  let repo = repoItem.submenu,
                  let issueItem = repo.items.first(where: { $0.submenu?.items.first?.action == #selector(StatusBarMenuManager.openIssues(_:)) }),
                  let issues = issueItem.submenu else { throw CocoaError(.coderInvalidValue) }

            let coordinator = manager.recentListCoordinator
            let items = data.issues
            coordinator.populateListMenu(
                issues, header: ListMenuHeader(
                    title: "Open Issues",
                    action: #selector(StatusBarMenuManager.openIssues(_:)),
                    systemImage: "exclamationmark.circle",
                    representedObject: data.selected
                ),
                extras: coordinator.issueFilterMenuItems(items: .issues(items)),
                content: .items(isEmpty: false, emptyTitle: nil) { menu in
                    for issue in items {
                        coordinator.addIssueMenuItem(issue, to: menu)
                    }
                }
            )
            for item in [repoItem, issueItem] {
                (item.view as? MenuItemHighlighting)?.setHighlighted(true)
            }
            let menus = [main, repo, issues]
            for menu in menus {
                menu.delegate = nil
                builder.refreshMenuViewHeights(in: menu, width: 360)
            }
            return menus
        }

        private static func hasHeatmap(_ view: NSView) -> Bool {
            if view is HeatmapRasterNSView {
                return view.layer?.contents != nil
            }
            return view.subviews.contains { self.hasHeatmap($0) }
        }

        private static func render(_ menus: [NSMenu], dark: Bool) throws -> Data {
            let panels = menus.map { MenuPanel(menu: $0, dark: dark) }
            let offsets: [CGFloat] = [24, 94, 231]
            let height = zip(panels, offsets).map { $0.frame.height + $1 }.max()! + 24
            let bounds = CGRect(x: 0, y: 0, width: 1144, height: height)
            let window = NSWindow(contentRect: bounds, styleMask: .borderless, backing: .buffered, defer: false)
            guard let root = window.contentView else { throw CocoaError(.coderInvalidValue) }

            root.wantsLayer = true
            let gradient = CAGradientLayer()
            gradient.frame = bounds
            gradient.type = .radial
            gradient.colors = [
                NSColor(srgbRed: 0.06, green: 0.21, blue: 0.16, alpha: 1).cgColor,
                NSColor(srgbRed: 0.043, green: 0.059, blue: 0.078, alpha: 1).cgColor
            ]
            gradient.startPoint = CGPoint(x: 0.38, y: 0.65)
            gradient.endPoint = CGPoint(x: 1, y: 1.5)
            root.layer?.addSublayer(gradient)
            for (index, panel) in panels.enumerated() {
                panel.setFrameOrigin(NSPoint(x: 24 + index * 368, y: Int(height - offsets[index] - panel.frame.height)))
                root.addSubview(panel)
            }
            root.layoutSubtreeIfNeeded()
            // HeatmapRasterNSView fills its layer asynchronously. Never publish a blank graph.
            let deadline = Date().addingTimeInterval(5)
            while !self.hasHeatmap(root) {
                guard Date() < deadline else { throw CocoaError(.coderInvalidValue) }

                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
            root.displayIfNeeded()
            guard let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: Int(bounds.width * 2),
                pixelsHigh: Int(bounds.height * 2),
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            ) else { throw CocoaError(.coderInvalidValue) }

            bitmap.size = bounds.size
            root.cacheDisplay(in: bounds, to: bitmap)
            guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }

            return png
        }
    }

    /// Reuse the hosted views offscreen. Only standard items need their title, symbol and shortcut drawn.
    private final class MenuPanel: NSView {
        override var isFlipped: Bool {
            true
        }

        private var rows: [(NSMenuItem, NSRect)] = []

        init(menu: NSMenu, dark: Bool) {
            super.init(frame: .zero)
            self.wantsLayer = true
            self.layer?.backgroundColor = (dark ? NSColor(srgbRed: 0.145, green: 0.159, blue: 0.17, alpha: 0.92) : .white).cgColor
            self.layer?.borderColor = NSColor(white: 1, alpha: 0.17).cgColor
            self.layer?.borderWidth = 0.5
            self.layer?.cornerRadius = 16
            self.layer?.shadowRadius = 10
            self.layer?.shadowOffset = CGSize(width: 0, height: -4)
            self.layer?.shadowOpacity = 0.45
            var y: CGFloat = 6
            for item in menu.items {
                if let view = item.view {
                    item.view = nil
                    view.setFrameOrigin(NSPoint(x: 0, y: y))
                    self.addSubview(view)
                    y += view.frame.height
                } else {
                    let frame = NSRect(x: 12, y: y, width: 336, height: item.isSeparatorItem ? 9 : 23)
                    self.rows.append((item, frame))
                    y += frame.height
                }
            }
            self.setFrameSize(NSSize(width: 360, height: ceil(y + 6)))
        }

        @available(*, unavailable)
        required init?(coder _: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func draw(_: NSRect) {
            let text: [NSAttributedString.Key: Any] = [.font: NSFont.menuFont(ofSize: 14), .foregroundColor: NSColor.labelColor]
            for (item, rect) in self.rows {
                if item.isSeparatorItem {
                    NSColor.separatorColor.setFill()
                    NSRect(x: rect.minX, y: rect.midY, width: rect.width, height: 1).fill()
                    continue
                }
                let iconFrame = NSRect(x: rect.minX, y: rect.midY - 7, width: 14, height: 14)
                let symbol = item.image?.withSymbolConfiguration(.init(hierarchicalColor: .labelColor))
                symbol?.draw(in: iconFrame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                let title = item.title as NSString
                let y = rect.midY - title.size(withAttributes: text).height / 2
                title.draw(at: NSPoint(x: rect.minX + 24, y: y), withAttributes: text)
                if !item.keyEquivalent.isEmpty {
                    let shortcut = "⌘" + item.keyEquivalent.uppercased() as NSString
                    shortcut.draw(at: NSPoint(x: rect.maxX - shortcut.size(withAttributes: text).width, y: y), withAttributes: text)
                }
            }
        }
    }
#endif
