# Build the Android app (APK and, for release, an App Bundle) into dist\android.
#   .\scripts\build_android.ps1                  universal APK + AAB
#   .\scripts\build_android.ps1 -SplitPerAbi     one APK per CPU type (smaller downloads)
#   .\scripts\build_android.ps1 -Mode debug
# Needs Flutter with the Android SDK set up (flutter doctor). Release builds are signed with
# app\android\key.properties when it exists, otherwise with the debug key (docs/building.md).
param(
  [ValidateSet("release", "debug", "profile")][string]$Mode = "release",
  [switch]$SplitPerAbi,
  [switch]$NoBundle
)
. (Join-Path $PSScriptRoot "build_common.ps1")

Assert-Flutter
Test-SymlinkSupport
Sync-Config
Invoke-PubGet

$outputs = Join-Path $AppDir "build\app\outputs"
Remove-Item -Recurse -Force (Join-Path $outputs "flutter-apk") -ErrorAction SilentlyContinue

Push-Location $AppDir
try {
  Write-Step "Building the $Mode APK"
  # No --no-pub: Flutter regenerates the plugin registrant for the build mode only in its own
  # pub step, and a debug-mode one names test-only plugins (integration_test) release leaves out.
  $apkArgs = @("build", "apk", "--$Mode")
  if ($SplitPerAbi) { $apkArgs += "--split-per-abi" }
  Invoke-Native "flutter" $apkArgs

  if ($Mode -eq "release" -and -not $NoBundle) {
    Write-Step "Building the App Bundle (Google Play)"
    Invoke-Native "flutter" @("build", "appbundle", "--release")
  }
} finally { Pop-Location }

Write-Step "Collecting the output"
$version = Get-AppVersion
$dest = Join-Path $DistRoot "android"
New-CleanDirectory $dest
Get-ChildItem (Join-Path $outputs "flutter-apk") -Filter "app*-$Mode.apk" | ForEach-Object {
  Copy-Item $_.FullName (Join-Path $dest ("easy_mam-$version-" + ($_.Name -replace '^app-', '')))
}
$aab = Join-Path $outputs "bundle\release\app-release.aab"
if ($Mode -eq "release" -and -not $NoBundle -and (Test-Path $aab)) {
  Copy-Item $aab (Join-Path $dest "easy_mam-$version-release.aab")
}
Get-ChildItem $dest | ForEach-Object { Write-Host ("    {0}  ({1:N1} MB)" -f $_.Name, ($_.Length / 1MB)) }

if ($Mode -eq "release" -and -not (Test-Path (Join-Path $AppDir "android\key.properties"))) {
  Write-Note "Signed with the debug key: fine for testing and sideloading, not for Google Play."
  Write-Note "Add app\android\key.properties to sign with your own key (docs/building.md)."
}
Write-Host ""
Write-Host "Android build ready: $dest" -ForegroundColor Green
