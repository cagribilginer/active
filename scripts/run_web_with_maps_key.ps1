param(
  [string]$ApiKey,
  [string]$RoutesApiKey,
  [int]$Port = 55059
)

$projectRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
$indexPath = Join-Path $projectRoot "web/index.html"
$placeholder = "YOUR_WEB_API_KEY"
$pushed = $false
$exitCode = 1

if (-not (Test-Path $indexPath)) {
  Write-Error "Missing web/index.html at $indexPath"
  exit 1
}

$original = Get-Content -Raw -Path $indexPath
if ($original.IndexOf($placeholder) -lt 0) {
  Write-Error "Placeholder '$placeholder' not found in web/index.html. Restore placeholder first."
  exit 1
}

if ([string]::IsNullOrWhiteSpace($ApiKey)) {
  $ApiKey = Read-Host "Enter Google Maps Web API key"
}

if ([string]::IsNullOrWhiteSpace($ApiKey)) {
  Write-Error "API key is required."
  exit 1
}

if ([string]::IsNullOrWhiteSpace($RoutesApiKey)) {
  # In dev, reuse the same key for Routes API unless explicitly overridden.
  $RoutesApiKey = $ApiKey
}

$updated = $original.Replace($placeholder, $ApiKey.Trim())

try {
  Set-Content -Path $indexPath -Value $updated -NoNewline
  Push-Location $projectRoot
  $pushed = $true

  & flutter run -d chrome --web-port $Port --dart-define "ROUTES_API_KEY=$RoutesApiKey"
  $exitCode = $LASTEXITCODE
}
finally {
  Set-Content -Path $indexPath -Value $original -NoNewline
  if ($pushed) {
    Pop-Location
  }
}

exit $exitCode
