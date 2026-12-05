# Secret Service

秘密情報の保存先は oo7 に統一する。GNOME Keyring / KWallet とそれぞれの PAM モジュールはイメージの明示的な導入対象から外す。

## 起動とログイン

- `oo7-daemon.service` を user unit として有効化し、Hyprland 以外でもユーザーのログイン時に起動する。コンポジターから daemon を直接起動しない。
- `org.freedesktop.secrets` の D-Bus activation は同じ systemd unit に委譲する。Fedora 45 の oo7 パッケージに activation ファイルがない場合も、libsecret クライアントから利用できる。
- SDDM の PAM は `pam_oo7.so` のみを呼び出す。認証時にパスワードを保持し、session の `auto_start` で daemon または login helper に渡す。SDDM 経由のパスワード変更にも同じモジュールを使う。
- ログインパスワードと keyring のパスワードが一致する場合に自動解除される。指紋ログイン・自動ログインでは復号用パスワードを取得できないため、必要時に手動解除する。空のパスワードや平文の資格情報は設定しない。

## ポータル

`oo7-portal` を導入し、`org.freedesktop.impl.portal.Secret` に割り当てる。

- `/etc/xdg/xdg-desktop-portal/hyprland-portals.conf` は Hyprland 用。画面共有は Hyprland、FileChooser は GTK を継続する。
- `/etc/xdg/xdg-desktop-portal/portals.conf` はデスクトップ固有の設定がない環境のフォールバック。
- skel の Hyprland 用設定にも同じ内容を置く。ユーザーの `~/.config/xdg-desktop-portal/*portals.conf` がシステム設定より優先されるため、既存ユーザーは同期または手動更新が必要。他のデスクトップ専用設定を使う場合も Secret の割り当てを追加する。

## 既存環境への反映

新しいイメージに更新して再起動後、既存の Hyprland / ポータル設定を skel と同期する。`ujust overwrite=1 sync-skel-config` は他の skel 管理ファイルも上書きするため、カスタマイズを退避してから実行する。個別に更新する場合は旧 `gnome-keyring-daemon` の起動行を削除し、ポータル設定に `org.freedesktop.impl.portal.Secret = oo7-portal` を追加する。

PAM 設定は `/etc` の変更を保持する Atomic のマージ対象になる。ホストで SDDM の PAM を変更している場合は、新しいイメージの設定と比較して旧 keyring モジュールを外す。ユーザーが独自に起動・有効化した旧 daemon も無効にする。切り替え後はログアウト・再ログインする。

GNOME Keyring の既存データは oo7 の移行機能に任せ、`~/.local/share/keyrings/` を削除しない。切り替え前にバックアップを取る。oo7 は Secret Service であり、SSH agent や PKCS#11 の代替ではない。

## 実機確認

```bash
systemctl --user status oo7-daemon.service
busctl --user status org.freedesktop.secrets
journalctl --user -b -u oo7-daemon.service -u oo7-portal.service
```

`org.freedesktop.secrets` の所有者が oo7 であることを確認する。パスワードログイン後、既存の秘密情報を使うアプリで移行と自動解除を確認する。Flatpak の Secret ポータル利用アプリと、指紋ログイン後の手動解除も別に確認する。
