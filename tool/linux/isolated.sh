#!/usr/bin/env bash
# Isolated GUI tests only. No session service directories, wallet or host display.
set -euo pipefail
root=$(mktemp -d /tmp/polar-test.XXXXXXXX)
trap 'rm -rf -- "$root"' EXIT
mkdir -m 700 "$root"/{runtime,home,tmp}
cat >"$root/bus.conf" <<XML
<busconfig>
  <type>session</type>
  <listen>unix:dir=$root/runtime</listen>
  <auth>EXTERNAL</auth>
  <policy context="default">
    <allow user="$(id -un)"/>
    <allow own="*"/>
    <allow send_destination="*"/>
    <allow receive_sender="*"/>
  </policy>
</busconfig>
XML
# Pass only test dependencies. Do not inherit Wayland, X11, session bus, SSH agent or desktop secrets.
exec 0</dev/null
env -i PATH="$PATH" LD_LIBRARY_PATH="${LD_LIBRARY_PATH:-}" LANG=C.UTF-8 \
  POLAR_TEST_ROOT="$root" HOME="$root/home" TMPDIR="$root/tmp" XDG_RUNTIME_DIR="$root/runtime" \
  XDG_CONFIG_HOME="$root/home/config" XDG_DATA_HOME="$root/home/data" \
  XDG_CACHE_HOME="$root/home/cache" XDG_CURRENT_DESKTOP=Generic \
  QT_QPA_PLATFORM=xcb GDK_BACKEND=x11 GSETTINGS_BACKEND=memory NO_AT_BRIDGE=1 \
  DBUS_SYSTEM_BUS_ADDRESS="unix:path=$root/no-system-bus" \
  nice -n 12 xvfb-run -a -s '-screen 0 1550x1000x24 -nolisten tcp' \
  dbus-run-session --config-file="$root/bus.conf" -- "$@"
