#!/usr/bin/env bash
set -euo pipefail

version=v2.1.0
rpm=SweetIME-Linux-x86_64.rpm
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"

curl -fsSL --retry 3 -o "$rpm" \
    "https://github.com/frost-1256/sweet-ime/releases/download/$version/$rpm"
echo "756b5fd2411087f6344e86c31d5c7afc462ea294c415ec981f68e8fc3d11c5d6  $rpm" | sha256sum -c -
dnf install -y --setopt=install_weak_deps=False --nogpgcheck "$work/$rpm"
