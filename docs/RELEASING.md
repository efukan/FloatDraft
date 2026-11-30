# FloatDraft リリース手順

App Store Connect に入力する内容は [APP_STORE.md](APP_STORE.md) にある。

## アップデートの手順

ふだんは次の 4 段で済む。Apple と通信するのは 3 と 4 だけ。

1. **バージョンを上げる**（オフライン）
   ```bash
   scripts/bump-version.sh 1.2.0      # 表示バージョンを 1.2.0 に、ビルド番号を +1。xcodegen も実行する
   ```
   `docs/APP_STORE.md` のリリースノートが 1.2.0 用の雛形（TODO）に置き換わる（前の版の文面は git に残る）。同じ版でビルドだけ作り直すとき（バイナリの却下など）は `scripts/bump-version.sh --build`
2. **文面を書いてコミットする**: [APP_STORE.md](APP_STORE.md) の TODO をリリースノートに書き換える。機能が変わったら説明文と審査メモも直す。保存するもの、権限、連携の機能が変わったら、先に efukan-pages の `privacy.html` を直してから [PRIVACY_POLICY.md](PRIVACY_POLICY.md) を合わせる。`swift scripts/asc.swift check` で字数、TODO の残り、他社名を確かめられる。見た目が変わったらスクリーンショットも撮り直す（下の「スクリーンショット」）。最後にすべてコミットする
3. **リリースする**
   ```bash
   scripts/release.sh
   ```
   次を順に行い、どこかで失敗したらそこで止まる。
   - 事前チェック: 作業ツリーがきれいか、ビルド番号が前回のアーカイブより大きいか、APP_STORE.md にこの版の文面がそろっているか（`asc.swift check`）、App Store Connect にこのビルド番号がまだないか（API キーがあるとき）
   - `scripts/verify.sh`（全項目）
   - `scripts/archive.sh --upload`: Xcode の Archives フォルダに Archive し、App Store Connect へ直接アップロードする（Transporter は不要）
   - git タグ `v<版>-build<ビルド>` を付ける（ローカルだけ。公開は `git push origin <タグ>`）
   - API キーがあれば `asc.swift prepare`: ビルドの処理完了を待ち（通常 5〜30 分）、App Store のバージョンを作り、日英の説明文・キーワード・プロモーションテキスト・リリースノート・審査メモを APP_STORE.md から入れて、ビルドを選ぶ。API キーがなければ、ここから先の手作業を表示して終わる
4. **確認して審査に出す**: 表示される App Store Connect のページで内容を確かめる。スクリーンショットを差し替えるなら `swift scripts/asc.swift screenshots`。問題なければ
   ```bash
   swift scripts/asc.swift submit     # 確認のあと審査に提出する
   ```
   3 と 4 は `scripts/release.sh --submit` でまとめて行える（提出の前に確認を求める）

途中で止まったとき:
- **Archive はできたがアップロードに失敗した**: `scripts/archive.sh --upload-existing` で再アップロードし、`scripts/release.sh --after-upload` で続きを行う
- **再アップロードが「bundle version must be higher」で拒否された**: 失敗したはずの送信が Apple 側では受け付けられていて、そのビルド番号はもう使えない（1.1.0 のビルド 4 で起きた）。`scripts/bump-version.sh --build` でビルド番号を上げてコミットし、`scripts/release.sh` をやり直す。使わなかったビルドのアーカイブは配布していないので、ゴミ箱に入れてよい
- **ビルドの処理を待ちきれなかった**（90 分で打ち切る。`ASC_WAIT_MINUTES` で変えられる）: あとで `swift scripts/asc.swift prepare` を実行し直す
- **状態を見る**: `swift scripts/asc.swift status`（バージョンの状態と最近のビルド）

### 初回だけの準備

設定は `~/.config/floatdraft/release.env`（リポジトリの外）に置く。雛形は [scripts/release.env.example](../scripts/release.env.example)。環境変数を使えばそちらが優先される。

