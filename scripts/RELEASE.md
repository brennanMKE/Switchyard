# Cutting a Switchyard release

End-to-end checklist for producing a Developer ID-signed, notarized, stapled
DMG that Gatekeeper accepts on a clean Mac, publishing it on
switchyard.sstools.co with a Sparkle appcast item, and tagging it. Modelled
on Batty's `scripts/RELEASE.md` (#0737); the same author, account and notary
service.

**Who runs what.** Every local step may be run by an agent: the build, the
Developer ID signing (`scripts/sign-developer-id.sh`, docs/code-signing.md),
the DMG, `verify-dmg.sh`, `appcast-item.sh`, `release-preflight.sh`. The four
steps that reach outside this Mac — **notarization** (step 3), **the website
deploy** (step 7), **the tag push** (step 8) and **the GitHub release**
(step 10) — are Brennan's, or run with his go-ahead each time. No script
chains one of them into another.

## One-time setup

- **Developer ID Application certificate** with its private key in the login
  keychain: `Developer ID Application: Brennan Stehling (XV8BAAVZ6V)`. Move it
  between Macs as a `.p12`; never reissue (docs/code-signing.md).
- **No provisioning profile.** Switchyard has no entitlements (only Sparkle's
  `Downloader.xpc` keeps its own), so Batty's profile and iCloud checks do not
  apply. If Switchyard ever gains a restricted entitlement, it needs Batty's
  `install-profiles.sh` / `verify-profile.sh` pattern.
- **Notary keychain profile.** The scripts use `sstools-notary`, shared with
  Batty, and `SWITCHYARD_NOTARY_PROFILE` overrides it. Until `sstools-notary`
  exists on a Mac that has only Batty's older profile, run with
  `SWITCHYARD_NOTARY_PROFILE=Batty-notary` (same App Store Connect key).
  Create it with `xcrun notarytool store-credentials sstools-notary --key …
  --key-id … --issuer …`, as Batty's `RELEASE-CREDENTIALS.md` describes.
