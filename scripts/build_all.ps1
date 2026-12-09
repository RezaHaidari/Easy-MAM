# Build Windows, Android and Linux one after another; a failed platform does not stop the rest.
#   .\scripts\build_all.ps1
#   .\scripts\build_all.ps1 -Targets windows,android
param([string[]]$Targets = @("windows", "android", "linux"))
. (Join-Path $PSScriptRoot "build_common.ps1")

# powershell -File (the .cmd launcher) passes "windows,android" as one string.
$Targets = @($Targets | ForEach-Object { $_ -split "," } | ForEach-Object { $_.Trim().ToLower() } | Where-Object { $_ })
foreach ($target in $Targets) {
  if ($target -notin @("windows", "android", "linux")) { throw "Unknown target '$target' (use windows, android, linux)." }
}

$results = [ordered]@{}
foreach ($target in $Targets) {
  Write-Host ""
  Write-Host "################ $target ################" -ForegroundColor Magenta
  $start = Get-Date
  try {
    & (Join-Path $PSScriptRoot "build_$target.ps1")
    $results[$target] = "ok"
  } catch {
    Write-Host $_ -ForegroundColor Red
    $results[$target] = "FAILED: $($_.Exception.Message)"
  }
  $results[$target] += " ({0:mm\:ss})" -f ((Get-Date) - $start)
}

Write-Step "Summary (output in $DistRoot)"
$failed = $false
foreach ($target in $results.Keys) {
  $ok = $results[$target].StartsWith("ok")
  if (-not $ok) { $failed = $true }
  Write-Host ("    {0,-8} {1}" -f $target, $results[$target]) -ForegroundColor $(if ($ok) { "Green" } else { "Red" })
}
if ($failed) { exit 1 }
