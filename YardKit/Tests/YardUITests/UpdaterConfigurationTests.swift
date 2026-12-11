// UpdaterConfigurationTests.swift
//
// #0736: Check for Updates… is enabled, and Sparkle started, only when the
// built Info.plist carries both a feed URL and an EdDSA public key. Debug
// builds blank both (Support/Sparkle.xcconfig).

import Foundation
import Testing
import YardUI

@Suite("UpdaterConfiguration")
struct UpdaterConfigurationTests {
    private static let feed = "https://switchyard.sstools.co/appcast.xml"
    private static let key = "17V/QFAmgnEvb+YhA0+c/oA8TghcNVLOY5qYIa6aMZA="

    @Test("A feed and a key together enable updates")
    func feedAndKeyEnable() {
        #expect(UpdaterConfiguration(feedURL: Self.feed, publicEDKey: Self.key).isConfigured)
    }

    @Test("An empty or missing value disables updates", arguments: [
        (String?.none, String?.none),
        ("", ""),
        (feed, ""),
        (feed, nil),
        ("", key),
        (nil, key),
        ("  ", key),
        (feed, " \n"),
    ] as [(String?, String?)])
    func emptyValueDisables(feedURL: String?, publicEDKey: String?) {
        #expect(!UpdaterConfiguration(feedURL: feedURL, publicEDKey: publicEDKey).isConfigured)
    }

    @Test("Reads SUFeedURL and SUPublicEDKey from an Info.plist dictionary")
    func readsInfoDictionary() {
        let both: [String: Any] = ["SUFeedURL": Self.feed, "SUPublicEDKey": Self.key]
        #expect(UpdaterConfiguration(infoDictionary: both).isConfigured)
        // A Release build before the key exists: the key expands to "".
        let noKey: [String: Any] = ["SUFeedURL": Self.feed, "SUPublicEDKey": ""]
        #expect(!UpdaterConfiguration(infoDictionary: noKey).isConfigured)
        #expect(!UpdaterConfiguration(infoDictionary: nil).isConfigured)
        #expect(!UpdaterConfiguration(infoDictionary: [:]).isConfigured)
    }
}
