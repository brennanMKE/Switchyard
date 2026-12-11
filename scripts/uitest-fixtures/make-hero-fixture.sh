#!/bin/zsh
# make-hero-fixture.sh <dir> — the website hero screenshot's repository (#0738).
#
# Run inside the Tart guest by scripts/run-ui-tests-vm.sh; never shared,
# never host-live, NEVER the network: `origin` is a bare repository in <dir>,
# reached by path. Writes:
#
#   <dir>/origin.git          the bare "remote"
#   <dir>/Lighthouse          the toured clone (a small menu-bar status app)
#   <dir>/Lighthouse-widgets  a linked worktree on experiment/widgets
#
# History, dated relative to now so every branch tip passes the map's
# two-week recency filter (#0429) while main reaches back about five weeks;
# four fictional authors:
#
#   main                      ~24 commits, tags v1.0 and v1.1, one --no-ff
#                             merge of feature/notifications; 2 commits ahead
#                             of origin/main
#   feature/notifications     3 commits, merged into main
#   feature/uptime-chart      3 commits ahead of main's v1.1; origin has 2
#   fix/offline-contrast      2 commits off an older main: behind main
#   experiment/widgets        1 commit, checked out in the linked worktree
#
# Working tree on main: one stash, BeaconStore.swift edited and STAGED,
# README.md edited and NOT staged, StatusBadge.swift untracked.
# SwitchyardUITests/0738WebsiteHeroScreenshotUITests.swift — keep in sync.
set -euo pipefail
dir="$1"
export GIT_CONFIG_NOSYSTEM=1

rm -rf "$dir"
mkdir -p "$dir"
cd "$dir"
git init -q --bare --initial-branch=main origin.git
git init -q --initial-branch=main Lighthouse
cd Lighthouse
git config user.email maya@lighthouse.example
git config user.name 'Maya Okafor'
git config commit.gpgsign false
git remote add origin ../origin.git

now=$(date +%s)
typeset -A EMAIL=(
  'Maya Okafor' maya@lighthouse.example
  'Daniel Reyes' daniel@lighthouse.example
  'Priya Natarajan' priya@lighthouse.example
  'Tom Lindqvist' tom@lighthouse.example
)
# c <days-ago> <hour> <author> <subject> — commit what is staged.
c() {
  local stamp="@$(( now - $1 * 86400 - (12 - $2) * 3600 )) +0000"
  GIT_AUTHOR_NAME="$3" GIT_AUTHOR_EMAIL="${EMAIL[$3]}" \
  GIT_COMMITTER_NAME="$3" GIT_COMMITTER_EMAIL="${EMAIL[$3]}" \
  GIT_AUTHOR_DATE="$stamp" GIT_COMMITTER_DATE="$stamp" \
    git commit -q -m "$4"
}
# w <path> <text> — write a file (directories made) and stage it.
w() { mkdir -p "${1:h}"; print -r -- "$2" > "$1"; git add "$1"; }
# a <path> <text> — append a line and stage it.
a() { print -r -- "$2" >> "$1"; git add "$1"; }

S=Sources/Lighthouse
T=Tests/LighthouseTests

w README.md '# Lighthouse

A tiny menu bar app that watches your services and tells you when one goes dark.'
w .gitignore '.build/
.swiftpm/
*.xcuserstate'
c 35 9 'Maya Okafor' 'Initial commit'

w Package.swift '// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Lighthouse",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Lighthouse"),
        .testTarget(name: "LighthouseTests", dependencies: ["Lighthouse"]),
    ]
)'
w $S/LighthouseApp.swift 'import SwiftUI

@main
struct LighthouseApp: App {
    var body: some Scene {
        MenuBarExtra("Lighthouse", systemImage: "light.beacon.max") {
            Text("No beacons yet")
        }
    }
}'
c 34 11 'Maya Okafor' 'Add Package.swift and the app target'

w $S/BeaconMonitor.swift 'import Foundation

actor BeaconMonitor {
    var interval: Duration = .seconds(30)

    func run() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: interval)
        }
    }
}'
c 33 14 'Daniel Reyes' 'Sketch the BeaconMonitor polling loop'

a README.md '
## Building

    swift build
    swift run Lighthouse'
c 32 10 'Priya Natarajan' 'Add build instructions to the README'

w $S/Beacon.swift 'import Foundation

struct Beacon: Codable, Identifiable, Hashable {
    let id: String
    var name: String
    var url: URL
    var isUp: Bool
}'
c 30 15 'Daniel Reyes' 'Parse the status endpoint into a Beacon model'