- **Sparkle EdDSA key**, generated 2026-12-10 with
  `generate_keys --account Switchyard`. The private key is in the login
  keychain; the public key is `SU_PUBLIC_ED_KEY` in `Support/Sparkle.xcconfig`
  (#0736). `sign_update` comes from the Sparkle SPM artifact:
  `(cd YardKit && swift package resolve)` puts it at
  `YardKit/.build/artifacts/sparkle/Sparkle/bin/sign_update`, and a Release
  build also leaves one under `build/DerivedData/SourcePackages/`.
- **Tools**: `brew install create-dmg fileicon`.
- **Website deploy access**: an `~/.ssh/config` entry for `photon` that can
  write `/var/www/vhosts/switchyard.sstools.co` (target in
  `scripts/website-target.sh`), with the vhost and TLS set up on photon.

## Release steps

0. **Run the preflight**

   ```bash
   SWITCHYARD_NOTARY_PROFILE=Batty-notary scripts/release-preflight.sh
   ```

   Credential gates (signing identity, notary profile, `sign_update`, Sparkle
   public key, create-dmg, fileicon), version gates (`MARKETING_VERSION` the
   same in every target and greater than the newest appcast item; a build now
   newer than the newest `sparkle:version`), website gates (index, appcast XML,
   the **appcast ↔ DMG consistency** gate, ssh to photon) and a clean tree.
   Fix every `[✗]`. `--credentials-only` for just "can this Mac release",
   `--skip-ssh-check`, `--allow-dirty`, `--strict`.

1. **Choose the version**

   `MARKETING_VERSION` lives in `Switchyard.xcodeproj/project.pbxproj`, once
   per target configuration; every occurrence must agree (the preflight,
   `release.sh` and `tag-release.sh` all refuse drift). SemVer. Commit a bump
   on its own as `Version X.Y.Z`.

   **Stay on 0.x (Brennan, 2026-12-10):** bump the minor, never the major,
   until he says otherwise, so 0.9.0 is followed by 0.10.0, not 1.0.0. A
   fix-only release bumps the patch (0.5.1).

   **Never set `CURRENT_PROJECT_VERSION` by hand.** `make-release.sh` stamps
   the UTC build time `YYYYMMDDHHMM` into `CFBundleVersion` (#0701), the number
   Sparkle compares. `release.sh` refuses a build number that is not strictly
   greater than the newest `sparkle:version` in `website/appcast.xml` or in
   `main`'s copy of it.

2. **Build and test**

   ```bash
   scripts/build.sh
   scripts/test.sh
   ```

   Both must print `PASS`. Don't proceed if anything is red.

3. **Run the release pipeline** — *Brennan's go-ahead: uploads to Apple*

   ```bash
   SWITCHYARD_NOTARY_PROFILE=Batty-notary scripts/release.sh
   ```

   `make-release.sh release` (unsigned Release build) →
   `sign-developer-id.sh` (inside-out, hardened runtime, timestamp) → version
   check against `MARKETING_VERSION` and the appcast → Sparkle keys present →
   `create-dmg` → codesign the DMG → `notarytool submit --wait` → staple →
   `stapler validate` → `spctl`. Output: `dist/Switchyard-<sha>.dmg`, plus
   the appcast `<item>` printed at the end (step 6). The notarytool output is
   kept in `dist/notarytool-<sha>.log`. It refuses a dirty tree.

   `scripts/release.sh --no-notarize` runs every local step and stops before
   the upload, leaving `dist/Switchyard-<sha>-unnotarized.dmg`. An agent may
   run it to prove the build, signing and DMG before asking for the real run.

   `release.sh` removes the intermediate apps and the archive from `build/`
   afterwards, so only one Switchyard.app exists on disk besides the installed
   one (CLAUDE.md: SMAppService and LaunchServices key on the bundle).

4. **Verify the DMG**

   ```bash
   scripts/verify-dmg.sh dist/Switchyard-<sha>.dmg
   ```

   Stapled ticket, Gatekeeper on the DMG and on a quarantined copy, the DMG's
   signature, the Applications link, the inner app's deep signature, hardened
   runtime, trust chain and Gatekeeper verdict, and a direct check of
   `Contents/MacOS/BrokerAgent` and `Contents/Resources/bin/switchyard`
   (Developer ID, the app's team and authority, runtime, timestamp, no
   `@rpath`). Must end `RESULT: READY TO DISTRIBUTE`. On a `--no-notarize`
   DMG the stapler and Gatekeeper checks fail as "signed but NOT notarized";
   that is expected.

5. **Smoke-test on a clean Mac**

   A fresh user account or a VM that has never run Switchyard: download the
   DMG (so it is quarantined), drag to Applications, launch — no
   "unidentified developer" warning, no right-click bypass.

6. **Update the appcast, downloads and changelog**

   ```bash
   cp dist/Switchyard-<sha>.dmg website/downloads/Switchyard-X.Y.Z.dmg
   scripts/appcast-item.sh website/downloads/Switchyard-X.Y.Z.dmg
   ```

   - **Generate the `<item>` from the DMG; never hand-type it.**
     `appcast-item.sh` mounts the DMG and reads `CFBundleShortVersionString`,
     `CFBundleVersion` and `LSMinimumSystemVersion` from the app inside, takes
     the length and EdDSA signature from `sign_update --account Switchyard`
     (a keychain prompt the first time: Always Allow), and checks the length
     against the file. The enclosure is
     `https://switchyard.sstools.co/downloads/Switchyard-X.Y.Z.dmg` and the
     release-notes link `https://switchyard.sstools.co/changelog.html#vX-Y-Z`.
     Copying the DMG does not change its bytes, so the item `release.sh`
     printed is the same one.
   - Paste the `<item>` as the **first** item in `website/appcast.xml` and
     fill in its `<description>`.
   - Add `<article id="vX-Y-Z">` to the top of `website/changelog.html`.
   - Point the download buttons in `website/index.html` and `llms.txt` at the
     new DMG; regenerate the CLI reference from the DMG's CLI and bump
     `sitemap.xml` (`website/README.md`, "Per-release workflow").
   - Re-run `scripts/release-preflight.sh`: the appcast ↔ DMG gate mounts
     `website/downloads/Switchyard-X.Y.Z.dmg` and checks its versions and
     length against the newest item, the enclosure URL and the changelog
     anchor.
   - Commit `website/` (the DMG itself stays out of git:
     `website/downloads/` holds only `.gitkeep`).

7. **Deploy the website** — *Brennan's go-ahead*

   ```bash
   scripts/deploy-website.sh -n    # dry run: read the list
   scripts/deploy-website.sh
   ```

   rsyncs `website/` to `photon:/var/www/vhosts/switchyard.sstools.co/`
   without `--delete` (older DMGs exist only on the server), excluding every
   `README.md`, `.gitkeep`, and the paths in `website/.deploy-hold` when that
   file exists. Then `curl -sI` the appcast and the DMG URL. Sparkle clients
   poll the appcast on a schedule, so the update appears within hours.

8. **Tag the release** — *Brennan's go-ahead to push*

   ```bash
   scripts/tag-release.sh            # asks before pushing
   scripts/tag-release.sh --no-push  # tag locally only
   ```

   Annotated `vX.Y.Z` on HEAD, version from `MARKETING_VERSION`; refuses a
   dirty tree or an existing tag.

9. **Write release notes**

   User-visible changes only, the same text as the changelog article, saved
   as `dist/release-notes-X.Y.Z.md` for the next step.

10. **Publish the GitHub release and attach the DMG** — *Brennan's go-ahead*

    The tag must be pushed (step 8). Upload the website copy so both places
    serve the identical file under the same name:

    ```bash
    gh release create vX.Y.Z website/downloads/Switchyard-X.Y.Z.dmg \
        --repo brennanMKE/Switchyard \
        --verify-tag \
        --title "X.Y.Z" \
        --notes-file dist/release-notes-X.Y.Z.md
    ```

    Verify the asset matches the website copy and passes Gatekeeper:

    ```bash
    mkdir -p /tmp/switchyard-asset-check && cd /tmp/switchyard-asset-check
    gh release download vX.Y.Z --repo brennanMKE/Switchyard --pattern "Switchyard-X.Y.Z.dmg"
    shasum -a 256 Switchyard-X.Y.Z.dmg "$OLDPWD/website/downloads/Switchyard-X.Y.Z.dmg"
    cd "$OLDPWD" && scripts/verify-dmg.sh /tmp/switchyard-asset-check/Switchyard-X.Y.Z.dmg
    ```

## 0.5.0, step by step

```bash
SWITCHYARD_NOTARY_PROFILE=Batty-notary scripts/release-preflight.sh --skip-ssh-check
scripts/build.sh && scripts/test.sh
SWITCHYARD_NOTARY_PROFILE=Batty-notary scripts/release.sh          # go-ahead: notarize
SWITCHYARD_NOTARY_PROFILE=Batty-notary scripts/verify-dmg.sh dist/Switchyard-<sha>.dmg
cp dist/Switchyard-<sha>.dmg website/downloads/Switchyard-0.5.0.dmg
scripts/appcast-item.sh website/downloads/Switchyard-0.5.0.dmg     # paste into appcast.xml
# changelog article v0-5-0, index.html download link, CLI docs, sitemap; commit website/
SWITCHYARD_NOTARY_PROFILE=Batty-notary scripts/release-preflight.sh
scripts/deploy-website.sh -n
scripts/deploy-website.sh                                          # go-ahead: deploy
scripts/tag-release.sh                                             # go-ahead: push v0.5.0
gh release create v0.5.0 website/downloads/Switchyard-0.5.0.dmg \
    --repo brennanMKE/Switchyard --verify-tag --title "0.5.0" \
    --notes-file dist/release-notes-0.5.0.md                       # go-ahead: GitHub release
```

## Testing the scripts

```bash
scripts/test-release-scripts.sh
```

Checks the version, URL, anchor and appcast logic in `release-common.sh`, and
runs `appcast-item.sh` end to end against a tiny DMG with a stand-in
`sign_update` (no keychain). Prints `RELEASE SCRIPTS TEST PASSED (N checks)`.

## Troubleshooting

- **`spctl --assess` fails on the signed `.app` but the DMG is fine.** The
  ticket is stapled to the DMG, not the app; check with `verify-dmg.sh`
  rather than the raw `.app`.
- **Notarization rejected.** `release.sh` prints
  `xcrun notarytool log <submission-id> --keychain-profile <profile>`, which
  lists the actual issues: usually a nested binary without hardened runtime
  or a timestamp. `sign-developer-id.sh` checks each Mach-O for both.
- **DMG fails Gatekeeper on the test Mac.** Make sure it has no earlier
  unstapled copy cached; `spctl --reset-default --type execute` clears it.
- **`errSecInternalComponent` / `User interaction is not allowed`** while
  signing: the keychain prompt for the Developer ID key could not be shown.
  A stop (AGENTS.md Rule 2) — run it in Terminal and choose Always Allow.
