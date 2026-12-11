param(
    [Parameter(Mandatory)][ValidateSet('codex','claude','agy','copilot','kimi','grok')][string]$Provider,
    [ValidateSet('today','week','month','all')][string]$Period = 'month'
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
    'all' { }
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

# Cache reads are billed far below fresh input, so what they would have cost as input shows what the cache saved.
function Get-CacheSaving($entries) {
    # Rates change rarely, so each model's two rates are kept for a week instead of asking TokScale every time.
    $cachePath = Join-Path $env:LOCALAPPDATA 'OrchestraWidget/pricing-cache.json'
    $rates = @{}
    try {
        $stored = Get-Content -LiteralPath $cachePath -Raw | ConvertFrom-Json
        foreach ($property in $stored.PSObject.Properties) {
            if (([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - [long]$property.Value.at) -lt 7 * 86400) { $rates[$property.Name] = $property.Value }
        }
    } catch {}
    $changed = $false
    $saved = [double]0
    foreach ($entry in @($entries | Where-Object { [long]$_.cacheRead -gt 0 } | Sort-Object cacheRead -Descending | Select-Object -First 4)) {
        $model = [string]$entry.model
        if (!$rates.ContainsKey($model)) {
            $ErrorActionPreference = 'Continue'
            try {
                $price = (& $exe pricing $model --json --offline 2>$null) -join "`n" | ConvertFrom-Json
                $rates[$model] = [pscustomobject]@{
                    at = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
                    input = [double]$price.allRates.input_cost_per_token
                    cache = [double]$price.allRates.cache_read_input_token_cost
                }
                $changed = $true
            } catch { continue }
        }
        $rate = $rates[$model]
        if ($rate.input -gt $rate.cache -and $rate.cache -gt 0) { $saved += [long]$entry.cacheRead * ($rate.input - $rate.cache) }
    }
    if ($changed) { try { [IO.File]::WriteAllText($cachePath, ($rates | ConvertTo-Json -Compress)) } catch {} }
    [Math]::Round($saved, 2)
}

# Tokens by weekday (Monday first) and hour of day, as 168 numbers.
$heat = New-Object 'long[]' 168
foreach ($entry in $hourly.entries) {
    $moment = [datetime]::MinValue
    if ([datetime]::TryParseExact(([string]$entry.hour).Trim(), 'yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$moment)) {
        $heat[(([int]$moment.DayOfWeek + 6) % 7) * 24 + $moment.Hour] += Get-Tokens $entry
    }
}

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
        $split = @($_.clients | Group-Object modelId | ForEach-Object {
            [ordered]@{ Model = [string]$_.Name; Cost = [double]($_.Group | Measure-Object cost -Sum).Sum }
        } | Sort-Object { $_.Cost } -Descending)
        [ordered]@{
            Name = [string]$_.date; Tokens = [long]$_.totals.tokens; Cost = [double]$_.totals.cost; Messages = [long]$_.totals.messages
            ActiveMs = [long]$_.activeTimeMs; Split = $split
        }
    })
    Heat = @($heat | ForEach-Object { [long]$_ })
    CacheSaved = Get-CacheSaving $models.entries
    # "2026-12-01 11:00" becomes the hour of day, summed over the period.
    Hours = @(Group-Rows $hourly.entries { param($e) ([string]$e.hour -split ' ')[-1] } | Sort-Object { $_.Name })
    Projects = @(Group-Rows $workspaces.entries { param($e) if ($e.workspaceLabel) { $e.workspaceLabel } else { 'Unknown folder' } } |
        Sort-Object { $_.Cost }, { $_.Tokens } -Descending | Select-Object -First 15)
    Months = @($monthly.entries | Sort-Object month -Descending | Select-Object -First 12 | ForEach-Object {
        [ordered]@{ Name = [string]$_.month; Tokens = Get-Tokens $_; Cost = [double]$_.cost; Messages = [long]$_.messageCount }
    })
    Activity = $activity
} | ConvertTo-Json -Depth 4 -Compress
