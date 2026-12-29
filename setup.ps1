# サーバーの公開、Windows への導入、過去ログの取り込み、スマホとの接続までを行う。何度実行してもよい。
#   pwsh -File setup.ps1                        すべて
#   pwsh -File setup.ps1 -Import export.json -Author 名前    過去ログも取り込む
#   pwsh -File setup.ps1 -PairOnly              スマホ接続用の QR だけ出す
#   pwsh -File setup.ps1 -LocalOnly             サーバーなしで Windows にだけ入れる
param([string]$Import, [string]$Author, [switch]$PairOnly, [switch]$LocalOnly, [switch]$NoAutostart,
  [string]$Target = "$env:LOCALAPPDATA\Programs\sokki", [string]$Data = "$env:LOCALAPPDATA\sokki")
$ErrorActionPreference = 'Stop'; $PSNativeCommandUseErrorActionPreference = $true
[Console]::OutputEncoding = [Text.Encoding]::UTF8
if ($Import) {
  if (-not $Author) { throw '-Import には -Author <Discord の投稿者名> も付けてください' }
  $Import = (Resolve-Path $Import).Path
}
Set-Location $PSScriptRoot
$env:PATH = "$env:LOCALAPPDATA\Programs\Blood\bin;$env:PATH"

Add-Type -Namespace Sokki -Name Cred -MemberDefinition @'
[StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] public struct C { public uint Flags, Type; public string TargetName, Comment; public long LastWritten; public uint BlobSize; public IntPtr Blob; public uint Persist, AttributeCount; public IntPtr Attributes; public string TargetAlias, UserName; }
[DllImport("advapi32", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool CredReadW(string t, uint type, uint f, out IntPtr p);
[DllImport("advapi32", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool CredWriteW(ref C c, uint f);
[DllImport("advapi32")] static extern void CredFree(IntPtr p);
public static string Read() { IntPtr p; if (!CredReadW("sokki", 1, 0, out p)) return null; try { var c = Marshal.PtrToStructure<C>(p); return Marshal.PtrToStringUni(c.Blob, (int)c.BlobSize / 2); } finally { CredFree(p); } }
public static void Write(string s) { var b = Marshal.StringToCoTaskMemUni(s); try { var c = new C { Type = 1, TargetName = "sokki", UserName = "token", Blob = b, BlobSize = (uint)s.Length * 2, Persist = 2 }; if (!CredWriteW(ref c, 0)) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error()); } finally { Marshal.ZeroFreeCoTaskMemUnicode(b); } }
'@

function Read-Config { if (Test-Path "$Data\config.json") { Get-Content "$Data\config.json" -Raw | ConvertFrom-Json } }
function Show-Pair {
  $c = Read-Config; $t = [Sokki.Cred]::Read()
  if (-not $c.url -or -not $t) { throw 'まだサーバーが設定されていません。先に setup.ps1 をそのまま実行してください' }
  Write-Host "`nスマホのカメラでこの QR を読み、開いたページの「sokki で開く」を押してください。"
  Write-Host 'この QR は合言葉を含みます。人に見せないでください。'
  # 合言葉は # の後ろに置くため、ページを開いてもサーバーには送られない。
  Push-Location worker; try { "$($c.url)/pair#$t" | node pair-qr.mjs } finally { Pop-Location }
}
if ($PairOnly) { Show-Pair; return }

$url = (Read-Config).url
if (-not $LocalOnly) {
  Write-Host '== サーバー'
  Push-Location worker
  try {
    npm ci --no-fund --no-audit --silent
    npm run build --silent
    $PSNativeCommandUseErrorActionPreference = $false
    npx wrangler whoami *> $null
    if ($LASTEXITCODE -ne 0) { Write-Host 'ブラウザで Cloudflare のログインを許可してください（2分以内）'; npx wrangler login }
    npx wrangler whoami *> $null
    if ($LASTEXITCODE -ne 0) { throw 'Cloudflare にログインできませんでした。もう一度実行してください' }
    $PSNativeCommandUseErrorActionPreference = $true

    $find = { $r = (npx wrangler d1 list --json 2>$null) -join "`n"; ($r.Substring($r.IndexOf('[')) | ConvertFrom-Json) | Where-Object name -eq 'sokki' | Select-Object -First 1 }
    $db = & $find
    if (-not $db) { npx wrangler d1 create sokki --location apac | Out-Null; $db = & $find }
    if (-not $db) { throw 'D1 を作成できませんでした' }
    $conf = (Get-Content wrangler.jsonc -Raw) -replace '("database_id":\s*)"[^"]*"', "`$1`"$($db.uuid)`""
    # 自分のデータベースの ID が入るため、Git に入れない別の設定に書く。
    $local = 'wrangler.local.jsonc'
    [IO.File]::WriteAllText("$PWD\$local", $conf)
    $env:CI = '1'; npx wrangler d1 migrations apply sokki --remote --config $local; Remove-Item Env:CI

    $token = [Sokki.Cred]::Read()
    if (-not $token) { $token = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32)).ToLower() }
    $out = (npx wrangler deploy --config $local 2>&1 | Tee-Object -Variable log | Out-String)
    $log | Write-Host
    $url = [regex]::Match($out, 'https://sokki\.[a-z0-9-]+\.workers\.dev').Value
    if (-not $url) { throw '公開先の URL を読み取れませんでした' }
    $token | npx wrangler secret put SOKKI_TOKEN --config $local | Out-Null
    [Sokki.Cred]::Write($token)

    Write-Host "確認中: $url"
    $ok = $false
    for ($i = 0; $i -lt 30 -and -not $ok; $i++) {
      try { $r = Invoke-RestMethod -Method Post "$url/sync" -Headers @{ authorization = "Bearer $token" } -Body '{"since":0,"epoch":"","items":[]}'; $ok = $null -ne $r.rev } catch { Start-Sleep 2 }
    }
    if (-not $ok) { throw 'サーバーが応答しません。少し待ってもう一度実行してください' }
  } finally { Pop-Location }
}

Write-Host '== Windows'
New-Item -ItemType Directory -Force dist, $Target, "$Target\fonts", $Data | Out-Null
blood build sokkidesk.main --release -o dist/sokki.exe
$old = Get-Process sokki -ErrorAction SilentlyContinue | Where-Object Path -eq "$Target\sokki.exe"
if ($old) { $old | Stop-Process -Force -Confirm:$false; $old | Wait-Process -Timeout 10 -ErrorAction SilentlyContinue }
Copy-Item dist\sokki.exe, assets\sokki.ico $Target -Force
Copy-Item assets\fonts\* "$Target\fonts" -Force
if ((Get-FileHash dist\sokki.exe).Hash -ne (Get-FileHash "$Target\sokki.exe").Hash) { throw 'sokki.exe を置き換えられませんでした' }
$c = Read-Config
if (-not $c) {
  $c = [pscustomobject]@{ url = ''; capture = @{ key = 78; ctrl = $false; alt = $true; shift = $false; win = $false }; list = @{ key = 78; ctrl = $false; alt = $true; shift = $true; win = $false } }
}
$c.url = "$url"
[IO.File]::WriteAllText("$Data\config.json", ($c | ConvertTo-Json -Compress))
if ($Import) { Write-Host '== 過去ログ'; node tools/import-discord.mjs $Import "$Data\log.jsonl" --author $Author }

$shell = New-Object -ComObject WScript.Shell
$links = @("$([Environment]::GetFolderPath('Programs'))\sokki.lnk")
if (-not $NoAutostart) { $links += "$([Environment]::GetFolderPath('Startup'))\sokki.lnk" }
foreach ($l in $links) { $s = $shell.CreateShortcut($l); $s.TargetPath = "$Target\sokki.exe"; $s.IconLocation = "$Target\sokki.ico"; $s.Save() }
Start-Process "$Target\sokki.exe"
Write-Host 'Alt+N で書く、Alt+Shift+N で一覧。'
if (-not $LocalOnly) { Show-Pair }
