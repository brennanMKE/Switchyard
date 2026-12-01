// DiffLineNumbersTests.swift — a diff line's old and new numbers (#0635)

import Testing
import YardGit
@testable import YardUI

private func hunk(_ header: String, old: Int, oldCount: Int, new: Int, newCount: Int,
                  _ body: [String]) -> Hunk {
    Hunk(id: "h", path: "f.txt", oldStart: old, oldCount: oldCount, newStart: new, newCount: newCount,
         header: header, body: body)
}

@Test
func contextCountsOnBothSidesRemovalsOnTheOldAndAdditionsOnTheNew() {
    let body = [" a", "-b", "-c", "+B", " d", "+e", "\\ No newline at end of file"]
    let numbers = DiffLineNumbers.of(hunk("@@ -8,4 +8,4 @@", old: 8, oldCount: 4, new: 8, newCount: 4, body))
    #expect(numbers == [
        DiffLineNumbers(old: 8, new: 8),
        DiffLineNumbers(old: 9),
        DiffLineNumbers(old: 10),
        DiffLineNumbers(new: 9),
        DiffLineNumbers(old: 11, new: 10),
        DiffLineNumbers(new: 11),
        DiffLineNumbers(),
    ])
}

@Test
func theSidesCountFromTheirOwnStarts() {
    // The diffopts fixture's code.txt edit: old line 15 became new line 17.
    let body = [" baz();", "-total = compute(1);", "+total = compute(10);", " line 16"]
    let numbers = DiffLineNumbers.of(hunk("@@ -14,3 +16,3 @@", old: 14, oldCount: 3, new: 16, newCount: 3, body))
    #expect(numbers.map(\.old) == [14, 15, nil, 16])
    #expect(numbers.map(\.new) == [16, nil, 17, 18])
}

@Test
func aCombinedHunkIsNotNumbered() {
    let numbers = DiffLineNumbers.of(hunk("@@@ -1,2 -1,2 +1,3 @@@", old: 1, oldCount: 2, new: 1, newCount: 3,
                                          ["-- old", " +theirs", "++resolved"]))
    #expect(numbers == Array(repeating: DiffLineNumbers(), count: 3))
}

@Test
func theGutterRightAlignsBothColumnsAndBlanksAMissingNumber() {
    #expect(DiffLineNumbers(old: 9, new: 10).gutter(digits: 3) == "  9  10")
    #expect(DiffLineNumbers(old: 15).gutter(digits: 3) == " 15    ")
    #expect(DiffLineNumbers(new: 117).gutter(digits: 3) == "    117")
    #expect(DiffLineNumbers().gutter(digits: 2) == "     ")
}

@Test
func theGutterIsAsWideAsTheLargestNumberInTheFile() {
    let small = hunk("@@ -1,3 +1,4 @@", old: 1, oldCount: 3, new: 1, newCount: 4, [])
    let large = hunk("@@ -95,3 +97,6 @@", old: 95, oldCount: 3, new: 97, newCount: 6, [])
    #expect(DiffLineNumbers.digits(in: [small]) == 1)
    #expect(DiffLineNumbers.digits(in: [small, large]) == 3)
    #expect(DiffLineNumbers.digits(in: []) == 1)
}

@Test
func theGutterReadsAsOldAndNewLines() {
    #expect(DiffLineNumbers(old: 9, new: 10).accessibilityLabel == "old line 9, new line 10")
    #expect(DiffLineNumbers(old: 15).accessibilityLabel == "old line 15")
    #expect(DiffLineNumbers(new: 17).accessibilityLabel == "new line 17")
    #expect(DiffLineNumbers().accessibilityLabel == nil)
}

