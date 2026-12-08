# Ingredients

Every input baked into the shipped `voodooinputmavericks-<version>.pkg`: where it is pinned, whether
Renovate tracks it, and what a change to it does. magic-trackpad2 is **its own upstream**
(original Mavergreen code, not a port), so there is no `-mavericks.N` repackage axis. A
release is `v<X.Y.Z>`, published by the push to main that moves the Declared state below or this
repo's own code (shipyard's `release-decision.sh`), the newest tag stepped by `release-notes/next/kind`.

| Ingredient | Pinned in | Renovate | On a change |
|---|---|---|---|
| magic-trackpad2 itself (its own upstream) | the newest `v*` tag stepped by `release-notes/next/kind` (semver), passed to CMake as `MAVERICKS_VERSION` | n/a: nothing external to track | add `release-notes/next/kind` and `changes/<slug>`, and the push to main publishes |
| MacOSX10.9 SDK (kext cross-build only) | URL + SHA-256 in shipyard's `scripts/fetch_sdk.sh` | ✅ via `Mavergreen/shipyard@v1` (the install action) | the next build uses it; the SDK cache is keyed on `fetch_sdk.sh`, and the kext equivalence gate must still pass |
| Sparkle framework (1.27.3, the updater) | shipyard's `scripts/fetch_sparkle_framework.sh`, via `mavericks_add_updater_app()` | ✅ via `shipyard@v1` | the next build uses it |
| Updater host, LaunchAgent, pkg helpers (`stage_updater.sh`, `build_component_pkg.sh`, compat guard) | shipyard, installed by `install@v1` | ✅ via `shipyard@v1` | the next build uses them |
| VoodooInput ABI headers + simulator sources (acidanthera) | vendored in `third_party/VoodooInput/` at `d897813` (see its `PROVENANCE`) | ❌ untrackable by Renovate: vendored verbatim on purpose (they define our wire ABI, so the bytes live in-tree), and a bump means re-vendoring and reviewing the diff, which no manager can do | re-sync by hand as `PROVENANCE` describes, then release |
| Cross compiler (clang22, Linux x86_64) | shipyard's `components/clang22/version`, fetched by `MavericksToolchain.cmake` and verified against the release's `SHA256SUMS` | ✅ via `shipyard@v1` | the next build uses it; the native kext equivalence gate and per-target compatibility guards must pass |
| Kext linker and static Mach-O tools (cctools/ld64, Linux x86_64) | `components/cctools/version`, verified against the release's `SHA256SUMS` | ✅ `github-releases` on `Mavergreen/cctools` | the next build uses it; kernel symbol/architecture/KPI equivalence still gates publishing |

These are release-time inputs rather than ingredients, but they decide what ships:

- **Native kext reference** `dist/characterization/`: the trusted native 10.9.5 build the cross-built
  kext must match. A native build on the 10.9 box rewrites it (kext POST_BUILD). Commit the refresh
  whenever kext sources change, or the next CI build fails the equivalence gate.
- **EdDSA signer** `ed25519-sign`: the latest `Mavergreen/ed25519` release, fetched by
  shipyard's `sign_and_appcast.sh` when signing. It is not in the pkg, and ed25519 signatures are
  deterministic, so its version does not change the output.
- **Update signing key**: the public half is `ED_PUBKEY` in `tools/CMakeLists.txt` (the
  Mavergreen org key); the private half is the `SPARKLE_PRIVATE_KEY` secret.

This repo is its own upstream, so there is no `repackage-on-ingredient-bump` caller. A cctools bump
moves the Declared state, so its push publishes; a shipyard-delivered input reaches users with the
next release.

## Declared state

A release is the realisation of a declared state, not the side effect of a push. As semver, this
repo declares no `upstream` (its version is tags plus `release-notes/next/kind`); its own code is
caught by `release-needed.sh --own-code`.

- cctools: components/cctools/version

## Upstream release notes

No upstream release notes: magic-trackpad2 is its own upstream -- original Mavergreen code,
versioned `vX.Y.Z` with no `-mavericks` axis -- so no release delivers someone else's changes for
its notes to link. The vendored VoodooInput files are an ingredient frozen at a pinned commit, not
an upstream this product repackages.

## Trust

- trust: none: input driver; no TLS

## Conformance deviations

- install-path:Library/Application?Support/Apple/BezelServices/MavericksMultitouch.plugin/*: BezelServices loads its connect/disconnect OSD plugins only from /Library/Application Support/Apple/BezelServices, so the trackpad's bezel plugin cannot live anywhere else
- install-path:Library/Application?Support/SIMBL/Plugins/VoodooInputMavericksPane.bundle/*: SIMBLAgent injects plugins into System Preferences only from /Library/Application Support/SIMBL/Plugins
- scheme: magic-trackpad2 is its own upstream (original code, no one else's release to repackage), so its version is plain vX.Y.Z with no -mavericks.N axis


`release.yml` runs `check-artifact-conformance.sh` on every build, against the shipped `.pkg` (and, on a
publishing run, the appcast and release notes). Everything else the pkg installs is under
`usr/local/mavergreen/trackpad2/`, `Library/Application Support/Mavergreen/`, or a
`dev.mavergreen.*` launchd plist. State (`session.trigger`, the boot sentinel and the quiesce
marker) is created in `/usr/local/mavergreen/var/trackpad2/` at install and run time.
- on-target: a kext for the Magic Trackpad 2, which needs the real device on a real Mac; the 10.9 guest has neither, so it is proven by hand on the maintainer's 10.9 box; exit: the product stops being a kext

## Linux builds and runtime acceptance

The release workflow builds and packages on Ubuntu. Portable C/C++ and shell tests run natively there;
static bundle checks run over the Darwin cross-build. cctools links the freestanding kext, with
clang22's userland defaults disabled. LLVM's Mach-O destructor lowering is disabled for kernel objects
so they retain `__mod_term_func` rather than import userland `__cxa_atexit`. The existing native 10.9
reference gate still compares all external symbols, architecture and KPI dependencies. This follows
the kernel distinction described in [LLVM's kext support work](https://github.com/llvm/llvm-project/pull/204805).

No macOS Actions runner is needed. Loading the kext, transport/gesture behavior, teardown and prefpane
acceptance still require the maintainer's real Mavericks system and Magic Trackpad 2. The existing
hardware handoffs and `docs/mt-stack/` remain authoritative; Linux checks do not complete that gate.

## Versioning

- semver

shipyard's `release-version.sh` steps the newest published tag by `release-notes/next/kind`
(`major`, `minor` or `patch`), and CI hands the result to CMake as `MAVERICKS_VERSION`. A push that
publishes must carry a fresh kind and a `changes/<slug>`. To time a release by hand, declare a hold
(`- hold: <reason; until ...>` under Conformance deviations); a `local_release` dispatch by a person
publishes over it.
