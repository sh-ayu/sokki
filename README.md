# sokki

[English](README.en.md)

思いついたことを、一瞬で書くためのメモアプリ。Windows と Android で同期します。

開く、打つ、Enter。タグも期限も聞きません。短い言葉ほど大きく並び、終わったものは線で消えます。

<p>
  <img src="docs/windows.png" width="52%" alt="Windows の入力欄と一覧">
  <img src="docs/android.png" width="32%" alt="Android の一覧">
</p>

[Blood](https://github.com/anomalyco/blood) で書いています。メモの保存と同期の規則、両 OS の一覧画面、Windows アプリ、サーバーの入力検証が同じ Blood のコードです。

> [!WARNING]
> 個人で作って使っているアプリです。Blood 自体も 1.0 前で、言語の仕様が変わります。消えて困るものは、ほかの場所にも残してください。

## 使い方

| | 書く | 見る |
|---|---|---|
| Windows | `Alt+N` → 打つ → `Enter` | `Alt+Shift+N` |
| Android | クイック設定タイル、ウィジェット、アイコン長押しの「書く」、他アプリの共有 | アプリを開く |

- 書いたものは、まず端末に保存されます。圏外でも書けて、つながったときに送られます。
- `Esc` を押すか画面の外を押すと、書きかけを残して閉じます。
- 一覧では、押すと完了、もう一度押すと元に戻ります。完了したものは削除でき、直後なら取り消せます。
- Windows で書いたものはすぐ送られます。ほかの端末で書いたものは1分ごとに受け取り、一覧を開いたときはその場で受け取ります。

## 入れる

サーバーは自分の Cloudflare アカウントに立てます。個人で使う量なら、無料枠に収まる見込みです。

### 必要なもの

- Windows 10 / 11（x64）と PowerShell 7
- [Blood 0.0.23](https://github.com/anomalyco/blood/blob/HEAD/docs/windows-bootstrap.md)、LLVM（Clang 16 以上）、Visual Studio Build Tools（C++）と Windows SDK
- Node.js 22 以上
- Cloudflare アカウント（同期する場合）
- Android 版を作る場合は、JDK 21、Android SDK（Platform 36 と Build Tools）、NDK 28。スマホは Android 9 以上、arm64、Vulkan 1.1 対応

### 1. サーバーと Windows

```powershell
pwsh -File setup.ps1
```

ブラウザが開いたら、2分以内に Cloudflare のログインを許可してください。サーバーの公開、Windows への導入、自動起動の登録まで進み、最後にスマホ接続用の QR が出ます。何度実行しても構いません。

| 付けられる指定 | 動き |
|---|---|
| `-LocalOnly` | サーバーを使わず、Windows だけで使う |
| `-NoAutostart` | 自動起動に登録しない |
| `-PairOnly` | QR だけをもう一度出す |
| `-Import <file.json> -Author <名前>` | Discord の投稿を「過去ログ」に取り込む（下を参照） |

### 2. Android

```powershell
$env:JAVA_HOME = '<JDK 21 の場所>'
pwsh -File android/build.ps1
adb install -r dist/sokki.apk
```

スマホのカメラで QR を読み、開いたページの「sokki で開く」→「同期する」を押します。**QR には合言葉が入っています。人に見せないでください。**

クイック設定の編集画面で「メモを書く」タイルを足しておくと、どの画面からでも書けます。

APK の署名鍵は、最初のビルドで `~/.android/sokki.keystore` に作られます。失うと上書き更新ができません。人に配る場合は、`SOKKI_KEYSTORE` と `SOKKI_KEYSTORE_PASS` で自分の鍵を指定してください。

### Discord から移す

次の形の JSON を読みます。`-Author` と一致する投稿だけを取り込み、本文のない投稿と、ログイン情報らしき投稿は飛ばします。繰り返しても増えません。

```json
{ "messages": [{ "id": "123", "author": "名前", "timestamp": "2026-04-09T07:35:15.514Z", "content": "本文" }] }
```

## テーマとフォント

一覧の右上の「設定」で選びます。選ぶとすぐに変わり、端末ごとに保存されます。

<img src="docs/settings.png" width="46%" alt="テーマ5色とフォント4種の設定画面">

- **テーマ**: 深緑、墨、紺、小豆、白
- **背景**（Windows 11 22H2 以降）: 単色、Mica、Acrylic（すりガラス）。「カスタム」で カラーコード（#RRGGBB）を入力するか RGB を調整し、「適用」を押すと、好きな色と組み合わせられます
- **フォント**: ゴシック（Gen Interface JP）、丸ゴシック（Zen Maru Gothic）、明朝（Zen Old Mincho）、システム

## ホットキーを変える

`%LOCALAPPDATA%\sokki\config.json` の `capture`（書く）と `list`（見る）を直し、sokki を起動し直します。`key` は[仮想キーコード](https://learn.microsoft.com/windows/win32/inputdev/virtual-key-codes)の10進数です（`N` は 78）。

ほかのアプリと重なって登録できないときは、起動時に一覧が開いて知らせます。

## しくみ

```text
Windows ─┐                 ┌─ Android
 Blood   ├─ HTTPS ─ Worker ─┤  Blood（一覧）
 + C     │      + D1        │  + Java（入力、共有、同期）
```

| フォルダ | 中身 |
|---|---|
| `core` | メモの状態、追記ログ、同期の規則 |
| `view` | 一覧と入力欄の画面。一覧は両 OS で共有 |
| `desktop` | Windows の常駐アプリ |
| `android` | Android アプリ。Gradle は使わない |
| `wire`、`worker` | 入力検証の Wasm と Cloudflare Worker |

- メモは、端末の `log.jsonl` に1行ずつ書き足されます。壊れた行があっても、ほかの行は読めます。
- 同じメモを両方で直したときは、新しい方が残ります。端末の時計が大きくずれていると、古い方が残ることがあります。
- メモは Cloudflare の D1 に保存されます。通信は HTTPS ですが、端末間の暗号化（エンドツーエンド暗号化）はしていません。
- 合言葉は、Windows の資格情報マネージャー、Android のアプリ専用領域、Worker の secret に置きます。

設計の理由は [DECISIONS.md](DECISIONS.md)、見た目の決まりは [DESIGN.md](DESIGN.md) にあります。

## 開発

```powershell
blood check; blood test                    # 型と単体テスト
cd worker; npm ci; npm run build; npm test # ローカルの Worker と D1
pwsh -File desktop/test/smoke.ps1          # 実際の画面。先に sokki を終了する。数秒間フォーカスを奪う
```

最後のテストは `dist/sokki.exe` を使います。

## やめるとき

1. タスクマネージャーで sokki を終了し、スタートメニューとスタートアップの `sokki` を消す
2. `%LOCALAPPDATA%\Programs\sokki` と、メモ本体の `%LOCALAPPDATA%\sokki` を消す
3. 資格情報マネージャーの `sokki` を消す
4. サーバーも消すなら、`worker` で `npx wrangler d1 delete sokki --config wrangler.local.jsonc` と `npx wrangler delete --config wrangler.local.jsonc`

## ライセンス

[MIT License](LICENSE) です。同梱のフォントは SIL Open Font License 1.1 です（[Gen Interface JP](assets/fonts/OFL.txt)、[Zen Maru Gothic](assets/fonts/OFL-ZenMaruGothic.txt)、[Zen Old Mincho](assets/fonts/OFL-ZenOldMincho.txt)）。