1. **Xcode に Apple ID でサインインしておく**（Xcode › Settings › Apple Accounts）。Archive の署名とアップロードはこのアカウントで行う
2. **TEAM_ID**: Apple Developer のチーム ID（developer.apple.com › Account › メンバーシップの詳細）
3. **App Store Connect API キー**（任意。あると 3 の後半と 4 が自動になる）
   1. App Store Connect › ユーザとアクセス › 統合 › App Store Connect API › チームキー で「+」を押し、アクセスを **App Manager** にしてキーを作る
   2. `.p8` をダウンロードする（**1 回しかダウンロードできない**）。`~/.appstoreconnect/private_keys/` に置く（`AuthKey_<キー ID>.p8` のまま）。リポジトリには置かない
   3. ページに出る「キー ID」と、表の上の「Issuer ID」を `release.env` の `ASC_KEY_ID` と `ASC_ISSUER_ID` に入れる
   4. `swift scripts/asc.swift status` で、FloatDraft のバージョン一覧が出れば設定できている

### 手作業でする場合

スクリプトを使わない場合や、一部だけ行う場合。

1. `project.yml` の `MARKETING_VERSION`（表示バージョン）と `CURRENT_PROJECT_VERSION`（ビルド番号）を変えて `xcodegen generate`。ビルド番号はアップロードのたびに上げる
2. `scripts/verify.sh` のあと `scripts/archive.sh`（`build/export/FloatDraft.pkg` を書き出す）。Transporter に .pkg をドラッグするか、Xcode › Window › Organizer からアップロードする。Apple のサーバーと通信せずに Archive できるかだけを確かめるなら、アドホック署名の `scripts/archive.sh --local` を使う（`build/local-archive` に作り、提出用のアーカイブと `build/export` には触れない）
3. App Store Connect で新しいバージョンを追加し、[APP_STORE.md](APP_STORE.md) の内容とビルドを設定して、審査に提出する

## アーカイブの保管

- 提出用のアーカイブは `~/Library/Developer/Xcode/Archives/<日付>/FloatDraft <版> (<ビルド>).xcarchive` に置く。Organizer に一覧で出る
- クラッシュレポートを読むのに dSYM が要るので、**配布したビルドのアーカイブは消さない**
- `scripts/archive.sh` は同じ版とビルド番号のアーカイブがあると、上書きせずに止まる
- 配布したビルドには `scripts/release.sh` が git タグ `v<版>-build<ビルド>` を付ける。1.1.0 より前のものにはタグがない
- 公開中の 1.0.0 (2) は、`2026-10-25/FloatDraft 2.xcarchive`（この命名にする前のもの）
- `build/` の中はどれも作り直せるものとして扱い、残したいものを置かない

## スクリーンショット

```bash
scripts/verify.sh --quick              # スクリプトが起動する Debug 版を作る
swift scripts/make-screenshots.swift   # build/screenshots/{ja,en}/1〜6-*.png
```
Debug 版だけにある `-screenshotScene` フック（`ScreenshotDemo.swift`）で場面を作り、パネルと、後ろに置く架空のチャットアプリのウィンドウを `screencapture -l` で撮る。それを、描いた背景とメニューバーの上に実寸（1440×900 の Retina 画面と同じ縮尺）で並べ、見出しを付ける。後ろのウィンドウは実在のアプリや製品を写さない。パネルは拡大しない（小さくて後ろの邪魔にならないことも売りなので、実際の大きさで見せる）。ポインタは描かない。

背景は、アプリの暖色と反対の青のグラデーションをスクリプトで描く。見出しの後ろに模様を置かないので、文字は白の太字だけで読める。後ろのウィンドウはダーク表示にして暗く沈め、明るい Paper のパネルが際立つようにしている（テーマの場面だけ、暗いパネルに合わせて後ろをライトにする）。チャットの信号機ボタンは、どのアプリが前面かで撮影結果が変わるので、色付きのものを描く。下書き・履歴・設定・クリップボードは使い捨てのものを使うので、実際のデータには触れない。デモはパネルを開いておくためにアプリを前面に出すので、実行中はキーボードとマウスに触らない。一部だけ試すときは `SCENES=open,compose LANGS=ja OUTPUT=<出力先>` を付ける（出力先の言語フォルダは作り直される）。

