#!/usr/bin/env bash
set -euo pipefail

version=v2.4.0
rpm=SweetIME-Linux-x86_64.rpm
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"

curl -fsSL --retry 3 -o "$rpm" \
    "https://github.com/frost-1256/sweet-ime/releases/download/$version/$rpm"
echo "4978456fd605f1b3506c96673a65b5afe1d647be2e234d78674a9381d4a0f0d8  $rpm" | sha256sum -c -
dnf install -y --setopt=install_weak_deps=False --nogpgcheck "$work/$rpm"
