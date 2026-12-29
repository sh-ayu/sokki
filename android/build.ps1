# libsokki.so と APK を作る。Gradle は使わない。
param([string]$Sdk = $(if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { "$env:LOCALAPPDATA\Android\Sdk" }), [string]$Version = '0.1.0', [int]$Build = 1)
$ErrorActionPreference = 'Stop'; $PSNativeCommandUseErrorActionPreference = $true
$root = Split-Path $PSScriptRoot; $out = "$root\dist"; $work = "$root\build\android"
if (-not $env:JAVA_HOME) { $env:JAVA_HOME = Split-Path (Split-Path (Get-Command javac).Source) }
$java = "$env:JAVA_HOME\bin"
$tools = (Get-ChildItem "$Sdk\build-tools" | Sort-Object { [version]$_.Name } | Select-Object -Last 1).FullName
$jar = (Get-ChildItem "$Sdk\platforms" | Sort-Object { [int]($_.Name -replace '\D') } | Select-Object -Last 1).FullName + '\android.jar'
if (-not $env:ANDROID_NDK_HOME) { $env:ANDROID_NDK_HOME = (Get-ChildItem "$Sdk\ndk" | Sort-Object { [version]$_.Name } | Select-Object -Last 1).FullName }

# package.lock のハッシュで固定された Blood 本体から、ネイティブホストと BloodView を写す。
Push-Location $root
try {
  blood pkg fetch | Out-Null
  $lock = Get-Content package.lock -Raw
  $cache = if ($env:BLOOD_PKG_CACHE) { $env:BLOOD_PKG_CACHE } else { "$env:LOCALAPPDATA\blood\cache\v1\pkgs" }
  function Package([string]$Name) { "$cache\" + [regex]::Match($lock, "name: `"$([regex]::Escape($Name))`"[\s\S]*?hash: `"blake3:([0-9a-f]{64})").Groups[1].Value }
  $ui = Package 'ui'; $uiAndroid = Package 'ui.android'
  $native = "$PSScriptRoot\native"
  if (Test-Path $native) { Remove-Item -Recurse -Force $native -Confirm:$false }
  New-Item -ItemType Directory -Force "$native\mac", "$native\android", $out | Out-Null
  Copy-Item "$ui\ui_host_abi.h", "$ui\ui_host_abi_gen.h", "$ui\ui_clips.h", "$ui\ui_icons.h" $native
  Copy-Item "$ui\mac\ui_types.h" "$native\mac"
  Copy-Item "$uiAndroid\AndroidApp.h" "$native\android"
  Copy-Item -Recurse "$uiAndroid\host" "$native\android"

  if (Test-Path $work) { Remove-Item -Recurse -Force $work -Confirm:$false }
  New-Item -ItemType Directory -Force "$work\apk\lib\arm64-v8a", "$work\gen", "$work\classes", "$work\apk\assets\fonts" | Out-Null
  Copy-Item "$root\assets\fonts\*" "$work\apk\assets\fonts"
  blood build sokkidroid --emit cdylib --target android-arm64 --release -o "$work\apk\lib\arm64-v8a\libsokki.so"

  & "$tools\aapt2" compile --dir "$PSScriptRoot\res" -o "$work\res.zip"
  & "$tools\aapt2" link -o "$work\sokki.apk" -I $jar --manifest "$PSScriptRoot\AndroidManifest.xml" --java "$work\gen" `
    --min-sdk-version 28 --target-sdk-version 36 --version-code $Build --version-name $Version "$work\res.zip"
  $sources = Get-ChildItem -Recurse -Filter *.java "$work\gen", "$PSScriptRoot\java", "$uiAndroid\java" | ForEach-Object { '"' + $_.FullName.Replace('\', '/') + '"' }
  Set-Content "$work\sources" $sources
  & "$java\javac" -encoding UTF-8 -nowarn -Xlint:-options -source 17 -target 17 -classpath $jar -d "$work\classes" "@$work\sources"
  & "$java\jar" cf "$work\classes.jar" -C "$work\classes" .
  & "$java\java" -cp "$tools\lib\d8.jar" com.android.tools.r8.D8 --release --min-api 28 --lib $jar --output "$work\apk" "$work\classes.jar"
  Push-Location "$work\apk"
  # aapt2 の -A は Windows だと区切り文字が端末と合わないため、フォントも jar で入れる。既定の書体だけは、早く開けるよう圧縮しない。
  & "$java\jar" uf0M ..\sokki.apk lib/arm64-v8a/libsokki.so assets/fonts/GenInterfaceJP-Medium.ttf assets/fonts/GenInterfaceJP-Bold.ttf
  & "$java\jar" ufM ..\sokki.apk classes.dex (Get-ChildItem assets/fonts -Exclude GenInterfaceJP-*.ttf | ForEach-Object { "assets/fonts/$($_.Name)" })
  Pop-Location
  & "$tools\zipalign" -f -P 16 4 "$work\sokki.apk" "$work\aligned.apk"

  # 署名鍵はリポジトリの外に置く。失うと上書き更新できなくなる。
  $key = if ($env:SOKKI_KEYSTORE) { $env:SOKKI_KEYSTORE } else { "$env:USERPROFILE\.android\sokki.keystore" }
  if (-not $env:SOKKI_KEYSTORE_PASS) { $env:SOKKI_KEYSTORE_PASS = 'android' }
  if (-not (Test-Path $key)) {
    New-Item -ItemType Directory -Force (Split-Path $key) | Out-Null
    & "$java\keytool" -genkeypair -keystore $key -storepass:env SOKKI_KEYSTORE_PASS -alias sokki -keyalg RSA -keysize 2048 -validity 10000 -dname CN=sokki
  }
  & "$java\java" -jar "$tools\lib\apksigner.jar" sign --ks $key --ks-pass env:SOKKI_KEYSTORE_PASS --out "$out\sokki.apk" "$work\aligned.apk"
  Remove-Item "$out\sokki.apk.idsig" -ErrorAction SilentlyContinue
  Get-Item "$out\sokki.apk" | Select-Object Name, Length
} finally { Pop-Location }
