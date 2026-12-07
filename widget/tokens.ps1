param(
    [Parameter(Mandatory)][ValidateSet('codex','claude','agy','copilot','kimi','grok')][string]$Provider,
    [ValidateSet('today','week','month')][string]$Period = 'week'
)
# Per-model token counts and estimated cost from this computer's session logs, read by TokScale.
# Only the local report command runs here: nothing logs in or submits usage.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)

$clients = @{
    codex = 'codex'; claude = 'claude'; agy = 'antigravity,antigravity-cli,antigravity-extension'
    copilot = 'copilot'; kimi = 'kimi'; grok = 'grok'
}[$Provider]
$exe = Join-Path $PSScriptRoot '../runtime/node_modules/@tokscale/cli-win32-x64-msvc/bin/tokscale.exe'
if (!(Test-Path -LiteralPath $exe)) { throw 'TokScale is not installed.' }

$arguments = @('models','--json','--no-spinner','--group-by','model','-c',$clients)
$arguments += switch ($Period) {
    'today' { '--today' }
    'week' { '--week' }
    'month' { '--since', (Get-Date).AddDays(-29).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) }
}
# TokScale writes pricing notes to stderr, which must not count as a failure.
$ErrorActionPreference = 'Continue'
$output = & $exe @arguments 2>$null
if ($LASTEXITCODE) { exit 1 }
$ErrorActionPreference = 'Stop'

$report = ($output -join "`n") | ConvertFrom-Json
$models = @($report.entries | Sort-Object cost -Descending | Select-Object -First 40 | ForEach-Object {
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
[ordered]@{ Models = $models } | ConvertTo-Json -Depth 4 -Compress
