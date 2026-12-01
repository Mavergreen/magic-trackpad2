#!/bin/sh
# platform: host-agnostic
# Broken updater configuration must fail on Linux as on Mavericks.
set -eu
repo="$(cd "$(dirname "$0")/.." && pwd)"
S=${1:-${SHIPYARD_SCRIPTS:?pass shipyard scripts directory}}
x="$(mktemp -d "${TMPDIR:-/tmp}/mt2-plists-test.XXXXXX")"
trap 'rm -rf "$x"' EXIT
if sh "$repo/cmake/check_plists.sh" "$x" "$S" > "$x/log" 2>&1; then
  echo 'FAIL: empty build accepted'; exit 1
fi
mkdir -p "$x/trackpad2-updater.app/Contents"
p="$x/trackpad2-updater.app/Contents/Info.plist"
printf 'not a plist\n' > "$p"
if sh "$repo/cmake/check_plists.sh" "$x" "$S" > "$x/log" 2>&1; then
  echo 'FAIL: malformed plist accepted'; exit 1
fi
cat > "$p" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>SUFeedURL</key><string>https://example.invalid/feed.xml</string>
<key>SUPublicEDKey</key><string>test-public-key</string>
</dict></plist>
PLIST
sh "$repo/cmake/check_plists.sh" "$x" "$S"
for key in SUFeedURL SUPublicEDKey; do
  sed "s#<key>$key</key><string>[^<]*</string>#<key>$key</key><string></string>#" "$p" > "$x/broken"
  cp "$p" "$x/good"
  cp "$x/broken" "$p"
  if sh "$repo/cmake/check_plists.sh" "$x" "$S" > "$x/log" 2>&1; then
    echo "FAIL: empty $key accepted"; exit 1
  fi
  cp "$x/good" "$p"
done
echo 'PASS: plist validation fails closed and requires updater feed and key'
