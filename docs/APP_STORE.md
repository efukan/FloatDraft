# FloatDraft — App Store Connect 入力内容

App Store Connect に入力する内容をまとめる。提出の手順は [RELEASING.md](RELEASING.md) にある。§3〜§5 の文面は `scripts/release.sh`（`swift scripts/asc.swift prepare`）がそのまま App Store Connect に入れるので、見出しと ``` の区切りの形を変えない。リリースノートは「<版>:」の行のあとに日本語と英語の ``` を 1 つずつ置く（`scripts/bump-version.sh` が雛形を入れる）。

---

## 1. 基本情報

| 項目 | 値 |
|---|---|
| バンドル ID | `jp.efukan.FloatDraft` |
| SKU | `floatdraft-mac` |
| プラットフォーム | macOS |
| プライマリ言語 | 日本語 |
| 名前 | FloatDraft |
| サブタイトル（ja、30字以内） | 誤送信を防ぐ、どこでも下書きパネル |
| サブタイトル（en） | Draft safely, paste when ready |
| カテゴリ（プライマリ） | 仕事効率化（Productivity） |
| カテゴリ（セカンダリ） | ユーティリティ（Utilities） |
| 年齢制限 | 4+（該当するコンテンツなし） |
| 価格 | 無料（広告なし、アプリ内課金なし） |
| 配信地域 | ヨーロッパ全体と中国本土を除くすべての国と地域（香港・マカオ・台湾は含める）。App Store Connect の 配信 › 価格および配信状況 › 配信状況 で選ぶ。あとから変えても審査は要らない |
| EU のトレーダー申告（DSA） | 1.0 では申告せず、ヨーロッパに配信しない。申告が要るのは EU 27 か国だけだが、まとめてヨーロッパ全体を外した。EU に出すときは、App Store Connect の「ビジネス」で本人が判断して申告してから国を足す。トレーダーと申告すると、住所・電話番号・メールが EU のストアに表示される |
| 中国本土 | 配信しない。中国本土のストアはアプリの ICP 備案番号を求めるため |
| 輸出コンプライアンス | 暗号化を使用しない（Info.plist に `ITSAppUsesNonExemptEncryption = NO` を設定済み） |

---

## 2. URL

どれも efukan.jp（別リポジトリの efukan-pages、Cloudflare Pages で配信）に置く。**URL の先を変えるときは、efukan-pages を push して本番に出てから入力・申請する**（審査の時点で開けないと却下される）。

| 欄 | 入れるもの | 備考 |
|---|---|---|
| サポート URL | `https://efukan.jp/apps/floatdraft/#contact` | Apple はサポート URL の先に連絡先があることを求める。紹介ページの末尾の「ご意見・不具合の報告」（X・GitHub） |
| マーケティング URL | `https://efukan.jp/apps/floatdraft/` | 任意 |
| プライバシーポリシー URL | `https://efukan.jp/privacy` | 全製品で共通のポリシー。FloatDraft は「第2部 各則7」（`#s-floatdraft`）。正本は efukan-pages の `privacy.html` で、[PRIVACY_POLICY.md](PRIVACY_POLICY.md) はその下書き |

---

## 3. 説明文

> **Guideline 2.3 / 5.2.1 への注意**: Slack、Teams、LINE、ChatGPT、Claude などの**他社の名称は、説明文・キーワード・スクリーンショットに入れない**。「チャットアプリ」「AI ツール」などの一般名称を使う。

