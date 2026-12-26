$bundledNode = Join-Path $PSScriptRoot '../runtime/node.exe'
$usageReader = Join-Path $PSScriptRoot 'usage-reader.mjs'

function Get-QuotaDeskNode {
    # An installed copy brings its own Node.js. A source checkout uses the one on PATH.
    if (Test-Path -LiteralPath $bundledNode) { return $bundledNode }
    (Get-Command node.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
}

function Initialize-QuotaDeskPath {
    . "$PSScriptRoot/../scripts/lib/orchestra.ps1"
    Set-OrchestraPath
}

function Get-UsageReading([string[]]$Providers, [string]$Node) {
    # One call reads all providers at the same time. Returns nothing if the reader fails.
    $ErrorActionPreference = 'Continue'
    try {
        $text = & $Node $usageReader ($Providers -join ',') 2>$null | Out-String
        if ($text.Trim()) { $text | ConvertFrom-Json -ErrorAction Stop }
    } catch { }
}
