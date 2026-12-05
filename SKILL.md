---
name: android-new-app-setup-skill
description: 新しいAndroidアプリ（Kotlin / Flutter）を作り始めるときの初期設定。iOSの署名は扱わない。専用の署名鍵の作成と1Passwordへの保存、Notionへの登録、GitHub非公開リポジトリへのpush、初回ビルド、全項目の最終チェックまでを行う。「新しいアプリを作る」「アプリを新規作成」「新規プロジェクトを立ち上げて」「このアプリの初期設定をして」などの依頼では、署名やNotionに触れていなくても必ず使う。既存アプリの機能追加や不具合修正には使わない。
---

# 新しいアプリの初期設定

## 基本の指示（常に守る）

> このアプリ専用の署名鍵を作る。鍵は1Passwordに保存して復元を確認し、ビルドで指紋を照合する。Notionの「アプリ署名鍵の台帳」にも記録する。Templateや他のアプリの鍵は使わない。秘密値は表示せず、NotionにもGitにも書かない。

このスキルは Google Play App Signing を使う前提で書く（新規アプリの既定）。その場合この鍵はアップロード鍵（upload key）になり、アプリ署名鍵はGoogleが保持する。アップロード鍵は紛失・漏えい時にPlay Consoleのサポート経由で再発行できる。自分の鍵で直接配布する場合に限り、鍵を変えると更新インストールができなくなるため、最初のアップロードより前に確定させる。

## 最初に決めること

依頼と状況から決まらないものだけを、まとめて一度聞く。

- アプリ名、リポジトリ名（英小文字とハイフン）、applicationId（自分のドメインを逆順にした `<逆順ドメイン>.<name>` の形。`com.example.*` は使わない）
- 構成：ネイティブAndroid（Kotlin）か、Flutter（自分のFlutterテンプレートのREADMEの生成手順）
- 一言の目的

置き場所は自分のプロジェクト置き場の下の `<repo名>` フォルダ（例：`~/Projects/Apps/<repo名>`）。同名のフォルダやGitHubリポジトリがあれば上書きせず確認する。このスキルはAndroidの署名を扱う。iOSの署名は対象外なので、iOSも作る場合はその旨を報告する。

## 前提

- 必要なコマンド：`op`（1Password CLI、サインイン済み）、`jq`、`gh`（認証済み）、`openssl`、`shasum`、JDK（`keytool`）、Android SDK（`ANDROID_HOME`、既定は `~/Library/Android/sdk`）。最初に `command -v op jq gh openssl shasum keytool` で確認し、足りなければ止めて報告する。
- 以下の `<このスキル>` は `~/.claude/skills/android-new-app-setup-skill` に読み替える。

## 手順

後の手順が前の手順の結果に依存する場合は、その手順が失敗したら先へ進まない。依存しない手順（Notion登録など）は失敗しても残りを進め、未完了として報告する。途中まで作ったものと残りを報告する。

### 1. ひな形と .gitignore
プロジェクトを作り `git init -b main` する。最初のcommitより前に `.gitignore` に次を入れる：`.local/`、`*.keystore`、`*.jks`、`key.properties`、`local.properties`、`build/`。
Templateから作った場合は、引き継いだ `key.properties`・鍵ファイル・`auth/*.local.json` が新しいプロジェクトに残っていないことを確認する。他のアプリの鍵を指す設定は外す。

### 2. 専用の署名鍵
```bash
bash <このスキル>/scripts/create_signing_key.sh <プロジェクトの絶対パス> <repo名> <applicationId>
```
鍵の生成、1Password（`Developer` 保管庫「<repo名> / Android署名 / 現役」）への保存、復元確認、`.local/` への配置を行い、証明書SHA-256を出力する。証明書の名義は既定で `CN=<repo名>`。別の名義が必要なら環境変数 `CERT_DNAME` で指定する（個人情報はスキルに書かない）。1Passwordの承認が出たら本人に任せる。
続けて [references/gradle-signing.md](references/gradle-signing.md) の署名設定と指紋の照合をbuild.gradle.ktsに入れ、READMEに署名の節（指紋と1Passwordの項目名）を書く。

### 3. Notionへの登録
同じ名前の行がないか確認してから行う。NotionのIDやURLはこのスキルに書かず、自分の環境で用意した値を使う（未設定なら、この項目は未完了として報告する）。
- プロジェクト一覧：自分のプロジェクト管理DB（データソース）に1行追加。状態は「準備中」、次の一手を書く。
- 署名鍵の台帳：自分の鍵の台帳ページの「鍵の所在を確認できたアプリ」の表に1行追加（アプリ、applicationId、専用鍵、指紋の先頭と末尾、1Passwordの項目名）。
秘密値は書かない。Notionに接続できなければ、Notion登録は未完了として報告に残し、他の手順は続ける（ビルドや最終チェックはNotionに依存しない）。

### 4. GitHubへ非公開でpush
同名のリポジトリがないことを `gh repo view <repo名>` が失敗することで確認する（あれば止めて報告する）。
`git add` は対象をファイル名で指定する（`git add -A` は使わない）。`git diff --cached --name-only` で中身を確認し、鍵や秘密情報が含まれていないことを確かめてからcommitする。`git config user.name` と `user.email` が未設定ならcommitせず報告する。
```bash
gh repo create <repo名> --private --source . --remote origin --push
```
リポジトリは認証中のGitHubアカウントに作られる。所属先が意図と違えば止めて確認する。このスキルの依頼は非公開リポジトリの作成とpushまでを含む。公開への変更はしない。

### 5. 初回ビルド
他のビルドが動いていないか、メモリと空き容量を確認してから `assembleDebug` と `assembleRelease`（Flutterは `flutter build apk` の debug と release）を実行する。他のプロセスは止めない。修正が出たらcommitしてpushする。実機へのインストールや配布は含まない。

### 6. 最終チェック
```bash
bash <このスキル>/scripts/check_new_app.sh <プロジェクトの絶対パス> <repo名>
```
スクリプトが見られないNotionの2件（プロジェクトの行、台帳の行と指紋）は、取得し直して確認する。
NGがあれば直して再実行する。直せないものは「未完了」と報告する。
成功後、Notionのプロジェクトの状態は、プロジェクト一覧の既存の選択肢から「ビルド済み」に最も近いものを選んで更新する。該当する選択肢がなければ、選択肢を報告して新しい値は作らない。次の一手は「最終チェックOK。次は最初の機能の実装」の形で書く。

## 別のマシンで作業する場合

`.local/` はGitに入らないため、clone直後はGradleの同期もビルドも「signing key not found」で止まる（意図した動作）。次の順で復元する。秘密値は表示・記録しない。

1. 1Passwordの項目「<repo名> / Android署名 / 現役」から鍵を戻す。
   ```bash
   op read "op://Developer/<項目ID>/keystore" --out-file .local/<repo名>.keystore
   ```
2. 同じ項目から `.local/signing.properties` を作る。
   ```bash
   umask 077
   printf 'storePassword=%s\nkeyAlias=%s\nkeyPassword=%s\n' "$(op read "op://Developer/<項目ID>/credential")" "$(op read "op://Developer/<項目ID>/keyAlias")" "$(op read "op://Developer/<項目ID>/credential")" > .local/signing.properties
   ```
3. `check_new_app.sh` を実行し、指紋の照合が通ることを確認する。

## 報告の形

チェック項目ごとの結果（OK / NG / 未確認）、指紋、1Passwordの項目名、Play App Signingを使う予定か（既定は使う）、GitHubとNotionのリンク、残った作業。