w $T/BeaconTests.swift 'import Testing
@testable import Lighthouse

@Test func decodesABeacon() throws {
    let json = #"{"id":"api","name":"API","url":"https://api.example","isUp":true}"#
    let beacon = try JSONDecoder().decode(Beacon.self, from: Data(json.utf8))
    #expect(beacon.isUp)
}'
c 29 11 'Tom Lindqvist' 'Add unit tests for Beacon decoding'

w $S/BeaconStore.swift 'import Observation

@Observable
final class BeaconStore {
    var beacons: [Beacon] = []
    var lastError: Error?
}'
c 28 16 'Maya Okafor' 'Introduce BeaconStore for the menu'

w $S/BeaconList.swift 'import SwiftUI

struct BeaconList: View {
    let store: BeaconStore

    var body: some View {
        ForEach(store.beacons) { beacon in
            Label(beacon.name, systemImage: beacon.isUp ? "circle.fill" : "circle")
        }
    }
}'
c 27 10 'Maya Okafor' 'Show beacons in the menu bar extra'

a $S/BeaconMonitor.swift '// An empty list is a valid answer, not an error.'
c 26 13 'Daniel Reyes' 'Fix a crash when the endpoint returns an empty list'

w Resources/AccentColor.txt 'Accent: #F2A93B (lamp amber)'
c 25 11 'Priya Natarajan' 'Add the app icon and amber accent colour'

w CHANGELOG.md '# Changelog

## 1.0

- Watch any number of status endpoints from the menu bar.'
c 24 17 'Maya Okafor' 'Write release notes for 1.0'
git tag -a v1.0 -m 'Lighthouse 1.0'

a $S/BeaconMonitor.swift '// Failed polls retry with exponential backoff, capped at five minutes.'
c 22 10 'Daniel Reyes' 'Retry failed polls with exponential backoff'

w docs/Configuration.md '# Configuration

Lighthouse reads `~/.config/lighthouse/beacons.json`.'
c 21 14 'Priya Natarajan' 'Document the configuration file format'

w $S/Localizable.xcstrings '{ "sourceLanguage" : "en", "strings" : {} }'
c 20 11 'Tom Lindqvist' 'Localise the status strings'

a $S/BeaconStore.swift '// Beacons are sorted: dark ones first.'
c 19 15 'Maya Okafor' 'Sort dark beacons to the top of the menu'

base_old=$(git rev-parse HEAD)

# feature/notifications, merged later with --no-ff.
git switch -q -c feature/notifications
w $S/Notifier.swift 'import UserNotifications

struct Notifier {
    func beaconWentDark(_ beacon: Beacon) async {
        let content = UNMutableNotificationContent()
        content.title = "\(beacon.name) is down"
    }
}'
c 12 10 'Priya Natarajan' 'Post a notification when a beacon goes dark'
w $S/NotificationSettings.swift 'import SwiftUI

struct NotificationSettings: View {
    @AppStorage("notifyOnRecovery") private var notifyOnRecovery = true
    var body: some View { Toggle("Notify when a beacon recovers", isOn: $notifyOnRecovery) }
}'
c 11 15 'Priya Natarajan' 'Add a notifications pane to Settings'
a $S/Notifier.swift '// Repeated alerts for the same beacon are grouped into one thread.'
c 9 11 'Priya Natarajan' 'Group repeated alerts for the same beacon'

git switch -q main
a $S/BeaconMonitor.swift '// One JSONDecoder, shared across polls.'
c 13 9 'Daniel Reyes' 'Share one JSONDecoder across polls'

# fix/offline-contrast: branched here, never merged, main moves on — behind.
git switch -q -c fix/offline-contrast
a $S/BeaconList.swift '// Offline badges use .red at full opacity for contrast.'
c 11 16 'Tom Lindqvist' 'Raise the contrast of the offline badge'
a $S/BeaconList.swift '// Rows use semantic colours so Dark Mode follows the system.'
c 10 10 'Tom Lindqvist' 'Use semantic colours in status rows'

git switch -q main
sed -i '' 's/swift-tools-version: 5.10/swift-tools-version: 6.0/' Package.swift
git add Package.swift
c 10 14 'Maya Okafor' 'Move to Swift 6 language mode'
a $S/BeaconStore.swift '// Store updates happen on the main actor.'
c 8 11 'Daniel Reyes' 'Isolate BeaconStore to the main actor'

