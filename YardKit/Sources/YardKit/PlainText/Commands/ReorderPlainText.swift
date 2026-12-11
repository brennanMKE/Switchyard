// ReorderPlainText.swift — plain text for `switchyard reorder` (#0742).

///     Moved 1a2b3c4 before 9f8e7d6
///     HEAD is now 5d6e7f8
///     See the rewrite: switchyard rewrite-diff <entryID>
nonisolated enum ReorderPlainText: PlainTextRenderer {
    static let command = "reorder"

    static func render(_ context: PlainTextContext) -> String? {
        let arguments = context.arguments
        let suffix: String
        if let reference = HistoryPlainText.value(of: "--before", in: arguments) {
            suffix = " before \(HistoryPlainText.short(reference))"
        } else if let reference = HistoryPlainText.value(of: "--after", in: arguments) {
            suffix = " after \(HistoryPlainText.short(reference))"
        } else {
            suffix = ""
        }
        return HistoryPlainText.rewrite(
            context, verb: "Moved", valueFlags: ["--before", "--after"], suffix: suffix)
    }
}
