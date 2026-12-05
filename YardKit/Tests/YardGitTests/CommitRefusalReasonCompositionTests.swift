// CommitRefusalReasonCompositionTests.swift — composing git's reason for a refused commit (#0719)

import Testing
@testable import YardGit

@Suite("#0719: CommitCreate.refusalReason")
struct CommitRefusalReasonCompositionTests {

    @Test func refusalReasonQuotesOnlyTheSummaryLineWhenNothingIsStaged() {
        let stdout = "On branch main\nUntracked files:\n\tx\n\nnothing added to commit but untracked files present (use \"git add\" to track)\n"
        #expect(CommitCreate.refusalReason(standardOutput: stdout, standardError: "")
            == "nothing is staged to commit (git: nothing added to commit but untracked files present (use \"git add\" to track))")
    }

    @Test func refusalReasonJoinsStderrThenStdoutOtherwise() {
        #expect(CommitCreate.refusalReason(standardOutput: "out\n", standardError: "  err\n")
            == "err\nout")
        #expect(CommitCreate.refusalReason(standardOutput: "", standardError: "hook said no\n")
            == "hook said no")
        #expect(CommitCreate.refusalReason(standardOutput: "\n", standardError: "") == "")
    }
}