| # | 場面 | 見出し（ja） |
|---|---|---|
| 1 | `open` 開いたばかりのパネルと ⌃⇧Space のキー | ショートカットひとつで、すぐ下書き |
| 2 | `compose` 日本語を変換中（下線あり） | Return は改行。送信されません |
| 3 | `copied` パネルが閉じ、コピー完了の表示だけ | ⌘Return でコピー、⌘V で貼るだけ |
| 4 | `tidy` 引用とコードブロック | 送る前に、整える |
| 5 | `history` 履歴サイドバー（ピン留め） | 送った下書きは、履歴から呼び戻せる |
| 6 | `themes` クイック設定（ダーク、インディゴ） | 好みの見た目で |

書き出す PNG はアルファチャンネルなしの sRGB（App Store Connect はアルファ入りの画像を受け付けない）。メニューバーの日付（木曜）、メモの定例（翌日の金曜）、チャットの発言と下書きの中身は、6 枚を通して話がつながるようにしてある。

Dock は描かない（FloatDraft は Dock にアイコンを出さないアプリで、ほかのアプリのアイコンも載せられないため）。
説明文と同じく、他社の名称やロゴは入れない。

## 既知の注意点

- **初回の署名**: 最初の Archive で、自動署名が「Apple Distribution」証明書（クラウド管理）と App ID `jp.efukan.FloatDraft` を作った（1.0.0 / ビルド 1 で実施済み）
- **アイコン**は Icon Composer 形式の `FloatDraft/Resources/AppIcon.icon` で、`scripts/make-app-icon.swift` が書き出す（アイコン全体を他のアプリのウィンドウに見立て、その上に鉛筆で書き込み中の下書きパネルが浮かぶ図柄。配色は Paper テーマとそのコーラルで、ダーク表示だけ深いコーラルにしている）。Liquid Glass の各表示（通常・ダーク・色付き・クリア）と、macOS 14〜15 用の平面のアイコンは Xcode がここから作る。変えるときはスクリプトを直して `swift scripts/make-app-icon.swift` で実行し、`AppIcon.icon` を直接編集しない。見た目の確認は Icon Composer で開くか、`ictool`（Icon Composer.app/Contents/Executables）で書き出す
- **ログイン時起動**は /Applications に置いたビルドで動作確認する（DerivedData のビルドでは登録が不安定なことがある）
- **4.2 対策の強化**: サービスメニュー「FloatDraft で編集」と App Intents（ショートカット.app）を実装済み。サービスは初回、システム設定 › キーボード › キーボードショートカット › サービス で有効になっているか確認する（/Applications に置いたビルドで確認）
- **ITMS-90284（リソース束の署名）**: 1.0.0 のビルド 1 は、KeyboardShortcuts のリソース束（`KeyboardShortcuts_KeyboardShortcuts.bundle`）が Apple Development の署名のまま残り、App Store Connect で却下された（書き出しはアプリ本体だけを Apple Distribution で署名し直し、束はそのままにする）。`project.yml` のビルド後スクリプトで束の署名を外し、アプリ本体の署名が束のファイルを含めて守る形にした。verify.sh が、署名付きの束が残っていないかを確かめる。Swift Package を足したら、その束も外す対象に入れる
- **署名**: `project.yml` はローカル用のアドホック署名（`CODE_SIGN_IDENTITY = "-"`）のまま。App Store 用は `scripts/archive.sh` がコマンドラインで自動署名とチーム ID を上書きする。Release では `CODE_SIGN_INJECT_BASE_ENTITLEMENTS = NO`（get-task-allow を含めない）
