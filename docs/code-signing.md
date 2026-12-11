# Code signing

How to get a **Developer ID–signed Switchyard** without risking the account's
certificates. Learned from Batty (`~/Developer/brennanMKE/Batty/docs/code-signing.md`
and the Batty session, 2026-12-01), which ships signed and notarized builds on the
same team.

## The one-line version

```sh
scripts/sign-developer-id.sh            # make-release.sh, then sign → build/Switchyard-<sha>-devid.app
scripts/sign-developer-id.sh path/to/Switchyard.app   # sign an existing unsigned build
```

Brennan or an agent may run it. The first time, a keychain prompt may ask to use the
Developer ID private key; Brennan chooses **Always Allow** (from an agent's
non-interactive shell that prompt surfaces as `errSecInternalComponent` — a stop).

## Why this is safe when signed `xcodebuild` runs were not

The 2026-07-24 incident (and Batty's #0265) came from **Automatic signing inside
`xcodebuild`**: Xcode's provisioning repair talks to Apple and will revoke and reissue
certificates. The script never does that:

- **It signs after the build, with `codesign` and an identity already in the keychain.**
  That is Manual signing. It contacts Apple only for the secure timestamp, never the
  account, so it cannot create or revoke anything.
- **The build itself stays unsigned** (`make-release.sh`, `CODE_SIGNING_ALLOWED=NO`).
  No project signing setting changes.
- **Switchyard has no entitlements**, so no provisioning profile is needed. (Batty needs
  one only for its iCloud key-value entitlement.) If Switchyard ever adds a restricted
  entitlement, it will need a committed Developer ID profile and Batty's
  `install-profiles.sh` pattern.

## What gets signed

Identity: `Developer ID Application: Brennan Stehling (XV8BAAVZ6V)`, all with
`--options runtime --timestamp`, inside-out:

1. `Contents/MacOS/BrokerAgent` — the launch agent SMAppService registers.
2. `Contents/Resources/bin/switchyard` — the CLI. `codesign --deep` does not reach
   `Resources/bin`, so it is signed and checked on its own (Batty #0273: an unchecked
   nested binary passes every bundle check and then fails notarization).
3. The bundle, which signs `MacOS/Switchyard` and seals resources over 1–2.

The script then checks the seal (`codesign --verify --deep --strict`) and each Mach-O
for the authority, team, hardened runtime and a timestamp.

## Notarizing (not done by this script)

The release pipeline is `scripts/release.sh`; the step list is `scripts/RELEASE.md` (#0737).

Only needed for a copy that will be **downloaded** (quarantined) — a DMG you share. A
copy you install yourself runs without it. Notarizing uploads the app to Apple, so it
is a per-time decision by Brennan. When wanted, follow Batty: a `notarytool` keychain
profile created once with `xcrun notarytool store-credentials` from an App Store
Connect API key, then `notarytool submit --keychain-profile <name> --wait`,
`stapler staple`, and a check under quarantine (`spctl -a -t open`). No secret
appears in a script or log.

## Rules (unchanged — AGENTS.md Rule 2)

- Never `-allowProvisioningUpdates` / `-allowProvisioningDeviceRegistration`; never
  Automatic signing for a Developer ID build.
- Never create, revoke, renew or delete certificates or profiles, and never use Xcode's
  Manage Certificates "+". To sign on another Mac, **move** the existing identity as a
  password-protected `.p12`; don't issue a new one. Developer ID certificates are scarce.
- Stop on `errSecInternalComponent`, `User interaction is not allowed`, a missing
  private key, or any offer to revoke/replace a certificate.
- **Agents may run this script** (Brennan, 2026-12-02), as Batty allows: it is local
  Manual signing only. A stop-word ends the attempt; report it, never retry.
- **Notarization needs Brennan's go-ahead each time**, because it uploads to Apple.