### 日本語
```
改行したくて押した Return や、日本語の変換を確定する Return で、書きかけのメッセージを送ってしまったことはありませんか？

FloatDraft は、ショートカット一つでマウスポインタのそばに開く、小さな下書きパネルです。ここでは Return は常に改行。何度改行しても、変換を確定・取り消ししても、何かが送信されることはありません。書き終えたら ⌘Return でコピー。元のアプリに戻るので、⌘V で貼り付けるだけです。

■ 誤送信を防ぐ設計
・Return は常に改行。送信操作がないので、何度改行しても送られません
・改行のための組み合わせキー（Shift＋Return など）を覚える必要はありません
・日本語の変換中は、Return・Esc・⌘Return を入力メソッドだけが受け取ります
・⌘Return で「コピーして消去」し、元のアプリに自動で戻ります

■ どこでもすぐに
・⌃⇧Space（変更可能）で、どのアプリからでも開けます
・マウスポインタの近く、または自分で決めた定位置に開きます
・フルスクリーンのアプリの上にも表示できます

■ 送る前に整える
・行の引用（> を付ける／外す）
・コードブロックで囲む
・行末のスペースと余分な空行を整理
・どの整形も ⌘Z で元に戻せます
・文字数・空白を除いた文字数・行数をリアルタイムに表示

■ 見えない文字に気づける
・貼り付けた文に紛れ込んだ、ゼロ幅スペースなどの見えない文字を数えて警告します
・AI ツールへのプロンプトに指示を隠す手口や、表示順を偽装する制御文字にも気づけます
・ワンクリックで取り除けて、⌘Z で元に戻せます

■ 履歴と定型文
・コピーした下書きを最新 30 件まで保存。検索・ピン留め・復元ができます
・ピン留めした文は ⌘1〜⌘9 でカーソル位置に挿入できます
・⌘N で入力中の下書きを履歴に保存して新しく書き始められます
・⌥⌘Return なら、消さずにコピー。同じ文を何か所にも送るときに便利です
・直前のテキストをワンクリックで再コピー

■ 好みの見た目に
・5 種類のテーマ（ペーパー、オーシャン、インディゴ、グラファイト、ガラス）
・背景の不透明度を 50〜100% で調整しても、文字はくっきり表示されます
・ライト／ダーク表示、文字サイズ、等幅フォントを選べます

■ Mac との連携
・サービスメニュー「FloatDraft で編集」: 他のアプリで選択したテキストを下書きに取り込めます
・ショートカット App: 「下書きパネルを開く」「テキストを下書きに追加」「直前にコピーしたテキストを取得」

■ プライバシー
・データはすべてこのMacの中だけに保存されます。通信は一切しません
・アクセシビリティ権限や入力監視の権限は不要です

メニューバーに常駐し、Dock を占有しません。ログイン時の自動起動も選べます。
```

### English
```
Ever sent a half-written message because Return — pressed for a new line, or to confirm your input method — also hit "Send"?

FloatDraft is a small draft panel that opens next to your pointer with one shortcut. In it, Return always adds a new line: add as many as you like, confirm or cancel an input-method conversion, and nothing is ever sent. When you're done, press ⌘Return to copy the draft — FloatDraft takes you back to your app so you can paste with ⌘V.

SAFE BY DESIGN
• Return is always a line break — there is no send, however many lines you add
• No need to remember which modifier makes a new line (Shift-Return and the like)
• While an input method is composing text, Return, Esc and ⌘Return go to the input method only
• ⌘Return copies and clears the draft and returns you to the previous app

ALWAYS AT HAND
• ⌃⇧Space (customizable) opens it from any app
• Opens next to the pointer, or at a spot you choose
• Works over full-screen apps

TIDY BEFORE YOU SEND
• Quote lines (add or remove "> ")
• Wrap in a code block
• Remove trailing spaces and extra blank lines
• Every edit can be undone with ⌘Z
• Live character, non-space and line counts

SPOT INVISIBLE CHARACTERS
• Warns about hidden characters in pasted text, such as zero-width spaces, and shows how many there are
• Helps you notice instructions hidden in AI prompts and control characters that reorder what you read
• Remove them with one click, and undo with ⌘Z

HISTORY AND SNIPPETS
• Keeps your last 30 copied drafts, with search, pinning and one-click restore
• Insert pinned text at the cursor with ⌘1–⌘9
• Press ⌘N to save the current draft to History and start fresh
• ⌥⌘Return copies without clearing, for sending the same text to several places
• Re-copy the last text with one click

MAKE IT YOURS
• Five themes: Paper, Ocean, Indigo, Graphite and Glass
• Set the background opacity from 50 to 100% while the text stays fully opaque
• Choose light or dark mode, text size and a monospaced font

WORKS WITH YOUR MAC
• Services menu: "Edit in FloatDraft" brings text selected in another app into your draft
• Shortcuts: Open Draft Panel, Add Text to Draft, Get Last Copied Text

PRIVATE
• Everything stays on your Mac. No network access at all
• No Accessibility or Input Monitoring permission required

Lives in the menu bar, not the Dock. Optional launch at login.
```

### キーワード（100 文字以内、カンマ区切り）
名前とサブタイトルの語は検索の対象になるので、ここで繰り返さない。
- ja: `日本語入力,IME,変換,メモ,チャット,改行,クリップボード,テキスト,エディタ,プロンプト,定型文,メニューバー`
- en: `scratchpad,newline,IME,Japanese,input,chat,clipboard,text,editor,notes,prompt,snippet,menubar`

