import Foundation

/// Decides which banner is on screen, and which ones wait for their turn.
public struct BannerQueue: Sendable {
    private struct Waiting {
        let banner: Banner
        let since: Date
    }

    /// A waiting banner older than this is no longer news.
    static let staleAfter: TimeInterval = 8

    public private(set) var current: Banner?
    public private(set) var expiresAt: Date?
    private var waiting: [Waiting] = []

    public init() {}

    public mutating func present(_ banner: Banner, now: Date) {
        waiting.removeAll { $0.banner.kind == banner.kind }

        guard let shown = current, shown.kind != banner.kind else {
            show(banner, now: now)
            return
        }
        if banner.priority >= shown.priority {
            // An interrupted alert comes back afterwards, a merely informative one does not.
            if shown.priority > 2 { waiting.append(Waiting(banner: shown, since: now)) }
            show(banner, now: now)
        } else if !banner.canWait, shown.priority <= 3 {
            // A key press must get a visible response, even over a battery warning.
            waiting.append(Waiting(banner: shown, since: now))
            show(banner, now: now)
        } else if banner.canWait {
            waiting.append(Waiting(banner: banner, since: now))
        }
    }

    /// Moves on once the current banner has had its time. Returns whether anything changed.
    @discardableResult
    public mutating func advance(now: Date) -> Bool {
        guard let expiry = expiresAt, now >= expiry else { return false }
        showNext(now: now)
        return true
    }

    public mutating func dismiss(now: Date) {
        guard current != nil else { return }
        showNext(now: now)
    }

    /// Drops every banner of a kind, for example after the user turned that kind off.
    public mutating func remove(_ kind: Banner.Kind, now: Date) {
        waiting.removeAll { $0.banner.kind == kind }
        if current?.kind == kind { showNext(now: now) }
    }

    private mutating func show(_ banner: Banner, now: Date) {
        current = banner
        expiresAt = now.addingTimeInterval(banner.duration)
    }

    private mutating func showNext(now: Date) {
        current = nil
        expiresAt = nil
        waiting.removeAll { now.timeIntervalSince($0.since) > Self.staleAfter }
        guard let best = waiting.indices.max(by: {
            (waiting[$0].banner.priority, $1) < (waiting[$1].banner.priority, $0)
        }) else { return }
        show(waiting.remove(at: best).banner, now: now)
    }
}
