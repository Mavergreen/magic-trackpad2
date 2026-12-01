name: release

# One automated build on Linux: cross-build the whole 10.9 product
# (x86_64 @ 10.9 userland + a real VoodooInputMavericks.kext built against a fetched
# MacOSX10.9 SDK), gate it, package it, and -- only when asked -- publish it.
#
# RELEASE MODEL: deliberate publish (the family's "publishes only from a tag or a
# dispatch" column, minus the tag). Entry points:
#   - pull_request to main : build + gate. The status check Renovate automerge waits on.
#   - push to main         : build + gate, never a release.
#   - workflow_dispatch    : with release=true, from main, publish v<MAVERICKS_VERSION>;
#                            without it, build an artifact only.
# The version is this repo's own semver, hand-bumped as MAVERICKS_VERSION in CMakeLists.txt
# (scripts/derive-upstream-version.sh reads it); the tag is v<that>, as for every release
# since v0.1.0. So cutting a release is: bump MAVERICKS_VERSION, commit
# release-notes/v<version>/kind and changes/<slug> (shipyard generates the rest), push main, dispatch with release=true.
#
# There is no tag trigger any more. shipyard's publish-release.yml mints the tag itself at
# the dispatched commit, and refuses a tag that already exists (two runs racing one
# version must rebuild, never relabel). A hand-pushed v* tag therefore cannot publish
# anything -- it would only make the dispatch for that version refuse -- so
# .githooks/pre-push refuses to push one.
#
# AUTHENTICITY / CORRECTNESS of the cross-built kext rests on two things, no old
# Xcode required:
#   1. the SDK is pinned by SHA-256 in shipyard's fetch_sdk.sh (integrity;
#      from Mavergreen/shipyard, consumed at @v1), and
#   2. the equivalence gate (cmake/characterize_build.sh compare) proves the
#      cross-built kext is identical -- in undefined+defined external symbol sets,
#      KPI deps, and arch -- to the trusted native 10.9.5 build committed in
#      dist/characterization/. A swapped/tampered SDK yields a different kext and
#      fails this gate.
#
# RELEASE INVARIANT: the single `publish` job is the ONLY thing that writes to
# GitHub Releases, and it `needs` both the build job and the signing-key scan, so any
# build/gate/scan failure skips publishing entirely -- never a partial release.

on:
  push:
    branches: [main]          # build + gate every change that lands; never publishes
  pull_request:
    branches: [main]          # PR build is the status check Renovate automerge waits on
  workflow_dispatch:
    inputs:
      release:
        # Not the family's local_release: that cuts a -mavericks.(N+1) repackage of someone else's
        # upstream. This repo is its own upstream with no -mavericks axis, so a dispatch publishes
        # exactly the committed MAVERICKS_VERSION, or nothing.
        description: "Publish v<MAVERICKS_VERSION> from main (off: build an artifact only)"
        type: boolean
        default: false

# Least privilege by default; only the publish job may write (to Releases).
permissions:
  contents: read

# Only a pull_request supersedes -- keyed per ref, so a force-push replaces its own predecessor.
# Everything else (a branch push, a workflow_dispatch) is keyed per RUN and is therefore alone in its
# group: never queued, never evicted, never cancelled. cancel-in-progress:false would not have been
# the protection it looks like: it protects the RUNNING job and not the QUEUED one -- GitHub keeps
# only the newest pending run per group and cancels the rest -- so a shared group silently discards
# a queued release (mavericks-golang lost one on 2026-09-09). Two dispatches of one version can now
# both build; publish-release.yml refuses the loser by name.
concurrency:
  group: >-
    release-${{ github.event_name == 'pull_request'
                && github.ref || github.run_id }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}

