#!/usr/bin/env zsh
#
# generate-website-cli-docs.sh — render website/docs/cli/ from `switchyard schema` (#0738).
#
#   scripts/generate-website-cli-docs.sh [--check] [--cli PATH]
#
# The CLI reference on switchyard.sstools.co is a rendering of the same
# CommandRegistry metadata that builds `--help`, `switchyard schema` and
# skills/switchyard/SKILL.md, so it cannot drift from the binary. Batty does the
# same from `batty capabilities --json` (tools/build-cli-reference.py there).
#
# Default: build the `switchyard` product in YardKit/, run `switchyard schema`
# (answered locally — no app, no repository, no XPC), write its stdout byte for
# byte to website/docs/cli/schema.json, then render index.html and index.md
# from that file. It also writes website/llms-full.txt: the agent skill
# (`switchyard skill`) followed by the CLI reference's markdown, as Batty's
# llms-full.txt concatenates its docs.
#
# --cli PATH  use an existing switchyard binary instead of building one (for a
#             release, the CLI inside the mounted DMG:
#             /Volumes/Switchyard/Switchyard.app/Contents/Resources/bin/switchyard).
# --check     write nothing; exit 1 when any generated file differs from
#             what the CLI would produce.
#
# Never edit the four generated files by hand.

set -eu

ROOT="${0:A:h:h}"
OUT="$ROOT/website/docs/cli"
CHECK=0
CLI=""

while (( $# > 0 )); do
    case "$1" in
        --check) CHECK=1 ;;
        --cli) shift; CLI="${1:?--cli needs a path}" ;;
        -h|--help) sed -n '3,25p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) print -u2 "unknown argument: $1"; exit 1 ;;
    esac
    shift
done

if [[ -z "$CLI" ]]; then
    ( cd "$ROOT/YardKit" && swift build --product switchyard >/dev/null )
    CLI="$(cd "$ROOT/YardKit" && swift build --product switchyard --show-bin-path)/switchyard"
