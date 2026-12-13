#!/usr/bin/env bash
set -euo pipefail

version=v2.2.0
rpm=SweetIME-Linux-x86_64.rpm
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"

curl -fsSL --retry 3 -o "$rpm" \
    "https://github.com/frost-1256/sweet-ime/releases/download/$version/$rpm"
echo "e2b6da2eaf29c1d7f2d0f9e704d6abe80b32535e8991d9e99d208ac627548761  $rpm" | sha256sum -c -
dnf install -y --setopt=install_weak_deps=False --nogpgcheck "$work/$rpm"
