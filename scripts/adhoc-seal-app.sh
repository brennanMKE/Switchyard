#!/bin/zsh
# adhoc-seal-app.sh <path/to/Switchyard.app> — give an UNSIGNED build a real
# ad-hoc signature with a sealed resource directory (#0418).
#
# Why: CODE_SIGNING_ALLOWED=NO leaves every Mach-O "linker-signed" and the
# bundle with "Sealed Resources=none". SMAppService refuses to load the broker
# agent's plist from such a bundle — smd logs "Unable to validate code
# signature on plist ... Code: -67056" (errSecCSResourcesNotFound) — so launchd
# never owns co.sstools.Switchyard.broker and every CLI command exits 2.
# Measured 2026-09-26 in the Tart VM: the same build re-signed by this script
# registers the broker and `switchyard whereami` exits 0.
#
# Ad-hoc (`--sign -`) uses no certificate, no identity, no keychain and no
# provisioning profile. It is NOT a signing asset and cannot trigger Xcode's
# provisioning repair. No entitlements are applied: the app is unsandboxed by
# design (guide §11 decision 5).
#
# Inside-out: nested code first, the bundle last. `codesign --deep` does not
# reach Contents/Resources/bin, so the CLI is signed explicitly.
set -euo pipefail

APP="${1:?usage: adhoc-seal-app.sh <path/to/App.app>}"
[[ -d "$APP/Contents/MacOS" ]] || { print -u2 "adhoc-seal-app: not an app bundle: $APP"; exit 1; }

# #0436: a hosted unit-test target (TEST_HOST = this app) builds its bundle
# INTO Contents/PlugIns, and Xcode creates that bundle's directories before
# this phase runs but fills them only after the app target finishes. The
# half-built .xctest makes codesign fail ("bundle format unrecognized" in
# subcomponent PlugIns/SwitchyardTests.xctest), and any seal made now would
# be invalidated when the test bundle lands. A test host is not sealed —
# hosted tests never needed the broker, and before #0418 no build was sealed.
test_bundles=("$APP"/Contents/PlugIns/*.xctest(N))
if (( ${#test_bundles} > 0 )); then
  print "adhoc-seal-app: skipped $APP — it hosts ${test_bundles[1]:t}; a test-host build is not sealed"
  exit 0
fi

for nested in "$APP/Contents/Resources/bin/switchyard" "$APP/Contents/MacOS/BrokerAgent"; do
  if [[ -f "$nested" ]]; then
    codesign --force --sign - --options runtime "$nested"
  fi
done
# #0736: embedded frameworks (Sparkle). Xcode copies Sparkle.framework without
# its Headers when signing is off, which breaks the framework's own ad-hoc
# signature ("a sealed resource is missing or invalid", measured 2026-12-10),
# so it is re-sealed inside-out as Sparkle documents: XPC services (keeping
# Downloader.xpc's entitlements), helper apps and executables, then the
# framework.
frameworks=("$APP"/Contents/Frameworks/*.framework(N))
for fw in $frameworks; do
  version="$fw/Versions/$(readlink "$fw/Versions/Current")"
  for xpc in "$version"/XPCServices/*.xpc(N); do
    codesign --force --sign - --options runtime --preserve-metadata=entitlements "$xpc"
  done
  for helper in "$version"/*.app(N) "$version"/*(N.x); do
    [[ "${helper:t}" == "${fw:t:r}" ]] && continue   # the framework's own binary: signed with it
    codesign --force --sign - --options runtime "$helper"
  done
  codesign --force --sign - --options runtime "$fw"
done

# #0434: a Debug build is split into a stub executable plus
# Contents/MacOS/<name>.debug.dylib (ENABLE_DEBUG_DYLIB). Under the hardened
# runtime, library validation makes dyld refuse any non-system library whose
# Team ID differs from the executable's — and an ad-hoc signature has no Team
# ID, so the dylib is refused ("different Team IDs") however it is signed:
# linker-signed, ad-hoc, or ad-hoc with --options runtime all fail (measured
# 2026-09-27). So a bundle that carries a dylib in Contents/MacOS is sealed
# WITHOUT the hardened runtime. A Release build has none and keeps it.
bundle_options=(--options runtime)
debug_dylibs=("$APP"/Contents/MacOS/*.dylib(N))
if (( ${#debug_dylibs} > 0 )); then
  bundle_options=()
fi
# #0736: the same holds for an embedded framework. An ad-hoc main executable
# with the hardened runtime refuses an ad-hoc library ("mapping process and
# mapped file (non-platform) have different Team IDs", measured 2026-12-10 with
# a two-file C program), so an unsigned build that embeds Sparkle is sealed
# without it. The Developer ID build (sign-developer-id.sh) signs everything
# with one Team ID and keeps the hardened runtime.
if (( ${#frameworks} > 0 )); then
  bundle_options=()
fi
codesign --force --sign - "${bundle_options[@]}" "$APP"
codesign --verify --deep --strict "$APP"
print "adhoc-seal-app: sealed $APP (ad-hoc)"
