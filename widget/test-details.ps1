$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/quota.ps1"

function Assert-Equal($Actual, $Expected, [string]$Field) {
    if ($Actual -cne $Expected) {
        throw "Unexpected value for $Field"
    }
}

$json = @'
{
  "providers": [
    {
      "provider": "codex",
      "plan": "Plus",
      "source": "fixture",
      "account": {"email": "fake-account@example.invalid", "id": "private-id", "organization": "private-org"},
      "accountKeys": ["private-account-key"],
      "attempts": [{"message": "fake-account@example.invalid"}],
      "state": {"status": "fresh", "refreshedAt": "2026-12-05T13:31:00+01:00"},
      "credits": {"remaining": 0, "unlimited": false, "unit": "credits"},
      "windows": [{
        "id": "five_hour",
        "kind": "session",
        "percentRemaining": 24.5,
        "windowSeconds": 18000,
        "resetsAt": "2026-12-05T16:29:00Z",
        "pace": {
          "status": "ahead", "burnMultiple": 1.4, "elapsedPercent": 40,
          "projectedExhaustedAt": "2026-12-05T15:01:00Z", "projectionConfidence": "early",
          "account": {"email": "fake-account@example.invalid"}
        }
      }]
    },
    {
      "provider": "claude",
      "source": {"email": "fake-account@example.invalid"},
      "credits": {"unlimited": true},
      "windows": [{"id": "weekly", "percentRemaining": 100}]
    }
  ]
}
'@
$reading = ConvertFrom-Json -InputObject $json
$cards = @(ConvertTo-WidgetQuota $reading)
$encoded = ConvertTo-Json -InputObject $cards -Depth 5 -Compress
if ($encoded -match 'fake-account@example\.invalid|private-id|private-org|private-account-key|"(account|accountKeys|attempts)"') {
    throw 'Private fields escaped the widget projection'
}
$cards = @(ConvertFrom-WidgetQuotaJson $encoded)
$codex = $cards[0]
$window = $codex.Windows[0]
Assert-Equal $codex.Plan 'Plus' 'Plan'
Assert-Equal $codex.Source 'fixture' 'Source'
Assert-Equal $codex.RefreshedAt '2026-12-05T12:31:00.0000000+00:00' 'RefreshedAt'
Assert-Equal $codex.Credits '0 credits' 'Credits'
Assert-Equal $window.Used 75.5 'Used'
Assert-Equal $window.WindowSeconds 18000 'WindowSeconds'
Assert-Equal $window.BurnMultiple 1.4 'BurnMultiple'
Assert-Equal $window.ElapsedPercent 40 'ElapsedPercent'
Assert-Equal $window.RunsOutAt '2026-12-05T15:01:00.0000000+00:00' 'RunsOutAt'
Assert-Equal $window.PaceStatus 'ahead' 'PaceStatus'
Assert-Equal $window.Confidence 'early' 'Confidence'
Assert-Equal $cards[1].Credits 'Unlimited' 'Unlimited credits'
$sparse = $cards[1].Windows[0]
foreach ($key in @('RunsOutAt','PaceStatus','Confidence')) {
    Assert-Equal $sparse.$key '' "Empty $key"
}
foreach ($key in @('BurnMultiple','ElapsedPercent')) {
    Assert-Equal $sparse.$key $null "Empty $key"
}
Assert-Equal $sparse.WindowSeconds 0 'Unknown WindowSeconds'
foreach ($key in @('Plan','Source','RefreshedAt','Credits')) {
    Assert-Equal $cards[2].$key '' "Empty $key"
}
Assert-Equal $cards[1].Source '' 'Non-string Source'

# Invalid types and out-of-range values fall back to the empty defaults.
$badJson = @'
{
  "providers": [{
    "provider": "codex", "plan": 5, "credits": {"remaining": "7"},
    "windows": [
      {"id": "five_hour", "percentRemaining": 50, "windowSeconds": "18000",
       "pace": {"burnMultiple": "fast", "elapsedPercent": "40", "projectedExhaustedAt": 20261205,
                "status": 7}},
      {"id": "weekly", "percentRemaining": 50, "windowSeconds": -5,
       "pace": {"burnMultiple": -1, "elapsedPercent": 101, "projectedExhaustedAt": "not a date",
                "status": "sideways"}},
      {"id": "monthly", "percentRemaining": 50, "windowSeconds": 0,
       "pace": {"elapsedPercent": -1, "projectedExhaustedAt": "1970-01-01T00:00:00Z"}}
    ]
  }]
}
'@
$bad = @(ConvertTo-WidgetQuota (ConvertFrom-Json -InputObject $badJson))[0]
Assert-Equal $bad.Plan '' 'Invalid Plan'
Assert-Equal $bad.Credits '' 'Invalid Credits'
Assert-Equal $bad.Windows.Count 3 'Invalid window count'
foreach ($badWindow in $bad.Windows) {
    Assert-Equal $badWindow.WindowSeconds 0 'Invalid WindowSeconds'
    Assert-Equal $badWindow.BurnMultiple $null 'Invalid BurnMultiple'
    Assert-Equal $badWindow.ElapsedPercent $null 'Invalid ElapsedPercent'
    Assert-Equal $badWindow.RunsOutAt '' 'Invalid RunsOutAt'
    Assert-Equal $badWindow.PaceStatus '' 'Invalid PaceStatus'
}

