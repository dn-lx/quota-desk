$ErrorActionPreference = 'Stop'
try {
    . "$PSScriptRoot/../scripts/lib/orchestra.ps1"
    . "$PSScriptRoot/quota.ps1"
    Set-OrchestraPath
    $catalog = Get-Content "$PSScriptRoot/providers.json" -Raw | ConvertFrom-Json
    $path = Join-Path $env:LOCALAPPDATA 'OrchestraWidget/position.json'
    if (Test-Path $path) {
        try {
            $prefs = Get-Content $path -Raw | ConvertFrom-Json
            if ($null -ne $prefs.providers) {
                $script:Providers = [ordered]@{}
                foreach ($name in $prefs.providers) {
                    $id = $catalog.PSObject.Properties[$name].Value
                    if ($id) { $script:Providers[$id] = $name }
                }
            }
        } catch { }
    }
    if (!$script:Providers.Count) { [Console]::WriteLine('[]'); exit 0 }
    $reading = Get-QuotaReading @($script:Providers.Keys)
    if (!$reading -or !$reading.providers) { exit 1 }
    $cards = @(ConvertTo-WidgetQuota $reading)
    # Only send display data to the widget. Use a known encoding on the pipe.
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
    ConvertTo-Json -InputObject $cards -Depth 5 -Compress
} catch {
    exit 1
}
