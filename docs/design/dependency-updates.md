# 依存関係の更新

イメージに含める外部依存は、再現性と供給元の検証のため、リポジトリ内でバージョンとチェックサムを固定する。固定した依存は `update-deps` ワークフローで自動更新し、更新 PR の必須チェックが成功した場合だけ `main` にマージする。

## 固定している依存

| 依存 | 固定場所 | 更新方法 |
|---|---|---|
| Sweet IME | `files/scripts/install-sweet-ime.sh` のタグと RPM の SHA-256 | `scripts/update-deps.sh` |
| Sunshine | `files/scripts/install-sunshine.sh` のタグとコミット | `scripts/update-deps.sh`（JIS パッチの適用確認を含む） |
| Hyprland スタック | `packages/hyprland/lock.yml` | `packages/hyprland/update-lock.sh` で手動更新 |
| GitHub Actions | `.github/workflows/**` | Dependabot |

Sweet IME は v2 系から配布物に RPM が追加されたため、tar.gz と `install.sh` ではなく `SweetIME-Linux-x86_64.rpm` を SHA-256 で検証して `dnf` で導入する。

## main の保護

`main` は Repository ruleset で保護されている。

- 変更は Pull Request 経由
- required status check は `bluebuild`
- linear history のため squash / rebase のみ
- bypass actor なし

`update-deps` は `deps/auto` ブランチから PR を作成し、`bluebuild` を含むチェックが成功した後に squash merge する。直接 push は行わない。

## 更新用トークン

`update-deps` は `UPDATE_TOKEN` シークレットを使う。`GITHUB_TOKEN` では、このリポジトリの設定で PR を作成できず、作成できた場合も `pull_request` ワークフローが起動しないため、必須チェック `bluebuild` が実行されない。

fine-grained PAT を作成し、リポジトリを `4osme/fedora-hyprtomic` のみに限定して、次の権限を付ける。

- Contents: Read and write
- Pull requests: Read and write
- Actions: Read

`gh pr checks` は Checks API を読むため `Checks: Read` が必要だが、fine-grained PAT では付与できない。そのため `update-deps` は `gh run watch` で PR の `build.yml` と `lint.yml` の実行完了を待つ。required check `bluebuild` の判定は GitHub 側が行うので、マージ時に Checks を読む権限は不要。

`UPDATE_TOKEN` を Actions シークレットに登録する。トークンが失効すると `Check token` ステップで失敗する。

```bash
gh secret set UPDATE_TOKEN
```

auto-merge は無効のままなので、`update-deps` がチェック完了を待って `gh pr merge --squash` を実行する。

## 更新フロー

`.github/workflows/update-deps.yml` が毎日 03:00 UTC に実行される。

1. `scripts/update-deps.sh` が最新の安定版リリースを取得する。
2. Sweet IME はリリースの `SHA256SUMS` から RPM のハッシュを取得し、RPM をダウンロードして照合する。
3. Sunshine は `scripts/check-sunshine-patches.sh` で JIS パッチが適用できるか確認する。適用できない場合はそのリリースを採用せず、既存の固定を維持する。
4. 変更があれば `deps/auto` ブランチにコミットし、`UPDATE_TOKEN` で Pull Request を作成する。
5. PR の `pull_request` ビルドが先行ビルドとして動き、`verify-install.sh` が必須コンポーネントの欠落を検出する。required check `bluebuild` が成功した場合だけ squash merge する。
6. merge は `UPDATE_TOKEN` による操作なので、`main` への push が通常どおり `build.yml` を起動し、署名済みイメージを公開する。

先行ビルドが失敗した場合、`main` は変更されず PR が残る。次回実行時は `deps/auto` を force-push して同じ PR を更新する。

Sweet IME のメジャーバージョン更新は自動採用せず、手動確認に回す。

## Sunshine のパッチ方針

Sunshine は上流に未マージの JIS キーボード対応パッチを当ててビルドする。自動更新の対象は安定版リリースだけとし、プレリリースは対象外とする。

`v2026.1210.14002` では `libvirtualhid` が git submodule から CMake の `CPMDeclarePackage` に移り、`uhid_backend.cpp` の内容も変わったため、`0003-libvirtualhid-jis-keyboard-mapping.patch` はそのままでは適用できない。このようにレイアウトが変わったリリースは自動採用せず、`install-sunshine.sh` とパッチを手動で更新する。

## 手動確認

```bash
scripts/update-deps.sh --dry-run
scripts/update-deps.sh --sunshine-tag v2026.1210.14002 --dry-run
scripts/check-sunshine-patches.sh v2026.914.233613
```
