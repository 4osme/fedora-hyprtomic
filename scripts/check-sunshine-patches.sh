#!/usr/bin/env bash
#
# Verify that the JIS patches still apply to a Sunshine tag.
#
#   scripts/check-sunshine-patches.sh v2026.914.233613
#
# Prints the resolved commit on success. Exits non-zero when the tag moves
# libvirtualhid out of third-party/libvirtualhid or when any patch no longer
# applies; install-sunshine.sh needs a matching update in those cases.

set -euo pipefail

tag=${1:?usage: check-sunshine-patches.sh <tag>}
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
patches="$root/files/system/usr/share/hyprtomic/sunshine/patches"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

src="$work/sunshine"

echo "==> cloning Sunshine $tag" >&2
git clone --quiet --depth 1 --branch "$tag" \
    https://github.com/LizardByte/Sunshine.git "$src"

for patch in "$patches"/0001-*.patch "$patches"/0002-*.patch; do
    echo "==> checking $(basename "$patch")" >&2
    git -C "$src" apply --check "$patch"
done

if ! grep -q 'path = third-party/libvirtualhid' "$src/.gitmodules" 2>/dev/null; then
    echo "libvirtualhid is not a third-party/libvirtualhid submodule in $tag;" >&2
    echo "install-sunshine.sh and 0003-*.patch need to be updated for the new layout." >&2
    exit 1
fi

echo "==> checking 0003-libvirtualhid-jis-keyboard-mapping.patch" >&2
git -C "$src" submodule update --init --depth 1 third-party/libvirtualhid ||
    git -C "$src" submodule update --init third-party/libvirtualhid
git -C "$src/third-party/libvirtualhid" apply --check "$patches"/0003-*.patch

git -C "$src" rev-parse HEAD
