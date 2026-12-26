# Whether the providers' own status pages report an incident. Plain public reads: nothing about you is sent.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}

# Settings -> Desktop -> Show provider incidents, saved as view-options.json. On unless switched off.
try {
    $options = Get-Content -LiteralPath (Join-Path $env:LOCALAPPDATA 'OrchestraWidget/view-options.json') -Raw | ConvertFrom-Json
    if ($options.providerStatus -eq $false) { '{}'; return }
} catch {}

$pages = [ordered]@{
    claude = 'https://status.claude.com/api/v2/summary.json'
    codex = 'https://status.openai.com/api/v2/summary.json'
    copilot = 'https://www.githubstatus.com/api/v2/summary.json'
}
$result = [ordered]@{}
foreach ($id in $pages.Keys) {
    try {
        $page = Invoke-RestMethod -Uri $pages[$id] -TimeoutSec 12 -Headers @{ 'User-Agent' = 'QuotaDesk' }
        $indicator = [string]$page.status.indicator
        if ($indicator -notin 'none', 'minor', 'major', 'critical', 'maintenance') { continue }
        $result[$id] = [ordered]@{
            Indicator = $indicator
            Description = [string]$page.status.description
            Page = [string]$page.page.url
            Incidents = @($page.incidents | Select-Object -First 3 | ForEach-Object {
                [ordered]@{ Name = [string]$_.name; Status = [string]$_.status; Impact = [string]$_.impact; Updated = [string]$_.updated_at }
            })
            Affected = @($page.components | Where-Object { $_.status -and $_.status -ne 'operational' } |
                Select-Object -First 6 | ForEach-Object { [string]$_.name })
        }
    } catch {}
}
ConvertTo-Json -InputObject $result -Depth 5 -Compress
