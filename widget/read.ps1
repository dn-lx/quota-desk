$ErrorActionPreference = 'Stop'
try {
    . "$PSScriptRoot/../scripts/lib/orchestra.ps1"
    . "$PSScriptRoot/quota.ps1"
    Set-OrchestraPath
    $reading = Get-QuotaReading @($script:Providers.Keys)
    if (!$reading -or !$reading.providers) { exit 1 }
    $cards = @(ConvertTo-WidgetQuota $reading)
    # Only send display data to the widget. Use a known encoding on the pipe.
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
    ConvertTo-Json -InputObject $cards -Depth 5 -Compress
} catch {
    exit 1
}
