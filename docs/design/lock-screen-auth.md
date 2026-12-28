# ロック画面の認証

SDDM のログイン画面と DMS のロック画面は、同じ PAM のゲート方式でパスワードと指紋を扱う。

## 仕様

- パスワードを入力して確定した場合は、指紋リーダーの完了を待たずに `password-auth` で検証する。
- パスワード欄を空のまま確定（空 Enter）した場合だけ、指紋リーダーを 1 回・最大 10 秒だけ待つ。
  指紋が失敗またはタイムアウトした場合は、同じ PAM 会話の中でパスワード入力へ戻る。
- 指紋リーダーをロック中ずっと保持する常駐の指紋認証は使わない。CS9711 の過熱防止と、
  ロック画面が応答しなくなる問題の回避のため。
- DMS 側の個別の指紋認証とカスタム PAM 設定は管理ポリシーで無効にし、
  `/etc/pam.d/dankshell` に一本化する。SDDM は `/etc/pam.d/sddm` を使う。

## ファイル

| パス | 役割 |
|---|---|
| `files/system/etc/pam.d/sddm` | SDDM 用 PAM スタック |
| `files/system/etc/pam.d/dankshell` | DMS ロック画面用 PAM スタック |
| `files/system/usr/libexec/hyprtomic/pam-fingerprint-gate` | 入力が空かどうかで指紋認証へ進むかを判定するゲート |
| `files/system/etc/dms/cli-policy.json` | DMS を上記 PAM スタックに固定し、常駐の指紋認証を無効化する |

## 運用

既存ユーザーはイメージ更新と再ログインで新しいポリシーが適用される。
`sddm` と `dankshell` の auth 行の先頭にある `pam_exec` が、空でないパスワードを受け取ったときに
`pam_fprintd` を飛ばす。`pam_fprintd` の行を `pam_exec` より前に置いたり、
`pam_fprintd` を `password-auth` 側へ追加したりしない。
