# 0005. ログインは OAuth アプリの Device Flow にし、トークンは Keychain に保存する

- ステータス: 採用
- 日付: 2026-12-10
- 関連: [設計書](../design.md) §4.4、ADR 0004、ADR 0011（期限付きのトークンとリフレッシュ）

## 背景

スターを付け外しするには、ユーザーの access token が要る。必要なスコープは `public_repo`（GitHub のドキュメント「Scopes for OAuth apps」で確認）。

このリポジトリは公開する。OAuth アプリの client secret をアプリに入れると、誰でも取り出せてしまう。GitHub のドキュメントにも、client secret を端末で動くコードに入れないよう書かれている。

## 決定

- ログインには、OAuth アプリの Device Flow を使う
  1. `POST https://github.com/login/device/code`（`client_id`、`scope=public_repo`）でコードを取る
  2. `user_code` を画面に出し、`verification_uri` をブラウザで開いてもらう
  3. `POST https://github.com/login/oauth/access_token` を `interval` 秒おきにポーリングする。`slow_down` が返ったら、返ってきた新しい `interval` に延ばす。`expired_token` ならやり直しを促す。`access_denied` ならキャンセルとして扱う。通信の失敗（オフライン・タイムアウトなど）では終えず、コードの期限まで同じ間隔で続ける（終えると、ブラウザで入れたコードを入れ直すことになるため）
- client ID はビルド設定（xcconfig）に置く。client ID は公開してよい値
- access token は Keychain に保存する。Keychain の読み書きはプロトコル（`TokenStore`）の後ろに置き、テストでは差し替える
- API が 401 を返したら、トークンを消してログアウトの状態にし、ログインを促す
- ポーリングの手順は `SignInUseCase`（`Domain`）に置く（ADR 0003）

## 理由

- **secret が要らない**：Device Flow のトークン取得に必要なのは `client_id`・`device_code`・`grant_type` だけで、ドキュメントにも「The `client_secret` is not needed for the device flow」とある。自前のサーバーを用意せずに、公開リポジトリのアプリでログインできる
- **Keychain に置く**：トークンは秘密の値なので、暗号化される Keychain に置く。UserDefaults やファイルには置かない
- **手順をテストできる**：ポーリングの間隔、`slow_down` での延長、期限切れの扱いは、時計と API をプロトコルで差し替えれば、待たずにテストできる

## 採用しなかった案

| 案 | 採用しなかった理由 |
| --- | --- |
| Web のログイン画面（`ASWebAuthenticationSession`）+ OAuth の認可コード | トークンを取るときに client secret が要る。アプリに入れるか、間に自前のサーバーを置く必要がある |
| 個人用のアクセストークン（PAT）を貼ってもらう | ユーザーが GitHub の設定画面でトークンを作る必要があり、不親切。スコープの付けすぎも起きやすい |
| GitHub App の user access token | 使えるが、OAuth アプリより設定項目が多い。スターを付けるだけなら OAuth アプリで足りる |
| トークンを UserDefaults に保存する | 暗号化されない。設定値の置き場所で、秘密の値には向かない |

## 準備（作者が行う）

- GitHub の設定画面で OAuth アプリを登録し、Device Flow を有効にする（有効にしないと Device Flow は使えない）
