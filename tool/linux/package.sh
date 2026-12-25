#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
version=$(awk '/^version:/{split($2,v,"+");print v[1]}' pubspec.yaml)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && $(uname -m) == x86_64 ]]
bundle="$PWD/build/linux/x64/release/bundle"
out="$PWD/build/dist/$version"
mkdir -p "$out"
tmp=$(mktemp -d "$PWD/build/pack.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
root="$tmp/root"
app="$root/opt/polar"
mkdir -p "$app" "$root/usr/bin"
cp -a "$bundle"/{polar,data,lib} "$app/"
test -x "$app/polar"
test -s "$app/lib/libapp.so"
test -s "$app/lib/libflutter_qjs_plugin.so"
test -s "$app/data/flutter_assets/assets/snippets.js"
ln -s ../../opt/polar/polar "$root/usr/bin/polar"
install -Dm644 tool/linux/dev.polar.polar.desktop "$root/usr/share/applications/dev.polar.polar.desktop"
# Wayland shells resolve the desktop entry by app ID, independently of GTK.
# A distinct name avoids reusing the old opaque icon from the desktop cache.
icons="$root/usr/share/icons/hicolor"
install -Dm644 assets/bear.png "$root/usr/share/pixmaps/dev.polar.polar-bear-v2.png"
install -Dm644 assets/polar.svg "$icons/scalable/apps/dev.polar.polar-bear-v2.svg"
install -Dm644 assets/bear.png "$icons/256x256/apps/dev.polar.polar-bear-v2.png"
ln -s dev.polar.polar-bear-v2.svg "$icons/scalable/apps/dev.polar.polar.svg"
ln -s dev.polar.polar-bear-v2.png "$icons/256x256/apps/dev.polar.polar.png"

(cd "$app"; zip -q -r "$tmp/bundle.zip" polar data lib)
cp tool/linux/portable.go "$tmp/"
(cd "$tmp"; CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o "$out/Polar-$version-linux-x86_64" portable.go)

rpmbuild -bb --define "_dbpath $tmp/rpmdb" --define "_topdir $tmp/rpm" --define "polar_version $version" \
 --define "source_root $root" tool/linux/polar.spec
cp "$tmp/rpm/RPMS/x86_64/polar-$version-1.x86_64.rpm" "$out/"
mkdir "$root/DEBIAN"
cat > "$root/DEBIAN/control" <<CONTROL
Package: polar
Version: $version-1
Architecture: amd64
Section: devel
Priority: optional
Maintainer: Polar <60ke@users.noreply.github.com>
Homepage: https://github.com/60ke/polar
Depends: libc6 (>= 2.38), libgtk-3-0 | libgtk-3-0t64, libstdc++6, ca-certificates
Installed-Size: $(du -sk "$root" | cut -f1)
Description: Polar HTTP and WebSocket client
 Desktop API client with request collections, local code generation and AI tools.
CONTROL
dpkg-deb --root-owner-group --build "$root" "$out/polar_${version}-1_amd64.deb"
(cd "$out"; sha256sum "Polar-$version-linux-x86_64" "polar_${version}-1_amd64.deb" "polar-$version-1.x86_64.rpm" > SHA256SUMS)
