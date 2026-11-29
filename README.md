# fedora-hyprtomic &nbsp; [![bluebuild build badge](https://github.com/j7b3y/fedora-hyprtomic/actions/workflows/build.yml/badge.svg)](https://github.com/j7b3y/fedora-hyprtomic/actions/workflows/build.yml)

HyprlandとDMSで構成されるホストOSとdistroboxを使ったモジュール的なアプリケーション管理、skelを使ったデフォルト環境の再現性を意識したFedoraAtomic Image.

- **Host** — Fedora Atomic ベース。HyprlandとDMSを主軸に[SweetIme](https://github.com/frost-1256/sweet-ime)やFlatpakなどが組み込まれています。
- **SKEL** — `/etc/skel`にデフォルトのコンフィグが内蔵されており`ujust sync-skel-config`で$HOMEに反映できます。
- **USR** — `~/.config/hyprtomic-user`でユーザーコンフィグを管理することができ`ujust user-config-apply`で$HOMEの対応した場所にリンクを生成します。
- **MACHINE** — 環境固有の rpm-ostree ステータス (layered packages, kargs, COPRs) を記録し環境の再現を手助けします。

これらはすべてベースシステムに組み込まれています。

## Repository layout

| Path | Purpose |
|---|---|
| `recipes/recipe.yml` | Host image (packages, COPRs, firstboot services, default flatpaks) |
| `packages/hyprland/**` | Pinned Hyprland stack sources, specs and `build.sh` (see below) |
| `files/system/**` | Files copied to `/` (skel, systemd units, PAM, SDDM theme overlay, ujust) |
| `files/scripts/**` | Build-time scripts (Sweet IME, Sunshine source build, SDDM theme, finalize) |
| `files/dnf/**` | COPR repo files; `hyprland-rpms/` is populated by CI (gitignored) |
| `scripts/check.sh` | Linux/WSL checks that do not need a container build |
| `docs/design/**` | Layer/design decisions (tracked) |
| `AGENTS.md` | Architecture notes, conventions and change rules |

## Installation

> [!WARNING]
> [This is an experimental feature](https://www.fedoraproject.org/wiki/Changes/OstreeNativeContainerStable), try at your own discretion.

To rebase an existing atomic Fedora installation to the latest build:

- First rebase to the unsigned image, to get the proper signing keys and policies installed:
  ```
  rpm-ostree rebase ostree-unverified-registry:ghcr.io/4osme/fedora-hyprtomic:latest
  ```
- Reboot to complete the rebase:
  ```
  systemctl reboot
  ```
- Then rebase to the signed image:
  ```
  rpm-ostree rebase ostree-image-signed:docker://ghcr.io/4osme/fedora-hyprtomic:latest
  ```
- Reboot again to complete the installation.

## First boot

```bash
ujust sync-skel-config                # `/etc/skel`から新規ファイルのみを$HOMEに呼び出します
ujust overwrite=1 sync-skel-config    # `/etc/skel`で管理しているファイルを呼び出し$HOMEを上書きします。
```
一部ファイルや後述する`~/.config/hyprtomic-user`にskelは干渉しません。

## User Configure

skelではデフォルト設定の再現やupstream追従以外を行えないためユーザー環境の再現を目的としたコマンド集を用意しています。
リポジトリとして管理することを想定しておりブランチを使い分けることで環境によって差分を作ったりなどを想定しています。

```bash
ujust user-config-init                # `~/.config/hyprtomic-user` を生成します
ujust user-config-register ~/.config/hypr/user.lua  # repositoryに指定ファイルを追加しコピーします。
ujust user-config-apply               # `~/.config/hyprtomic-user`で管理しているファイルに対応したリンクを$HOMEに展開します。
ujust user-config-status              # check for drift
ujust prune=1 user-config-apply       # *非推奨 リポジトリで管理しているファイルを破棄して$HOME
ujust user-config-update              # git pull --ff-only, then apply
```

## Machine state

rpm-ostreeレイヤのステータスを以下のパスに記録します。
(`~/.config/hyprtomic-machine/machine.json`):

```bash
ujust machine-init                    # create an empty manifest (git init)
ujust machine-export                  # seed it from this machine
ujust machine-apply                   # COPRs, packages, kargs, Flatpaks, user units
ujust dry_run=1 machine-apply         # preview
```

## Checks

```bash
bash scripts/check.sh                 # CRLF, YAML, shellcheck, Python, Lua, just
```

The same script runs in the `lint` GitHub Actions workflow.

## Verification

These images are signed with [Sigstore](https://www.sigstore.dev/)'s
[cosign](https://github.com/sigstore/cosign). Download `cosign.pub` from this repo
and run:

```bash
cosign verify --key cosign.pub ghcr.io/j7b3y/fedora-hyprtomic
```
