param(
    [Parameter(Mandatory)][ValidateSet('codex','claude','agy','copilot','kimi','grok')][string]$Provider,
    [ValidateSet('today','week','month')][string]$Period = 'month'
)
# Token counts and estimated cost from this computer's session logs, read by TokScale.
# Only local report commands run here: nothing logs in or submits usage.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)

$clients = @{
    codex = 'codex'; claude = 'claude'; agy = 'antigravity,antigravity-cli,antigravity-extension'
    copilot = 'copilot'; kimi = 'kimi'; grok = 'grok'
}[$Provider]
$exe = Join-Path $PSScriptRoot '../runtime/node_modules/@tokscale/cli-win32-x64-msvc/bin/tokscale.exe'
if (!(Test-Path -LiteralPath $exe)) { throw 'TokScale is not installed.' }

$range = @(switch ($Period) {
    'today' { '--today' }
    'week' { '--week' }
    'month' { '--since', (Get-Date).AddDays(-29).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) }
})

function Read-Report([string[]]$Command) {
    # TokScale writes pricing notes to stderr, which must not count as a failure.
    $ErrorActionPreference = 'Continue'
    $output = & $exe @Command --no-spinner -c $clients 2>$null
    if ($LASTEXITCODE) { return }
    try { ($output -join "`n") | ConvertFrom-Json } catch {}
}

function Get-Tokens($entry) {
    [long]$entry.input + [long]$entry.output + [long]$entry.cacheRead + [long]$entry.cacheWrite + [long]$entry.reasoning
}

# One row per key, adding up tokens, cost and messages.
function Group-Rows($entries, [scriptblock]$Key) {
    $rows = [ordered]@{}
    foreach ($entry in $entries) {
        $name = [string](& $Key $entry)
        if (!$rows.Contains($name)) { $rows[$name] = [ordered]@{ Name = $name; Tokens = [long]0; Cost = [double]0; Messages = [long]0 } }
        $rows[$name].Tokens += Get-Tokens $entry
        $rows[$name].Cost += [double]$entry.cost
        $rows[$name].Messages += [long]$entry.messageCount
    }
    @($rows.Values)
}

$models = Read-Report (@('models','--json','--group-by','model') + $range)
if (!$models) { exit 1 }
$graph = Read-Report (@('graph') + $range)
$hourly = Read-Report (@('hourly','--json') + $range)
$workspaces = Read-Report (@('models','--json','--group-by','workspace,model') + $range)
$monthly = Read-Report @('monthly','--json')

$activity = $null
if ($graph.timeMetrics.sessionCount) {
    $activity = [ordered]@{
        ActiveMs = [long]$graph.timeMetrics.totalActiveTimeMs
        LongestMs = [long]$graph.timeMetrics.longestContinuousMs
        Concurrent = [int]$graph.timeMetrics.maxConcurrentSessions
        Sessions = [int]$graph.timeMetrics.sessionCount
        ActiveDays = [int]$graph.summary.activeDays
        AveragePerDay = [double]$graph.summary.averagePerDay
        BusiestDayCost = [double]$graph.summary.maxCostInSingleDay
    }
}

[ordered]@{
    Models = @($models.entries | Sort-Object cost -Descending | Select-Object -First 25 | ForEach-Object {
        [ordered]@{
            Model = [string]$_.model
            Input = [long]$_.input
            Output = [long]$_.output
            CacheRead = [long]$_.cacheRead
            CacheWrite = [long]$_.cacheWrite
            Reasoning = [long]$_.reasoning
            Messages = [long]$_.messageCount
            Cost = [double]$_.cost
        }
    })
    Daily = @($graph.contributions | Sort-Object date -Descending | Select-Object -First 31 | ForEach-Object {
        [ordered]@{ Name = [string]$_.date; Tokens = [long]$_.totals.tokens; Cost = [double]$_.totals.cost; Messages = [long]$_.totals.messages }
    })
    # "2026-12-01 11:00" becomes the hour of day, summed over the period.
    Hours = @(Group-Rows $hourly.entries { param($e) ([string]$e.hour -split ' ')[-1] } | Sort-Object { $_.Name })
    Projects = @(Group-Rows $workspaces.entries { param($e) if ($e.workspaceLabel) { $e.workspaceLabel } else { 'Unknown folder' } } |
        Sort-Object { $_.Cost }, { $_.Tokens } -Descending | Select-Object -First 15)
    Months = @($monthly.entries | Sort-Object month -Descending | Select-Object -First 12 | ForEach-Object {
        [ordered]@{ Name = [string]$_.month; Tokens = Get-Tokens $_; Cost = [double]$_.cost; Messages = [long]$_.messageCount }
    })
    Activity = $activity
} | ConvertTo-Json -Depth 4 -Compress
