#!/bin/sh
# platform: host-agnostic -- stevedore validates and reads the built plists
# Fail the build if a shipped Info.plist is malformed, or the updater ships with a
# broken self-update configuration.
#
# Two invariants:
#   (1) Every shipped Info.plist that exists must pass `stevedore plist xml1`. A malformed plist
#       means the SIMBL/kext/updater bundle won't load (or will load with a nil
#       Info dictionary) on the target machine.
#   (2) If the updater app is present, its Info.plist MUST carry a non-empty SUFeedURL
#       (else Sparkle can't find the appcast -> no updates) AND a non-empty SUPublicEDKey
#       (else Sparkle can't verify a downloaded update -> refuses/insecure). Shipping the
#       updater without either is worse than not shipping it.
#
# Fail-closed: if zero plists were found to lint, that's a broken/empty build, not a pass.
#
# Usage: check_plists.sh <build-dir>
set -eu
BUILD=$1
S=${2:-${SHIPYARD_SCRIPTS:?pass shipyard scripts directory}}
STEVEDORE="$(sh "$S/fetch_stevedore.sh")"

PLISTS="
$BUILD/VoodooInputMavericksPane.bundle/Contents/Info.plist
$BUILD/VoodooInputMavericks.kext/Contents/Info.plist
$BUILD/trackpad2-updater.app/Contents/Info.plist
"

fail=0
linted=0
for p in $PLISTS; do
  [ -f "$p" ] || continue
  linted=$((linted + 1))
  if ! "$STEVEDORE" plist xml1 "$p" >/dev/null 2>&1; then
    echo "check_plists: MALFORMED plist $p" >&2
    "$STEVEDORE" plist xml1 "$p" >&2 || true
    echo "  fix: repair the plist syntax (stevedore names the error)." >&2
    fail=1
  fi
done

# Updater self-update config: SUFeedURL + SUPublicEDKey must be present and non-empty.
UPD_PLIST="$BUILD/trackpad2-updater.app/Contents/Info.plist"
if [ -f "$UPD_PLIST" ]; then
  for key in SUFeedURL SUPublicEDKey; do
    val=$("$STEVEDORE" plist get "$UPD_PLIST" "$key" 2>/dev/null || true)
    if [ -z "$val" ]; then
      echo "check_plists: updater $UPD_PLIST is missing/empty $key." >&2
      echo "  fix: an updater without $key can't $( [ "$key" = SUFeedURL ] && echo 'check for' || echo 'verify' ) updates -- set it before shipping." >&2
      fail=1
    fi
  done
fi

# Fail closed.
[ "$linted" -gt 0 ] || { echo "check_plists: no shipped plists found under $BUILD (fail-closed)" >&2; exit 2; }

[ "$fail" = 0 ] && echo "check_plists: $linted shipped plist(s) valid$( [ -f "$UPD_PLIST" ] && echo ' + updater self-update config present')" || exit 1
