#!/usr/bin/env bash
set -euo pipefail

version=v2.3.2
rpm=SweetIME-Linux-x86_64.rpm
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"

curl -fsSL --retry 3 -o "$rpm" \
    "https://github.com/frost-1256/sweet-ime/releases/download/$version/$rpm"
echo "7f0745cc6b250c6375adb24cd202efc405d80f79de2d109f8486067f21a95868  $rpm" | sha256sum -c -
dnf install -y --setopt=install_weak_deps=False --nogpgcheck "$work/$rpm"
