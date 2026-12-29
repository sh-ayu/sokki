# sokki

[日本語](README.md)

A memo app for catching a thought the moment you have it, synced between Windows and Android.

Open, type, Enter. No tags, no due dates. Short notes appear large, and finished ones are struck through. The interface is in Japanese.

<p>
  <img src="docs/windows.png" width="52%" alt="The capture bar and list on Windows">
  <img src="docs/android.png" width="32%" alt="The list on Android">
</p>

Written in [Blood](https://github.com/anomalyco/blood). Storage and sync rules, the list on both systems, the Windows app and the server's input validation are all Blood.

> [!WARNING]
> This is a new, personal app, and Blood is pre-1.0 and still changing. Keep another copy of anything you can't afford to lose.

## Use

| | Write | Read |
|---|---|---|
| Windows | `Alt+N`, type, `Enter` | `Alt+Shift+N` |
| Android | Quick Settings tile, widget, long-press the icon, or share from another app | Open the app |

- Notes are saved on the device first. You can write offline; they are sent when you reconnect.
- `Esc` or a tap outside closes the field and keeps your draft.
- Tap a note to finish it and tap again to undo. Finished notes can be deleted, and a deletion can be undone right away.
- Windows sends notes immediately. It checks for notes from other devices every minute, and whenever you open the list.

## Install

The server runs in your own Cloudflare account. Personal use should fit the free plan.

### Requirements

- Windows 10 or 11 (x64) and PowerShell 7
- [Blood 0.0.23](https://github.com/anomalyco/blood/blob/HEAD/docs/windows-bootstrap.md), LLVM (Clang 16+), Visual Studio Build Tools (C++) and a Windows SDK
- Node.js 22+
- A Cloudflare account, if you want sync
- For Android: JDK 21, the Android SDK (Platform 36 and Build Tools) and NDK 28. The phone needs Android 9+, arm64 and Vulkan 1.1

### 1. Server and Windows

```powershell
pwsh -File setup.ps1
```

When the browser opens, approve the Cloudflare login within two minutes. The script deploys the server, installs the Windows app, adds it to startup, and prints a QR code for your phone. It is safe to run again.

| Option | Effect |
|---|---|
| `-LocalOnly` | Windows only, without a server |
| `-NoAutostart` | Don't start with Windows |
| `-PairOnly` | Print the QR code again |
| `-Import <file.json> -Author <name>` | Import Discord messages into the archive (see below) |

### 2. Android

```powershell
$env:JAVA_HOME = '<path to JDK 21>'
pwsh -File android/build.ps1
adb install -r dist/sokki.apk
```

Scan the QR code with the phone's camera, then tap 「sokki で開く」 and 「同期する」. **The QR code contains your secret token. Don't show it to anyone.**

Add the 「メモを書く」 tile in Quick Settings to write from any screen.

The first build creates a signing key at `~/.android/sokki.keystore`. Without it you can't update an installed app. To distribute the APK, use your own key through `SOKKI_KEYSTORE` and `SOKKI_KEYSTORE_PASS`.

### Import from Discord

The importer reads the JSON below. It takes messages whose author matches `-Author` and skips ones with no text or that look like login details. Running it again adds nothing twice.

```json
{ "messages": [{ "id": "123", "author": "name", "timestamp": "2026-04-09T07:35:15.514Z", "content": "text" }] }
```

## Themes and fonts

Tap 「設定」 at the top right of the list. Changes apply at once and are kept per device.

<img src="docs/settings.png" width="46%" alt="The settings screen with five themes and four fonts">

- **Themes**: green, black, navy, dark red, white
- **Backgrounds** (Windows 11 22H2 or later): solid, Mica or Acrylic. Choose カスタム, enter a hex color (#RRGGBB) or adjust RGB, then press 適用 to use your own color
- **Fonts**: gothic (Gen Interface JP), rounded (Zen Maru Gothic), mincho (Zen Old Mincho), or the system font

## Change the hotkeys

Edit `capture` and `list` in `%LOCALAPPDATA%\sokki\config.json` and restart sokki. `key` is a decimal [virtual-key code](https://learn.microsoft.com/windows/win32/inputdev/virtual-key-codes) (`N` is 78). If another app already uses the combination, sokki opens its list at startup and says so.

## How it works

| Folder | Contents |
|---|---|
| `core` | Note state, append-only log, sync rules |
| `view` | List and capture screens. Both systems share the list |
| `desktop` | The Windows app (Blood, plus C for OS features) |
| `android` | The Android app: the list in Blood; capture, sharing and sync in Java. No Gradle |
| `wire`, `worker` | Validation compiled to Wasm, and the Cloudflare Worker with D1 |

- Each device appends notes to `log.jsonl`, one per line. A damaged line doesn't affect the others.
- If both devices change the same note, the newer change wins. A badly wrong device clock can make the older one win.
- Notes are stored in Cloudflare D1. Traffic uses HTTPS, but there is no end-to-end encryption.
- The token is kept in Windows Credential Manager, the Android app's private storage and a Worker secret.

The reasons behind the design are in [DECISIONS.md](DECISIONS.md) (Japanese).

## Develop

```powershell
blood check; blood test                    # types and unit tests
cd worker; npm ci; npm run build; npm test # local Worker and D1
pwsh -File desktop/test/smoke.ps1          # real windows; quit sokki first. Takes focus for a few seconds
```

The last one runs `dist/sokki.exe`.

## Uninstall

1. Quit sokki in Task Manager and delete the `sokki` shortcuts in the Start menu and Startup folder
2. Delete `%LOCALAPPDATA%\Programs\sokki`, and `%LOCALAPPDATA%\sokki`, which holds your notes
3. Delete `sokki` in Credential Manager
4. To remove the server, run `npx wrangler d1 delete sokki --config wrangler.local.jsonc` and `npx wrangler delete --config wrangler.local.jsonc` in `worker`

## License

[MIT](LICENSE). The bundled fonts are under the SIL Open Font License 1.1 ([Gen Interface JP](assets/fonts/OFL.txt), [Zen Maru Gothic](assets/fonts/OFL-ZenMaruGothic.txt), [Zen Old Mincho](assets/fonts/OFL-ZenOldMincho.txt)).
