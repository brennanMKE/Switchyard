# Cost ledger

Measured token counts from this project's dispatcher subagents, captured as they were reported.

**Why this file exists.** These figures are reported once, in a completion notification, and exist
nowhere else — not in git, not in a log, not in any API. When a session ends they are gone. Anything
not written down here at the moment it was measured is unrecoverable.

**Rate:** Claude Opus 5 — $5.00 per million input tokens, $25.00 per million output.
`subagent_tokens` is a combined figure with no input/output split, so cost is computed at an assumed
**85% input / 15% output** = **$8.00 per million combined tokens**. The assumption is stated wherever
a figure derived from it appears.

**Planning moved to Opus 5 on 2026-08-09** (Brennan's instruction), so planning rows now bill at
the Opus rate above and carry `(O)`. Rows marked `(F)` predate the change. **Implementation rounds
from 2026-08-17 carry `(S)`** — Sonnet at $3/$15 per million, the same 85/15 split, so **$4.80 per
million combined**. They are measured, not estimated: a subagent reports its token count once, in a
completion notification that exists nowhere else.

**Fable 5**, used for planning until then, billed at $10.00 per million input and $50.00 per million output; the
same 85/15 assumption gives **$16.00 per million combined tokens**. Rows using it are marked `(F)`.

**Local implementation via Ornith/LM Studio is $0.00** at any volume and is not listed here.

## Measured dispatcher subagent runs

| Date | Issue | Subagent purpose | Tokens (measured) | Cost @ $8/MTok |
|---|---|---|---:|---:|
| 2026-08-06 | #0070 | Dispatch round 1 (initial run) | 35,523 | $0.28 |
| 2026-08-06 | #0070 | Dispatch round 1 (resumed after early return) | 49,526 | $0.40 |
| 2026-08-06 | #0070 | Dispatch round 2 (sandbox-blocked, no output) | 33,338 | $0.27 |
| 2026-08-06 | #0070 | Dispatch round 3 (converged) | 54,035 | $0.43 |
| 2026-08-06 | #0011 | Dispatch round 1 (rejected — exit codes swapped) | 50,281 | $0.40 |
| 2026-08-06 | #0011 | Dispatch round 2 (rejected — stdout contract still broken) | 44,269 | $0.35 |
| 2026-08-06 | #0010 | Dispatch round 1 (timed out, broken build) | 49,698 | $0.40 |
| 2026-08-06 | #0085 | Dispatch round 1 (correct code, spec defect found) | 47,061 | $0.38 |
| 2026-08-06 | #0001–#0005 | Work-log format conversion | 28,417 | $0.23 |
| 2026-08-06 | #0006–#0009 | Work-log format conversion | 25,992 | $0.21 |
| 2026-08-06 | #0024 | Work-log format conversion | 19,096 | $0.15 |
| 2026-08-06 | #0098 | Dispatch round 1 (failed: sandbox denial, exit 7) | 45,120 | $0.36 |
| 2026-08-06 | #0098 | Dispatch round 2 (converged, 190s) | 55,326 | $0.44 |
| 2026-08-06 | #0090 | Dispatch round 1 (REJECTED, 1289s) | 50,649 | $0.41 |
| 2026-08-06 | #0090 | Dispatch round 2 (accepted, 139s) | 45,920 | $0.37 |
| 2026-08-06 | #0090 | Failure post-mortem subagent | 77,282 | $0.62 |
| 2026-08-06 | — | Cross-cutting post-mortem over all failed rounds | 134,166 | $1.07 |
| 2026-08-06 | #0086 | Dispatch round 1 (REJECTED, 125s) | 47,974 | $0.38 |
| 2026-08-06 | #0086 | Dispatch round 2 (accepted, 302s) | 60,608 | $0.48 |
| 2026-08-06 | #0091 | Dispatch round 1 (accepted, 782s) | 62,046 | $0.50 |
| 2026-08-06 | #0087 | Dispatch round 1 (REJECTED, 856s) | 124,876 | $1.00 |
| 2026-08-06 | #0092 | Dispatch round 1 (accepted, 437s) | 50,143 | $0.40 |
| 2026-08-06 | #0087 | Dispatch round 2 (accepted, 1548s) | 80,048 | $0.64 |
| 2026-08-06 | #0093 | Dispatch round 1 (REJECTED, timed out at 1800s) | 60,714 | $0.49 |
| 2026-08-06 | #0102 | Dispatch round 1 (REJECTED, 1044s) | 114,261 | $0.91 |
| 2026-08-06 | #0102 | Dispatch round 2 (REJECTED, 132s) | 58,603 | $0.47 |
| 2026-08-06 | #0102 | Dispatch round 3 (95%, finished by hand) | 58,121 | $0.46 |
| 2026-08-06 | #0093 | Dispatch round 2 (accepted, 686s) | 50,650 | $0.41 |
| 2026-08-06 | #0104 | Dispatch round 1 (accepted, 648s) | 47,260 | $0.38 |
| 2026-08-06 | #0099 | Dispatch round 1 (accepted, 1044s) | 41,981 | $0.34 |
| 2026-08-06 | #0100 | Dispatch round 1 (accepted, 471s) | 42,344 | $0.34 |
| 2026-08-06 | #0094 | Dispatch round 1 (accepted, 1019s) | 56,551 | $0.45 |
| 2026-08-06 | #0012 | Dispatch round 1 (REJECTED, timed out at 1800s) | 37,875 | $0.30 |
| 2026-08-07 | #0020 | Dispatch round 1 (REJECTED, timed out at 1800s) | 54,972 | $0.44 |
| 2026-08-07 | #0012 | Dispatch round 2 (REJECTED, timed out at 1800s) | 72,322 | $0.58 |
| 2026-08-07 | #0012 | Dispatch round 3 (accepted, 504s) | 51,411 | $0.41 |
| 2026-08-07 | #0020 | Dispatch round 2 (REJECTED, red suite) | 62,080 | $0.50 |
| 2026-08-07 | #0020 | Dispatch round 3 (accepted, 246s) | 52,087 | $0.42 |
| 2026-08-07 | #0013 | Dispatch round 1 (no output, truncated write) | 48,408 | $0.39 |
| 2026-08-07 | #0014 | Dispatch round 1 (no output, truncated write) | 45,134 | $0.36 |
| 2026-08-07 | #0014 | Dispatch round 2 (timed out, placeholder bodies) | 44,477 | $0.36 |
| 2026-08-07 | #0113 | Dispatch round 1 (sandbox rejection, no output) | 41,137 | $0.33 |
| 2026-08-07 | #0113 | Dispatch round 2 (REJECTED, red suite) | 51,226 | $0.41 |
| 2026-08-07 | #0014 | Round 3 dispatch blocked by unmerged review | 44,255 | $0.35 |
| 2026-08-07 | #0113 | Dispatch round 3 + hand finish (accepted) | 52,198 | $0.42 |
| 2026-08-07 | #0014 | Dispatch round 3 (REJECTED, review defect) | 59,498 | $0.48 |
| 2026-08-07 | #0107 | Dispatch round 1 (accepted, 176s) | 37,723 | $0.30 |
| 2026-08-07 | #0111 | Dispatch round 1 (REJECTED, fabricated comments) | 38,174 | $0.31 |
| 2026-08-07 | #0014 | Dispatch round 4 + hand finish (accepted) | 64,602 | $0.52 |
| 2026-08-07 | #0111 | Dispatch round 2 + hand finish (accepted) | 42,137 | $0.34 |
| 2026-08-07 | #0106 | Dispatch round 1 (REJECTED, unfalsifiable assertions) | 38,807 | $0.31 |
| 2026-08-07 | #0106 | Dispatch round 2 + hand finish (accepted) | 41,050 | $0.33 |
| 2026-08-07 | #0105 | Dispatch round 1 + hand finish (accepted) | 44,917 | $0.36 |
| 2026-08-07 | #0112 | Dispatch round 1 (REJECTED, unrunnable mutations) | 40,053 | $0.32 |
| 2026-08-07 | #0095 | Dispatch round 1 (REJECTED, tests never compiled) | 57,216 | $0.46 |
| 2026-08-07 | #0095 | Dispatch round 2 + hand finish (accepted) | 55,081 | $0.44 |
| 2026-08-07 | #0112 | Dispatch round 2 (REJECTED, cherry-pick fixture untouched) | 53,571 | $0.43 |
| 2026-08-07 | #0110 | Dispatch round 1 (accepted) | 53,310 | $0.43 |
| 2026-08-07 | #0112 | Dispatch round 3 (accepted) | 54,826 | $0.44 |
| 2026-08-07 | #0096 | Dispatch round 1 (REJECTED, no tests written) | 50,676 | $0.41 |
| 2026-08-07 | #0088 | Dispatch round 1 (REJECTED, two assertions absent, scope violation) | 62,839 | $0.50 |
| 2026-08-07 | #0096 | Dispatch round 2 (REJECTED, test file does not compile) | 64,158 | $0.51 |
| 2026-08-07 | #0088 | Dispatch round 2 + hand finish (accepted) | 65,420 | $0.52 |
| 2026-08-07 | #0096 | Dispatch round 3 (REJECTED, timeout; cap spent, split to #0120) | 53,429 | $0.43 |
| 2026-08-07 | #0117 | Dispatch round 1 + hand finish (accepted) | 48,971 | $0.39 |
| 2026-08-07 | #0013 | Dispatch round 2 (REJECTED, no tests, fabricated report) | 62,109 | $0.50 |
| 2026-08-07 | #0013 | Dispatch round 3 + hand finish (accepted) | 63,774 | $0.51 |
| 2026-08-07 | #0120 | Dispatch round 1 (FAILED, hung inference, zero output) | 45,710 | $0.37 |
| 2026-08-07 | #0120 | Round-2 guard refusal, no round spent | 39,653 | $0.32 |
| 2026-08-07 | #0120 | Dispatch round 2 + hand finish (accepted) | 62,182 | $0.50 |
| 2026-08-07 | #0114 | Dispatch round 1 (REJECTED, deadlocking test, unbuildable criteria) | 67,757 | $0.54 |
| 2026-08-07 | #0119 | Dispatch round 1 (REJECTED, red suite reported as green) | 59,665 | $0.48 |
| 2026-08-07 | #0114 | Dispatch round 2 + hand finish (accepted) | 59,241 | $0.47 |
| 2026-08-07 | #0119 | Dispatch round 2 + hand finish (accepted) | 60,583 | $0.48 |
| 2026-08-07 | #0121 | Dispatch round 1 (REJECTED, removed a line with two jobs) | 46,854 | $0.37 |
| 2026-08-07 | #0121 | Dispatch round 2 (FAILED, compaction fabricated history) | 50,014 | $0.40 |
| 2026-08-07 | #0116 | Dispatch round 1 (REJECTED, timeout, signatures not supplied) | 59,663 | $0.48 |
| 2026-08-07 | #0118 | Dispatch round 1 (accepted, no hand finish) | 58,213 | $0.47 |
| 2026-08-07 | #0116 | Dispatch round 2 + hand finish (accepted) | 67,812 | $0.54 |
| 2026-08-07 | #0122 | Dispatch round 1 + hand finish (accepted) | 56,208 | $0.45 |
| 2026-08-07 | #0097 | Dispatch round 1 (REJECTED, fixture path never matched git's) | 67,185 | $0.54 |
| 2026-08-07 | #0097 | Dispatch round 2 (REJECTED, found a real production defect) | 65,428 | $0.52 |
| 2026-08-07 | #0097 | Dispatch round 3 + hand finish (accepted) | 49,704 | $0.40 |
| 2026-08-07 | #0123 | Dispatch round 1 (accepted, app-launch fix) | 65,077 | $0.52 |
| 2026-08-07 | #0126 | Dispatch round 1 + hand finish (accepted) | 41,760 | $0.33 |
| 2026-08-07 | #0124 | Dispatch round 1 (FAILED, hung inference, no code) | 44,636 | $0.36 |
| 2026-08-07 | #0124 | Dispatch round 2 (REJECTED, sandbox reject mid-edit) | 43,288 | $0.35 |
| 2026-08-07 | #0124 | Dispatch round 3 (REJECTED, no tests; cap spent) | 61,388 | $0.49 |
| 2026-08-07 | #0108 | Fable planning update to code level | 93,698 | $0.75 |
| 2026-08-07 | #0108 | Dispatch round 1 (ACCEPTED, no hand finish) | 65,164 | $0.52 |
| 2026-08-07 | #0109 | Fable planning update to code level | 94,382 | $0.75 |
| 2026-08-07 | #0109 | Dispatch round 1 + hand finish (accepted) | 72,666 | $0.58 |
| 2026-08-07 | #0017 | Dispatch round 1 — FAILED, no code (context exhaustion) | 48,824 | $0.39 |
| 2026-08-07 | #0127 | Fable planning pass, re-author to code level (F) | 148,904 | $2.38 |
| 2026-08-07 | #0016 | Fable planning pass, re-author to code level + split (F) | 189,586 | $3.03 |
| 2026-08-07 | #0127 | Dispatch round 1 (accepted, one hand-finish line) | 51,082 | $0.41 |
| 2026-08-07 | #0017 | Dispatch round 1 retry on fixed harness (accepted) | 55,219 | $0.44 |
| 2026-08-07 | #0019 | Dispatch round 1 (rejected, incomplete) + failure analysis | 69,807 | $0.56 |
| 2026-08-07 | #0018 | Fable planning pass, re-author to code level (F) | 201,161 | $3.22 |
| 2026-08-07 | #0018 | Dispatch round 1 (accepted, one round) | 56,016 | $0.45 |
| 2026-08-07 | #0019 | Dispatch round 2 (accepted with hand finish) | 70,873 | $0.57 |
| 2026-08-07 | #0015 | Fable planning pass, re-author to code level (F) | 250,956 | $4.02 |
| 2026-08-07 | #0016 | Dispatch round 1 (accepted) + ~25min stranded in await | 58,592 | $0.47 |
| 2026-08-07 | #0015 | Dispatch round 1 (accepted) + stranded-await re-poll | 114,910 | $0.92 |
| 2026-08-07 | #0021/#0023/#0128 | Fable planning pass, three-way split + measure (F) | 303,020 | $4.85 |
| 2026-08-07 | #0025 | Fable planning pass, re-author to code level (F) | 225,068 | $3.60 |
| 2026-08-07 | #0021 | Dispatch round 1 (accepted) | 68,364 | $0.55 |
| 2026-08-07 | #0023 | Dispatch round 1 (accepted) | 73,262 | $0.59 |
| 2026-08-07 | #0026 | Fable planning pass + filed #0129 gap issue (F) | 176,309 | $2.82 |
| 2026-08-07 | #0025 | Dispatch round 1 (accepted) | 65,062 | $0.52 |
| 2026-08-07 | #0026 | Dispatch round 1 (accepted) | 64,950 | $0.52 |
| 2026-08-07 | #0128 | Dispatch round 1 (accepted) | 46,991 | $0.38 |
| 2026-08-07 | #0129 | Fable planning pass + filed #0130-#0136 (F) | 181,156 | $2.90 |
| 2026-08-07 | #0129 | Dispatch round 1 FAILED — no anthropic provider (0 model tokens) | 43,819 | $0.35 |
| 2026-08-07 | #0130 | Fable planning pilot for the wire-encoding family (F) | 125,631 | $2.01 |
| 2026-08-07 | #0131 | Fable planning pilot, Decision 6 verdict (F) | 157,109 | $2.51 |
| 2026-08-07 | #0134 | Fable planning pilot, Decision 5 verdict + filed #0137 (F) | 194,573 | $3.11 |
| 2026-08-07 | #0131 | Dispatch round 1 (accepted) | 56,305 | $0.45 |
| 2026-08-07 | #0130 | Dispatch round 1 (accepted) | 57,397 | $0.46 |
| 2026-08-07 | #0133 | Fable planning pilot, Decision 5 case-name clause (F) | 182,877 | $2.93 |
| 2026-08-07 | #0132 | Fable planning pass, diff/blame payloads (F) | 183,863 | $2.94 |
| 2026-08-07 | #0132 | Dispatch round 1 (accepted) | 61,228 | $0.49 |
| 2026-08-07 | #0133 | Dispatch round 1 (accepted) | 62,430 | $0.50 |
| 2026-08-07 | #0136 | Fable planning pass, signing payloads (F) | 160,045 | $2.56 |
| 2026-08-07 | #0137 | Dispatch round 1 (accepted) | 63,018 | $0.50 |
| 2026-08-07 | #0134 | Dispatch round 1 (accepted; heredoc thrash, 1.8M local tokens) | 61,778 | $0.49 |
| 2026-08-07 | #0135 | Fable planning pilot + filed #0138 (F) | 211,501 | $3.38 |
| 2026-08-07 | #0135 | Dispatch round 1 (accepted) | 65,678 | $0.53 |
| 2026-08-07 | #0136 | Dispatch round 1 (accepted) | 68,361 | $0.55 |
| 2026-08-07 | #0138 | Dispatch round 1 (accepted) | 60,615 | $0.48 |
| 2026-08-07 | M1 | Fable milestone review; filed #0139-#0145 (F) | 110,872 | $1.77 |
| 2026-08-07 | #0140 | Fable planning pass, non-repository gate (F) | 161,031 | $2.58 |
| 2026-08-07 | #0141 | Fable planning pass, ExitClass + filed #0146 (F) | 144,866 | $2.32 |
| 2026-08-07 | #0140 | Dispatch round 1 (accepted) | 62,011 | $0.50 |
| 2026-08-07 | #0141 | Dispatch round 1 (accepted) | 62,673 | $0.50 |
| 2026-08-07 | #0139 | Fable planning pass, GCResult struct (F) | 148,576 | $2.38 |
| 2026-08-07 | #0139 | Dispatch round 1 (stashed its own work; recovered) | 56,260 | $0.45 |
| 2026-08-07 | #0146 | Fable planning pass + filed #0147 (F) | 154,778 | $2.48 |
| 2026-08-07 | #0146 | Dispatch round 1 (accepted) | 55,482 | $0.44 |
| 2026-08-07 | #0147 | Dispatch round 1 (accepted) | 51,957 | $0.42 |
| 2026-08-07 | #0029 | Fable planning pass + filed #0149/#0150 (F) | 165,982 | $2.66 |
| 2026-08-07 | #0027 | Fable planning pass + filed #0151/#0152 (F) | 243,167 | $3.89 |
| 2026-08-07 | #0029 | Dispatch round 1 FAILED — model reloaded mid-round | 44,296 | $0.35 |
| 2026-08-07 | #0032 | Fable planning pass, flock design (F) | 167,213 | $2.68 |
| 2026-08-07 | #0036 | Fable planning pass, keyless signing verification (F) | 179,259 | $2.87 |
| 2026-08-07 | #0042 | Fable planning pass + filed #0153/#0154 (F) | 189,902 | $3.04 |
| 2026-08-07 | #0029 | Dispatch round 1 re-run (accepted) | 60,369 | $0.48 |
| 2026-08-07 | #0028 | Fable planning pass + filed #0155/#0156/#0157 (F) | 229,612 | $3.67 |
| 2026-08-07 | #0031 | Fable planning pass, union-comparison guard (F) | 221,254 | $3.54 |
| 2026-08-07 | #0041 | Fable planning pass + filed #0158/#0159 (F) | 253,591 | $4.06 |
| 2026-08-07 | #0027 | Dispatch round 1 (accepted) | 73,145 | $0.59 |
| 2026-08-07 | #0043 | Fable planning pass + filed #0160 (F) | 219,170 | $3.51 |
| 2026-08-07 | #0040 | Fable planning pass + filed #0161/#0162 (F) | 234,906 | $3.76 |
| 2026-08-07 | #0037 | Fable planning pass + filed #0163 decision (F) | 169,693 | $2.72 |
| 2026-08-08 | #0033 | Fable planning pass, prune ordering invariant (F) | 241,452 | $3.86 |
| 2026-08-08 | #0030 | Fable planning pass + filed #0164 (F) | 236,059 | $3.78 |
| 2026-08-08 | #0028 | Dispatch r1+r2 + review (O) | 81,851 | $1.31 |
| 2026-08-08 | #0030 | Dispatch r1 + review (O) | 52,592 | $0.84 |
| 2026-08-08 | #0034 | Fable planning: umbrella + filed #0165-#0171 (F) | 280,785 | $4.49 |
| 2026-08-08 | #0030 | Dispatch r2 + review (O) | 101,422 | $1.62 |
| 2026-08-08 | #0165 | Dispatch r1 + review (O) | 58,793 | $0.94 |
| 2026-08-08 | #0165 | Dispatch r2 + review (O) | 52,545 | $0.84 |
| 2026-08-08 | #0166 | Dispatch r1 + review (O) | 61,931 | $0.99 |
| 2026-08-08 | #0032 | Dispatch r1 + review (O) | 66,724 | $1.07 |
| 2026-08-08 | #0155 | Fable planning: re-author to code level (F) | 192,559 | $3.08 |
| 2026-08-08 | #0033 | Dispatch r1 + review (O) | 81,945 | $1.31 |
| 2026-08-08 | #0044 | Fable planning: umbrella + filed #0172, #0173 (F) | 259,409 | $4.15 |
| 2026-08-08 | #0155 | Dispatch r1+r2 + review (O) | 77,907 | $1.25 |
| 2026-08-08 | #0172 | Dispatch r1 + review (O) | 60,037 | $0.96 |
| 2026-08-08 | #0173 | Dispatch r1 + review (O) | 59,906 | $0.96 |
| 2026-08-08 | #0031 | Dispatch r1 + review (O) | 69,312 | $1.11 |
| 2026-08-08 | #0167 | Fable planning: re-author to code level (F) | 219,108 | $3.51 |
| 2026-08-08 | #0042 | Dispatch r1 + review (O) | 71,873 | $1.15 |
| 2026-08-08 | #0168 | Fable planning: re-author + filed #0175 (F) | 301,011 | $4.82 |
| 2026-08-08 | #0167 | Dispatch r1+r2 + review (O) | 75,611 | $1.21 |
| 2026-08-08 | #0041 | Dispatch r1 + review (O) | 72,098 | $1.15 |
| 2026-08-08 | #0170 | Fable planning: re-author to code level (F) | 268,440 | $4.30 |
| 2026-08-08 | #0168 | Dispatch r1+r2 + review (O) | 118,488 | $1.90 |
| 2026-08-08 | #0169 | Fable planning: re-author to code level (F) | 292,247 | $4.68 |
| 2026-08-08 | #0170 | Dispatch r1+r2 + review (O) | 80,548 | $1.29 |
| 2026-08-08 | #0169 | Dispatch r1+r2 + review (O) | 96,364 | $1.54 |
| 2026-08-08 | #0040 | Dispatch r1 + review (O) | 77,021 | $1.23 |
| 2026-08-08 | #0181 | Fable planning: author to code level (F) | 154,773 | $2.48 |
| 2026-08-08 | #0043 | Dispatch r1 + review (O) | 86,092 | $1.38 |
| 2026-08-08 | #0151 | Fable planning: author to code level (F) | 278,794 | $4.46 |
| 2026-08-08 | #0151 | Dispatch r1+r2 + review (O) | 86,127 | $1.38 |
| 2026-08-08 | #0181 | Dispatch r1 + review (O) | 78,108 | $1.25 |
| 2026-08-08 | #0182 | Fable planning: re-author + filed #0185 (F) | 199,317 | $3.19 |
| 2026-08-08 | #0036 | Dispatch r1 + review (O) | 84,049 | $1.34 |
| 2026-08-08 | #0152 | Fable planning: re-author + filed #0186 (F) | 254,722 | $4.08 |
| 2026-08-08 | #0176 #0177 | Fable planning: both authored to code level (F) | 210,849 | $3.37 |
| 2026-08-08 | #0152 | Dispatch r1+r2 + review (O) | 98,394 | $1.57 |
| 2026-08-08 | #0176 #0177 | Dispatch (3 rounds) + review (O) | 117,130 | $1.87 |
| 2026-08-08 | #0182 | Dispatch r1 + review, in-context (O) | 46,000 | $0.74 |
| 2026-08-08 | #0185 | Dispatch r1 + review, in-context (O, estimated) | 38,000 | $0.61 |
| 2026-08-08 | #0184 | Plan + dispatch + review, in-context (O, estimated) | 55,000 | $0.88 |
| 2026-08-08 | #0183 | Plan + dispatch + review, in-context (O, estimated) | 52,000 | $0.83 |
| 2026-08-08 | #0180 | Plan + dispatch + review + hand-fix, in-context (O, estimated) | 68,000 | $1.09 |
| 2026-08-08 | #0179 | Plan + dispatch + review, in-context (O, estimated) | 58,000 | $0.93 |
| 2026-08-08 | #0186 #0187 | Plan + dispatch + review + hand-fix, in-context (O, estimated) | 71,000 | $1.14 |
| 2026-08-08 | #0148 #0174 | Plan + dispatch + review, in-context (O, estimated) | 74,000 | $1.18 |
| 2026-08-08 | #0178 | Plan + dispatch + review, in-context (O, estimated) | 49,000 | $0.78 |
| 2026-08-08 | #0157 | Plan + 3 failed rounds + hand-written tests (O, estimated) | 96,000 | $1.54 |
| 2026-08-09 | #0156 | Written and verified in-context (O, estimated) | 88,000 | $1.41 |
| 2026-08-09 | #0164 | Written and verified in-context (O, estimated) | 74,000 | $1.18 |
| 2026-08-09 | #0174 | Written and verified in-context (O, estimated) | 92,000 | $1.47 |
| 2026-08-09 | #0175 | Filter half written and verified in-context (O, estimated) | 61,000 | $0.98 |
| 2026-08-09 | #0171 | Written and verified in-context (O, estimated) | 105,000 | $1.68 |
| 2026-08-09 | #0035 | Written and verified in-context (O, estimated) | 79,000 | $1.26 |
| 2026-08-17 | #0189 | Implementation round 1, Sonnet subagent (S, measured) | 79,574 | $0.38 |
| 2026-08-17 | #0178 | Implementation rounds 1-2, Sonnet subagent (S, measured) | 197,264 | $0.95 |
| 2026-08-17 | #0161 | Implementation round 1, Sonnet subagent (S, measured) | 82,335 | $0.40 |
| 2026-08-17 | #0153 | Implementation round 1, Sonnet subagent (S, measured) | 115,748 | $0.56 |
| 2026-08-17 | M1 | **Milestone review** (O, measured) | 179,973 | $2.88 |
| 2026-08-17 | #0162 | Implementation round 1, Sonnet subagent (S, measured) | 85,351 | $0.41 |
| 2026-08-17 | #0158 | Implementation round 1, Sonnet subagent (S, measured) | 109,134 | $0.52 |
| 2026-08-17 | #0159 | Implementation round 1, Sonnet subagent (S, measured) | 88,556 | $0.43 |
| 2026-08-17 | #0191 | Implementation round 1, Sonnet subagent (S, measured) | 110,758 | $0.53 |
| 2026-08-17 | #0188 | Implementation round 1, Sonnet subagent (S, measured) | 159,879 | $0.77 |
| 2026-08-17 | #0034 | **Umbrella review** (O, measured) | 127,185 | $2.03 |
| 2026-08-17 | #0190 | Implementation round 1, Sonnet subagent (S, measured) | 88,909 | $0.43 |
| 2026-08-17 | #0192 | Implementation round 1, Sonnet subagent (S, measured) | 75,354 | $0.36 |
| 2026-08-17 | #0149 | Implementation round 1, Sonnet subagent (S, measured) | 142,785 | $0.69 |
| 2026-08-17 | #0044 | **Umbrella review** (O, measured) | 124,667 | $1.99 |
| 2026-08-17 | #0193 | Implementation round 1, Sonnet subagent (S, measured) | 113,207 | $0.54 |
| 2026-08-17 | #0200 | Implementation round 1, Sonnet subagent (S, measured) | 119,281 | $0.57 |
| 2026-08-17 | #0199 | Implementation round 1, Sonnet subagent (S, measured) | 83,488 | $0.40 |
| 2026-08-17 | #0203 | Implementation round 1, Sonnet subagent (S, measured) | 95,511 | $0.46 |
| 2026-08-17 | #0034 | **Umbrella review, second pass** (O, measured) | 97,136 | $1.55 |
| 2026-08-17 | #0202 | Implementation round 1, Sonnet subagent (S, measured) | 130,748 | $0.63 |
| 2026-08-17 | #0201 | Implementation round 1, Sonnet subagent (S, measured) | 102,586 | $0.49 |
| 2026-08-17 | #0196 | Implementation round 1, Sonnet subagent (S, measured) | 97,941 | $0.47 |
| 2026-08-17 | #0204 | Implementation round 1, Sonnet subagent (S, measured) | 115,395 | $0.55 |
| 2026-08-17 | #0195 | Implementation round 1, Sonnet subagent (S, measured) | 100,611 | $0.48 |
| 2026-08-17 | #0205 | Implementation round 1, Sonnet subagent (S, measured) | 126,183 | $0.61 |
| 2026-08-17 | #0034 | **Umbrella review, third pass — closes it** (O, measured) | 103,057 | $1.65 |
| 2026-08-17 | #0198 | Implementation round 1, Sonnet subagent (S, measured) | 89,968 | $0.43 |
| 2026-08-17 | #0197 | Implementation round 1, Sonnet subagent (S, measured) | 166,179 | $0.80 |
| 2026-08-17 | #0207 | Implementation round 1, Sonnet subagent (S, measured) | 132,774 | $0.64 |
| 2026-08-17 | #0206 | Implementation round 1, Sonnet subagent (S, measured) | 136,366 | $0.65 |
| 2026-08-17 | #0038 | Implementation round 1, Sonnet subagent (S, measured) | 101,719 | $0.49 |
| 2026-08-17 | #0175 | Implementation round 1, Sonnet subagent (S, measured) | 144,893 | $0.70 |
| 2026-08-17 | #0208 | Implementation round 1, Sonnet subagent (S, measured) | 132,214 | $0.63 |
| 2026-08-17 | #0044 | **Umbrella review, second pass** (O, measured) | 95,497 | $1.53 |
| 2026-08-17 | #0046 | Implementation rounds 1-2, Sonnet subagent (S, measured) | 214,000 | $1.03 |
| 2026-08-17 | #0047 | Implementation round 1, Sonnet subagent (S, measured) | 103,646 | $0.50 |
| 2026-08-17 | #0039 | Implementation round 1, Sonnet subagent (S, measured) | 167,050 | $0.80 |
| 2026-08-17 | #0039 | Implementation round 2, same agent resumed (S, measured) | 207,419 | $1.00 |
| 2026-08-17 | #0048 | Implementation round 1, Sonnet subagent (S, measured) | 145,108 | $0.70 |
| 2026-08-17 | #0048 | Implementation round 2, same agent resumed (S, measured) | 159,961 | $0.77 |
| 2026-08-17 | #0049 | Implementation round 1, Sonnet subagent (S, measured) | 121,083 | $0.58 |
| 2026-08-17 | #0215 | Implementation round 1, Sonnet subagent (S, measured) | 90,357 | $0.43 |
| 2026-08-17 | #0220 | Implementation round 1, Sonnet subagent (S, measured) | 187,644 | $0.90 |
| 2026-08-17 | #0218 | Implementation round 1, Sonnet subagent (S, measured) | 117,382 | $0.56 |
| 2026-08-17 | #0218 | Implementation round 2, same agent resumed (S, measured) | 135,328 | $0.65 |
| 2026-08-17 | #0211 | Implementation round 1, Sonnet subagent (S, measured) | 140,895 | $0.68 |
| 2026-08-17 | #0223 | Implementation round 1, Sonnet subagent (S, measured) | 94,246 | $0.45 |
| 2026-08-17 | #0211 | Implementation round 2, same agent resumed (S, measured) | 185,430 | $0.89 |
| 2026-08-17 | #0124 | Implementation round 1, Sonnet subagent (S, measured) | 156,050 | $0.75 |
| 2026-08-17 | #0221 | Implementation round 1, Sonnet subagent (S, measured) | 235,109 | $1.13 |
| 2026-08-17 | #0124 | Implementation round 2, same agent resumed (S, measured) | 240,732 | $1.16 |
| 2026-08-17 | #0221 | Implementation round 2, same agent resumed (S, measured) | 265,106 | $1.27 |
| 2026-08-17 | #0124 | Implementation round 3, same agent resumed (S, measured) | 295,324 | $1.42 |
| 2026-08-17 | #0214 | Implementation round 1, Sonnet subagent (S, measured) | 117,012 | $0.56 |
| 2026-08-17 | #0150 | Implementation round 1, Sonnet subagent (S, measured) | 107,929 | $0.52 |
| 2026-08-17 | #0044 | **Umbrella review, third pass** (O, measured) | 136,620 | $2.19 |
| 2026-08-17 | #0230 | Implementation round 1, Sonnet subagent (S, measured) | 106,981 | $0.51 |
| 2026-08-17 | #0160 | **Umbrella review** (O, measured) | 128,578 | $2.06 |
| 2026-08-17 | #0233 | Implementation round 1, Sonnet subagent (S, measured) | 101,048 | $0.49 |
| 2026-08-17 | #0234 | Implementation round 1, Sonnet subagent (S, measured) | 132,198 | $0.63 |
| 2026-08-17 | #0235 | Implementation round 1, Sonnet subagent (S, measured) | 120,978 | $0.58 |
| 2026-08-17 | #0235 | Implementation round 2, same agent resumed (S, measured) | 161,412 | $0.77 |
| 2026-08-17 | #0160 | **Umbrella review, second pass** (O, measured) | 115,475 | $1.85 |
| 2026-08-17 | #0163 | Implementation rounds 1-2, Sonnet subagent (S, measured) | 472,127 | $2.27 |
| 2026-08-17 | #0236 | Implementation round 1, Sonnet subagent (S, measured) | 138,961 | $0.67 |
| 2026-08-17 | #0239 | Implementation round 1, Sonnet subagent (S, measured) | 107,062 | $0.51 |
| 2026-08-17 | #0238 | Implementation round 1, Sonnet subagent (S, measured) | 95,847 | $0.46 |
| 2026-08-17 | #0237 | Implementation round 1, Sonnet subagent (S, measured) | 215,745 | $1.04 |
| 2026-08-17 | #0240 | Investigation round 1, Sonnet subagent (S, measured) | 69,156 | $0.33 |
| 2026-08-17 | #0240 | Investigation rounds 2-3, same agent resumed (S, measured) | 341,034 | $1.64 |
| 2026-08-17 | #0160 | **Umbrella review, third pass** (O, measured) | 104,896 | $1.68 |
| 2026-08-17 | #0242 | Implementation round 1, Sonnet subagent (S, measured) | 145,181 | $0.70 |
| 2026-08-17 | #0241 | Implementation round 1, Sonnet subagent (S, measured) | 186,026 | $0.89 |
| 2026-08-17 | #0231 | Implementation round 1, Sonnet subagent (S, measured) | 238,947 | $1.15 |
| 2026-08-17 | #0194 | Implementation round 1, Sonnet subagent (S, measured) | 143,328 | $0.69 |
| 2026-08-17 | #0232 | Implementation rounds 1-2, Sonnet subagent (S, measured) | 687,049 | $3.30 |
| 2026-08-17 | #0244 | Implementation round 1, Sonnet subagent (S, measured) | 131,829 | $0.63 |
| 2026-08-17 | M1 | **Milestone review** (O, measured) | 147,793 | $2.36 |
| 2026-08-17 | #0245 | Implementation round 1, Sonnet subagent (S, measured) | 94,548 | $0.45 |
| 2026-08-17 | #0246 | Implementation round 1, Sonnet subagent (S, measured) | 130,776 | $0.63 |
| 2026-08-17 | M1 | **Milestone review, second pass** (O, measured) | 100,549 | $1.61 |
| 2026-08-17 | #0247 | Implementation round 1, Sonnet subagent (S, measured) | 98,185 | $0.47 |
| 2026-08-17 | #0044 | **Umbrella review, fourth pass** (O, measured) | 127,098 | $2.03 |
| 2026-08-17 | #0249 | Implementation round 1, Sonnet subagent (S, measured) | 66,727 | $0.32 |
| 2026-08-17 | #0250 | Implementation round 1, Sonnet subagent (S, measured) | 107,527 | $0.52 |
| 2026-08-17 | #0248 | Implementation round 1, Sonnet subagent (S, measured) | 223,397 | $1.07 |
| 2026-08-17 | #0252 | Implementation round 1, Sonnet subagent (S, measured) | 125,398 | $0.60 |
| 2026-08-17 | #0160 | **Umbrella review, fourth pass** (O, measured) | 141,643 | $2.27 |
| 2026-08-17 | #0044 | **Umbrella review, fifth pass** (O, measured) | 157,227 | $2.52 |
| 2026-08-17 | #0255 | Implementation round 1, Sonnet subagent (S, measured) | 149,270 | $0.72 |
| 2026-08-17 | #0251 | Implementation round 1, Sonnet subagent (S, measured) | 220,537 | $1.06 |
| 2026-08-17 | #0253 | Implementation round 1, Sonnet subagent (S, measured) | 268,735 | $1.29 |
| 2026-08-17 | M1 | **Milestone review, third pass** (O, measured) | 163,524 | $2.62 |
| 2026-08-17 | #0254 | Implementation round 1, Sonnet subagent (S, measured) | 136,599 | $0.66 |
| 2026-08-18 | #0254 | Hazard probe, same subagent resumed (S, measured) | 150,449 | $0.72 |
| 2026-08-18 | #0256 | Implementation round 1, Sonnet subagent (S, measured) | 166,943 | $0.80 |
| 2026-08-18 | #0257 | Implementation round 1, Sonnet subagent (S, measured) | 110,075 | $0.53 |
| 2026-08-18 | #0261 | Implementation round 1, Sonnet subagent (S, measured) | 118,275 | $0.57 |
| 2026-08-18 | #0256 | Implementation round 2, Sonnet subagent (S, measured) | 143,606 | $0.69 |
| 2026-08-18 | #0259 | Implementation round 1, Sonnet subagent (S, measured) | 119,537 | $0.57 |
| 2026-08-18 | #0260 | Implementation round 1, Sonnet subagent (S, measured) | 147,827 | $0.71 |
| 2026-08-18 | #0262 | Implementation rounds 1-2, Sonnet subagent (S, measured) | 246,771 | $1.18 |
| 2026-08-18 | #0044 | **Umbrella review, sixth pass** (O, measured) | 154,695 | $2.48 |
| 2026-08-18 | #0160 | **Umbrella review, fifth pass** (O, measured) | 135,003 | $2.16 |
| 2026-08-18 | #0263 | Implementation round 1, Sonnet subagent (S, measured) | 105,445 | $0.51 |
| 2026-08-18 | #0264 | Implementation round 1, Sonnet subagent (S, measured) | 247,581 | $1.19 |
| 2026-08-18 | M1 | **Milestone review, fourth pass** (O, measured) | 151,936 | $2.43 |
| 2026-08-18 | #0265 | Implementation round 1, Sonnet subagent (S, measured) | 81,084 | $0.39 |
| 2026-08-18 | #0267 | Implementation round 1, Sonnet subagent (S, measured) | 87,968 | $0.42 |
| 2026-08-18 | #0266 | Implementation round 1, Sonnet subagent (S, measured) | 79,455 | $0.38 |
| 2026-08-18 | M1 | **Milestone review, fifth pass** (O, measured) | 171,003 | $2.74 |
| 2026-08-18 | #0160 | **Umbrella review, sixth pass** (O, measured) | 133,499 | $2.14 |
| 2026-08-18 | #0044 | **Umbrella review, seventh pass — clean** (O, measured) | 146,842 | $2.35 |
| 2026-08-18 | #0268 | Implementation round 1, Sonnet subagent (S, measured) | 96,691 | $0.46 |
| 2026-08-18 | #0271 | Implementation rounds 1-2, Sonnet subagent (S, measured) | 168,112 | $0.81 |
| 2026-08-18 | #0269 | Implementation round 1, Sonnet subagent (S, measured) | 85,320 | $0.41 |
| 2026-08-18 | #0270 | Implementation round 1, Sonnet subagent (S, measured) | 102,927 | $0.49 |
| 2026-08-18 | #0275 | Implementation round 1, Sonnet subagent (S, measured) | 109,959 | $0.53 |
| 2026-08-18 | #0273 | Implementation rounds 1-2, Sonnet subagent (S, measured) | 720,252 | $3.46 |
| 2026-08-18 | M1 | **Milestone review, sixth pass** (O, measured) | 160,726 | $2.57 |
| 2026-08-18 | #0280 | Implementation round 1, Sonnet subagent (S, measured) | 108,604 | $0.52 |
| 2026-08-18 | #0284 | Implementation round 1, Sonnet subagent (S, measured) | 217,452 | $1.04 |
| 2026-08-18 | #0160 | **Umbrella review, seventh pass — clean** (O, measured) | 159,061 | $2.54 |
| 2026-08-18 | #0276 | Implementation round 1, Sonnet subagent (S, measured) | 75,798 | $0.36 |
| 2026-08-18 | #0285 | Implementation round 1, Sonnet subagent (S, measured) | 122,713 | $0.59 |
| 2026-08-18 | #0044 | **Umbrella review, eighth pass — clean, closes** (O, measured) | 149,437 | $2.39 |
| 2026-08-18 | #0281 | Implementation round 1, Sonnet subagent (S, measured) | 105,159 | $0.50 |
| 2026-08-18 | #0277 | Implementation round 1, Sonnet subagent (S, measured) | 99,159 | $0.48 |
| 2026-08-18 | #0282 | Implementation round 1, Sonnet subagent (S, measured) | 88,388 | $0.42 |
| 2026-08-18 | #0278 | Implementation round 1, Sonnet subagent (S, measured) | 94,720 | $0.45 |
| 2026-08-18 | #0283 | Implementation round 1, Sonnet subagent (S, measured) | 92,334 | $0.44 |
| 2026-08-18 | #0279 | Implementation round 1, Sonnet subagent (S, measured) | 74,783 | $0.36 |
| 2026-08-18 | #0286 | Implementation rounds 1-2, Sonnet subagent (S, measured) | 261,407 | $1.25 |
| 2026-08-18 | M1 | **Milestone review, seventh pass** (O, measured) | 153,065 | $2.45 |
| 2026-08-18 | #0160 | **Umbrella review, eighth pass** (O, measured) | 128,138 | $2.05 |
| 2026-08-18 | #0287 | Implementation round 1, Sonnet subagent (S, measured) | 127,147 | $0.61 |
| 2026-08-18 | #0288 | Implementation round 1, Sonnet subagent (S, measured) | 94,873 | $0.46 |
| 2026-08-18 | #0289 | Implementation round 1, Sonnet subagent (S, measured) | 103,812 | $0.50 |
| 2026-08-18 | #0290 | Implementation round 1, Sonnet subagent (S, measured) | 89,896 | $0.43 |
| 2026-08-18 | #0291 | Implementation round 1, Sonnet subagent (S, measured) | 166,541 | $0.80 |
| 2026-08-18 | #0292 | Implementation round 1, Sonnet subagent (S, measured) | 125,414 | $0.60 |
| 2026-08-18 | M1 | **Milestone review, eighth pass** (O, measured) | 185,413 | $2.97 |
| 2026-08-18 | #0293 | Implementation round 1, Sonnet subagent (S, measured) | 88,816 | $0.43 |
| 2026-08-18 | #0296 | Implementation round 1, Sonnet subagent (S, measured) | 84,759 | $0.41 |
| 2026-08-18 | #0295 | Implementation round 1, Sonnet subagent (S, measured) | 102,567 | $0.49 |
| 2026-08-18 | #0294 | Implementation round 1, Sonnet subagent (S, measured) | 85,185 | $0.41 |
| 2026-08-18 | #0297 | Implementation round 1, Sonnet subagent (S, measured) | 133,367 | $0.64 |
| 2026-08-18 | #0160 | **Umbrella review, ninth pass** (O, measured) | 137,568 | $2.20 |
| 2026-08-18 | #0298 | Implementation round 1, Sonnet subagent (S, measured) | 149,098 | $0.72 |
| 2026-08-18 | M1 | **Milestone review, ninth pass** (O, measured) | 198,530 | $3.18 |
| 2026-08-18 | #0300 | Implementation round 1, Sonnet subagent (S, measured) | 94,724 | $0.45 |
| 2026-08-18 | #0301 | Implementation round 1, Sonnet subagent (S, measured) | 99,273 | $0.48 |
| 2026-08-18 | #0302 | Implementation round 1, Sonnet subagent (S, measured) | 75,563 | $0.36 |
| 2026-08-18 | #0299 | Implementation round 1, Sonnet subagent (S, measured) | 65,820 | $0.32 |
| 2026-08-18 | M1 | **Milestone review, tenth pass — clean** (O, measured) | 132,253 | $2.12 |
| 2026-08-18 | #0160 | **Umbrella review, tenth pass** (O, measured) | 156,462 | $2.50 |
| 2026-08-18 | #0303 | Implementation round 1, Sonnet subagent (S, measured) | 122,713 | $0.59 |
| 2026-08-18 | M1 | **Milestone review, eleventh pass** (O, measured) | 165,147 | $2.64 |
| 2026-08-18 | #0304 | Implementation round 1, Sonnet subagent (S, measured) | 99,951 | $0.48 |
| 2026-08-18 | #0305 | Implementation round 1, Sonnet subagent (S, measured) | 92,430 | $0.44 |
| 2026-08-18 | #0306 | Implementation round 1, Sonnet subagent (S, measured) | 67,264 | $0.32 |
| 2026-08-18 | #0307 | Implementation round 1, Sonnet subagent (S, measured) | 72,003 | $0.35 |
| 2026-08-18 | #0160 | **Umbrella review, eleventh pass** (O, measured) | 140,755 | $2.25 |
| 2026-08-18 | M1 | **Milestone review, twelfth pass** (O, measured) | 200,740 | $3.21 |
| 2026-08-18 | #0309 | Implementation round 1, Sonnet subagent (S, measured) | 72,263 | $0.35 |
| 2026-08-18 | #0313 | Implementation round 1, Sonnet subagent (S, measured) | 115,721 | $0.56 |
| 2026-08-18 | #0316 | Implementation rounds 1-2, Sonnet subagent (S, measured) | 380,446 | $1.83 |
| 2026-08-18 | #0312 | Implementation round 1, Sonnet subagent (S, measured) | 90,404 | $0.43 |
| 2026-08-18 | #0311 | Implementation round 1, Sonnet subagent (S, measured) | 119,373 | $0.57 |
| 2026-08-18 | #0314 | Implementation round 1, Sonnet subagent (S, measured) | 80,416 | $0.39 |
| 2026-08-18 | #0310 | Implementation round 1, Sonnet subagent (S, measured) | 79,288 | $0.38 |
| 2026-08-18 | #0315 | Implementation round 1, Sonnet subagent (S, measured) | 91,397 | $0.44 |
| 2026-08-18 | #0160 | **Umbrella review, twelfth pass** (O, measured) | 183,169 | $2.93 |
| 2026-08-18 | M1 | **Milestone review, thirteenth pass** (O, measured) | 138,099 | $2.21 |
| 2026-08-18 | #0319 | Implementation round 1, Sonnet subagent (S, measured) | 106,571 | $0.51 |
| 2026-08-18 | #0317 | Implementation round 1, Sonnet subagent (S, measured) | 149,691 | $0.72 |
| 2026-08-18 | #0321 | Implementation round 1, Sonnet subagent (S, measured) | 111,086 | $0.53 |
| 2026-08-18 | #0318 | Implementation round 1, Sonnet subagent (S, measured) | 83,317 | $0.40 |
| 2026-08-18 | #0320 | Implementation round 1, Sonnet subagent (S, measured) | 127,644 | $0.61 |
| 2026-08-18 | #0160 | **Umbrella review, thirteenth pass** (O, measured) | 161,061 | $2.58 |
| 2026-08-18 | #0322 | Implementation round 1, Sonnet subagent (S, measured) | 119,660 | $0.57 |
| 2026-08-18 | M1 | **Milestone review, fourteenth pass** (O, measured) | 141,985 | $2.27 |
| 2026-08-18 | #0323 | Round 1 (S, measured) | 97,712 | $0.29 |
| 2026-08-18 | #0327 | Round 1 (S, measured) | 73,437 | $0.22 |
| 2026-08-18 | #0160 | **Umbrella review, fourteenth pass** (O, measured) | 175,205 | $2.80 |
| 2026-08-18 | #0328 | Round 1 (S, measured) | 108,313 | $0.32 |
| 2026-08-18 | #0329 | Round 1 (S, measured) | 112,723 | $0.34 |
| 2026-08-18 | #0324 | Round 1 (S, measured) | 94,828 | $0.28 |
| 2026-08-18 | #0325 | Round 1 (S, measured) | 99,243 | $0.30 |
| 2026-08-18 | #0333 | Round 1 (S, measured) | 66,753 | $0.20 |
| 2026-08-18 | #0326 | Round 1 (S, measured) | 108,093 | $0.32 |
| 2026-08-18 | #0331 | Round 1 (S, measured) | 65,454 | $0.20 |
| 2026-08-18 | #0332 | Round 1 (S, measured) | 108,059 | $0.32 |
| 2026-08-18 | #0330 | Round 1 (S, measured) | 138,319 | $0.41 |
| 2026-08-18 | #0337 | Round 1 (S, measured) | 98,251 | $0.29 |
| 2026-08-18 | #0336 | Round 1 (S, measured) | 95,894 | $0.29 |
| 2026-08-18 | #0339 | Round 1 (S, measured) | 124,968 | $0.37 |
| 2026-08-18 | #0340 | Round 1 (S, measured) | 82,856 | $0.25 |
| 2026-08-18 | #0080 | Round 1 (S, measured) | 151,868 | $0.46 |
| 2026-08-18 | #0341 | Round 1 (S, measured) | 175,086 | $0.53 |
| 2026-08-18 | #0334 | Round 1 (S, measured) | 93,017 | $0.28 |
| 2026-08-18 | #0335 | Round 1 (S, measured) | 96,383 | $0.29 |
| 2026-08-18 | #0082 | Round 1 (S, measured) | 127,539 | $0.38 |
| 2026-08-18 | #0160 | **Umbrella review, fifteenth pass** (O, measured) | 118,751 | $1.90 |
| 2026-08-18 | #0343 | Round 1 (S, measured) | 84,755 | $0.25 |
| 2026-08-18 | #0081 | Round 1 (S, measured) | 124,281 | $0.37 |
| 2026-08-18 | #0052 | Round 1 (S, measured) | 106,845 | $0.32 |
| 2026-08-18 | #0272 | Round 1 (S, measured) | 113,855 | $0.34 |
| 2026-09-12 | #0358-#0363 | M7 UX planning pass (O, measured) | 298,955 | $2.39 |
| 2026-09-12 | #0358-#0386 | M7 follow-up planning pass, resumed agent (O, measured; figure as reported, may be cumulative with the row above) | 484,189 | $3.87 |
| 2026-09-12 | #0387-#0394 | M8 filing pass, resumed agent (O, measured; figure as reported, may be cumulative) | 586,624 | $4.69 |
| 2026-09-22 | #0404 | round 1, Sonnet implementation, 416 s wall, passed (S, measured) | 80,366 | — |
| 2026-09-22 | #0405 | round 1, Sonnet implementation, 1,264 s wall, passed (S, measured) | 86,735 | — |
| 2026-09-22 | #0401 | round 1, Sonnet implementation, 595 s wall, passed (S, measured) | 125,810 | — |
| 2026-09-22 | #0407 | round 1, Sonnet implementation, 70 s wall, passed (S, measured) | 57,781 | — |
| 2026-09-22 | #0399 | round 1, Sonnet implementation, 578 s wall, passed (S, measured) | 98,578 | — |
| 2026-09-22 | #0399 | round 2, Sonnet implementation, 167 s wall, passed (S, measured) | 62,664 | — |
| 2026-09-22 | #0400 | round 1, Sonnet implementation, 486 s wall, passed (S, measured) | 93,792 | — |
| 2026-09-22 | #0406 | round 1, Sonnet implementation, 819 s wall, passed (S, measured) | 107,762 | — |
| 2026-09-22 | #0409 | round 1, Sonnet implementation, 607 s wall, passed (S, measured) | 90,687 | — |
| 2026-09-22 | #0403 | round 1, Sonnet implementation, 589 s wall, passed (S, measured) | 112,614 | — |
| 2026-09-22 | #0409 | round 2, Sonnet implementation, 298 s wall, passed (S, measured) | 70,338 | — |
| 2026-09-22 | #0402 | round 1, Sonnet implementation, 858 s wall, passed (S, measured) | 141,531 | — |
| 2026-09-23 | #0411 | round 1, Sonnet implementation, 577 s wall, passed (S, measured) | 87,646 | — |
| 2026-09-23 | #0412 | round 1, Sonnet implementation, 1,061 s wall, passed (S, measured) | 77,933 | — |
| 2026-09-23 | #0413 | round 1, Sonnet implementation, 1,043 s wall, passed (S, measured) | 80,772 | — |
| 2026-09-23 | #0414 | round 1, Sonnet implementation, 992 s wall, passed (S, measured) | 99,922 | — |
| 2026-09-23 | #0415 | round 1, Sonnet implementation, 604 s wall, passed (S, measured) | 89,981 | — |
| 2026-09-23 | #0410-#0415 | Opus planning/orchestration subagent for the branch map (design, prototype, 5 plans, reviews, VM runs), 11,916 s wall (O, measured; excludes its Sonnet rounds, already listed) | 332,401 | — |
| 2026-09-26 | open-issue audit | Opus audit of #0066-#0069, #0074, #0076, #0089, #0103, #0408, 82 s wall (O, measured) | 81,640 | — |
| 2026-09-26 | #0419-#0422 | Opus planning subagent, four issues, 1,083 s wall (O, measured) | 205,612 | — |
| 2026-09-26 | #0419 | round 1, Sonnet implementation, 123 s wall, passed (S, measured) | 69,088 | — |
| 2026-09-26 | #0420 | round 1, Sonnet implementation, 332 s wall, passed pending review (S, measured) | 102,155 | — |
| 2026-09-26 | #0422 | round 1, Sonnet implementation, 303 s wall, passed pending review (S, measured) | 87,650 | — |
| 2026-09-26 | #0421 | rounds 1-2, Sonnet implementation, 290 s wall, passed (S, measured) | 96,873 | — |
| 2026-09-26 | branch-map design | Opus design subagent, four layout options plus an interactive demo page, 1,362 s wall (O, measured) | 171,443 | — |
| 2026-09-26 | #0418, #0423 | Opus planning subagent: CLI over XPC root cause, with VM measurements, 2,298 s wall (O, measured) | 214,194 | — |
| 2026-09-26 | #0416, #0417 | Opus planning subagent: open-into-window and native tabs, prototypes and VM runs, 4,312 s wall (O, measured) | 326,198 | — |
| 2026-09-26 | #0423 | round 1, Sonnet implementation, 714 s wall, passed pending review (S, measured) | 84,209 | — |
| 2026-09-26 | #0418 | round 1, Sonnet implementation, 793 s wall, passed pending review (S, measured) | 134,015 | — |
| 2026-09-26 | #0416 | round 1, Sonnet implementation, 1,443 s wall, passed pending review (S, measured) | 181,962 | — |
| 2026-09-26 | #0418 | Opus VM review (end-to-end CLI check + UI spike 0415), 320 s wall, passed (O, measured) | 66,827 | — |
| 2026-09-26 | #0417 | round 1, Sonnet implementation, 726 s wall, passed pending review (S, measured) | 190,731 | — |
| 2026-09-26 | #0425-#0431 | Opus planning subagent: branch map option B (decision 29, umbrella + 6 children, prototype, VM runs), 3,539 s wall (O, measured) | 370,937 | — |
| 2026-09-26 | #0426 | round 1, Sonnet implementation, 881 s wall, passed pending review (S, measured) | 166,118 | — |
| 2026-09-26 | #0431 | round 1, Sonnet implementation, 893 s wall, passed pending review (S, measured) | 104,809 | — |
| 2026-09-26 | #0427 | round 1, Sonnet implementation, 1,008 s wall, passed pending review (S, measured) | 157,040 | — |
| 2026-09-27 | #0428 | round 1, Sonnet implementation, 854 s wall, passed pending review (S, measured) | 129,942 | — |
| 2026-09-27 | #0429 | round 1, Sonnet implementation, 569 s wall, passed pending review (S, measured) | 157,655 | — |
| 2026-09-27 | #0408 | Opus planning subagent: three root causes, 90-run loop, 2,207 s wall (O, measured) | 129,760 | — |
| 2026-09-27 | #0408 | round 1, Sonnet implementation, 629 s wall, passed pending review (S, measured) | 100,830 | — |
| 2026-09-27 | #0430 | round 1, Sonnet implementation, 975 s wall, passed pending review (S, measured) | 153,176 | — |
| 2026-09-27 | #0432, #0433 | Opus planning subagent: tabs banner flake + sidebar truncation, 10 VM passes, 2,556 s wall (O, measured) | 194,643 | — |
| 2026-09-27 | #0433 | round 1, Sonnet implementation, 516 s wall, passed pending review (S, measured) | 100,801 | — |
| 2026-09-27 | #0432 | round 1, Sonnet implementation, 588 s wall, passed pending review (S, measured) | 105,507 | — |
| 2026-09-27 | #0434 | Opus planning subagent: debug-dylib crash root cause, VM launch smoke, 3,735 s wall (O, measured) | 170,566 | — |
| 2026-09-27 | #0434 | round 1, Sonnet implementation, 639 s wall, passed pending review (S, measured) | 116,679 | — |
| 2026-09-27 | #0435 | Opus planning subagent: wrong-repo root cause, VM before/after, 4,356 s wall (O, measured) | 179,396 | — |
| 2026-09-27 | #0435 | round 1, Sonnet implementation, 821 s wall, passed pending review (S, measured) | 145,545 | — |
| 2026-09-28 | #0436 | Opus planning subagent: reproduced, root cause, fix + VM smoke, 585 s wall (O, measured) | 97,393 | — |
| 2026-09-28 | #0424 | Opus planning subagent: pid-named clones, sweep test, VM concurrency proof, 718 s wall (O, measured) | 119,077 | — |
| 2026-09-28 | #0424 | round 1, Sonnet implementation, 113 s wall, passed pending review (S, measured) | 86,792 | — |
| 2026-09-28 | #0436 | round 1, Sonnet implementation, 278 s wall, passed pending review (S, measured) | 81,811 | — |
| 2026-09-28 | #0437-#0448 | Opus planning subagent: staging and committing (decision 30, umbrella + 11 children, prototype, VM spikes), 2,372 s wall (O, measured) | 362,212 | — |
| 2026-09-28 | #0438 | round 1, Sonnet implementation, 778 s wall, passed pending review (S, measured) | 85,347 | — |
| 2026-09-28 | #0448 | round 1, Sonnet implementation, 1,183 s wall, passed pending review (S, measured) | 104,219 | — |
| 2026-09-28 | #0439 | round 1, Sonnet implementation, 734 s wall, passed pending review (S, measured) | 113,923 | — |
| 2026-09-28 | #0442 | round 1, Sonnet implementation, 367 s wall, passed pending review (S, measured) | 108,270 | — |
| 2026-09-28 | #0440 | round 1, Sonnet implementation, 464 s wall, passed pending review (S, measured) | 100,650 | — |
| 2026-09-28 | #0441 | round 1, Sonnet implementation, 1,130 s wall, passed pending review (S, measured) | 119,238 | — |
| 2026-09-28 | #0443 | round 1, Sonnet implementation, 592 s wall, passed pending review (S, measured) | 120,946 | — |
| 2026-09-28 | #0444 | round 1, Sonnet implementation, 536 s wall, passed pending review (S, measured) | 98,720 | — |
| 2026-09-28 | #0445 | round 1, Sonnet implementation, 413 s wall, passed pending review (S, measured) | 93,469 | — |
| 2026-09-28 | #0446 | round 1, Sonnet implementation, 330 s wall, passed pending review (S, measured) | 89,523 | — |
| 2026-09-28 | #0447 | round 1, Sonnet implementation, 791 s wall, passed pending review (S, measured) | 110,525 | — |
| 2026-09-29 | #0066-#0069 | Opus planning subagent: agent skill (decision 31), 3 plans + #0069 wontfix verdict, 1,737 s wall (O, measured) | 214,669 | — |
| 2026-09-29 | #0066 | round 1, Sonnet implementation, 483 s wall, passed pending review (S, measured) | 100,984 | — |
| 2026-09-29 | #0067 | round 1, Sonnet implementation, 567 s wall, passed pending review (S, measured) | 105,482 | — |
| 2026-09-29 | #0068 | round 1, Sonnet implementation, 652 s wall, passed pending review (S, measured) | 89,640 | — |
| 2026-09-29 | #0449 | Opus planning subagent: 30 verified usage strings, renderers, tests, 937 s wall (O, measured) | 165,434 | — |
| 2026-09-29 | #0449 | round 1, Sonnet implementation, 852 s wall, passed pending review (S, measured) | 130,685 | — |
| 2026-09-29 | #0451 | Opus planning subagent: cancel-test root cause under load, loops, 3,252 s wall (O, measured) | 120,575 | — |
| 2026-09-29 | #0450-#0459 | Opus planning subagent: fetch/pull/push (decision 32, umbrella + 8 children, prototype, VM spikes), 5,836 s wall (O, measured) | 327,531 | — |
| 2026-09-29 | #0451 | round 1, Sonnet implementation, 427 s wall, passed pending review (S, measured) | 97,559 | — |
| 2026-09-29 | #0452 | round 1, Sonnet implementation, 304 s wall, passed pending review (S, measured) | 102,472 | — |
| 2026-09-29 | #0455 | round 1, Sonnet implementation, 373 s wall, passed pending review (S, measured) | 107,970 | — |
| 2026-09-29 | #0453 | round 1, Sonnet implementation, 330 s wall, passed pending review (S, measured) | 101,439 | — |
| 2026-09-29 | #0460 | Opus planning subagent: zsh ERR/EXIT trap root cause, cleanup test, VM proof, 777 s wall (O, measured) | 108,870 | — |
| 2026-09-29 | #0454 | round 1, Sonnet implementation, 285 s wall, passed pending review (S, measured) | 86,900 | — |
| 2026-09-29 | #0460 | round 1, Sonnet implementation, 126 s wall, passed pending review (S, measured) | 87,565 | — |
| 2026-09-29 | #0456 | round 1, Sonnet implementation, 317 s wall, passed pending review (S, measured) | 98,342 | — |
| 2026-09-29 | #0457 | round 1, Sonnet implementation, 400 s wall, passed pending review (S, measured) | 116,976 | — |
| 2026-09-29 | #0458 | round 1, Sonnet implementation, 941 s wall, passed pending review (S, measured) | 103,363 | — |
| 2026-09-29 | #0459 | round 1, Sonnet implementation, 302 s wall, passed pending review (S, measured) | 97,451 | — |
| 2026-09-29 | #0461 | planning (Opus, 380 s, 129,779 tokens) + round 1 (Sonnet, 294 s, 89,486 tokens), measured | 219,265 | — |
| 2026-09-29 | #0462-#0466 | Opus planning subagent: amend (decision 33, umbrella + 4 children, prototype, VM spikes), 1,685 s wall (O, measured) | 226,836 | — |
| 2026-09-29 | #0463 | round 1, Sonnet implementation, 323 s wall, passed pending review (S, measured) | 108,673 | — |
| 2026-09-29 | #0464 | round 1, Sonnet implementation, 407 s wall, passed pending review (S, measured) | 102,215 | — |
| 2026-09-29 | #0465 | round 1, Sonnet implementation, 408 s wall, passed pending review (S, measured) | 102,004 | — |
| 2026-09-29 | #0466 | round 1, Sonnet implementation, 424 s wall, passed pending review (S, measured) | 110,658 | — |
| 2026-09-29 | #0467-#0472 | Opus planning subagent: discard (decision 34, umbrella + 5 children, prototype, VM spikes), 3,740 s wall (O, measured) | 288,126 | — |
| 2026-09-29 | #0468 | round 1, Sonnet implementation, 672 s wall, passed pending review (S, measured) | 107,634 | — |
| 2026-09-29 | #0473 | Opus planning subagent: filter-safe worktree snapshot, 4 reproductions, fix + perf, 1,335 s wall (O, measured) | 170,767 | — |
| 2026-09-29 | #0469 | round 1, Sonnet implementation, 272 s wall, passed pending review (S, measured) | 92,316 | — |
| 2026-09-29 | #0473 | round 1, Sonnet implementation, 634 s wall, passed pending review (S, measured) | 140,453 | — |
| 2026-09-29 | #0470 | round 1, Sonnet implementation, 383 s wall, passed pending review (S, measured) | 97,415 | — |
| 2026-09-29 | #0471 | round 1, Sonnet implementation, 316 s wall, passed pending review (S, measured) | 102,541 | — |
| 2026-09-29 | #0472 | round 1, Sonnet implementation, 921 s wall, passed pending review (S, measured) | 105,624 | — |
| 2026-09-29 | #0474-#0480 | Opus planning subagent: line-level staging (decision 35, umbrella + 6 children, exhaustive selection check, VM spikes), 5,319 s wall (O, measured) | 360,326 | — |
| 2026-09-29 | #0475 | round 1, Sonnet implementation, 304 s wall, passed pending review (S, measured) | 81,047 | — |
| 2026-09-29 | #0476 | round 1, Sonnet implementation, 343 s wall, passed pending review (S, measured) | 116,566 | — |
| 2026-09-29 | #0478 | round 1, Sonnet implementation, 375 s wall, passed pending review (S, measured) | 84,414 | — |
| 2026-09-29 | #0477 | round 1, Sonnet implementation, 404 s wall, passed pending review (S, measured) | 90,855 | — |
| 2026-09-29 | #0481-#0488 | Opus planning subagent: CRLF/combining-mark parser audit, 6 children + 1 deferred, 1,262 s wall (O, measured) | 183,821 | — |
| 2026-09-29 | #0482 | round 1, Sonnet implementation, 422 s wall, passed pending review (S, measured) | 77,440 | — |
| 2026-09-29 | #0483 | round 1, Sonnet implementation, 464 s wall, passed pending review (S, measured) | 100,373 | — |
| 2026-09-29 | #0479 | round 1, Sonnet implementation, 667 s wall, passed pending review (S, measured) | 110,256 | — |
| 2026-09-29 | #0484 | round 1, Sonnet implementation, 551 s wall, passed pending review (S, measured) | 91,030 | — |
| 2026-09-29 | #0485 | round 1, Sonnet implementation, 552 s wall, passed pending review (S, measured) | 115,954 | — |
| 2026-09-29 | #0486 | round 1, Sonnet implementation, 348 s wall, passed pending review (S, measured) | 80,780 | — |
| 2026-09-29 | #0480 | round 1, Sonnet implementation, 740 s wall, passed pending review (S, measured) | 129,665 | — |
| 2026-09-29 | #0487 | round 1, Sonnet implementation, 414 s wall, passed pending review (S, measured) | 84,613 | — |
| 2026-09-29 | #0488 | Opus planning subagent: combining-mark reads in line staging, 6 sites reproduced, 526 s wall (O, measured) | 107,174 | — |
| 2026-09-29 | #0488 | round 1, Sonnet implementation, 342 s wall, passed pending review (S, measured) | 102,794 | — |
| 2026-09-29 | #0489-#0496 | Opus planning subagent: stash support (decision 36, umbrella + 7 children, StashSnapshot journal piece, VM spikes), 2,827 s wall (O, measured) | 417,433 | — |
| 2026-09-29 | #0490 | round 1, Sonnet implementation, 421 s wall, passed pending review (S, measured) | 136,480 | — |
| 2026-09-29 | #0491 | round 1, Sonnet implementation, 317 s wall, passed pending review (S, measured) | 93,782 | — |
| 2026-09-29 | #0494 | round 1, Sonnet implementation, 415 s wall, passed pending review (S, measured) | 125,635 | — |
| 2026-09-29 | #0492 | round 1, Sonnet implementation, 575 s wall, passed pending review (S, measured) | 87,286 | — |
| 2026-09-29 | #0493 | round 1, Sonnet implementation, 464 s wall, passed pending review (S, measured) | 96,730 | — |
| 2026-09-29 | #0495 | round 1, Sonnet implementation, 757 s wall, passed pending review (S, measured) | 108,803 | — |
| 2026-09-29 | #0496 | round 1, Sonnet implementation, 898 s wall, passed pending review (S, measured) | 173,343 | — |
| 2026-09-29 | #0497 | planning (Opus): CLI verbs umbrella + #0498-#0505, decision 37, 1680 s wall (measured) | 316,732 | — |
| 2026-09-29 | #0498 | round 1, Sonnet implementation, 356 s wall, passed pending review (S, measured) | 108,547 | — |
| 2026-09-29 | #0499 | round 1, Sonnet implementation, 703 s wall, passed pending review (S, measured) | 128,282 | — |
| 2026-09-29 | #0500 | round 1, Sonnet implementation, 584 s wall, passed pending review (S, measured) | 117,270 | — |
| 2026-09-29 | #0501 | round 1, Sonnet implementation, 1075 s wall, passed pending review (S, measured) | 104,267 | — |
| 2026-09-29 | #0502 | round 1, Sonnet implementation, 604 s wall, passed pending review (S, measured) | 141,169 | — |
| 2026-09-29 | #0503 | round 1, Sonnet implementation, 930 s wall, passed pending review (S, measured) | 123,494 | — |
| 2026-09-29 | #0504 | round 1, Sonnet implementation, 752 s wall, passed pending review (S, measured) | 119,573 | — |
| 2026-09-29 | #0505 | round 1, Sonnet implementation, 293 s wall, passed pending review (S, measured) | 89,240 | — |
| 2026-09-29 | #0506 | planning (Opus): switch/checkout/delete refs umbrella + #0507-#0512, decision 38, prototype + VM spike, 1438 s wall (measured) | 332,696 | — |
| 2026-09-29 | #0507 | round 1, Sonnet implementation, 443 s wall, passed pending review (S, measured) | 106,093 | — |
| 2026-09-29 | #0508 | round 1, Sonnet implementation, 591 s wall, passed pending review (S, measured) | 94,143 | — |
| 2026-09-29 | #0509 | round 1, Sonnet implementation, 686 s wall, passed pending review (S, measured) | 108,850 | — |
| 2026-09-29 | #0510 | round 1, Sonnet implementation, 700 s wall, passed pending review (S, measured) | 115,391 | — |
| 2026-09-29 | #0511 | round 1, Sonnet implementation, 433 s wall, passed pending review (S, measured) | 106,613 | — |
| 2026-09-29 | #0512 | round 1, Sonnet implementation, 410 s wall, passed pending review (S, measured) | 106,556 | — |
| 2026-09-29 | #0512 | learning subagent (Sonnet) on round 1 VM failure: hypothesis confirmed, 120 s wall (measured) | 88,942 | — |
| 2026-09-29 | #0512 | round 2, Sonnet implementation (runRefAction fix), 305 s wall, passed pending review (S, measured) | 84,416 | — |
| 2026-09-29 | #0513 | planning (Opus): blame + file history umbrella + #0514-#0520, decision 39, prototype + 3 VM spike runs, 4710 s wall (measured) | 319,023 | — |
| 2026-09-29 | #0515 | round 1, Sonnet implementation, 394 s wall, passed pending review (S, measured) | 92,286 | — |
| 2026-09-29 | #0514 | round 1, Sonnet implementation, 725 s wall, passed pending review (S, measured) | 103,641 | — |
| 2026-09-29 | #0516 | round 1, Sonnet implementation, 676 s wall, passed pending review (S, measured) | 98,591 | — |
| 2026-09-29 | #0517 | round 1, Sonnet implementation, 360 s wall, passed pending review (S, measured) | 102,768 | — |
| 2026-09-29 | #0518 | round 1, Sonnet implementation, 457 s wall, passed pending review (S, measured) | 95,128 | — |
| 2026-09-29 | #0519 | round 1, Sonnet implementation, 749 s wall, passed pending review (S, measured) | 107,446 | — |
| 2026-09-29 | #0520 | round 1, Sonnet implementation, 684 s wall, passed pending review (S, measured) | 112,705 | — |
| 2026-09-29 | #0521 | planning (Opus): chose History search (decision 40), umbrella + #0522-#0525, prototype + 2 VM spike runs, 4587 s wall (measured) | 236,800 | — |
| 2026-09-29 | #0523 | round 1, Sonnet implementation, 361 s wall, passed pending review (S, measured) | 72,526 | — |
| 2026-09-29 | #0522 | round 1, Sonnet implementation, 435 s wall, passed pending review (S, measured) | 85,099 | — |
| 2026-09-30 | #0524 | round 1, Sonnet implementation, 370 s wall, passed pending review (S, measured) | 107,830 | — |
| 2026-09-30 | #0525 | round 1, Sonnet implementation, 305 s wall, passed pending review (S, measured) | 95,650 | — |
| 2026-09-30 | #0526 | planning (Opus): remote management umbrella + #0527-#0533, decision 41, prototype + VM spike + negative control, 4394 s wall (measured) | 322,658 | — |
| 2026-09-30 | #0527 | round 1, Sonnet implementation, 336 s wall, passed pending review (S, measured) | 100,084 | — |
| 2026-09-30 | #0529 | round 1, Sonnet implementation, 324 s wall, passed pending review (S, measured) | 79,259 | — |
| 2026-09-30 | #0528 | round 1, Sonnet implementation, 375 s wall, passed pending review (S, measured) | 103,019 | — |
| 2026-09-30 | #0530 | round 1, Sonnet implementation, 409 s wall, passed pending review (S, measured) | 137,001 | — |
| 2026-09-30 | #0531 | round 1, Sonnet implementation, 297 s wall, passed pending review (S, measured) | 91,644 | — |
| 2026-09-30 | #0532 | round 1, Sonnet implementation, 470 s wall, passed pending review (S, measured) | 123,394 | — |
| 2026-09-30 | #0533 | round 1, Sonnet implementation, 416 s wall, passed pending review (S, measured) | 110,824 | — |
| 2026-09-30 | #0534 | planning (Opus): diff view options umbrella + #0535-#0542, decision 42, prototype + VM spikes, 5114 s wall (measured) | 290,763 | — |
| 2026-09-30 | #0536 | round 1, Sonnet implementation, 369 s wall, passed pending review (S, measured) | 78,524 | — |
| 2026-09-30 | #0535 | round 1, Sonnet implementation, 373 s wall, passed pending review (S, measured) | 84,322 | — |
| 2026-09-30 | #0537 | round 1, Sonnet implementation, 380 s wall, passed pending review (S, measured) | 94,571 | — |
| 2026-09-30 | #0538 | round 1, Sonnet implementation, 367 s wall, passed pending review (S, measured) | 85,652 | — |
| 2026-09-30 | #0540 | round 1, Sonnet implementation, 349 s wall, passed pending review (S, measured) | 93,351 | — |
| 2026-09-30 | #0539 | round 1, Sonnet implementation, 460 s wall, passed pending review (S, measured) | 112,806 | — |
| 2026-09-30 | #0541 | round 1, Sonnet implementation, 580 s wall, passed pending review (S, measured) | 95,033 | — |
| 2026-09-30 | #0542 | round 1, Sonnet implementation, 372 s wall, passed pending review (S, measured) | 103,506 | — |
| 2026-09-30 | #0543 | planning (Opus): CLI verbs for switch/tag delete/file-history/blame/fetch remote/remote, decision 43, #0544-#0550, 1340 s wall (measured) | 277,809 | — |
| 2026-09-30 | #0544 | round 1, Sonnet implementation, 957 s wall, passed pending review (S, measured) | 105,969 | — |
| 2026-09-30 | #0545 | round 1, Sonnet implementation, 874 s wall, passed pending review (S, measured) | 105,570 | — |
| 2026-09-30 | #0546 | round 1, Sonnet implementation, 734 s wall, passed pending review (S, measured) | 121,826 | — |
| 2026-09-30 | #0547 | round 1, Sonnet implementation, 381 s wall, passed pending review (S, measured) | 110,835 | — |
| 2026-09-30 | #0548 | round 1, Sonnet implementation, 819 s wall, passed pending review (S, measured) | 105,409 | — |
| 2026-09-30 | #0549 | round 1, Sonnet implementation, 839 s wall, passed pending review (S, measured) | 129,404 | — |
| 2026-09-30 | #0550 | round 1, Sonnet implementation, 580 s wall, passed pending review (S, measured) | 90,236 | — |
| 2026-09-30 | #0551 | planning (Opus): chose large-repo History performance (decision 44), #0552-#0556, git/git probes + VM before/after, 2586 s wall (measured) | 298,789 | — |
| 2026-09-30 | #0552 | round 1, Sonnet implementation, 342 s wall, passed pending review (S, measured) | 97,229 | — |
| 2026-09-30 | #0553 | round 1, Sonnet implementation, 358 s wall, passed pending review (S, measured) | 81,085 | — |
| 2026-09-30 | #0556 | planning (Opus): diagnosed ⌘G stale-closure and arrow .function-modifier bugs, split into #0556/#0557, VM spikes fail→pass, 1848 s wall (measured) | 181,241 | — |
| 2026-09-30 | #0554 | round 1, Sonnet implementation, 434 s wall, passed pending review (S, measured) | 107,286 | — |
| 2026-09-30 | #0555 | round 1, Sonnet implementation, 362 s wall, passed pending review (S, measured) | 103,454 | — |
| 2026-09-30 | #0556 | round 1, Sonnet implementation, 331 s wall, passed pending review (S, measured) | 91,078 | — |
| 2026-09-30 | #0557 | round 1, Sonnet implementation, 365 s wall, passed pending review (S, measured) | 84,728 | — |
| 2026-09-30 | #0558 | planning (Opus): commit composer umbrella + #0559-#0568, decision 45, prototype + VM spike + negative control, 1910 s wall (measured) | 252,717 | — |
| 2026-09-30 | #0560 | round 1, Sonnet implementation, 319 s wall, passed pending review (S, measured) | 70,923 | — |
| 2026-09-30 | #0559 | round 1, Sonnet implementation, 395 s wall, passed pending review (S, measured) | 97,144 | — |
| 2026-09-30 | #0561 | round 1, Sonnet implementation, 357 s wall, passed pending review (S, measured) | 75,578 | — |
| 2026-09-30 | #0562 | round 1, Sonnet implementation, 362 s wall, passed pending review (S, measured) | 76,339 | — |
| 2026-09-30 | #0563 | round 1, Sonnet implementation, 425 s wall, passed pending review (S, measured) | 80,544 | — |
| 2026-09-30 | #0564 | round 1, Sonnet implementation, 352 s wall, passed pending review (S, measured) | 90,239 | — |
| 2026-09-30 | #0565 | round 1, Sonnet implementation, 424 s wall, passed pending review (S, measured) | 93,331 | — |
| 2026-09-30 | #0566 | round 1, Sonnet implementation, 286 s wall, passed pending review (S, measured) | 76,690 | — |
| 2026-09-30 | #0567 | round 1, Sonnet implementation, 298 s wall, passed pending review (S, measured) | 80,429 | — |
| 2026-09-30 | #0568 | round 1, Sonnet implementation, 416 s wall, passed pending review (S, measured) | 105,250 | — |
| 2026-09-30 | #0569 | hardening pass (Opus): exploratory VM review, 5 VM runs, filed #0570-#0574, 3162 s wall (measured) | 333,003 | — |
| 2026-09-30 | #0571 | round 1, Sonnet implementation, 387 s wall, passed pending review (S, measured) | 113,793 | — |
| 2026-09-30 | #0570 | round 1, Sonnet implementation, 772 s wall, passed pending review (S, measured) | 117,108 | — |
| 2026-09-30 | #0572 | round 1, Sonnet implementation, 567 s wall, passed pending review (S, measured) | 98,887 | — |
| 2026-09-30 | #0574 | round 1, Sonnet implementation, 416 s wall, passed pending review (S, measured) | 107,357 | — |
| 2026-09-30 | #0573 | round 1, Sonnet implementation, 440 s wall, passed pending review (S, measured) | 112,620 | — |
| 2026-10-05 | #0575 | planning (Opus): merge bug reproduced in the VM, root cause (merge diff hidden), #0576-#0579, 1531 s wall (measured) | 267,861 | — |
| 2026-10-05 | #0576 | round 1, Sonnet implementation, 459 s wall, passed pending review (S, measured) | 100,583 | — |
| 2026-10-05 | #0577 | round 1, Sonnet implementation, 544 s wall, passed pending review (S, measured) | 99,788 | — |
| 2026-10-05 | #0578 | round 1, Sonnet implementation, 412 s wall, passed pending review (S, measured) | 116,875 | — |
| 2026-10-05 | #0579 | round 1, Sonnet implementation, 413 s wall, passed pending review (S, measured) | 88,064 | — |
| 2026-10-05 | #0580 | planning (Opus): Fixup with Parent (decision 46), #0581-#0584, alias measurements, prototype + VM spike, 5729 s wall (measured) | 280,964 | — |
| 2026-10-05 | #0581 | round 1, Sonnet implementation, 705 s wall, passed pending review (S, measured) | 142,534 | — |
| 2026-10-05 | #0590 | planning (Opus): history-operation VM suite, 17 spike classes run in the VM, #0591-#0600, 7551 s wall (measured) | 358,899 | — |
| 2026-10-05 | #0582 | round 1, Sonnet implementation, 641 s wall, passed pending review (S, measured) | 159,264 | — |
| 2026-10-05 | #0583 | round 1, Sonnet implementation, 716 s wall, passed pending review (S, measured) | 96,220 | — |
| 2026-10-05 | #0591 | round 1, Sonnet implementation, 744 s wall, handed back mid-suite (S, measured) | 159,276 | — |
| 2026-10-05 | #0599 | round 1, Sonnet implementation, 381 s wall, passed pending review (S, measured) | 67,959 | — |
| 2026-10-05 | #0592 | round 1, Sonnet implementation, 134 s wall, passed pending review (S, measured) | 79,851 | — |
| 2026-10-05 | #0593 | round 1, Sonnet implementation, 164 s wall, passed pending review (S, measured) | 83,927 | — |
| 2026-10-05 | #0594 | round 1, Sonnet implementation, 129 s wall, passed pending review (S, measured) | 82,398 | — |
| 2026-10-05 | #0584 | round 1, Sonnet implementation, 662 s wall, passed pending review (S, measured) | 77,766 | — |
| 2026-10-05 | #0596 | round 1, Sonnet implementation, 129 s wall, passed pending review (S, measured) | 87,710 | — |
| 2026-10-05 | #0595 | round 1, Sonnet implementation, 121 s wall, passed pending review (S, measured) | 83,003 | — |
| 2026-10-05 | #0597 | round 1, Sonnet implementation, 141 s wall, passed pending review (S, measured) | 83,556 | — |
| 2026-10-05 | #0598 | round 1, Sonnet implementation, 154 s wall, passed pending review (S, measured) | 79,088 | — |
| 2026-10-06 | #0601 | planning pass, Opus (#0601-#0603, decision 48, prototype + VM spike red/green) (O, measured) | 201,996 | — |
| 2026-10-06 | #0604 | planning pass, Opus (decision 49, prototype, 5 VM runs, 2 mutations) (O, measured) | 166,122 | — |
| 2026-10-06 | #0604 | round 1, Sonnet implementation, 446 s wall, passed pending review (S, measured) | 85,084 | — |
| 2026-11-30 | — | VM screenshot tour of Switchyard on Batty, Sonnet→Opus low (measured) | 139,033 | — |
| 2026-11-30 | — | GitUp screenshot tour in VM, Opus low (measured) | 149,594 | — |
| 2026-11-30 | — | design review rev 1, Fable (measured) | 139,591 | — |
| 2026-11-30 | — | design review rev 2 vs GitUp, Fable (measured) | 225,059 | — |
| 2026-11-30 | — | MCP-on-CLI proposal doc, Opus (measured) | 134,143 | — |
| 2026-11-30 | #0609 | planning pass, Opus (prototype, VM spike, 2 mutations) (measured) | 162,766 | — |
| 2026-12-01 | #0609 | round 1, Opus low implementation, 356 s wall, passed pending review (measured) | 74,429 | — |
| 2026-12-01 | #0606 | planning pass, Opus (prototype, Light+Dark VM spike, 3 mutations, split #0641) (measured) | 239,102 | — |
| 2026-12-01 | #0606 | round 1, Opus low implementation, 358 s wall, passed pending review (measured) | 72,005 | — |
| 2026-12-01 | #0613 | planning pass, Opus (prototype, Light+Dark VM spike, mutation) (measured) | 155,111 | — |
| 2026-12-01 | #0609 | review round 1, Opus (suite x2, mutation, 2 VM spikes) — PASS (measured) | 98,313 | — |
| 2026-12-01 | #0613 | round 1, Opus low implementation, 598 s wall, passed pending review (measured) | 73,489 | — |
| 2026-12-01 | #0606 | review round 1, Opus (suite x3, mutation, VM Light+Dark, launch) — PASS (measured) | 103,778 | — |
| 2026-12-01 | #0622 | planning pass, Opus (measured undo vs later edits both ref formats, 710-line prototype, mutation, filed #0642) (measured) | 220,765 | — |
| 2026-12-01 | #0610 | planning pass, Opus (prototype, Light+Dark VM spike, 0494 update, mutation) (measured) | 202,147 | — |
| 2026-12-01 | #0622 | round 1, Opus low implementation, 382 s wall, passed pending review (measured) | 71,367 | — |
| 2026-12-01 | #0613 | review round 1, Opus (suite x2, mutation, VM Light+Dark, removed .orig leftovers) — PASS (measured) | 110,439 | — |
| 2026-12-01 | #0610 | round 1, Opus low implementation, 585 s wall, passed pending review (measured) | 72,754 | — |
| 2026-12-01 | #0622 | review round 1, Opus (suite x2, mutation, gc/fsck check) — PASS (measured) | 119,509 | — |
| 2026-12-01 | #0642 #0643 | planning pass, Opus (both measured in both ref formats; #0643 rescoped to tests) (measured) | 147,486 | — |
| 2026-12-01 | #0642 | round 1, Opus low implementation, 416 s wall (measured) | 71,845 | — |
| 2026-12-01 | #0643 | round 1, Opus low implementation, 445 s wall (measured) | 72,236 | — |
| 2026-12-01 | #0615 | planning pass, Opus (prototype, Light+Dark VM spikes, 2 unit mutations, VM hit-test mutant) (measured) | 199,863 | — |
| 2026-12-01 | #0635 | planning pass, Opus (prototype, Light+Dark VM spike, unit + VM mutation) (measured) | 203,807 | — |
| 2026-12-01 | #0635 | round 1, Opus low implementation, 606 s wall (measured) | 72,456 | — |
| 2026-12-01 | #0615 | round 1, Opus low implementation, 633 s wall (measured) | 71,913 | — |
| 2026-12-01 | #0615 | review round 1, Opus (suite x2, mutation, VM 0615+0606, text-field F spike) — PASS (measured) | 124,577 | — |
| 2026-12-01 | #0635 | review round 1, Opus (suite x2, mutation, VM 0635+0542) — PASS (measured) | 113,901 | — |
| 2026-12-01 | #0636 | planning pass, Opus (prototype, Light+Dark VM spike, unit + VM mutation, split #0644) (measured) | 153,827 | — |
| 2026-12-01 | #0636 | round 1, Opus low implementation, 528 s wall (measured) | 73,992 | — |
| 2026-12-01 | #0610 | review round 1, Opus (suite x2, mutation, VM 0610+0494+0613, 3 VM env retries) — PASS (measured) | 122,361 | — |
| 2026-12-01 | #0616 | planning pass, Opus (found behaviour already works; tests-only plan, VM spike + VM mutant) (measured) | 163,805 | — |
| 2026-12-01 | #0616 | round 1, Opus low implementation (tests only), 389 s wall (measured) | 71,340 | — |
| 2026-12-01 | #0636 | review round 1, Opus (suite x2, mutation, VM 0636 Light+Dark) — PASS (measured) | 89,865 | — |
| 2026-12-01 | #0634 | planning pass, Opus (prototype, Light+Dark VM spike, 0571/0386 updates, 2 mutations) (measured) | 244,003 | — |
| 2026-12-01 | #0641 | planning pass, Opus (CommitLog %at, bubble date, Light+Dark VM spike, git/git timing) (measured) | 171,341 | — |
| 2026-12-01 | #0634 | round 1, Opus low implementation, 444 s wall (measured) | 74,529 | — |
| 2026-12-01 | #0614 | planning pass, Opus (prototype, Light+Dark VM spike with Undo/Redo git-state asserts, 0610 spike update, mutation) (measured) | 178,894 | — |
| 2026-12-01 | #0641 | round 1, Opus low implementation, 471 s wall (measured) | 70,416 | — |
| 2026-12-01 | #0610 | round 2, Opus debug+fix of the bubble regression (VM bisect, instrumented build, map+history groups) (measured) | 142,030 | — |
| 2026-12-01 | #0623 | planning pass, Opus (prototype, Light+Dark VM spike with 2-step undo git asserts, 2 mutations, split #0645/#0646) (measured) | 224,812 | — |
| 2026-12-01 | #0614 | round 1, Opus low implementation, 880 s wall (measured) | 75,887 | — |
| 2026-12-01 | #0645 #0646 | planning pass, Opus (both prototyped, suites twice, 3 mutations, split #0647) (measured) | 243,435 | — |
| 2026-12-01 | #0646 | round 1, Opus low implementation, 396 s wall (measured) | 73,219 | — |
| 2026-12-01 | #0646 | review round 1, Opus (suite x2, mutation, generator diff, CLI exit checks) — PASS (measured) | 119,284 | — |
| 2026-12-01 | #0645 | round 1, Opus low implementation, 427 s wall (measured) | 71,486 | — |
| 2026-12-01 | #0623 | round 1, Opus low implementation, 462 s wall (measured) | 71,778 | — |
| 2026-12-01 | #0641 | review round 1, Opus (suite x2, mutation, VM 0641+map+history) — PASS (measured) | 112,294 | — |
| 2026-12-01 | #0647 | planning pass, Opus (12 tests, both ref formats, mutation) (measured) | 160,666 | — |
| 2026-12-01 | #0607 | planning pass, Opus (prototype, Light+Dark VM spike, 2 mutations) (measured) | 193,658 | — |
| 2026-12-01 | #0607 | round 1, Opus low implementation, 524 s wall (measured) | 72,042 | — |
| 2026-12-01 | #0647 | round 1, Opus low implementation, 552 s wall (measured) | 71,082 | — |
| 2026-12-01 | #0639 | planning pass, Opus (measured contrast, palette + tints, 4 mutations, Light/Dark VM spike, many disk retries) (measured) | 186,586 | — |
| 2026-12-01 | #0644 | planning pass, Opus (prototype, Light+Dark VM spike, mutation) (measured) | 139,257 | — |
| 2026-12-01 | #0639 | round 1, Opus low implementation, 431 s wall (measured) | 74,058 | — |
| 2026-12-01 | #0644 | round 1, Opus low implementation, 421 s wall (measured) | 69,766 | — |
| 2026-12-01 | #0634 | review round 1, Opus (suite x2, mutation, VM 0634+0571; 0386/map/history blocked on host memory) (measured) | 148,292 | — |
| 2026-12-01 | #0638 | planning pass, Opus (tour script + fixture + spike; VM run blocked on host memory; split #0649) (measured) | 215,908 | — |
| 2026-12-01 | #0614 | review round 1, Opus (suite x2, mutation, VM 0614+0610; map/history blocked on host memory) (measured) | 129,452 | — |
| 2026-12-01 | #0639 | review round 1, Opus (suite x2, mutation; VM blocked on host memory for 2h) (measured) | 121,427 | — |
| 2026-12-01 | #0607 | review round 1, Opus (suite x2, mutation, VM 0607 Light+Dark; 0415/map/history blocked on memory) (measured) | 106,993 | — |
| 2026-12-01 | #0608 | planning pass, Opus (prototype, Light+Dark VM spike, mutation) (measured) | 181,669 | — |
| 2026-12-01 | #0608 | round 1, Opus low implementation, 339 s wall (measured) | 71,596 | — |
| 2026-12-01 | #0611 | planning pass, Opus (prototype, 14 tests, 2 mutations; VM spike compiled, not run) (measured) | 243,387 | — |
| 2026-12-01 | #0623 | review round 1, Opus (suite x2, mutation, spike hand-finish, VM history+map) — PASS (measured) | 131,657 | — |
| 2026-12-01 | #0628 | planning pass, Opus (prototype, 3 mutations; VM spike compiled, not run) (measured) | 224,345 | — |
| 2026-12-01 | #0628 | round 1, Opus low implementation, 404 s wall (measured) | 72,440 | — |
| 2026-12-01 | #0608 | review round 1, Opus (suite x2, mutation, VM 0608+map+history) — PASS (measured) | 119,354 | — |
| 2026-12-01 | #0618 | planning pass, Opus (prototype, spike compiled not run, mutation) (measured) | 166,809 | — |
| 2026-12-01 | #0648 | planning pass, Opus (two attempts; placement fallback, 4 tests, mutation, spike compiled) (measured) | 96,722 (+ first attempt, stopped, not reported) | — |
| 2026-12-01 | #0618 | round 1, Opus low implementation, 405 s wall (measured) | 69,796 | — |
| 2026-12-01 | #0624 | planning pass, Opus (engine preview + popover, 8 tests, 2 mutations, spike compiled) (measured) | 233,219 | — |
| 2026-12-01 | #0648 | round 1, Opus low implementation, 401 s wall (measured) | 69,328 | — |
| 2026-12-01 | #0619 | planning pass, Opus (side-by-side layout, 2 tests, 2 mutations, spike compiled) (measured) | 166,315 | — |
| 2026-12-01 | #0630 | planning pass, Opus (MapCover, 4 tests, mutation, spike compiled) (measured) | 150,844 | — |
| 2026-12-01 | #0624 | round 1, Opus low implementation, 407 s wall (report first written before tests finished, then corrected) (measured) | 72,371 | — |
| 2026-12-01 | #0631 | planning pass, Opus (results column, 5 tests, mutation, spike compiled) (measured) | 153,280 | — |
| 2026-12-01 | #0619 | round 1, Opus low implementation, 421 s wall (measured) | 69,691 | — |
| 2026-12-01 | #0625 | planning pass, Opus (JournalRefusal, 6 tests, mutation, spike compiled; filed #0650 #0651) (measured) | 215,967 | — |
| 2026-12-01 | #0630 | round 1, Opus low implementation, 434 s wall (measured) | 71,159 | — |
| 2026-12-01 | #0651 | planning pass, Opus (measured both formats, outcome-refs guard + Continue fix, 4 tests x2, 2 mutations) (measured) | 178,925 | — |
| 2026-12-01 | #0631 | round 1, Opus low implementation, 432 s wall (measured) | 72,064 | — |
| 2026-12-01 | #0620 | planning pass, Opus (prominent button, ⋯ menu, 1 test, mutation, spike compiled, 2 spikes updated) (measured) | 141,228 | — |
| 2026-12-01 | #0651 | round 1, Opus low implementation, 387 s wall (measured) | 70,470 | — |
| 2026-12-01 | #0626 | planning pass, Opus (preview overlay, 12 tests, 2 mutations, spike compiled) (measured) | 188,049 | — |
| 2026-12-01 | #0633 | planning pass, Opus (branch control + counts, 8 tests, mutation, spike compiled) (measured) | 169,192 | — |
| 2026-12-01 | #0625 | round 1, Opus low implementation, 438 s wall (measured) | 72,228 | — |
| 2026-12-01 | #0650 | planning pass, Opus (engine stash+undo, 6 tests x2, 2 mutations, spike compiled; filed #0652) (measured) | 230,059 | — |
| 2026-12-01 | #0620 | round 1, Opus low implementation, 433 s wall (measured) | 71,074 | — |
| 2026-12-01 | #0649 | planning pass, Opus (tour --app gitup option, host checks, mutation, spike compiled; found #0638 bundle-name bug) (measured) | 164,318 | — |
| 2026-12-01 | #0640 | planning pass, Opus (audit: 3 hits, grep test, 2 mutations, spike compiled) (measured) | 136,660 | — |
| 2026-12-01 | #0626 | round 1, Opus low implementation, 424 s wall (measured) | 70,598 | — |
| 2026-12-01 | #0633 | round 1, Opus low implementation, 401 s wall (measured) | 71,608 | — |
| 2026-12-01 | #0650 | round 1, Opus low implementation, 434 s wall (measured) | 70,824 | — |
| 2026-12-01 | #0638 #0649 | round 1 (shared), Opus low implementation, 454 s wall (measured) | 73,576 | — |
| 2026-12-01 | #0652 | planning pass, Opus (measured both formats, later-changes-stash slot, 5 tests x2, mutation) (measured) | 138,405 | — |
| 2026-12-01 | #0640 | round 1, Opus low implementation, 527 s wall (measured) | 71,121 | — |
| 2026-12-01 | #0652 | round 1, Opus low implementation, 422 s wall (measured) | 71,273 | — |
| | | **Total measured** (tokens include 2026-09-22/23 rows; $ not updated for them) | **47,386,796** | **$437.24** |

## What this total does and does not cover

**Covers:** every dispatcher subagent spawned during the project — the review and verification layer
around delegated rounds, plus the work-log maintenance runs.

**Does not cover:** main-loop authoring and review (issue writing, diff review, doc work, merges).
This harness reports no per-turn usage, and with no `ANTHROPIC_API_KEY` and no `ant` CLI on this
machine there is no `count_tokens` call available either. **That spend is real and is larger than the
figure above** — it is simply not measurable from inside a session. #0089 tracks closing the gap.

## The economics so far, stated honestly

**$3.48 measured on dispatch and review. $0.00 on implementation — for one issue.** #0070 is the only
issue Ornith has implemented end to end, and it took three rounds, of which one produced nothing.
#0010 and #0011 were rejected and re-dispatched.

So the delegation has not yet paid for itself: review cost is currently higher than the
implementation cost it replaces. That is expected this early — the review discipline caught a swapped
exit-code contract and three false claims about git that would otherwise have shipped — but it should
be revisited once several M1 issues have gone through cleanly, and the `Rounds` column is the number
to watch.

## Recording rule

**Write a measurement down in the same turn it is reported.** A number held only in conversation
context is already lost.

## Ornith — the local model

Tracked separately in **[ornith-tally.md](ornith-tally.md)**, regenerated by
`./scripts/ornith-tally.sh --write`. This file covers the hosted side — authoring and review in Opus
tokens, which is the number that is not zero.

**Do not mirror those figures here.** Twenty-three per-issue Ornith rows were added to the table
above during 2026-08-08 and removed the same day: reconciling them against the tally found two
issues **double-counted** (#0030 and #0165 — a cumulative row added without removing the earlier
per-round one), one short by 513,723 tokens, and seventy-five missing outright. The mirror drifted
within a single day.

The two halves have genuinely different sources, and that is the whole reason they are kept
differently. Dispatcher and planner figures are reported **once**, in a completion notification, and
exist nowhere else — so they are hand-written the moment they are measured, and anything missed is
unrecoverable. Ornith figures live in OpenCode's SQLite database, which **survives the session**, so
hand-maintaining them buys nothing and costs accuracy.
