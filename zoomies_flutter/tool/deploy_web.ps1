# Builds the Flutter web app and puts it in the repository root, which GitHub Pages serves at
# https://mokoyoshi227-sys.github.io/zoomies_app/ . Commit and push the root afterwards to publish it.
#
#   powershell -ExecutionPolicy Bypass -File zoomies_flutter\tool\deploy_web.ps1
#
# Left out: canvaskit/ (the app loads it from Google's CDN), source maps, and Flutter's own service worker
# (it only unregisters itself, and here sw.js handles push notifications).
$ErrorActionPreference = 'Stop'
$app = Split-Path -Parent $PSScriptRoot
$root = Split-Path -Parent $app
$out = Join-Path $app 'build\web'

Push-Location $app
try {
  if (Test-Path $out) { Remove-Item -Recurse -Force $out }
  $flutter = (Get-Command flutter -ErrorAction SilentlyContinue).Source
  if (-not $flutter) { $flutter = 'C:\flutter\bin\flutter.bat' }
  & $flutter build web --release --no-wasm-dry-run --base-href /zoomies_app/
  if ($LASTEXITCODE -ne 0) { throw 'flutter build web failed' }
} finally { Pop-Location }

$skip = @('canvaskit', 'flutter_service_worker.js', '.last_build_id')
Get-ChildItem $out | Where-Object { $skip -notcontains $_.Name -and $_.Extension -ne '.map' } | ForEach-Object {
  $dest = Join-Path $root $_.Name
  if ($_.PSIsContainer) {
    if ($_.Name -eq 'assets' -and (Test-Path $dest)) { Remove-Item -Recurse -Force $dest }   # no stale files from an older build
    New-Item -ItemType Directory -Force $dest | Out-Null
    Copy-Item (Join-Path $_.FullName '*') $dest -Recurse -Force
  } else {
    Copy-Item $_.FullName $dest -Force
  }
}
Write-Host "Copied the web build to $root. Commit and push to publish."
