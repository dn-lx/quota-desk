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

# Exercise the reader and cache JSON depths with 15 fully populated providers.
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
Assert-Equal $fullCards.Count 15 'Provider count'
Assert-Equal $fullCards[14].Windows.Count 11 'Window count'
Assert-Equal $fullCards[14].Windows[10].Confidence 'early' 'Cached confidence'
$bytes = [Text.Encoding]::UTF8.GetByteCount($encoded) + 2
if ($bytes -ge 64KB) { throw 'Detailed reader output exceeds the Rust limit' }
Write-Output "Details privacy, defaults and JSON round trip passed ($bytes bytes for 15 providers)."
