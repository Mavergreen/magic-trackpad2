#!/bin/sh
# platform: host-agnostic
# Print the version a local build reports: the MAVERICKS_VERSION default in CMakeLists.txt.
#
#   scripts/derive-upstream-version.sh      ->   0.5.2
#
# magic-trackpad2 is its OWN upstream (original Mavergreen code, not a port), so it has no
# -mavericks.N axis: a release's version is its own semver, the newest tag stepped by
# release-notes/next/kind (shipyard's release-version.sh), which CI passes to CMake as
# -DMAVERICKS_VERSION. Nothing bumps the default by hand; it only names a local build.
#
# The family's derive-upstream-version.sh hooks also WRITE an UPSTREAM_VERSION file, for shipyard's
# version.sh/lib.sh. This one only prints: nothing here reads that file (there is no -mavericks.N to
# count), and a gitignored copy of a value that lives in CMakeLists.txt would be one more thing to
# go stale. shipyard's conventions gate wants this script (or UPSTREAM_VERSION) to exist; no
# workflow calls it.
#
# POSIX sh + BSD sed/grep: runs natively on 10.9 as well as in CI.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
v="$(sed -n 's/^[[:space:]]*set(MAVERICKS_VERSION[[:space:]][[:space:]]*"\([^"]*\)").*/\1/p' "$ROOT/CMakeLists.txt" | head -1)"
# x.y.z with an optional pre-release suffix (-pre.1, -rc.1): the shape CMakeLists.txt documents.
printf '%s\n' "$v" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$' \
  || { echo "derive-upstream-version: no MAVERICKS_VERSION x.y.z[-suffix] in $ROOT/CMakeLists.txt (got '$v')" >&2; exit 1; }
printf '%s\n' "$v"
