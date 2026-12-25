Name: polar
Version: %{polar_version}
Release: 1
Summary: Polar HTTP and WebSocket client
License: LicenseRef-Polar
URL: https://github.com/60ke/polar
Requires: gtk3, libstdc++, ca-certificates
%global debug_package %{nil}
%global __os_install_post %{nil}
%global __provides_exclude_from ^/opt/polar/.*$
%global __requires_exclude ^lib(flutter_linux_gtk|file_selector_linux_plugin)[.]so.*$

%description
Desktop API client with request collections, local code generation and AI tools.

%install
mkdir -p "%{buildroot}"
cp -a "%{source_root}/." "%{buildroot}/"

%files
%defattr(-,root,root,-)
/opt/polar
/usr/bin/polar
/usr/share/applications/dev.polar.polar.desktop
/usr/share/pixmaps/dev.polar.polar.png
