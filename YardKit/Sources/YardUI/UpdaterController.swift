// UpdaterController.swift
//
// #0736: in-app updates through Sparkle, as Batty does (its
// BattyKit/Sources/BattyKit/Updater/UpdaterController.swift, same author, MIT).
//
// The feed URL and the EdDSA public key come from the app's Info.plist
// (`SUFeedURL`, `SUPublicEDKey`), which takes them from the `SU_FEED_URL` and
// `SU_PUBLIC_ED_KEY` build settings (Support/Sparkle.xcconfig). Debug builds
// leave both blank. When either is empty the
// updater is never started -- so no automatic check and no first-launch
// consent prompt -- and the app menu shows "Check for Updates…" disabled.
//
// Sparkle is linked by YardUI, which only the app links. The `switchyard` CLI
// must never link it.

import Foundation
import OSLog
import Sparkle
import YardKit

nonisolated private let logger = Logger(subsystem: ServiceNames.logSubsystem, category: "updater")

/// The two Info.plist values Sparkle needs. Updates are configured only when
/// both are non-empty: a feed without a key cannot verify an update, and a key
/// without a feed has nothing to check.
nonisolated public struct UpdaterConfiguration: Equatable, Sendable {
    public let feedURL: String
    public let publicEDKey: String

    public init(feedURL: String?, publicEDKey: String?) {
        self.feedURL = (feedURL ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        self.publicEDKey = (publicEDKey ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public init(infoDictionary: [String: Any]?) {
        self.init(
            feedURL: infoDictionary?["SUFeedURL"] as? String,
            publicEDKey: infoDictionary?["SUPublicEDKey"] as? String
        )
    }

    public var isConfigured: Bool {
        !feedURL.isEmpty && !publicEDKey.isEmpty
    }
}

/// Thin wrapper around Sparkle's `SPUStandardUpdaterController`. Created on
/// first use, which is the app menu's first render at launch.
@MainActor
public final class UpdaterController {
    public static let shared = UpdaterController(
        configuration: UpdaterConfiguration(infoDictionary: Bundle.main.infoDictionary)
    )

    public let isConfigured: Bool
    private let controller: SPUStandardUpdaterController

    private init(configuration: UpdaterConfiguration) {
        isConfigured = configuration.isConfigured
        controller = SPUStandardUpdaterController(
            startingUpdater: configuration.isConfigured,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
        if !configuration.isConfigured {
            logger.info("SUFeedURL or SUPublicEDKey is empty; the updater is not started")
        }
    }

    public func checkForUpdates() {
        guard isConfigured else {
            logger.info("SUFeedURL or SUPublicEDKey is empty; Check for Updates is disabled")
            return
        }
        controller.checkForUpdates(nil)
    }
}
