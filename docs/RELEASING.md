# FloatDraft リリース手順

App Store Connect に入力する内容は [APP_STORE.md](APP_STORE.md) にある。

## アップデートの手順

`<TEAM_ID>` は Apple Developer のチーム ID。

1. **バージョンを上げる**: `project.yml` の `MARKETING_VERSION`（表示バージョン）と `CURRENT_PROJECT_VERSION`（ビルド番号）を変えて、`xcodegen generate` を実行する。ビルド番号はアップロードのたびに上げる
2. **文面を直す**: [APP_STORE.md](APP_STORE.md) のリリースノートを書き換える。機能が変わったら説明文と審査メモも直す。保存するもの、権限、連携の機能が変わったら、先に efukan-pages の `privacy.html` を直してから [PRIVACY_POLICY.md](PRIVACY_POLICY.md) を合わせる
3. **Archive と書き出し**
   ```bash
   scripts/verify.sh
   TEAM_ID=<TEAM_ID> scripts/archive.sh
   ```
   アーカイブは Xcode の Archives フォルダに、書き出した `FloatDraft.pkg` は `build/export` にできる。Apple のサーバーと通信せずに Archive できるかだけを確かめるなら、アドホック署名の `scripts/archive.sh --local` を使う（`build/local-archive` に作り、提出用のアーカイブと `build/export` には触れない）
4. **アップロード**: Transporter に .pkg をドラッグする。または Xcode › Window › Organizer から
5. **スクリーンショット**: 見た目が変わったら撮り直す（下の「スクリーンショット」）
6. **App Store Connect で入力**: 新しいバージョンを追加し、[APP_STORE.md](APP_STORE.md) の内容とビルドを設定する
7. 審査に提出

## アーカイブの保管

- 提出用のアーカイブは `~/Library/Developer/Xcode/Archives/<日付>/FloatDraft <版> (<ビルド>).xcarchive` に置く。Organizer に一覧で出る
- クラッシュレポートを読むのに dSYM が要るので、**配布したビルドのアーカイブは消さない**
- `scripts/archive.sh` は同じ版とビルド番号のアーカイブがあると、上書きせずに止まる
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
