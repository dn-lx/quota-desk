param([ValidateSet('0', '1')][string]$Updates, [ValidateSet('0', '1')][string]$Incidents)
# The two choices on setup's privacy page, kept where Settings -> Desktop keeps them.
# Without arguments the exit code tells the current choices: 10, plus 1 for updates and 2 for incidents.
$ErrorActionPreference = 'Stop'
try {
    $path = Join-Path $env:LOCALAPPDATA 'OrchestraWidget/view-options.json'
    $options = $null
    # The app also ignores a damaged file and uses its defaults.
    try { $options = [IO.File]::ReadAllText($path) | ConvertFrom-Json } catch {}
    if ($options -isnot [Management.Automation.PSCustomObject]) { $options = [pscustomobject]@{} }
    $current = @{ autoUpdate = $options.autoUpdate -ne $false; providerStatus = $options.providerStatus -ne $false }
    if (!$Updates) { exit (10 + [int]$current.autoUpdate + 2 * [int]$current.providerStatus) }

    $wanted = @{ autoUpdate = $Updates -eq '1'; providerStatus = $Incidents -eq '1' }
    $changed = @($wanted.Keys | Where-Object { $wanted[$_] -ne $current[$_] })
    if (!$changed) { exit 0 }
    foreach ($name in $changed) { $options | Add-Member -NotePropertyName $name -NotePropertyValue $wanted[$name] -Force }
    $null = New-Item -ItemType Directory -Force (Split-Path -Parent $path)
    [IO.File]::WriteAllText($path, ($options | ConvertTo-Json -Depth 20))
    exit 0
} catch { exit 1 }
