#!/usr/bin/env bash
set -euo pipefail

version=v1.0.0
archive=SweetIME-Linux-x86_64.tar.gz
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"

curl -fsSL --retry 3 -o "$archive" \
    "https://github.com/frost-1256/sweet-ime/releases/download/$version/$archive"
echo "2ebda437fdbc3e73065007c59ca7db60ace6e118bca83262014aec9fbf90e356  $archive" | sha256sum -c -
tar -xzf "$archive"
bash sweet-ime-linux-x86_64/install.sh --prefix /usr --addon-dir /usr/lib64/fcitx5
