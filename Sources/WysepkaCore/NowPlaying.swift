import Foundation

public struct NowPlaying: Equatable, Sendable {
    public var title: String
    public var artist: String
    public var album: String
    public var bundleIdentifier: String
    public var isPlaying: Bool
    public var duration: TimeInterval?
    /// Position at `timestamp`, not now. See `position(at:)`.
    public var elapsed: TimeInterval
    public var timestamp: Date?
    public var rate: Double
    public var artwork: Data?

    public init(
        title: String, artist: String = "", album: String = "", bundleIdentifier: String = "",
        isPlaying: Bool = true, duration: TimeInterval? = nil, elapsed: TimeInterval = 0,
        timestamp: Date? = nil, rate: Double = 1, artwork: Data? = nil
    ) {
        self.title = title
        self.artist = artist
        self.album = album
        self.bundleIdentifier = bundleIdentifier
        self.isPlaying = isPlaying
        self.duration = duration
        self.elapsed = elapsed
        self.timestamp = timestamp
        self.rate = rate
        self.artwork = artwork
    }

    public func position(at date: Date) -> TimeInterval {
        var position = elapsed
        if isPlaying, let timestamp { position += max(0, date.timeIntervalSince(timestamp)) * rate }
        return min(max(0, position), duration ?? .greatestFiniteMagnitude)
    }

    public func progress(at date: Date) -> Double {
        guard let duration, duration > 0 else { return 0 }
        return position(at: date) / duration
    }

    public func isSameTrack(as other: NowPlaying?) -> Bool {
        guard let other else { return false }
        return title == other.title && artist == other.artist && album == other.album
    }
}

/// Reads the output of `mediaremote-adapter.pl stream --micros`: one JSON object per line,
/// either a full snapshot or a diff against everything sent before.
public struct NowPlayingStreamParser {
    private var fields: [String: Any] = [:]

    public init() {}

    public enum Update: Equatable, Sendable {
        case playing(NowPlaying)
        case nothing
    }

    /// Returns nil for lines that carry no usable update.
    public mutating func consume(line: Data) -> Update? {
        guard
            let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
            object["type"] as? String == "data",
            let payload = object["payload"] as? [String: Any]
        else { return nil }

        if object["diff"] as? Bool != true { fields = [:] }
        for (key, value) in payload {
            if value is NSNull { fields[key] = nil } else { fields[key] = value }
        }
        return snapshot().map(Update.playing) ?? .nothing
    }

    private func snapshot() -> NowPlaying? {
        guard let title = fields["title"] as? String, !title.isEmpty else { return nil }
        let isPlaying = fields["playing"] as? Bool ?? false
        let rate = number("playbackRate") ?? 1
        return NowPlaying(
            title: title,
            artist: fields["artist"] as? String ?? "",
            album: fields["album"] as? String ?? "",
            bundleIdentifier: fields["parentApplicationBundleIdentifier"] as? String
                ?? fields["bundleIdentifier"] as? String ?? "",
            isPlaying: isPlaying,
            duration: number("durationMicros").map { $0 / 1_000_000 }.flatMap { $0 > 0 ? $0 : nil },
            elapsed: (number("elapsedTimeMicros") ?? 0) / 1_000_000,
            timestamp: number("timestampEpochMicros").map { Date(timeIntervalSince1970: $0 / 1_000_000) },
            // Some players report a rate of 0 for a moment after resuming.
            rate: rate > 0 ? rate : 1,
            artwork: (fields["artworkData"] as? String).flatMap {
                Data(base64Encoded: $0, options: .ignoreUnknownCharacters)
            }
        )
    }

    private func number(_ key: String) -> Double? { (fields[key] as? NSNumber)?.doubleValue }
}

/// Cuts a byte stream into lines. Lines with artwork are hundreds of kilobytes long and
/// arrive in many pieces, so only the new piece is searched.
public struct LineBuffer {
    private var pending = Data()

    public init() {}

    public mutating func append(_ chunk: Data) -> [Data] {
        var lines: [Data] = []
        var rest = chunk[...]
        while let newline = rest.firstIndex(of: 0x0A) {
            pending.append(rest[rest.startIndex..<newline])
            if !pending.isEmpty { lines.append(pending) }
            pending = Data()
            rest = rest[rest.index(after: newline)...]
        }
        pending.append(rest)
        return lines
    }
}
