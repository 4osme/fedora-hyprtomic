#!/usr/bin/env bash
#
# Refresh the pinned upstream dependencies tracked by the repository.
#
#   scripts/update-deps.sh
#   scripts/update-deps.sh --sunshine-tag v2026.1210.14002
#   scripts/update-deps.sh --dry-run
#
# Sweet IME is pinned by release tag and RPM checksum. Sunshine is pinned by
# release tag and commit; a new Sunshine release is only accepted when the JIS
# patches still apply (see check-sunshine-patches.sh). Changes are written in
# place; the update-deps workflow builds the result before merging it.

set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

sweet_ime_script="$root/files/scripts/install-sweet-ime.sh"
sunshine_script="$root/files/scripts/install-sunshine.sh"

sunshine_tag=""
dry_run=0

while (($# > 0)); do
    case "$1" in
        --sunshine-tag)
            sunshine_tag=${2:?--sunshine-tag requires a tag}
            shift 2
            ;;
        --dry-run)
            dry_run=1
            shift
            ;;
        -h | --help)
            sed -n '2,12p' "$0"
            exit 0
            ;;
        *)
            echo "unknown option: $1" >&2
            exit 1
            ;;
    esac
done

changed=0
summary=()

note() {
    echo "$*"
    summary+=("$*")
}

latest_release_tag() {
    local repo=$1
    local -a auth=()
    if [[ -n ${GITHUB_TOKEN:-} ]]; then
        auth=(-H "Authorization: Bearer $GITHUB_TOKEN")
    fi
    curl -fsSL --retry 3 \
        -H "Accept: application/vnd.github+json" \
        "${auth[@]}" \
        "https://api.github.com/repos/$repo/releases/latest" |
        python3 -c 'import json, sys; print(json.load(sys.stdin)["tag_name"])'
}

replace_sweet_ime_pin() {
    local version=$1 sha256=$2
    python3 - "$sweet_ime_script" "$version" "$sha256" <<'PY'
import re
import sys

path, version, sha256 = sys.argv[1:]
text = open(path, encoding="utf-8").read()
text, versions = re.subn(r"(?m)^version=\S+$", f"version={version}", text)
text, checksums = re.subn(
    r'(?m)^echo "[0-9a-f]{64}  \$rpm"',
    f'echo "{sha256}  $rpm"',
    text,
)
if versions != 1 or checksums != 1:
    raise SystemExit(f"unexpected install-sweet-ime.sh layout: version={versions} checksum={checksums}")
with open(path, "w", encoding="utf-8") as handle:
    handle.write(text)
PY
}

replace_sunshine_pin() {
    local version=$1 commit=$2
    python3 - "$sunshine_script" "$version" "$commit" <<'PY'
import re
import sys

path, version, commit = sys.argv[1:]
text = open(path, encoding="utf-8").read()
text, versions = re.subn(r'(?m)^version="[^"]+"$', f'version="{version}"', text)
text, commits = re.subn(r'(?m)^commit="[0-9a-f]{40}"$', f'commit="{commit}"', text)
if versions != 1 or commits != 1:
    raise SystemExit(f"unexpected install-sunshine.sh layout: version={versions} commit={commits}")
with open(path, "w", encoding="utf-8") as handle:
    handle.write(text)
PY
}

update_sweet_ime() {
    local current latest rpm=SweetIME-Linux-x86_64.rpm
    local sums="$work/sweet-ime-SHA256SUMS"
    local asset="$work/$rpm"
    local sha256

    current=$(sed -n 's/^version=//p' "$sweet_ime_script")
    latest=$(latest_release_tag frost-1256/sweet-ime)
    if [[ -z $current || -z $latest ]]; then
        echo "unable to determine Sweet IME versions" >&2
        exit 1
    fi
    if [[ $current == "$latest" ]]; then
        note "Sweet IME: $current (up to date)"
        return
    fi
    local current_major latest_major
    current_major=${current#v}
    current_major=${current_major%%.*}
    latest_major=${latest#v}
    latest_major=${latest_major%%.*}
    if [[ $current_major != "$latest_major" ]]; then
        note "Sweet IME: $current -> $latest skipped (major update requires manual review)"
        return
    fi

    echo "==> Sweet IME: $current -> $latest"
    curl -fsSL --retry 3 \
        "https://github.com/frost-1256/sweet-ime/releases/download/$latest/SHA256SUMS" \
        -o "$sums"
    sha256=$(awk -v name="$rpm" '$2 == name { print $1 }' "$sums")
    if [[ ! $sha256 =~ ^[0-9a-f]{64}$ ]]; then
        echo "cannot find $rpm in Sweet IME $latest SHA256SUMS" >&2
        exit 1
    fi

    curl -fsSL --retry 3 \
        "https://github.com/frost-1256/sweet-ime/releases/download/$latest/$rpm" \
        -o "$asset"
    (cd "$work" && echo "$sha256  $rpm" | sha256sum -c -)
    rm -f "$asset" "$sums"

    if ((dry_run == 0)); then
        replace_sweet_ime_pin "$latest" "$sha256"
    fi
    note "Sweet IME: $current -> $latest"
    changed=1
}

update_sunshine() {
    local current candidate commit
    local -a checked

    current=$(sed -n 's/^version="\(.*\)"$/\1/p' "$sunshine_script")
    if [[ -n $sunshine_tag ]]; then
        candidate=$sunshine_tag
    else
        candidate=$(latest_release_tag LizardByte/Sunshine)
    fi
    if [[ -z $current || -z $candidate ]]; then
        echo "unable to determine Sunshine versions" >&2
        exit 1
    fi
    if [[ $current == "$candidate" ]]; then
        note "Sunshine: $current (up to date)"
        return
    fi

    echo "==> Sunshine: $current -> $candidate"
    commit=$(git ls-remote https://github.com/LizardByte/Sunshine.git \
        "refs/tags/${candidate}^{}" | awk '{ print $1 }')
    if [[ -z $commit ]]; then
        commit=$(git ls-remote https://github.com/LizardByte/Sunshine.git \
            "refs/tags/$candidate" | awk '{ print $1 }')
    fi
    if [[ ! $commit =~ ^[0-9a-f]{40}$ ]]; then
        echo "cannot resolve Sunshine $candidate to a commit" >&2
        exit 1
    fi

    if ! checked=$(bash "$root/scripts/check-sunshine-patches.sh" "$candidate" 2>&1); then
        note "Sunshine: $candidate skipped (JIS patches no longer apply; install-sunshine.sh needs an update)"
        printf '%s\n' "$checked" >&2
        return
    fi
    checked=${checked##*$'\n'}

    if ((dry_run == 0)); then
        replace_sunshine_pin "$candidate" "$commit"
    fi
    note "Sunshine: $current -> $candidate ($commit)"
    changed=1
}

update_sweet_ime
update_sunshine

if ((changed == 0)); then
    note "dependencies are up to date"
fi

if [[ -n ${GITHUB_STEP_SUMMARY:-} ]]; then
    {
        printf '## Dependency update\n\n'
        printf -- '- %s\n' "${summary[@]}"
    } >> "$GITHUB_STEP_SUMMARY"
fi

if [[ -n ${GITHUB_OUTPUT:-} ]]; then
    {
        echo "changed=$([[ $changed == 1 ]] && echo true || echo false)"
    } >> "$GITHUB_OUTPUT"
fi
