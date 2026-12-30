import Foundation

/// Tabs of the opened island.
public enum IslandPage: String, CaseIterable, Sendable {
    case media, timer, overview
}

/// Everything that decides what the island shows and how large it is.
public struct IslandState: Sendable {
    public enum Mode: Equatable, Sendable {
        case idle
        case live(LiveActivity)
        case banner(Banner)
        case expanded(IslandPage)
    }

    /// Front activity first.
    public private(set) var live: [LiveActivity] = []
    public private(set) var banners = BannerQueue()
    public private(set) var isExpanded = false
    public private(set) var page: IslandPage = .overview

    public init() {}

    public var mode: Mode {
        if isExpanded { return .expanded(page) }
        if let banner = banners.current { return .banner(banner) }
        if let first = live.first { return .live(first) }
        return .idle
    }

    /// The second activity sits in its own bubble next to the island.
    public var bubble: LiveActivity? {
        guard case .live = mode, live.count > 1 else { return nil }
        return live[1]
    }

    // MARK: Live activities

    public mutating func start(_ activity: LiveActivity) {
        guard !live.contains(activity) else { return }
        live.insert(activity, at: 0)
    }

    public mutating func end(_ activity: LiveActivity) {
        live.removeAll { $0 == activity }
    }

    public mutating func bringToFront(_ activity: LiveActivity) {
        guard live.contains(activity) else { return }
        live.removeAll { $0 == activity }
        live.insert(activity, at: 0)
    }

    // MARK: Banners

    public mutating func present(_ banner: Banner, now: Date) { banners.present(banner, now: now) }
    @discardableResult
    public mutating func advance(now: Date) -> Bool { banners.advance(now: now) }
    public mutating func dismissBanner(now: Date) { banners.dismiss(now: now) }
    public mutating func removeBanners(_ kind: Banner.Kind, now: Date) { banners.remove(kind, now: now) }

    // MARK: Opening

    /// Opens on the page that matches what the island is currently about.
    public mutating func expand() {
        guard !isExpanded else { return }
        switch mode {
        case .banner(.timerFinished), .live(.timer): page = .timer
        case .banner(.track), .live(.nowPlaying): page = .media
        case .banner, .idle, .expanded: page = live.isEmpty ? .overview : page(for: live[0])
        }
        isExpanded = true
    }

    public mutating func collapse() { isExpanded = false }
    public mutating func select(_ page: IslandPage) { self.page = page }

    private func page(for activity: LiveActivity) -> IslandPage {
        switch activity {
        case .nowPlaying: return .media
        case .timer: return .timer
        }
    }
}
