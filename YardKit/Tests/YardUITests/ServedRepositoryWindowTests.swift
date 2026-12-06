// ServedRepositoryWindowTests.swift
//
// #0730: after the app serves a CLI command, a successful writing command
// for a repository no open window shows opens it -- once, in the background
// -- and nothing else opens anything. Driven with a fake opener (the
// presenter's two closures record what would have been shown), fake
// repository resolution and a fresh window store, so nothing here touches
// SwiftUI, AppKit windows or git.

import Foundation
import Testing
import YardGit
@testable import YardUI

@MainActor
private struct Harness {
    let tabs: RepositoryTabs
    let windows = WindowStore()
    let presenter = WindowPresenter()
    let opened: Recorder

    @MainActor final class Recorder {
        var background: [WindowID] = []
        var activating: [WindowID] = []
    }

    init() {
        struct Unknown: Error {}
        let contexts = [
            "/agent": WorktreeContext(topLevel: "/agent", gitDir: "/agent/.git", commonDir: "/agent/.git", worktreeName: nil),
            "/shown": WorktreeContext(topLevel: "/shown", gitDir: "/shown/.git", commonDir: "/shown/.git", worktreeName: nil),
        ]
        tabs = RepositoryTabs(resolver: { path in
            guard let context = contexts[path] else { throw Unknown() }
            return context
        })
        let opened = Recorder()
        self.opened = opened
        presenter.showInBackground = { opened.background.append($0) }
        presenter.show = { opened.activating.append($0) }
    }

    func serve(_ arguments: [String], exitCode: Int32 = 0, in path: String = "/agent") -> ServedRepositoryWindow.Outcome {
        ServedRepositoryWindow.show(
            forServedCommand: arguments, exitCode: exitCode, workingDirectory: path,
            tabs: tabs, windowStore: windows, presenter: presenter)
    }

    /// What `ContentView.onAppear` does for the window SwiftUI opens.
    func appear(_ id: WindowID) { windows.noteShown(id) }
}

@MainActor
@Test("A writing command opens its repository once, in the background, and later commands reuse it")
func writingCommandOpensOnce() throws {
    let h = Harness()
    // The launch window is on screen showing another repository.
    h.tabs.open(path: "/shown")
    let shown = try #require(h.tabs.tabs.first)
    let launch = h.windows.place(shown)
    h.appear(launch.id)
    let first = h.serve(["commit", "--no-sign", "--message", "m"])
    guard case let .presented(id) = first else {
        Issue.record("first commit did not present a window: \(first)")
        return
    }
    #expect(h.opened.background == [id])
    #expect(h.opened.activating.isEmpty, "the CLI path activated the app")
    let tab = try #require(h.tabs.tabs.first { $0.context.topLevel == "/agent" })
    #expect(h.windows.window(showing: tab.id)?.id == id)
    #expect(id != launch.id, "the agent's repository replaced the one on screen")
    h.appear(id)
    #expect(h.serve(["stage", "a.txt"]) == .alreadyShown(id))
    #expect(h.opened.background == [id], "a later command presented the window again")
}

@MainActor
@Test("Read-only and failed commands open nothing and create no tab")
func readOnlyAndFailedOpenNothing() {
    let h = Harness()
    #expect(h.serve(["whereami"]) == .ignored)
    #expect(h.serve(["--json", "status"]) == .ignored)
    #expect(h.serve(["log"]) == .ignored)
    #expect(h.serve(["commit", "--message", "m"], exitCode: 1) == .ignored)
    #expect(h.serve(["commit", "--message", "m"], in: "") == .ignored)
    #expect(h.tabs.tabs.isEmpty)
    #expect(h.opened.background.isEmpty && h.opened.activating.isEmpty)
}

@MainActor
@Test("A repository whose window is already on screen is not opened again")
func alreadyShownIsLeftAlone() throws {
    let h = Harness()
    h.tabs.open(path: "/agent")
    let tab = try #require(h.tabs.tabs.first)
    let window = h.windows.place(tab)
    h.appear(window.id)
    #expect(h.serve(["commit", "--message", "m"]) == .alreadyShown(window.id))
    #expect(h.opened.background.isEmpty && h.opened.activating.isEmpty)
}

@MainActor
@Test("A repository whose window was closed is presented again")
func closedWindowIsPresentedAgain() throws {
    let h = Harness()
    h.tabs.open(path: "/agent")
    let tab = try #require(h.tabs.tabs.first)
    let window = h.windows.place(tab)
    h.appear(window.id)
    h.windows.noteHidden(window.id)
    #expect(h.serve(["commit", "--message", "m"]) == .presented(window.id))
    #expect(h.opened.background == [window.id])
}

@MainActor
@Test("A working directory that is not a repository is refused and opens nothing")
func notARepositoryIsRefused() {
    let h = Harness()
    #expect(h.serve(["commit", "--message", "m"], in: "/nowhere") == .refused)
    #expect(h.opened.background.isEmpty)
}
