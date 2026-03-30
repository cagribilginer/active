param(
  [string]$RoutesApiKey,
  [string]$AndroidMapsApiKey,
  [string]$EmulatorId = "Pixel_9_Pro",
  [string]$DeviceId,
  [switch]$SkipLaunch,
  [int]$BootTimeoutSeconds = 90
)

$projectRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
$manifestPath = Join-Path $projectRoot "android/app/src/main/AndroidManifest.xml"
$manifestPlaceholder = "YOUR_ANDROID_API_KEY"
$manifestOriginal = $null
$manifestPatched = $false
$pushed = $false
$exitCode = 1

function Get-FirstAndroidDeviceId {
  try {
    $raw = & flutter devices --machine 2>$null
    if ([string]::IsNullOrWhiteSpace($raw)) {
      return $null
    }

    $devices = $raw | ConvertFrom-Json
    $android = $devices | Where-Object {
      $_.targetPlatform -like "android*"
    } | Select-Object -First 1

    if ($null -eq $android) {
      return $null
    }

    return [string]$android.id
  }
  catch {
    return $null
  }
}

if ([string]::IsNullOrWhiteSpace($RoutesApiKey)) {
  $RoutesApiKey = Read-Host "Enter ROUTES_API_KEY"
}

if ([string]::IsNullOrWhiteSpace($RoutesApiKey)) {
  Write-Error "ROUTES_API_KEY is required."
  exit 1
}

if ([string]::IsNullOrWhiteSpace($AndroidMapsApiKey)) {
  $AndroidMapsApiKey = Read-Host "Enter Android Maps API key (leave blank to reuse ROUTES_API_KEY)"
  if ([string]::IsNullOrWhiteSpace($AndroidMapsApiKey)) {
    $AndroidMapsApiKey = $RoutesApiKey
  }
}

if (Test-Path $manifestPath) {
  $manifestOriginal = Get-Content -Raw -Path $manifestPath
  if ($manifestOriginal.IndexOf($manifestPlaceholder) -ge 0) {
    $patched = $manifestOriginal.Replace($manifestPlaceholder, $AndroidMapsApiKey.Trim())
    Set-Content -Path $manifestPath -Value $patched -NoNewline
    $manifestPatched = $true
    Write-Host "Temporarily injected Android Maps API key into AndroidManifest.xml"
  } else {
    Write-Warning "AndroidManifest.xml does not contain $manifestPlaceholder placeholder."
    Write-Warning "Assuming a key is already configured manually in manifest."
  }
}

try {
  if ([string]::IsNullOrWhiteSpace($DeviceId)) {
    $DeviceId = Get-FirstAndroidDeviceId
  }

  if ([string]::IsNullOrWhiteSpace($DeviceId) -and -not $SkipLaunch) {
    Write-Host "Launching emulator '$EmulatorId'..."
    & flutter emulators --launch $EmulatorId

    $deadline = (Get-Date).AddSeconds($BootTimeoutSeconds)
    do {
      Start-Sleep -Seconds 3
      $DeviceId = Get-FirstAndroidDeviceId
    } while ([string]::IsNullOrWhiteSpace($DeviceId) -and (Get-Date) -lt $deadline)
  }

  if ([string]::IsNullOrWhiteSpace($DeviceId)) {
    throw "No Android device detected. Start an emulator/device and try again."
  }

  Push-Location $projectRoot
  $pushed = $true

  Write-Host "Using Android device: $DeviceId"
  & flutter run -d $DeviceId --dart-define "ROUTES_API_KEY=$RoutesApiKey"
  $exitCode = $LASTEXITCODE
}
catch {
  Write-Error $_
  $exitCode = 1
}
finally {
  if ($manifestPatched -and $null -ne $manifestOriginal) {
    Set-Content -Path $manifestPath -Value $manifestOriginal -NoNewline
  }

  if ($pushed) {
    Pop-Location
  }
}

exit $exitCode