jobs:
  version-check:
    name: Version and portable tests
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@v7
        with:
          fetch-depth: 0
      - name: Install mavericks-shipyard
        uses: Mavergreen/shipyard/.github/actions/install@v1
      - name: Validate the next semver release
        env:
          RELEASE_INPUT: ${{ github.event_name == 'workflow_dispatch' && inputs.release }}
        run: |
          set -eu
          version="$(sh "$SHIPYARD_SCRIPTS/release-version.sh" --product trackpad2)"
          committed="$(sh scripts/derive-upstream-version.sh)"
          [ "$version" = "v$committed" ] || { echo "::error::CMake MAVERICKS_VERSION=$committed must match $version"; exit 1; }
          publishing=no
          if [ "$RELEASE_INPUT" = true ]; then
            [ "$GITHUB_REF" = refs/heads/main ] || { echo "::error::publish from main only"; exit 1; }
            publishing=yes
          fi
          sh "$SHIPYARD_SCRIPTS/check-release-version.sh" --product trackpad2 \
            --version "$version" --sha "$GITHUB_SHA" --publishing "$publishing"

      - name: Configure portable logic and packaging tests
        run: shipyard-cmake -S . -B "$RUNNER_TEMP/mt2-host" -DMT2_HOST_TESTS_ONLY=ON
      - name: Build portable tests
        run: shipyard-cmake --build "$RUNNER_TEMP/mt2-host" --parallel 4
      - name: Test portable logic and out-of-tree packaging on Linux
        run: shipyard-ctest --test-dir "$RUNNER_TEMP/mt2-host" --output-on-failure

  build-linux:
    needs: [version-check]
    runs-on: ubuntu-24.04
    permissions:
      contents: read
    outputs:
      tag: ${{ steps.ver.outputs.tag }}
      publish: ${{ steps.ver.outputs.publish }}
    steps:
      - uses: actions/checkout@v7
        with:
          # release-notes.sh decides the release kind (first release vs. repackage) from visible
          # tags; a shallow checkout hides them and it refuses to run. Full history, always -- this
          # job is also the PR/push build, and a shallow clone there would fail differently on the
          # rare PR that touches release notes generation.
          fetch-depth: 0

      # shipyard installs itself via its own action: the pkg lands shipyard-cmake on PATH -- the only
      # cmake find_package(MavericksShipyard) accepts, and the one that supplies the prefix, so there
      # is still no CMAKE_PREFIX_PATH downstream. The action also exports $SHIPYARD_SCRIPTS, the
      # installed scripts dir every later step uses -- never a hard-coded
      # $HOME/.local/share/cmake/<package>/scripts path, which is exactly what broke when the package
      # was renamed from MavericksSharedCMake. @v1 like every sibling: Renovate's github-actions
      # manager tracks the moving major tag.
      - name: Install mavericks-shipyard
        uses: Mavergreen/shipyard/.github/actions/install@v1

      - name: Propagate the source timestamp to packaging
        run: |
          epoch="$(git log -1 --format=%ct)"
          echo "SOURCE_DATE_EPOCH=$epoch" >> "$GITHUB_ENV"

      - name: Record the pre-build tree
        run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh" --record

      - name: Build out of tree
        run: |
          echo "MAVERICKS_BUILD_ROOT=$RUNNER_TEMP/mm-build" >> "$GITHUB_ENV"
          echo "MT2_BUILD_DIR=$RUNNER_TEMP/mm-build/magic-trackpad2-cross" >> "$GITHUB_ENV"

      # The SDK cache key is the content of the script that pins the SDK: its URL, its SHA-256 and the
      # extract-time stub conversion all live in fetch_sdk.sh, so a change to any of them invalidates
      # the cache, and nothing else does. (Keying on what @v1 resolves to would miss nothing either,
      # but shipyard cuts a release on every push to its main, so that key would rarely hit.)
      - name: Key the SDK cache on shipyard's SDK pin
        id: sdkkey
        run: |
          set -eu
          [ -f "$SHIPYARD_SCRIPTS/fetch_sdk.sh" ] || { echo "::error::no fetch_sdk.sh under SHIPYARD_SCRIPTS='$SHIPYARD_SCRIPTS' (install@v1 exports it)"; exit 1; }
          sum="$(cat "$SHIPYARD_SCRIPTS/fetch_sdk.sh" "$SHIPYARD_SCRIPTS/sdk-pins.sh" | shasum -a 256 | cut -d' ' -f1)"
          echo "sum=$sum" >> "$GITHUB_OUTPUT"

      # Decide the whole release plan ONCE, before the long build: the version (MAVERICKS_VERSION, the
      # single source of truth the pkg name, pkgbuild --version and the updater's CFBundleVersion all
      # derive from), its tag, and whether this run publishes. Only a release=true dispatch from main
      # publishes; everything that would make publish-release.yml refuse later is refused HERE, with
      # the fix named, instead of after twenty minutes of building.
      - name: Determine version + release plan (from CMake MAVERICKS_VERSION)
        id: ver
        env:
          RELEASE_INPUT: ${{ github.event_name == 'workflow_dispatch' && inputs.release }}
        run: |
          set -eu
          VER="$(sh scripts/derive-upstream-version.sh)"
          TAG="v$VER"
          publish=false
          if [ "$RELEASE_INPUT" = true ]; then
            [ "$GITHUB_REF" = refs/heads/main ] \
              || { echo "::error::a release is cut from main only; this dispatch ran on $GITHUB_REF"; exit 1; }
            # publish-release.yml has no prerelease flag, so a suffixed version would become
            # /releases/latest/ -- the updater's SUFeedURL -- and be offered to every installed client.
            case "$VER" in *-*)
              echo "::error::$VER carries a pre-release suffix; publishing it would make it the release every installed updater is offered"
              exit 1 ;;
            esac
            # The same three-way answer publish-release.yml uses: 0 = taken, 2 = free, else unknown.
            set +e
            git ls-remote --exit-code --tags origin "refs/tags/$TAG" >/dev/null 2>&1
            rc=$?
            set -e
            case "$rc" in
              0) echo "::error::$TAG is already released. Bump MAVERICKS_VERSION and add release-notes/v<new>/kind plus changes/<slug>, push main, and dispatch again."
                 exit 1 ;;
              2) echo "$TAG is free" ;;
              *) echo "::error::could not read tags from origin (git ls-remote exit $rc); refusing to build a release blind"
                 exit 1 ;;
            esac
            # Release notes are generated below by shipyard's release-notes.sh; hand-authored prose
            # in release-notes/$TAG/changes/ must be committed before publishing.
            publish=true
          fi
          {
            echo "version=$VER"
            echo "tag=$TAG"
            echo "publish=$publish"
          } >> "$GITHUB_OUTPUT"
          echo "version=$VER tag=$TAG publish=$publish"

      # Persist the fetched SDK across runs so releases don't depend on the phracker
      # archive being up every time. Keyed on fetch_sdk.sh's content (step above), so a change to the
      # SDK pin auto-invalidates the cache.
      - name: Cache the MacOSX10.9 SDK
        uses: actions/cache@v6
        with:
          path: ${{ runner.temp }}/.mt2-sdk-cache
          key: macosx10.9-sdk-${{ steps.sdkkey.outputs.sum }}

      - name: Fetch + checksum-verify the MacOSX10.9 SDK
        id: sdk
        env:
          MAVERICKS_SDK_CACHE: ${{ runner.temp }}/.mt2-sdk-cache
        # Two statements, not echo "path=$(...)": inside an argument, a failing command substitution is
        # invisible -- echo succeeds, the step goes green with path= empty, and the failure surfaces
        # later as a confusing configure/kext error. That is how this step hid the package rename.
        run: |
          set -eu
          sdk="$(sh "$SHIPYARD_SCRIPTS/fetch_sdk.sh")" \
            || { echo "::error::fetch_sdk.sh failed (see above) -- no MacOSX10.9 SDK to cross-build the kext"; exit 1; }
          [ -d "$sdk/usr/lib" ] || { echo "::error::fetch_sdk.sh printed '$sdk', which is not an SDK root"; exit 1; }
          echo "path=$sdk" >> "$GITHUB_OUTPUT"

      # NB (shared-cmake refactor, now shipyard): Sparkle + ed25519 are no longer fetched here. mavericks_add_updater_app()
      # self-fetches the Sparkle framework at configure time (cached under ~/Library/Caches), and the release
      # signing step below uses scripts/sign_and_appcast.sh, which fetches the prebuilt ed25519-sign via gh.
      # Only the 10.9 SDK (for the kext cross-build) still needs an explicit fetch + -D pass.

      - name: Cache verified Linux compiler downloads
        uses: actions/cache@v6
        with:
          path: |
            ~/.cache/mavergreen-clang22
            ~/.cache/mavergreen-tars
            ~/.cache/mavergreen-pkgs
          key: mt2-linux-tools-${{ env.SHIPYARD_VERSION }}-${{ steps.sdkkey.outputs.sum }}-${{ hashFiles('components/cctools/version') }}

      - name: Fetch the pinned Linux kext linker
        run: |
          set -eu
          version="$(cat components/cctools/version)"
          archive="$(sh "$SHIPYARD_SCRIPTS/fetch-release-pkg.sh" cctools "$version" "cctools-$version-linux-x86_64.tar.gz" "$RUNNER_TEMP/cctools-download")"
          mkdir -p "$RUNNER_TEMP/mt2-tools"
          tar -xzf "$archive" -C "$RUNNER_TEMP/mt2-tools"
          echo "$RUNNER_TEMP/mt2-tools/cctools/bin" >> "$GITHUB_PATH"
          echo "MT2_KEXT_LINKER=$RUNNER_TEMP/mt2-tools/cctools/bin/ld" >> "$GITHUB_ENV"

      - name: Configure + build (x86_64 @ 10.9 userland + kext + updater)
        run: |
          shipyard-cmake -S . -B "$MT2_BUILD_DIR" -DMT2_MACOSX_10_9_SDK="${{ steps.sdk.outputs.path }}" \
            -DCMAKE_TOOLCHAIN_FILE="$SHIPYARD_SCRIPTS/../MavericksToolchain.cmake" \
            -DMT2_KEXT_LINKER="$MT2_KEXT_LINKER"
          shipyard-cmake --build "$MT2_BUILD_DIR"
          echo "userland slice:"; lipo -info "$MT2_BUILD_DIR/sbin/mt2_reenumerate"
          echo "kext:"; file "$MT2_BUILD_DIR/VoodooInputMavericks.kext/Contents/MacOS/VoodooInputMavericks"

      - name: Kext cross-build equivalence gate (vs native 10.9 reference, fail-closed)
        run: sh cmake/characterize_build.sh compare dist/characterization "$MT2_BUILD_DIR"

      - name: Static checks on cross-built bundles
        # Portable tests run natively in version-check. Darwin executables and RE/device
        # oracles still require Mavericks; Linux checks their static artifact contracts.
        run: shipyard-ctest --test-dir "$MT2_BUILD_DIR" --output-on-failure -R '^test_(plists|pane_updater_identity)$'

      - name: Build .pkg (10.9.5 install floor)
        run: |
          shipyard-cmake --build "$MT2_BUILD_DIR" --target pkg   # version derives from CMake MAVERICKS_VERSION
          stevedore="$(sh "$SHIPYARD_SCRIPTS/fetch_stevedore.sh")"
          "$stevedore" expand "$MT2_BUILD_DIR/voodooinputmavericks-${{ steps.ver.outputs.version }}.pkg" "$RUNNER_TEMP/pkg-floor"
          grep -o 'os-version min="[0-9.]*"' "$RUNNER_TEMP/pkg-floor/Distribution"

      - name: The build must not have written into the source tree
        run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh"

      # Generated once, straight into the artifact dir: this file becomes BOTH the appcast
      # <description> (inlined below) AND the GitHub Release body (publish-release.yml reads it
      # from the artifact, unmodified) -- the same bytes, read twice. release-notes.sh composes the
      # title itself and includes the committed release-notes/$TAG/changes/<slug> sentences
      # (see release-notes/README.md), followed by the generated build-input and footer sections.
      - name: Generate the release notes
        if: steps.ver.outputs.publish == 'true'
        run: |
          set -eu
          [ -f "$SHIPYARD_SCRIPTS/release-notes.sh" ] || { echo "::error::no release-notes.sh under SHIPYARD_SCRIPTS='$SHIPYARD_SCRIPTS'"; exit 1; }
          # --tag/--version equal, as for every self-upstream repo (this repo has no separate "full
          # version" distinct from its tag; --version's only other job, golang's line disambiguation,
          # doesn't apply here): this both matches release-notes.sh's own contract and titles the
          # release "v0.5.4", the form every prior hand-authored heading used.
          sh "$SHIPYARD_SCRIPTS/release-notes.sh" \
            --tag "${{ steps.ver.outputs.tag }}" --version "${{ steps.ver.outputs.tag }}" \
            --product "Mavericks Trackpad 2" --min-os 10.9.5 --out "$MT2_BUILD_DIR/RELEASE_NOTES.md"
          echo "=== RELEASE_NOTES.md ==="; cat "$MT2_BUILD_DIR/RELEASE_NOTES.md"

      - name: Sign the .pkg + generate the Sparkle appcast
        if: steps.ver.outputs.publish == 'true'
        env:
          SPARKLE_PRIVATE_KEY: ${{ secrets.SPARKLE_PRIVATE_KEY }}
          GH_TOKEN: ${{ github.token }}   # sign_and_appcast.sh fetches the prebuilt ed25519-sign via gh
        run: |
          set -eu
          VER="${{ steps.ver.outputs.version }}"
          TAG="${{ steps.ver.outputs.tag }}"
          PKG="$MT2_BUILD_DIR/voodooinputmavericks-$VER.pkg"
          # printenv, not [ -n "$SPARKLE_PRIVATE_KEY" ]: the shell never expands the key, so no trace
          # (set -x, a debug re-run) can print it. grep -q . fails on unset and empty alike.
          printenv SPARKLE_PRIVATE_KEY | grep -q . || { echo "::error::SPARKLE_PRIVATE_KEY secret not set"; exit 1; }
          # The enclosure names the asset publish-release.yml will attach under $TAG, the tag it mints.
          URL="https://github.com/${GITHUB_REPOSITORY}/releases/download/$TAG/voodooinputmavericks-$VER.pkg"
          # shipyard's signer (scripts/sign_and_appcast.sh) fetches the prebuilt ed25519-sign and hands it
          # the key on STDIN, via `printenv SPARKLE_PRIVATE_KEY | ed25519-sign -f - PKG` inside the
          # script: this step never expands the key into a command line or a trace. It then runs
          # assert_update_trusted.sh, which verifies the signature against the SUPublicEDKey of the
          # updater ALREADY INSTALLED -- read from the live release's pkg via the live appcast, not from
          # this repo -- so a key installed clients would reject fails HERE, not on users' machines, and
          # no appcast is written. $MT2_BUILD_DIR/RELEASE_NOTES.md (generated above) is inlined as the
          # appcast <description> -- the very file that also becomes the GitHub Release body.
          [ -f "$SHIPYARD_SCRIPTS/sign_and_appcast.sh" ] || { echo "::error::no sign_and_appcast.sh under SHIPYARD_SCRIPTS='$SHIPYARD_SCRIPTS'"; exit 1; }
          sh "$SHIPYARD_SCRIPTS/sign_and_appcast.sh" --product trackpad2 --feed-dir "$MT2_BUILD_DIR" \
            --channel-title "Mavericks Trackpad 2" --version "$VER" --pkg-url "$URL" \
            --notes-file "$MT2_BUILD_DIR/RELEASE_NOTES.md" --pkg "$PKG" --min-os 10.9.5
          echo "=== trackpad2.xml ==="; cat "$MT2_BUILD_DIR/trackpad2.xml"

      # What comes OUT, held to the family's schemes (shipyard SKILL.md "Artifact conformance"): pkg
      # identity + floor + version, every installed bundle id, launchd Label and path, and -- on a
      # publishing run -- the appcast's enclosure and notes against the release body. Every run, not
      # just releases, so a PR that breaks an identity fails here. Staged into a dir of its own because
      # the build dir also holds the intermediate voodooinputmavericks-component.pkg, which is not
      # shipped and has no floor of its own. Declared deviations live in INGREDIENTS.md.
      - name: Artifact conformance
        run: |
          set -eu
          DIST="$RUNNER_TEMP/conformance-dist"
          rm -rf "$DIST"; mkdir -p "$DIST"
          VER="${{ steps.ver.outputs.version }}"
          cp "$MT2_BUILD_DIR/voodooinputmavericks-$VER.pkg" "$DIST/"
          for f in trackpad2.xml RELEASE_NOTES.md; do
            [ ! -f "$MT2_BUILD_DIR/$f" ] || cp "$MT2_BUILD_DIR/$f" "$DIST/"
          done
          [ -f "$DIST/trackpad2.xml" ] || sh "$SHIPYARD_SCRIPTS/stand-in-feeds.sh" "$DIST" "$VER"
          sh "$SHIPYARD_SCRIPTS/artifact-facts.sh" "$DIST" "$VER" . > "$RUNNER_TEMP/mt2-artifact-facts"
          sh "$SHIPYARD_SCRIPTS/check-artifact-conformance.sh" < "$RUNNER_TEMP/mt2-artifact-facts"

      # publish-release.yml attaches EVERY file in this artifact (bar RELEASE_NOTES.md) as a release
      # asset, so it holds exactly the pkg, and on a publishing run the appcast + notes -- nothing else.
      - name: Upload build artifact
        uses: actions/upload-artifact@v7
        with:
          name: voodooinputmavericks-pkg
          if-no-files-found: warn   # the .pkg always exists; trackpad2.xml + RELEASE_NOTES.md only when publishing
          path: |
            ${{ env.MT2_BUILD_DIR }}/voodooinputmavericks-${{ steps.ver.outputs.version }}.pkg
            ${{ env.MT2_BUILD_DIR }}/trackpad2.xml
            ${{ env.MT2_BUILD_DIR }}/RELEASE_NOTES.md

  # Before anything is published: no log of this run, and no file about to be released, carries a
  # piece of the signing key. publish-release.yml looks for this job's record on any signed release;
  # it cannot run the scan itself (reading job logs needs actions: read, which a called workflow may
  # not ask for). always(): a build that fails AFTER signing has logs written while the key was in
  # use, and they are just as public -- so they are scanned too.
  scan:
    needs: [build-linux]
    if: always() && (needs.build-linux.outputs.publish == 'true')
    permissions:
      actions: read     # this run's job logs
      contents: read
    uses: Mavergreen/shipyard/.github/workflows/scan-for-key.yml@v1
    with:
      artifact: voodooinputmavericks-pkg
    secrets:
      SPARKLE_PRIVATE_KEY: ${{ secrets.SPARKLE_PRIVATE_KEY }}

  # All-or-nothing publish through the family's one publisher: it regenerates SHA256SUMS, uses
  # RELEASE_NOTES.md from the artifact as the Release body (failing if it is missing or empty), refuses
  # an already-taken tag, and mints the tag at this run's commit (a tag pushed with GITHUB_TOKEN would
  # trigger nothing, so the publisher must mint it inline). `version` IS the tag name: v<version>, the
  # shape every release of this repo has had. A forgotten `needs` entry is the classic way to ship a
  # partial release -- keep this list complete as build jobs are added.
  publish:
    needs: [build-linux, scan]
    if: needs.build-linux.outputs.publish == 'true'
    permissions:
      contents: write
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
    with:
      product: trackpad2
      version: ${{ needs.build-linux.outputs.tag }}
      artifact: voodooinputmavericks-pkg