### プロモーションテキスト（任意、170字以内）
- ja: `改行のつもりでも、変換の確定でも、送信してしまう事故をもう起こさない。書いてから、送る。`
- en: `No more half-written messages sent by a Return meant for a new line or for confirming Japanese input. Write first, then send.`

### リリースノート（このバージョンの新機能）
1.1.0:
```
・新しい下書き（⌘N / ヘッダーのボタン）を追加しました。コピーせずに今の下書きを履歴へ保存して新しく書き始められます
・アプリのアイコンを新しくしました
・ピン留めを外した古い項目が、そのまま履歴から消えてしまうことがある問題を修正しました
・履歴ファイルを読み込めなかったときに、次のコピーで以前の履歴が上書きされないようにしました
・他のアプリから貼り付けた文で、改行の種類によって「空白を整理」が効かなかったり、引用やコードブロックの形が崩れたりする問題を修正しました
・メニューバーから再コピーしたときの完了表示が、画面の外や隅に出ることがある問題を修正しました
・日本語変換中のショートカット保護、見えない文字の検出精度、下書き保存やフォーカス復帰の安定性を改善しました
```
```
• Added New Draft (⌘N or header button) to save the current draft to History and start fresh without touching the clipboard
• New app icon
• Fixed an issue where an old item could disappear from history when you unpinned it
• If the history file can't be read, the next copy no longer overwrites your earlier history
• Fixed Tidy Whitespace, quotes and code blocks with some line break types in text pasted from other apps
• Fixed the confirmation after Re-copy from the menu bar sometimes appearing off screen or in a corner
• Improved input-method protection during composition, invisible character detection, draft persistence and focus handling
```

---

## 4. App のプライバシー（App Store Connect の「App のプライバシー」）

- **データの収集: 「データを収集しない」**
  - 下書き・履歴・設定はすべて端末内（サンドボックス内の UserDefaults と Application Support）に保存し、外部に送信しない
  - ネットワークの権限（entitlement）自体を持たない
- プライバシーマニフェスト（`PrivacyInfo.xcprivacy`）: トラッキングなし、収集データなし、UserDefaults の利用理由 `CA92.1`、システム起動時間（`systemUptime`）の利用理由 `35F9.1`

---

## 5. 審査メモ（App Review Information › Notes）

> 審査担当者がメニューバーアプリの UI を見つけられずにリジェクトされる（Guideline 2.1）ことを防ぐため、手順を具体的に書く。

```
FloatDraft is a menu bar app (no Dock icon). On first launch a "Welcome to FloatDraft" window explains how it works.

How to test:
1. Open any app with a text field (e.g. TextEdit or Notes) and place the cursor in it.
2. Press Control-Shift-Space (or click the pencil icon in the menu bar). A small draft panel opens next to the mouse pointer.
3. Type a few lines. Return inserts a line break; it never sends or copies anything. (In many chat apps Return sends the message, so a Return meant for a new line sends a half-written message. Preventing that is the app's core purpose.)
   With a Japanese input method: confirming a conversion with Return, or cancelling it with Esc, does not close the panel or copy text either.
4. Press Command-Return. The text is copied to the clipboard, the panel closes and focus returns to the previous app. Press Command-V to paste.
5. Other features: header buttons for quote / code block / tidy whitespace (all undoable with Command-Z), History (clock icon or Command-Y) with search and pinning, the slider icon for background opacity and pinning the panel.
6. Services menu: select text in TextEdit, then choose TextEdit › Services › Edit in FloatDraft. The panel opens with the text added to the draft (undo with Command-Z). The service only receives the text the user sends; FloatDraft never reads the general clipboard.
7. Shortcuts app: search for "FloatDraft" to find Open Draft Panel, Add Text to Draft and Get Last Copied Text (returns the last text sent with Command-Return, from FloatDraft's own history).
8. Right-click the menu bar icon for Settings (shortcut recorder, launch at login), the welcome guide and Quit.

FloatDraft does not use the network, Accessibility or Input Monitoring permissions. The global shortcut uses the standard Carbon hot key API. All data stays on the device.
```

---

## 6. スクリーンショット

2880×1800（16:10）、日英 6 枚ずつ。作り方と各場面は [RELEASING.md](RELEASING.md#スクリーンショット) にある。説明文と同じく、他社の名称やロゴは入れない。
