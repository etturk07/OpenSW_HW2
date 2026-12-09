param(
  [string]$Url = 'http://127.0.0.1:8000/api/convert',
  [string]$LogPath = 'deploy-monitor.jsonl',
  [string]$MarkerPath = 'deploy-marker.txt',
  [string]$StopPath = 'deploy-stop.txt',
  [string]$ReadyPath = 'deploy-pre-ready.txt'
)
$ErrorActionPreference = 'Continue'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$fixedText = "Title`n`n- Item"
$started = Get-Date
"" | Set-Content -LiteralPath $LogPath -Encoding utf8
function Write-Event([hashtable]$event) {
  $event.timestamp = (Get-Date).ToUniversalTime().ToString('o')
  ($event | ConvertTo-Json -Compress) | Add-Content -LiteralPath $LogPath -Encoding utf8
}
function Get-Phase {
  if (Test-Path $MarkerPath) { return (Get-Content -LiteralPath $MarkerPath -Raw).Trim() }
  return 'pre'
}
function Invoke-Probe {
  $begin = Get-Date
  $status = 0; $valid = $false; $version = 'unknown'; $errorText = ''
  try {
    $body = @{ text = $fixedText; purpose = 'report' } | ConvertTo-Json -Compress
    $response = Invoke-WebRequest -Uri $Url -Method Post -ContentType 'application/json' -Body $body -UseBasicParsing -TimeoutSec 5
    $status = [int]$response.StatusCode
    $json = $response.Content | ConvertFrom-Json
    $valid = ($json.latex -match '\\documentclass')
    try {
      $headerValues = $response.Headers.GetValues('X-App-Version')
      if ($headerValues) { $version = ($headerValues -join ',') }
    } catch { $version = 'header-missing' }
  } catch { $errorText = $_.Exception.Message }
  $end = Get-Date
  Write-Event @{ phase = Get-Phase; start = $begin.ToUniversalTime().ToString('o'); end = $end.ToUniversalTime().ToString('o'); response_ms = [math]::Round(($end-$begin).TotalMilliseconds, 2); status = $status; valid = $valid; version = $version; error = $errorText }
  return ($status -eq 200 -and $valid)
}
$preHealthy = 0
while (-not (Test-Path $StopPath)) {
  $ok = Invoke-Probe
  if ((Get-Phase) -eq 'pre' -and $ok) { $preHealthy++ } else { $preHealthy = 0 }
  if ($preHealthy -ge 5 -and -not (Test-Path $ReadyPath)) { New-Item -ItemType File -Path $ReadyPath -Force | Out-Null }
  Start-Sleep -Seconds 1
}
Write-Event @{ phase = 'monitor-stopped'; start = $started.ToUniversalTime().ToString('o'); end = (Get-Date).ToUniversalTime().ToString('o'); response_ms = 0; status = 0; valid = $true; version = 'n/a'; error = '' }
