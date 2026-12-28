#!/usr/bin/env bash
# Repository checks that do not need a container build.
#
# Run from WSL/Linux (or CI) before pushing:
#   bash scripts/check.sh
#
# This catches YAML/Lua/Python/shell syntax errors and CRLF in the files that
# are executed inside the image (shell scripts, patch files, skel helpers).
set -uo pipefail

cd "$(dirname "$0")/.." || exit 1

fail=0
warn() { echo "WARN  $*" >&2; }
err() { echo "FAIL  $*" >&2; fail=1; }

echo "==> CRLF check (scripts and patches must be LF)"
crlf_targets=(
    files/scripts
    files/system/usr/libexec/hyprtomic
    files/system/etc/skel/.local/bin
    files/system/etc/skel/.config/sunshine
    files/system/usr/share/hyprtomic/sunshine/patches
    packages/hyprland
)
for target in "${crlf_targets[@]}"; do
    [ -e "$target" ] || continue
    if grep -rIl $'\r' "$target" >/dev/null 2>&1; then
        err "CRLF found under $target"
        grep -rIl $'\r' "$target" >&2 || true
    fi
done

echo "==> YAML"
if command -v python3 >/dev/null 2>&1 && python3 -c 'import yaml' >/dev/null 2>&1; then
    python3 - <<'PY'
import sys
from configparser import ConfigParser
from pathlib import Path

import yaml

documents = {}
for path in ("recipes/recipe.yml", "packages/hyprland/lock.yml"):
    with open(path, encoding="utf-8") as handle:
        documents[path] = yaml.safe_load(handle)
    print(f"ok    {path}")

modules = documents["recipes/recipe.yml"]["modules"]
packages = {
    package
    for module in modules if module["type"] == "dnf"
    for package in module.get("install", {}).get("packages", [])
}
required = {"oo7-daemon", "oo7-portal", "oo7-cli", "pam_oo7", "libsecret"}
assert required <= packages, f"Missing keyring packages: {required - packages}"
assert not packages & {"gnome-keyring", "gnome-keyring-pam", "kwallet", "pam-kwallet"}
assert any(
    "oo7-daemon.service" in module.get("user", {}).get("enabled", [])
    for module in modules if module["type"] == "systemd"
), "oo7-daemon.service must be enabled"

root = Path("files/system")
pam = (root / "etc/pam.d/sddm").read_text(encoding="utf-8")
entries = [line.split() for line in pam.splitlines() if "pam_oo7.so" in line]
assert entries == [
    ["-auth", "optional", "pam_oo7.so"],
    ["-password", "optional", "pam_oo7.so"],
    ["-session", "optional", "pam_oo7.so", "auto_start"],
], "SDDM must use oo7 for auth/password/session"
assert "password    substack      password-auth" in pam
assert "pam_gnome_keyring.so" not in pam and "pam_kwallet" not in pam
assert "gnome-keyring-daemon" not in (
    root / "etc/skel/.config/hypr/hyprland.lua"
).read_text(encoding="utf-8")

# Both SDDM and the DMS lock screen must skip pam_fprintd for a typed password
# and run a single bounded attempt only for an empty submit. The DMS admin
# policy pins its lock screen to this service and disables its separate
# background fingerprint loop.
gate = "/usr/libexec/hyprtomic/pam-fingerprint-gate"
for name in ("sddm", "dankshell"):
    text = (root / "etc/pam.d" / name).read_text(encoding="utf-8")
    live = [line.strip() for line in text.splitlines() if line.strip() and not line.strip().startswith("#")]
    exec_lines = [line for line in live if "pam_exec.so" in line and gate in line]
    assert len(exec_lines) == 1, f"{name}: expected one pam_fingerprint gate line"
    assert "expose_authtok" in exec_lines[0] and "success=1" in exec_lines[0], name
    fprint_lines = [line for line in live if "pam_fprintd.so" in line]
    assert len(fprint_lines) == 1, f"{name}: expected one bounded pam_fprintd line"
    assert "timeout=10" in fprint_lines[0] and "max-tries=1" in fprint_lines[0], name
    assert any(line.split()[0] == "auth" and "password-auth" in line for line in live), name

import json
policy = json.loads((root / "etc/dms/cli-policy.json").read_text(encoding="utf-8"))
assert policy["disable_custom_lock_pam"] is True
assert policy["lock_settings"]["enableFprint"] is False