# The whole reading with a stand-in for Antigravity's program, in a separate folder for settings.
. "$PSScriptRoot/../scripts/lib/orchestra.ps1"
$saved = $env:Path, $env:LOCALAPPDATA, $env:ORCH_TOOLS_DIR
$sandbox = Join-Path ([IO.Path]::GetTempPath()) ('quota-read-' + [guid]::NewGuid().ToString('N'))
try {
    $null = New-Item -ItemType Directory -Force "$sandbox\bin", "$sandbox\tools", "$sandbox\OrchestraWidget"
    Set-OrchestraPath
    $node = (Get-Command node.exe -CommandType Application | Select-Object -First 1).Source
    Copy-Item -LiteralPath $node -Destination "$sandbox\bin"
    # Only the stand-in and Windows itself are on the path, so no real provider is asked.
    $env:Path = "$sandbox\bin;$env:SystemRoot\System32"
    $env:ORCH_TOOLS_DIR = "$sandbox\tools"
    $env:LOCALAPPDATA = $sandbox
    Set-Content -LiteralPath "$sandbox\bin\agy.cmd" -Encoding ASCII -Value '@echo off', 'if "%*"=="usage --json" type "%~dp0reply.json"'
    # Cursor was offered by earlier versions.
    Set-Content -LiteralPath "$sandbox\OrchestraWidget\position.json" -Encoding ASCII -Value '{"providers":["Antigravity","Codex / ChatGPT","Cursor"]}'
    function Read-Cards([string]$Reply) {
        Set-Content -LiteralPath "$sandbox\bin\reply.json" -Encoding ASCII -Value $Reply
        $text = & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\read.ps1" -MaxAgeSeconds 0
        if ($LASTEXITCODE) { throw 'The reading failed.' }
        $read = $text | ConvertFrom-Json
        $read
    }
    $good = '{"status":"SUCCESS","command":{"data":{"groups":[{"buckets":[{"id":"gemini-weekly","remaining_fraction":0.4,"reset_time":"2099-01-01T00:00:00Z"}]}]}}}'
    $cards = @(Read-Cards $good)
    Assert-Equal $cards.Count 2 'A provider that is no longer offered is left out'
    Assert-Equal $cards[0].Status 'Current' 'Antigravity status'
    Assert-Equal $cards[0].Windows[0].Used 60 'Antigravity usage'
    Assert-Equal $cards[1].Status 'Provider app not found' 'Codex without its program'
    $cards = @(Read-Cards 'broken')
    Assert-Equal $cards[0].Status 'Stale or unverified reading' 'A failed reading is marked as out of date'
    Assert-Equal $cards[0].Windows[0].Used 60 'A failed reading keeps the last figures'
    $cards = @(Read-Cards '{"status":"ERROR","error":"Please sign in first"}')
    Assert-Equal $cards[0].Status 'Sign in to read usage' 'Antigravity without a sign-in'
} finally {
    $env:Path, $env:LOCALAPPDATA, $null = $saved
    if ($saved[2]) { $env:ORCH_TOOLS_DIR = $saved[2] } else { Remove-Item Env:\ORCH_TOOLS_DIR -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath $sandbox -Recurse -Force -ErrorAction SilentlyContinue
}

# Exercise the reader and cache JSON depths with 10 fully populated providers.
$catalog = Get-Content -LiteralPath "$PSScriptRoot/providers.json" -Raw | ConvertFrom-Json
$script:Providers = [ordered]@{}
$expanded = foreach ($entry in $catalog.PSObject.Properties) {
    $script:Providers[$entry.Value] = $entry.Name
    $provider = $reading.providers[0] | ConvertTo-Json -Depth 7 | ConvertFrom-Json
    $provider.provider = $entry.Value
    $provider.windows = $provider.windows * 11
    $provider
}
$snapshot = @{ Cards = @(ConvertTo-WidgetQuota @{ providers = $expanded }) } | ConvertTo-Json -Depth 7 | ConvertFrom-Json
$encoded = ConvertTo-Json -InputObject @($snapshot.Cards) -Depth 5 -Compress
$fullCards = @(ConvertFrom-WidgetQuotaJson $encoded)
Assert-Equal $fullCards.Count 10 'Provider count'
Assert-Equal $fullCards[9].Windows.Count 11 'Window count'
Assert-Equal $fullCards[9].Windows[10].Confidence 'early' 'Cached confidence'
$bytes = [Text.Encoding]::UTF8.GetByteCount($encoded) + 2
if ($bytes -ge 64KB) { throw 'Detailed reader output exceeds the Rust limit' }
Write-Output "Details privacy, defaults and JSON round trip passed ($bytes bytes for 10 providers)."
