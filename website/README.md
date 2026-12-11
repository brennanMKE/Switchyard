# Switchyard website

The static site that backs [switchyard.sstools.co](https://switchyard.sstools.co/),
built the way Batty's site is (`~/Developer/brennanMKE/Batty/website`). It serves
three purposes:

1. Landing page (`index.html`) — what Switchyard is, plus the download link.
2. Sparkle appcast endpoint (`appcast.xml`). The app's `SUFeedURL` must be
   `https://switchyard.sstools.co/appcast.xml` (#0736).
3. Direct DMG download (`downloads/`). The same DMG is also attached to the
   matching [GitHub release](https://github.com/brennanMKE/Switchyard/releases).

No build step. Plain HTML and one hand-written stylesheet, no JavaScript. The one
generated part is the CLI reference.

## Layout

| Path | What it is |
|---|---|
| `index.html` | Landing page: features, the CLI for agents, download button |
| `changelog.html` | One `<article id="vX-Y-Z">` per release, newest first. Sparkle's `releaseNotesLink` points at the anchor. |
| `privacy.html` | What the app sends over the network (Sparkle update checks; git remotes only when asked) |
| `appcast.xml` | Sparkle feed, RSS 2.0 with the `sparkle` namespace. No items until the first release. |
| `downloads/` | `Switchyard-<version>.dmg`, copied in at release time. Empty in git apart from `.gitkeep`. |
| `docs/cli/` | **Generated.** `schema.json`, `index.html` and `index.md`, the CLI reference |
| `llms.txt` | Agent-facing index ([llmstxt.org](https://llmstxt.org/) format, as Batty's) |
| `llms-full.txt` | **Generated.** The agent skill followed by the CLI reference's markdown |
| `robots.txt`, `sitemap.xml` | Crawl hints. `sitemap.xml`'s `<lastmod>` is hand-kept: bump a page's date when it changes. |
| `css/style.css` | The one stylesheet. Dark by default, light under `prefers-color-scheme: light`. |
| `assets/` | Icons and screenshots, below |

## The CLI reference is generated

`docs/cli/` and `llms-full.txt` come from the same `CommandRegistry` metadata
that builds `switchyard --help`, `switchyard schema` and
`skills/switchyard/SKILL.md`. Never edit them by hand. From the repo root:

```bash
scripts/generate-website-cli-docs.sh            # build the CLI, regenerate
scripts/generate-website-cli-docs.sh --check    # exit 1 if anything is stale
```

At release time, regenerate from the CLI inside the DMG so the page matches what
ships:

```bash
hdiutil attach -nobrowse -readonly website/downloads/Switchyard-<version>.dmg
scripts/generate-website-cli-docs.sh --cli /Volumes/Switchyard/Switchyard.app/Contents/Resources/bin/switchyard
hdiutil detach /Volumes/Switchyard
```

## Assets

| `assets/` | Source |
|---|---|
| `switchyard-icon.png` | `Switchyard/Assets.xcassets/AppIcon.appiconset/mac-512.png` |
| `favicon-32.png` | `…/AppIcon.appiconset/mac-32.png` |
| `apple-touch-icon.png` | `…/AppIcon.appiconset/mac-256.png`, scaled to 180 px with `sips -z 180 180` |
| `screenshots/map-light.png`, `map-dark.png` | `docs/images/0699/after/light.png` and `dark.png`, captured in the UI-test VM |

Screenshots come from VM UI-test runs only (`docs/ui-test-automation-vm.md`);
never launch the app on the host to take one.

## Preview locally

```bash
batty server serve website      # or: photon, from the photon skill
```

Pages to spot-check: `/`, `/changelog.html`, `/privacy.html`,
`/docs/cli/index.html`, `/appcast.xml` (parses as RSS), `/sitemap.xml`,
`/robots.txt`, `/llms.txt`, `/llms-full.txt`.

## Checks before committing

```bash
xmllint --noout website/appcast.xml website/sitemap.xml
scripts/generate-website-cli-docs.sh --check
```

macOS's `/usr/bin/tidy` and `xmllint --html` predate HTML5 and report
`<header>`, `<main>`, `<nav>` and the like as errors; use a current
`tidy-html5` (`brew install tidy-html5`) for `tidy -e -q website/*.html`.

## Deployment

The site is served from `photon:/var/www/vhosts/switchyard.sstools.co/`, copied
with rsync as Batty's is, by `scripts/deploy-website.sh` (`-n` for a dry run; target in
`scripts/website-target.sh`). The vhost and TLS on photon are Brennan's to set up. Deploying is user-run, or done with Brennan's go-ahead
each time.

The rsync excludes `README.md` and `.gitkeep` and never uses `--delete`: older DMGs exist only
on the server, and `--delete` would remove them.

## Per-release workflow

When the release pipeline (`scripts/release.sh`, steps in `scripts/RELEASE.md`) has
produced a notarized DMG, from the repo root:

1. Copy the DMG to `website/downloads/Switchyard-<version>.dmg` and point the
   home page's download buttons (`index.html`) and `llms.txt` at it.
2. Paste the signed `<item>` as the first item in `appcast.xml`; never hand-type
   the signature or length (see the comment in `appcast.xml`).
3. Add an `<article id="vX-Y-Z">` to the top of `changelog.html`, with the
   release date in its heading, summarising user-visible changes. The id is the
   one the appcast's `<sparkle:releaseNotesLink>` references.
4. Regenerate the CLI reference from the DMG's CLI (above).
5. Bump `<lastmod>` in `sitemap.xml` for every page that changed.
6. Run the checks above, commit `website/`, then deploy.

## House rules

- No tracking. No analytics. No external JS.
- Content describes what the shipping build does; nothing from the design docs
  that isn't built.
- Keep the CSS in one file. Resist a build pipeline.
