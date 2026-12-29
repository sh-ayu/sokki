# 実ウィンドウの動作確認。専用の SOKKI_HOME を使い、キー入力は対象ウィンドウへだけ送る。
param([string]$Exe = "$PSScriptRoot\..\..\dist\sokki.exe", [string]$Out = "$env:TEMP\sokki-smoke", [string]$Url = "", [switch]$KeepData)
$ErrorActionPreference = 'Stop'
if (Get-Process sokki -ErrorAction SilentlyContinue) { throw 'sokki が起動中です。終了してから実行してください' }
if (-not $KeepData -and (Test-Path $Out)) { Remove-Item -Recurse -Force $Out -Confirm:$false }
New-Item -ItemType Directory -Force $Out | Out-Null
Add-Type -ReferencedAssemblies System.Drawing.Common, System.Drawing.Primitives, System.Private.Windows.GdiPlus, System.Private.Windows.Core -TypeDefinition @'
using System; using System.Text; using System.Drawing; using System.Runtime.InteropServices;
public static class W {
  delegate bool Cb(IntPtr h, IntPtr l);
  [DllImport("user32")] static extern bool EnumWindows(Cb c, IntPtr l);
  [DllImport("user32")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint p);
  [DllImport("user32", CharSet = CharSet.Unicode)] static extern int GetWindowTextW(IntPtr h, StringBuilder s, int n);
  [DllImport("user32")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32")] public static extern bool PostMessageW(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32")] static extern bool GetWindowRect(IntPtr h, out R r);
  [DllImport("user32")] static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f);
  [DllImport("user32")] public static extern void keybd_event(byte k, byte s, uint f, UIntPtr x);
  [DllImport("user32")] public static extern bool SetProcessDpiAwarenessContext(IntPtr v);
  public struct R { public int L, T, Rr, B; }
  public static IntPtr Find(uint pid, string title) {
    IntPtr f = IntPtr.Zero;
    EnumWindows((h, l) => { uint p; GetWindowThreadProcessId(h, out p); var s = new StringBuilder(128); GetWindowTextW(h, s, 128);
      if (p == pid && s.ToString() == title) { f = h; return false; } return true; }, IntPtr.Zero);
    return f;
  }
  public static string Shot(IntPtr h, string path) {
    R r; GetWindowRect(h, out r);
    using (var b = new Bitmap(r.Rr - r.L, r.B - r.T)) { using (var g = Graphics.FromImage(b)) { var dc = g.GetHdc(); PrintWindow(h, dc, 2); g.ReleaseHdc(dc); } b.Save(path); }
    return r.L + "," + r.T + " " + (r.Rr - r.L) + "x" + (r.B - r.T);
  }
}
'@
[void][W]::SetProcessDpiAwarenessContext([IntPtr]-4)
$env:SOKKI_HOME = $Out
if ($Url) {
  @{ url = $Url; capture = @{ key = 78; ctrl = $false; alt = $true; shift = $false; win = $false }; list = @{ key = 78; ctrl = $false; alt = $true; shift = $true; win = $false } } |
    ConvertTo-Json -Compress | Set-Content -NoNewline "$Out\config.json"
}
function Wait-For([scriptblock]$Test, [string]$What, [int]$Ms = 5000) {
  $t = [Diagnostics.Stopwatch]::StartNew()
  while (-not (& $Test)) { if ($t.ElapsedMilliseconds -gt $Ms) { throw "時間切れ: $What" }; Start-Sleep -Milliseconds 5 }
  $t.ElapsedMilliseconds
}
function Send-Text([IntPtr]$H, [string]$Text) { foreach ($c in $Text.ToCharArray()) { [void][W]::PostMessageW($H, 0x102, [IntPtr][int]$c, [IntPtr]1) } }
function Send-Key([IntPtr]$H, [int]$Vk, [int]$Scan) { [void][W]::PostMessageW($H, 0x100, [IntPtr]$Vk, [IntPtr](1 + ($Scan -shl 16))); [void][W]::PostMessageW($H, 0x101, [IntPtr]$Vk, [IntPtr](0xC0000001L + ($Scan -shl 16))) }
function Press-Hotkey { foreach ($k in @(0x12, 0), @(0x4E, 0), @(0x4E, 2), @(0x12, 2)) { [W]::keybd_event($k[0], 0, $k[1], [UIntPtr]::Zero) } }
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$p = Start-Process -PassThru $Exe
try {
  $ms = Wait-For { $p.HasExited -or [W]::Find($p.Id, 'sokki 入力') -ne [IntPtr]::Zero } '起動'
  if ($p.HasExited) { throw "終了コード $($p.ExitCode)" }
  "起動: ${ms}ms"
  Start-Sleep -Milliseconds 700
  $cap = [W]::Find($p.Id, 'sokki 入力')
  if ([W]::IsWindowVisible($cap)) { throw '起動直後に入力欄が見えている' }
  foreach ($text in 'ルーター再起動', '見る https://example.com/a') {
    Press-Hotkey
    "表示まで: $(Wait-For { [W]::IsWindowVisible($cap) } '入力欄の表示')ms"
    Start-Sleep -Milliseconds 250
    "前面: $([W]::GetForegroundWindow() -eq $cap)"
    Send-Text $cap $text
    Start-Sleep -Milliseconds 250
    "入力欄: $([W]::Shot($cap, "$Out\capture.png"))"
    Send-Key $cap 0x0D 0x1C
    "保存して閉じるまで: $(Wait-For { -not [W]::IsWindowVisible($cap) } '入力欄が閉じる')ms"
  }
  # 実際のホットキー（Alt+N）で開き、フォーカスが移ること、Esc で閉じて元のウィンドウへ戻ることを見る。
  $before = [W]::GetForegroundWindow()
  Press-Hotkey
  "ホットキーから表示まで: $(Wait-For { [W]::IsWindowVisible($cap) } 'ホットキーでの表示')ms"
  "前面になるまで: $(Wait-For { [W]::GetForegroundWindow() -eq $cap } '前面化')ms"
  Start-Sleep -Milliseconds 200
  Send-Key $cap 0x1B 0x01
  [void](Wait-For { -not [W]::IsWindowVisible($cap) } 'Esc で閉じる')
  "元のウィンドウへ復帰: $([W]::GetForegroundWindow() -eq $before)"
  # 二重起動は一覧を開くだけで終わる。
  $second = Start-Process -PassThru -Wait $Exe
  "二重起動の終了コード: $($second.ExitCode)"
  [void](Wait-For { [W]::Find($p.Id, 'sokki') -ne [IntPtr]::Zero } '一覧')
  Start-Sleep -Milliseconds 1500
  "一覧: $([W]::Shot([W]::Find($p.Id, 'sokki'), "$Out\list.png"))"
  $c0 = $p.TotalProcessorTime.TotalMilliseconds; Start-Sleep 3; $p.Refresh()
  "待機中CPU: $([math]::Round(($p.TotalProcessorTime.TotalMilliseconds - $c0) / 30, 2))%  メモリ: $([math]::Round($p.WorkingSet64 / 1MB))MB"
  'ログ:'; Get-Content "$Out\log.jsonl"
} finally { if (-not $p.HasExited) { $p.Kill() }; Remove-Item Env:SOKKI_HOME }
