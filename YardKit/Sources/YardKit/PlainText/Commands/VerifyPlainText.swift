// VerifyPlainText.swift — plain text for `switchyard verify` (#0753, parent #0742).

/// The verdict on one line, with the format, then the signer and key git
/// reported, when it reported them.
///
///     Good signature (ssh)
///     signer: Ada <ada@example.com>
///     key: SHA256:abc
///
/// An unsigned commit prints "No signature".
nonisolated enum VerifyPlainText: PlainTextRenderer {
    static let command = "verify"

    static func render(_ context: PlainTextContext) -> String? {
        let result = context.result
        guard let code = result["state"]?["code"]?.string else { return nil }
        var verdict: String
        switch code {
        case "noSignature": verdict = "No signature"
        case "good": verdict = "Good signature"
        case "goodUntrusted": verdict = "Good signature, untrusted key"
        case "bad": verdict = "BAD signature"
        case "expiredSignature": verdict = "Good signature, expired"
        case "expiredKey": verdict = "Good signature, expired key"
        case "revokedKey": verdict = "Good signature, revoked key"
        case "cannotCheck": verdict = "Cannot check signature"
        default: verdict = code
        }
        if let format = result["format"]?.string, format != "none" {
            verdict += " (\(format))"
        }
        if let reason = result["state"]?["reason"]?.string, !reason.isEmpty {
            verdict += ": \(reason)"
        }
        var lines = [verdict]
        if let signer = result["signer"]?.string, !signer.isEmpty { lines.append("signer: \(signer)") }
        if let key = result["key"]?.string, !key.isEmpty { lines.append("key: \(key)") }
        return lines.joined(separator: "\n")
    }
}
