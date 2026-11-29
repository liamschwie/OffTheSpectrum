#!/bin/bash
#
# Packages NetworkCompatibility.dylib as jailbreak .debs (rootful + rootless).
# No Theos required: a deb is just an `ar` archive of debian-binary,
# control.tar.gz and data.tar.gz. We build it manually so files are owned by
# root:root (macOS dpkg-deb lacks --root-owner-field).
#
# Rootful  -> /Library/MobileSubstrate/DynamicLibraries/   (unc0ver, checkra1n, ...)
# Rootless -> /var/jb/Library/MobileSubstrate/...          (Dopamine, palera1n rootless)
#
# Sileo/Zebra pick the compatible one automatically when both share the same
# package id; the filenames are suffixed so sideloading via GitHub Releases
# stays unambiguous.
#
set -euo pipefail
cd "$(dirname "$0")"

VERSION="${SPEC_VERSION:-$(sed -n 's/^Version: //p' control)}"
PKG_ID="$(sed -n 's/^Package: //p' control)"
ARCHITECTURE="$(sed -n 's/^Architecture: //p' control)"
DYLIB="NetworkCompatibility.dylib"
PLIST="NetworkCompatibility.plist"
DIST="dist"

command -v bsdtar >/dev/null 2>&1 || { echo "bsdtar not found"; exit 1; }
[ -x "/usr/bin/ar" ] || { echo "ar not found"; exit 1; }
[ -f "$DYLIB" ] || ./build.sh >/dev/null

build_deb() {
  local scheme="$1" prefix="$2" suffix="$3"
  local stage
  stage="$(mktemp -d)/stage"
  mkdir -p "$stage/DEBIAN" \
           "$stage${prefix}/Library/MobileSubstrate/DynamicLibraries"

  awk -v version="$VERSION" '/^Version: / { $0 = "Version: " version } { print }' \
    control > "$stage/DEBIAN/control"
  cp "$DYLIB" "$stage${prefix}/Library/MobileSubstrate/DynamicLibraries/$DYLIB"
  cp "$PLIST"  "$stage${prefix}/Library/MobileSubstrate/DynamicLibraries/${DYLIB%.dylib}.plist"

  # md5sums (paths relative to install root, no ./ prefix)
  ( cd "$stage" && find . -type f ! -path "./DEBIAN/*" | sed 's|^\./||' | \
    while IFS= read -r f; do printf '%s  %s\n' "$(md5 -q "$f")" "$f"; done \
    > DEBIAN/md5sums )

  local tmp
  tmp="$(mktemp -d)"
  ( cd "$stage" && bsdtar -czf "$tmp/data.tar.gz" \
      --uid 0 --gid 0 --uname root --gname root \
      ".${prefix}/Library" )
  ( cd "$stage/DEBIAN" && bsdtar -czf "$tmp/control.tar.gz" \
      --uid 0 --gid 0 --uname root --gname root ./control ./md5sums )
  printf '2.0\n' > "$tmp/debian-binary"

  mkdir -p "$DIST"
  local out="$PWD/$DIST/${PKG_ID}_${VERSION}_${ARCHITECTURE}${suffix}.deb"
  ( cd "$tmp" && rm -f "$out" && /usr/bin/ar -rcS "$out" debian-binary control.tar.gz data.tar.gz )
  echo "built $out ($scheme)"
}

build_deb rootful  ""        ""
build_deb rootless "/var/jb" "-rootless"

echo
echo "== verification =="
if command -v dpkg-deb >/dev/null 2>&1; then
  for deb in "$DIST"/*.deb; do
    echo "--- $deb"
    dpkg-deb -I "$deb" | sed -n '3,12p'
    dpkg-deb -c "$deb"
  done
else
  echo "dpkg-deb not found; skipping content verification"
fi
