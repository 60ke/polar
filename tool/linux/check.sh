#!/usr/bin/env bash
# Run in an isolated display with xvfb-run -a.
set -euo pipefail
cd "$(dirname "$0")/../.."
version=$(awk '/^version:/{split($2,v,"+");print v[1]}' pubspec.yaml)
cd "build/dist/$version"
sha256sum -c SHA256SUMS
tmp=$(mktemp -d)
trap 'if [[ -n ${pid:-} ]]; then kill "$pid" || true; fi; rm -rf "$tmp"' EXIT
export GDK_BACKEND=x11 TMPDIR="$tmp" XDG_DATA_HOME="$tmp/profile" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
unset WAYLAND_DISPLAY
if [[ -z ${POLAR_TEST_ROOT:-} ]]; then unset DBUS_SESSION_BUS_ADDRESS; fi
mkdir -p "$tmp"/{deb,rpm}
dpkg-deb -x polar_*.deb "$tmp/deb"
rpmkeys --dbpath "$tmp/db" --checksig polar-*.rpm
if rpm --dbpath "$tmp/db" -qpR polar-*.rpm | grep -E '^lib(flutter_linux_gtk|file_selector_linux_plugin)\.so'; then
  echo 'Unexpected external dependency on a bundled library' >&2; exit 1
fi
# cpio may close a pipe at TRAILER!!! before rpm2cpio writes padding (SIGPIPE).
rpm2cpio polar-*.rpm > "$tmp/package.cpio"
(cd "$tmp/rpm"; cpio -id --quiet < "$tmp/package.cpio")
for root in "$tmp/deb" "$tmp/rpm"; do
 desktop-file-validate "$root/usr/share/applications/dev.polar.polar.desktop"
 test -x "$root/usr/bin/polar"
 desktop="$root/usr/share/applications/dev.polar.polar.desktop"
 name=$(sed -n 's/^Icon=//p' "$desktop")
 test "$name" = dev.polar.polar-bear-v2
 for icon in "$name" dev.polar.polar; do
   cmp "$root/usr/share/icons/hicolor/scalable/apps/$icon.svg" ../../../assets/polar.svg
   cmp "$root/usr/share/icons/hicolor/256x256/apps/$icon.png" "$root/opt/polar/data/flutter_assets/assets/bear.png"
 done
done
diff -qr "$tmp/deb/opt" "$tmp/rpm/opt"
for exe in "$PWD"/Polar-*-linux-x86_64 "$tmp/deb/usr/bin/polar" "$tmp/rpm/usr/bin/polar"; do
 echo "Launching $exe"
 "$exe" > "$tmp/log" 2>&1 &
 pid=$!
 if ! timeout 20 xdotool search --sync --onlyvisible --name '^Polar$' >/dev/null; then
   cat "$tmp/log"; exit 1
 fi
 sleep 1
 kill -TERM "$pid"
 wait "$pid" || test "$?" = 143
 unset pid
 if compgen -G "$tmp/Polar-*" >/dev/null || compgen -G "$tmp/polar-*" >/dev/null; then
   echo "Portable runtime left behind" >&2; exit 1
 fi
done