fi
[[ -x "$CLI" ]] || { print -u2 "not an executable: $CLI"; exit 1; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/sy-cli-docs.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

"$CLI" schema > "$WORK/schema.json"
"$CLI" skill > "$WORK/skill.md"

python3 -I - "$WORK/schema.json" "$WORK" <<'PY'
import html
import json
import sys
from pathlib import Path

src, out = Path(sys.argv[1]), Path(sys.argv[2])
payload = json.loads(src.read_text(encoding="utf-8"))
if payload.get("ok") is not True or "commands" not in payload.get("result", {}):
    sys.exit("switchyard schema did not return a success envelope with result.commands")
commands = payload["result"]["commands"]
names = [c["command"] for c in commands]
if len(set(names)) != len(names):
    sys.exit("duplicate command names in schema")

top = next((c for c in commands if c["command"] == "switchyard"), None)
rest = [c for c in commands if c["command"] != "switchyard"]
error_codes = commands[0]["envelope"]["failure"]["error"]["code"]["enum"]


def slug(name):
    return "cmd-" + "".join(ch if ch.isalnum() else "-" for ch in name.lower())


def e(text):
    return html.escape(str(text), quote=True)


def md(text):
    return str(text).replace("|", "\\|").replace("\n", " ")


def flag_name(f):
    long = f"--{f['long']}"
    if f.get("short"):
        long = f"-{f['short']}, {long}"
    if f.get("argument"):
        long += f" <{f['argument']}>"
    return long


def title(c):
    return "switchyard" if c["command"] == "switchyard" else f"switchyard {c['command']}"


def fields_of(c):
    result = c["envelope"]["success"].get("result", {})
    return result.get("fields", [])


# ---- HTML -------------------------------------------------------------------

h = []
w = h.append
w("<!doctype html>")
w('<html lang="en">')
w("<head>")
w('    <meta charset="utf-8">')
w('    <meta name="viewport" content="width=device-width, initial-scale=1">')
w("    <title>CLI reference — Switchyard</title>")
w('    <meta name="description" content="Every switchyard command, its flags, exit codes and JSON result fields, generated from switchyard schema.">')
w("")
w('    <link rel="icon" type="image/png" sizes="32x32" href="../../assets/favicon-32.png">')
w('    <link rel="icon" href="../../assets/switchyard-icon.png" type="image/png">')
w('    <link rel="apple-touch-icon" href="../../assets/apple-touch-icon.png">')
w('    <link rel="stylesheet" href="../../css/style.css">')
w("</head>")
w('<body class="page">')
w('    <header class="page-header">')
w('        <a class="back" href="../../index.html">← Switchyard</a>')
w("        <h1>switchyard command-line reference</h1>")
w("    </header>")
w("")
w('    <main class="prose cli-reference">')
w('        <p class="meta">Generated from <code>switchyard schema</code>. Machine-readable copy: <a href="schema.json">schema.json</a>.</p>')
w("        <p><code>switchyard</code> is the command-line companion to Switchyard.app. The app owns the git engine; each command is sent to it over XPC and its reply printed. Most commands launch the app when it is not running. Run <code>switchyard schema</code> for the exact surface of the build you have installed, and <code>switchyard skill</code> for the agent skill, which adds workflows to this reference.</p>")
w('        <h2 id="envelope">The JSON envelope</h2>')
w('        <p>By default commands print plain text for people, and errors print <code>error:</code> and <code>hint:</code> lines on stderr. <strong>Agents pass <code>--json</code> on every call</strong> (anywhere on the line): with it, every command prints exactly one JSON object on stdout (<code>watch</code> streams one per line). Exit codes are the same in both modes. Success is <code>{"schemaVersion":1,"ok":true,"result":{…}}</code>; failure is <code>{"schemaVersion":1,"ok":false,"error":{"code":…,"message":…,"hint":…}}</code>, with <code>hint</code> optional. The error codes are:</p>')
w("        <p>" + ", ".join(f"<code>{e(code)}</code>" for code in error_codes) + ".</p>")
w('        <h2 id="commands">Commands</h2>')
w('        <ul class="toc">')
for c in ([top] if top else []) + rest:
    w(f'            <li><a href="#{slug(c["command"])}">{e(c["command"])}</a></li>')
w("        </ul>")

for c in ([top] if top else []) + rest:
    w(f'        <h3 id="{slug(c["command"])}"><code>{e(title(c))}</code></h3>')
    w(f"        <p>{e(c['summary'])}</p>")
    w(f"        <p>Usage: <code>{e('switchyard ' + c['usage'] if c['command'] != 'switchyard' else c['usage'])}</code></p>")
    if c["flags"]:
        w("        <table>")
        w("            <thead><tr><th>Flag</th><th>Description</th></tr></thead>")
        w("            <tbody>")
        for f in c["flags"]:
            w(f"                <tr><td><code>{e(flag_name(f))}</code></td><td>{e(f['help'])}</td></tr>")
        w("            </tbody>")
        w("        </table>")
    fields = fields_of(c)
    if fields:
        w("        <table>")
        w("            <thead><tr><th>Result field</th><th>Type</th><th>Optional</th><th>Description</th></tr></thead>")
        w("            <tbody>")
        for f in fields:
            desc = e(f["description"])
            if f.get("enum"):
                desc += " One of: " + ", ".join(f"<code>{e(v)}</code>" for v in f["enum"]) + "."
            w(f"                <tr><td><code>{e(f['name'])}</code></td><td>{e(f['type'])}</td><td>{'yes' if f['optional'] else 'no'}</td><td>{desc}</td></tr>")
        w("            </tbody>")
        w("        </table>")
    if c["exitCodes"]:
        w("        <table>")
        w("            <thead><tr><th>Exit</th><th>Meaning</th></tr></thead>")
        w("            <tbody>")
        for x in c["exitCodes"]:
            w(f"                <tr><td>{x['code']}</td><td>{e(x['meaning'])}</td></tr>")
        w("            </tbody>")
        w("        </table>")

w("    </main>")
w("")
w("    <footer>")
w("        <nav>")
w('            <a href="../../index.html">Home</a>')
w('            <a href="../../changelog.html">Changelog</a>')
w('            <a href="../../privacy.html">Privacy</a>')
w('            <a href="https://github.com/brennanMKE/Switchyard/issues">Report an issue</a>')
w("        </nav>")
w('        <p class="copyright">© Switchyard contributors. MIT licensed.</p>')
w("    </footer>")
w("</body>")
w("</html>")
(out / "index.html").write_text("\n".join(h) + "\n", encoding="utf-8")

# ---- Markdown ---------------------------------------------------------------

m = []
a = m.append
a("# switchyard command-line reference")
a("")
a("Generated from `switchyard schema`. Machine-readable copy: [schema.json](schema.json).")
a("")
a("`switchyard` is the command-line companion to Switchyard.app. The app owns the git engine; each command is sent to it over XPC and its reply printed. Most commands launch the app when it is not running. Run `switchyard schema` for the exact surface of the build you have installed, and `switchyard skill` for the agent skill, which adds workflows to this reference.")
a("")
a("## The JSON envelope")
a("")
a('By default commands print plain text for people, and errors print `error:` and `hint:` lines on stderr. **Agents pass `--json` on every call** (anywhere on the line): with it, every command prints exactly one JSON object on stdout (`watch` streams one per line). Exit codes are the same in both modes. Success is `{"schemaVersion":1,"ok":true,"result":{…}}`; failure is `{"schemaVersion":1,"ok":false,"error":{"code":…,"message":…,"hint":…}}`, with `hint` optional. The error codes are: ' + ", ".join(f"`{code}`" for code in error_codes) + ".")
a("")
a("## Commands")
for c in ([top] if top else []) + rest:
    a("")
    a(f"### `{title(c)}`")
    a("")
    a(c["summary"])
    a("")
    a(f"Usage: `{'switchyard ' + c['usage'] if c['command'] != 'switchyard' else c['usage']}`")
    if c["flags"]:
        a("")
        a("| Flag | Description |")
        a("|---|---|")
        for f in c["flags"]:
            a(f"| `{md(flag_name(f))}` | {md(f['help'])} |")
    fields = fields_of(c)
    if fields:
        a("")
        a("| Result field | Type | Optional | Description |")
        a("|---|---|---|---|")
        for f in fields:
            desc = md(f["description"])
            if f.get("enum"):
                desc += " One of: " + ", ".join(f"`{v}`" for v in f["enum"]) + "."
            a(f"| `{f['name']}` | {f['type']} | {'yes' if f['optional'] else 'no'} | {desc} |")
    if c["exitCodes"]:
        a("")
        a("| Exit | Meaning |")
        a("|---|---|")
        for x in c["exitCodes"]:
            a(f"| {x['code']} | {md(x['meaning'])} |")
(out / "index.md").write_text("\n".join(m) + "\n", encoding="utf-8")

# ---- llms-full.txt ----------------------------------------------------------

skill = (out / "skill.md").read_text(encoding="utf-8")
if skill.startswith("---\n"):
    skill = skill.split("\n---\n", 1)[1].lstrip("\n")
reference = "\n".join(m).replace(
    "[schema.json](schema.json)",
    "[schema.json](https://switchyard.sstools.co/docs/cli/schema.json)")
full = [
    "# Switchyard documentation",
    "",
    "> Switchyard is a macOS git client with journaled undo and an agent-facing command-line tool, switchyard, that prints JSON.",
    "",
    "Source: https://github.com/brennanMKE/Switchyard/blob/main/skills/switchyard/SKILL.md",
    "",
    skill.rstrip("\n"),
    "",
    "---",
    "",
    "Source: https://switchyard.sstools.co/docs/cli/index.md",
    "",
    reference,
]
(out / "llms-full.txt").write_text("\n".join(full) + "\n", encoding="utf-8")
PY

if (( CHECK )); then
    stale=0
    for f in schema.json index.html index.md; do
        if ! cmp -s "$WORK/$f" "$OUT/$f"; then
            print -u2 "stale: website/docs/cli/$f — run scripts/generate-website-cli-docs.sh"
            stale=1
        fi
    done
    if ! cmp -s "$WORK/llms-full.txt" "$ROOT/website/llms-full.txt"; then
        print -u2 "stale: website/llms-full.txt — run scripts/generate-website-cli-docs.sh"
        stale=1
    fi
    exit $stale
fi

mkdir -p "$OUT"
for f in schema.json index.html index.md; do
    cp "$WORK/$f" "$OUT/$f"
done
cp "$WORK/llms-full.txt" "$ROOT/website/llms-full.txt"
print "wrote website/docs/cli/schema.json, index.html, index.md and website/llms-full.txt ($(grep -c '"command" :' "$OUT/schema.json") commands)"
