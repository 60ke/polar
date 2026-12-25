#!/usr/bin/env bash
set -euo pipefail
version=$(awk '/^version:/{split($2,v,"+"); print v[1]}' pubspec.yaml)
mkdir -p dist
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
case "$1" in
  macos)
    app=build/macos/Build/Products/Release/polar.app
    test -x "$app/Contents/MacOS/polar"
    ditto "$app" "$stage/Polar.app"
    ln -s /Applications "$stage/Applications"
    dmg="dist/Polar-$version-macOS.dmg"
    hdiutil create -volname Polar -srcfolder "$stage" -format UDZO -ov "$dmg"
    hdiutil verify "$dmg"
    lipo -archs "$app/Contents/MacOS/polar"
    ;;
  ios)
    app=build/ios/iphoneos/Runner.app
    test -x "$app/Runner"
    ditto "$app" "$stage/Payload/Runner.app"
    ipa="$PWD/dist/Polar-$version-iOS-unsigned.ipa"
    (cd "$stage"; zip -qry "$ipa" Payload)
    unzip -tq "$ipa"
    ;;
  *) exit 2 ;;
esac