GIT_AUTHOR_NAME='Maya Okafor' GIT_AUTHOR_EMAIL="${EMAIL[Maya Okafor]}" \
GIT_COMMITTER_NAME='Maya Okafor' GIT_COMMITTER_EMAIL="${EMAIL[Maya Okafor]}" \
GIT_AUTHOR_DATE="@$(( now - 7 * 86400 )) +0000" GIT_COMMITTER_DATE="@$(( now - 7 * 86400 )) +0000" \
  git merge -q --no-ff feature/notifications -m "Merge branch 'feature/notifications'"

a CHANGELOG.md '
## 1.1

- Notifications when a beacon goes dark, grouped per beacon.
- Swift 6.'
c 6 15 'Maya Okafor' 'Prepare the 1.1 release'
git tag -a v1.1 -m 'Lighthouse 1.1'

# feature/uptime-chart: in progress, ahead of main; origin has two of three.
git switch -q -c feature/uptime-chart
w $S/UptimeHistory.swift 'import Foundation

struct UptimeSample: Codable { let date: Date; let isUp: Bool }

actor UptimeHistory {
    private(set) var samples: [UptimeSample] = []
}'
c 5 10 'Daniel Reyes' 'Record uptime samples in UptimeHistory'
w $S/UptimeChart.swift 'import Charts
import SwiftUI

struct UptimeChart: View {
    let samples: [UptimeSample]
    var body: some View {
        Chart(samples, id: \.date) { LineMark(x: .value("Time", $0.date), y: .value("Up", $0.isUp ? 1 : 0)) }
    }
}'
c 4 14 'Daniel Reyes' 'Draw a 24-hour uptime chart with Swift Charts'
chart_pushed=$(git rev-parse HEAD)
a $S/UptimeChart.swift '// Hovering a point shows the sample time.'
c 1 11 'Daniel Reyes' 'Show the sample time when hovering the chart'

git switch -q main
a $S/BeaconList.swift '// The menu is at least 280 pt wide on small displays.'
c 4 10 'Tom Lindqvist' 'Fix the menu width on small displays'
a README.md '
## Configuration

See [docs/Configuration.md](docs/Configuration.md).'
c 3 16 'Priya Natarajan' 'Link the configuration guide from the README'

# experiment/widgets: one commit, checked out in a linked worktree.
git switch -q -c experiment/widgets
w Widgets/LighthouseWidget.swift 'import WidgetKit
import SwiftUI

struct LighthouseWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "beacons", provider: Provider()) { _ in Text("Lighthouse") }
    }
}'
c 2 15 'Maya Okafor' 'Spike a WidgetKit extension'
git switch -q main

# Push what origin should have, then let main get ahead by two.
git push -q origin main feature/notifications fix/offline-contrast v1.0 v1.1 2>/dev/null
git push -q origin "${chart_pushed}:refs/heads/feature/uptime-chart" 2>/dev/null
git branch -q --set-upstream-to=origin/main main
git fetch -q origin
git branch -q --set-upstream-to=origin/feature/notifications feature/notifications
git branch -q --set-upstream-to=origin/fix/offline-contrast fix/offline-contrast
git branch -q --set-upstream-to=origin/feature/uptime-chart feature/uptime-chart

a $S/BeaconStore.swift '// Errors surface in the menu instead of being dropped.'
c 1 14 'Maya Okafor' 'Surface polling errors in the menu'
a $S/BeaconMonitor.swift '// Polling pauses while the Mac sleeps.'
c 0 11 'Daniel Reyes' 'Pause polling while the Mac is asleep'

git worktree add -q ../Lighthouse-widgets experiment/widgets

# A stash, then the working copy: one staged edit, one unstaged, one new file.
print -r -- '// Try a softer amber in Dark Mode.' >> Resources/AccentColor.txt
git stash push -q -m 'Try a softer amber in Dark Mode'

cat >> $S/BeaconStore.swift <<'EOF'

extension BeaconStore {
    /// The beacons that are down, most recently failed first.
    var darkBeacons: [Beacon] {
        beacons.filter { !$0.isUp }
    }
}
EOF
git add $S/BeaconStore.swift
cat >> README.md <<'EOF'

## Notifications

Lighthouse posts a notification when a beacon goes dark, and another when it
recovers. Turn either off in Settings ▸ Notifications.
EOF
cat > $S/StatusBadge.swift <<'EOF'
import SwiftUI

struct StatusBadge: View {
    let isUp: Bool
    var body: some View {
        Circle()
            .fill(isUp ? Color.green : Color.red)
            .frame(width: 8, height: 8)
    }
}
EOF
