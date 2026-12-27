param([Parameter(Mandatory)][string]$Provider)
$ErrorActionPreference = 'Stop'

try {
    $catalog = Get-Content -LiteralPath "$PSScriptRoot/provider-sign-in.json" -Raw | ConvertFrom-Json
    $action = $catalog.PSObject.Properties[$Provider].Value
    if (!$action) { exit 1 }

    if ($action.command) {
        . "$PSScriptRoot/QuotaTools.ps1"
        Initialize-QuotaDeskPath
        $client = Get-Command $action.command[0] -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($client) {
            # The provider's client owns browser authorization and saves the local session.
            $launch = @{ FilePath = $client.Source; WindowStyle = 'Normal'; PassThru = $true }
            if ($action.command.Count -gt 1) { $launch.ArgumentList = @($action.command | Select-Object -Skip 1) }
            if (Test-Path -LiteralPath "$PSScriptRoot/store.marker") {
                # Outside the package, so the sign-in is saved where the provider's program always looks.
                $launch.ArgumentList = @('--run-window', ('"{0}"' -f $client.Source)) + @($launch.ArgumentList | Where-Object { $_ })
                $launch.FilePath = Join-Path (Split-Path -Parent $PSScriptRoot) 'Quota Desk.exe'
            }
            $login = Start-Process @launch
            try {
                if ($action.interactive) { exit 3 }
                $login.WaitForExit()
                if ($login.ExitCode -ne 0) { exit 1 }
            } finally { $login.Dispose() }
            exit 0
        }
    }

    $destination = [Uri]$action.url
    if (!$destination.IsAbsoluteUri -or $destination.Scheme -ne 'https') { exit 1 }
    Start-Process $destination.AbsoluteUri
    exit 2
} catch { exit 1 }
