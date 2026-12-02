// set-appearance.c — #0670: switches the VM guest's system appearance to
// Light or Dark before a UI test runs, for apps that take no appearance flag
// (GitUp). Compiled and run in the guest by scripts/run-ui-tests-vm.sh;
// never run on the host.
//
// Usage: set-appearance dark|light
//
// Why not something simpler (measured, see issues/0670.md): `defaults write
// -g AppleInterfaceStyle Dark` from the test runner left GitUp and the
// guest's own notification banners Light (run 20261202-081313-11137);
// `-AppleInterfaceStyle Light` as a launch argument does not change an
// AppKit app's effectiveAppearance on macOS 27 (host, 2026-12-02); and
// System Events' `dark mode` is refused in the guest (#0649, no Apple Events
// grant). SkyLight's appearance theme is the session-wide switch System
// Settings uses. It is private, so it is looked up with dlsym and a missing
// symbol is an error, not a crash.
//
// Prints `appearance: dark|light` once the session reports the requested
// appearance; exits 1 if it never does, 2 on bad usage or a missing symbol.

#include <dlfcn.h>
#include <stdbool.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

int main(int argc, char *argv[]) {
    if (argc != 2 || (strcmp(argv[1], "dark") != 0 && strcmp(argv[1], "light") != 0)) {
        fprintf(stderr, "usage: set-appearance dark|light\n");
        return 2;
    }
    bool dark = strcmp(argv[1], "dark") == 0;

    void *skylight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY);
    if (skylight == NULL) {
        fprintf(stderr, "set-appearance: cannot load SkyLight: %s\n", dlerror());
        return 2;
    }
    void (*setTheme)(bool) = (void (*)(bool))dlsym(skylight, "SLSSetAppearanceThemeLegacy");
    bool (*getTheme)(void) = (bool (*)(void))dlsym(skylight, "SLSGetAppearanceThemeLegacy");
    if (setTheme == NULL || getTheme == NULL) {
        fprintf(stderr, "set-appearance: SkyLight has no SLSSet/GetAppearanceThemeLegacy\n");
        return 2;
    }

    setTheme(dark);
    for (int attempt = 0; attempt < 20; attempt++) {
        if (getTheme() == dark) {
            printf("appearance: %s\n", dark ? "dark" : "light");
            return 0;
        }
        usleep(250000);
    }
    fprintf(stderr, "set-appearance: the session still reports %s\n", getTheme() ? "dark" : "light");
    return 1;
}