portal_paths = [
    root / "etc/skel/.config/xdg-desktop-portal/hyprland-portals.conf",
    root / "etc/xdg/xdg-desktop-portal/hyprland-portals.conf",
    root / "etc/xdg/xdg-desktop-portal/portals.conf",
]
for path in portal_paths:
    config = ConfigParser()
    config.read(path, encoding="utf-8")
    assert config["preferred"]["org.freedesktop.impl.portal.Secret"] == "oo7-portal", path
    if path.name == "hyprland-portals.conf":
        assert config["preferred"]["default"] == "hyprland;gtk", path
        assert config["preferred"]["org.freedesktop.impl.portal.FileChooser"] == "gtk", path
assert portal_paths[0].read_bytes() == portal_paths[1].read_bytes()

activation = ConfigParser()
activation.read(root / "usr/share/dbus-1/services/org.freedesktop.secrets.service")
assert dict(activation["D-BUS Service"]) == {
    "name": "org.freedesktop.secrets",
    "exec": "/usr/libexec/oo7-daemon",
    "systemdservice": "oo7-daemon.service",
}, "Secret Service activation must use oo7"
print("ok    oo7 packages, PAM, activation and portals")

# Bitwarden system-auth unlock (distrobox build) checks
# host polkitd for action com.bitwarden.Bitwarden.unlock; the container /
# sandbox cannot install it itself on this immutable image.
bitwarden_policy = (
    root / "usr/share/polkit-1/actions/com.bitwarden.Bitwarden.policy"
).read_text(encoding="utf-8")
assert 'id="com.bitwarden.Bitwarden.unlock"' in bitwarden_policy
assert "<allow_active>auth_self</allow_active>" in bitwarden_policy
print("ok    bitwarden polkit unlock action")
PY
    [ $? -eq 0 ] || fail=1
else
    warn "python3 + PyYAML not available; skipping YAML"
fi

echo "==> shellcheck"
if command -v shellcheck >/dev/null 2>&1; then
    shellcheck -S warning -s bash files/scripts/*.sh || fail=1
    shellcheck -S warning -s bash scripts/*.sh || fail=1
    shellcheck -S warning -s bash \
        packages/hyprland/build.sh packages/hyprland/update-lock.sh || fail=1
    shellcheck -S warning -s bash \
        files/system/usr/libexec/hyprtomic/user-config \
        files/system/usr/libexec/hyprtomic/machine-config \
        files/system/usr/libexec/hyprtomic/seed-dms-wallpaper \
        files/system/usr/libexec/hyprtomic/flatpak-fonts \
        files/system/usr/libexec/hyprtomic/distrobox-apps \
        files/system/usr/libexec/hyprtomic/distrobox-app-hooks \
        files/system/usr/libexec/hyprtomic/distrobox-host-dbus || fail=1
    shellcheck -S warning -s bash \
        files/system/usr/libexec/hyprtomic/setup-*.sh || fail=1
    shellcheck -S warning -s sh \
        files/system/usr/libexec/hyprtomic/pam-fingerprint-gate || fail=1
else
    warn "shellcheck not installed; skipping"
fi

echo "==> Python syntax"
if command -v python3 >/dev/null 2>&1; then
    python3 - <<'PY'
import pathlib
import sys

paths = [
    pathlib.Path("files/system/etc/skel/.config/sunshine/hypr-stream-display.py"),
    pathlib.Path("files/system/etc/skel/.local/bin/sunshine-session"),
]
failed = False
for path in paths:
    try:
        compile(path.read_text(encoding="utf-8"), str(path), "exec")
        print(f"ok    {path}")
    except SyntaxError as error:
        print(f"FAIL  {path}: {error}", file=sys.stderr)
        failed = True
sys.exit(1 if failed else 0)
PY
    [ $? -eq 0 ] || fail=1
else
    warn "python3 not available; skipping Python syntax"
fi

echo "==> Lua syntax"
luac_bin=""
for candidate in luac luac5.4 luac5.3; do
    if command -v "$candidate" >/dev/null 2>&1; then
        luac_bin="$candidate"
        break
    fi
done
if [ -n "$luac_bin" ]; then
    while IFS= read -r file; do
        "$luac_bin" -p "$file" || fail=1
        echo "ok    $file"
    done < <(find files/system/etc/skel/.config/hypr -name '*.lua' -type f)
else
    warn "luac not installed; skipping Lua"
fi

echo "==> justfile"
if command -v just >/dev/null 2>&1; then
    # Parse the file with `--list`; `--fmt --check` output differs between just
    # versions, so formatting stays a local/CI-editor concern.
    just --unstable \
        --justfile files/system/usr/share/ublue-os/just/60-custom.just \
        --list >/dev/null || fail=1
    echo "ok    60-custom.just"
else
    warn "just not installed; skipping justfile"
fi

if [ "$fail" -ne 0 ]; then
    echo
    echo "checks failed" >&2
    exit 1
fi

echo
echo "all checks passed"
