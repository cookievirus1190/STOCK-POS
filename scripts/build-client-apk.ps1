<#
.SYNOPSIS
  Builds a zero-setup Android release APK with your cloud backend defaults baked in.

.EXAMPLE
  .\scripts\build-client-apk.ps1 `
    -SupabaseUrl "https://xxxxxxxx.supabase.co" `
    -AnonKey "eyJhbGciOi..." `
    -OwnerViewUrl "https://your-owner-view.netlify.app"
#>
param(
  [string]$SupabaseUrl = $env:SUPABASE_URL,
  [string]$AnonKey = $env:SUPABASE_ANON_KEY,
  [string]$OwnerViewUrl = $env:OWNER_VIEW_URL
)

$ErrorActionPreference = 'Stop'

# Built-in defaults for this client deployment (public publishable key & URLs).
if ([string]::IsNullOrWhiteSpace($SupabaseUrl)) {
  $SupabaseUrl = 'https://mxflxqlnciwcxwcqeuqz.supabase.co'
}
if ([string]::IsNullOrWhiteSpace($AnonKey)) {
  $AnonKey = 'sb_publishable_Hc7TLo10xS9GbPD0pmgm6w_IBq-UGX6'
}
if ([string]::IsNullOrWhiteSpace($OwnerViewUrl)) {
  $OwnerViewUrl = 'https://luminous-cocada-d8c2e7.netlify.app'
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$appDir = Join-Path $repoRoot 'app'

Write-Host "Building pre-configured client APK..." -ForegroundColor Cyan
Write-Host "  SUPABASE_URL   : $SupabaseUrl"
Write-Host "  OWNER_VIEW_URL : $OwnerViewUrl"

Push-Location $appDir
try {
  flutter build apk --release `
    "--dart-define=SUPABASE_URL=$($SupabaseUrl.Trim())" `
    "--dart-define=SUPABASE_ANON_KEY=$($AnonKey.Trim())" `
    "--dart-define=OWNER_VIEW_URL=$(if ($OwnerViewUrl) { $OwnerViewUrl.Trim() } else { '' })"

  if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
  }

  $srcApk = Join-Path $appDir 'build\app\outputs\flutter-apk\app-release.apk'
  $dstApk = Join-Path $appDir 'Simple-POS-release.apk'
  Copy-Item $srcApk $dstApk -Force

  $info = Get-Item $dstApk
  $mb = [math]::Round($info.Length / 1MB, 1)
  Write-Host "`nDone! Ready to install on client tablet:" -ForegroundColor Green
  Write-Host "  $($info.FullName) ($mb MB)"
}
finally {
  Pop-Location
}
