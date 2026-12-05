// BuildInfo.swift — which build this is, for the About panel (#0700).
//
// `scripts/stamp-build-info.sh` runs as the app target's "Stamp build info"
// phase and writes four keys into the BUILT Info.plist. This type reads them
// back from an info dictionary and formats the About panel's version line, so
// the formatting is a pure function a unit test can pin. Every key is
// optional: a SwiftUI preview or a `swift test` bundle has none of them, and
// shows "unknown" rather than crashing.

import Foundation

nonisolated public struct BuildInfo: Equatable, Sendable {
    /// Info.plist keys written by `scripts/stamp-build-info.sh`.
    public enum Key {
        public static let gitCommit = "SYGitCommit"
        public static let gitDirty = "SYGitDirty"
        public static let buildDate = "SYBuildDate"
        public static let buildConfiguration = "SYBuildConfiguration"
    }

    public static let unknown = "unknown"

    /// Short commit, e.g. `8ac07f96`, or `nil` when the key is absent.
    public let commit: String?
    /// Tracked files differed from HEAD when the app was built.
    public let isDirty: Bool
    /// UTC ISO-8601, e.g. `2026-12-05T04:12:33Z`, as stamped.
    public let buildDate: String?
    /// `Debug` or `Release`.
    public let configuration: String?

    public init(infoDictionary: [String: Any]) {
        commit = Self.nonEmpty(infoDictionary[Key.gitCommit])
        isDirty = (infoDictionary[Key.gitDirty] as? Bool) ?? false
        buildDate = Self.nonEmpty(infoDictionary[Key.buildDate])
        configuration = Self.nonEmpty(infoDictionary[Key.buildConfiguration])
    }

    /// `8ac07f96-dirty`, `8ac07f96`, or `unknown`.
    public var commitDescription: String {
        guard let commit else { return Self.unknown }
        return isDirty ? "\(commit)-dirty" : commit
    }

    /// `2026-12-05 04:12 UTC`; the raw stamp if it does not parse; `unknown`
    /// when absent.
    public var buildDateDescription: String {
        guard let buildDate else { return Self.unknown }
        guard let date = try? Date.ISO8601FormatStyle().parse(buildDate) else { return buildDate }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return "\(formatter.string(from: date)) UTC"
    }

    /// The About panel's `.version` option, shown in parentheses after the
    /// marketing version: `8ac07f96-dirty · Release · 2026-12-05 04:12 UTC`.
    public var aboutVersion: String {
        [commitDescription, configuration ?? Self.unknown, buildDateDescription]
            .joined(separator: " · ")
    }

    private static func nonEmpty(_ value: Any?) -> String? {
        guard let string = value as? String, !string.isEmpty else { return nil }
        return string
    }
}
