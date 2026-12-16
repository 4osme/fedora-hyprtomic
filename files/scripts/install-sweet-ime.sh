#!/usr/bin/env bash
set -euo pipefail

version=v2.3.1
rpm=SweetIME-Linux-x86_64.rpm
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"

curl -fsSL --retry 3 -o "$rpm" \
    "https://github.com/frost-1256/sweet-ime/releases/download/$version/$rpm"
echo "5035651b38048f18f73d47bfa1d3ece7494007d6099054c4164212cfd4054f52  $rpm" | sha256sum -c -
dnf install -y --setopt=install_weak_deps=False --nogpgcheck "$work/$rpm"
