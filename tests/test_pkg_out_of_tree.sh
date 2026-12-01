#!/bin/sh
# platform: host-agnostic
# Regression: the real pkg target must find source history from a separate build directory.
set -eu
repo="$(cd "$(dirname "$0")/.." && pwd)"
S=${1:-${SHIPYARD_SCRIPTS:?pass shipyard scripts directory}}
cmake=${CMAKE_COMMAND:-cmake}
stevedore="$(sh "$S/fetch_stevedore.sh")"
work="$(mktemp -d "${TMPDIR:-/tmp}/mt2-pkg-test.XXXXXX")"
trap 'rm -rf "$work"' EXIT
src="$work/source checkout"; build="$work/build outside checkout"
mkdir -p "$src/cmake" "$build/sbin"
cp "$repo/cmake/voodooinputmavericks_pkg.cmake" "$repo/cmake/check_pkg_payload.sh" "$src/cmake/"
cp -R "$repo/dist" "$src/"
cat > "$src/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.13)
project(pkg_regression NONE)
set(MAVERICKS_VERSION 0.6.0)
foreach(t kext mt2_reenumerate VoodooInputMavericksPane_simbl mt2_linkstated trackpad2-updater)
  add_custom_target(${t})
endforeach()
include(cmake/voodooinputmavericks_pkg.cmake)
CMAKE
for bundle in VoodooInputMavericks.kext VoodooInputMavericksPane.bundle trackpad2-updater.app; do
  mkdir -p "$build/$bundle/Contents/MacOS"
  name=${bundle%.*}
  printf 'fixture binary\n' > "$build/$bundle/Contents/MacOS/$name"
  cat > "$build/$bundle/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>dev.mavergreen.$name</string>
<key>CFBundleVersion</key><string>0.6.0</string>
<key>CFBundleExecutable</key><string>$name</string>
</dict></plist>
PLIST
done
cat > "$build/trackpad2-updater.app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>dev.mavergreen.voodooinputmavericks.updater</string>
<key>CFBundleVersion</key><string>0.6.0</string>
<key>CFBundleExecutable</key><string>trackpad2-updater</string>
<key>SUFeedURL</key><string>https://github.com/Mavergreen/magic-trackpad2/releases/latest/download/trackpad2.xml</string>
</dict></plist>
PLIST
printf 'fixture tool\n' > "$build/sbin/mt2_reenumerate"
printf 'fixture tool\n' > "$build/sbin/mt2_linkstated"
git -C "$src" init -q
git -C "$src" add .
GIT_AUTHOR_DATE='2000-01-01T00:00:00Z' GIT_COMMITTER_DATE='2000-01-01T00:00:00Z'
export GIT_AUTHOR_DATE GIT_COMMITTER_DATE
git -C "$src" -c user.name=Test -c user.email=test@example.invalid commit -qm fixture
unset SOURCE_DATE_EPOCH MAVERICKS_ROOT
"$cmake" -S "$src" -B "$build" "-DMavericksShipyard_SCRIPTS=$S"
"$cmake" --build "$build" --target pkg
pkg="$build/voodooinputmavericks-0.6.0.pkg"
"$stevedore" expand "$pkg" "$work/expanded"
check_mtime() {
gzip -dc "$1/voodooinputmavericks-component.pkg/Payload" > "$work/payload.cpio"
mkdir "$1/files"
(cd "$1/files" && cpio -idm < "$work/payload.cpio") || exit 1
file="$1/files/usr/local/mavergreen/trackpad2/sbin/voodooinputmavericks-run"
case "$(uname -s)" in
  Darwin) actual=$(stat -f %m "$file") ;;
  *) actual=$(stat -c %Y "$file") ;;
esac
[ "$actual" = "$2" ] || { echo "FAIL: packaged mtime $actual, expected $2" >&2; exit 1; }
}
check_mtime "$work/expanded" 946684800
# A source archive without git must still honor an explicit epoch.
rm -rf "$src/.git"
SOURCE_DATE_EPOCH=1234567890 "$cmake" --build "$build" --target pkg
"$stevedore" expand "$pkg" "$work/override"
check_mtime "$work/override" 1234567890
if SOURCE_DATE_EPOCH=invalid "$cmake" --build "$build" --target pkg > "$work/invalid.log" 2>&1; then
  echo 'FAIL: invalid SOURCE_DATE_EPOCH accepted' >&2; exit 1
fi
grep 'not a non-negative integer' "$work/invalid.log"
echo 'PASS: out-of-tree pkg uses source commit time, honors epoch override and rejects invalid epochs'
