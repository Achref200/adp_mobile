# Adds the Google web client ID to the server on Vercel. The app reads it from the server: nothing to rebuild.
# Usage:  powershell -ExecutionPolicy Bypass -File scripts\activate-google-signin.ps1 -ClientIds "WEB-ID,IOS-ID"
# Then redeploy from Vercel. This script commits and pushes nothing.
param(
  [Parameter(Mandatory = $true)]
  [string]$ClientIds
)
foreach ($id in $ClientIds.Split(',')) {
  if ($id.Trim() -notmatch '^[0-9a-z-]+\.apps\.googleusercontent\.com$') {
    Write-Error "'$id' is not a Google OAuth client ID (expected: xxxx.apps.googleusercontent.com)."
    exit 1
  }
}
$ClientIds | vercel env add GOOGLE_CLIENT_IDS production --force
Write-Host 'Done. Redeploy the project in Vercel, then open the sign-in page.'
