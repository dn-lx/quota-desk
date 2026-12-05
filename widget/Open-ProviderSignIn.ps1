param([Parameter(Mandatory)][string]$Provider)
$ErrorActionPreference = 'Stop'

try {
    $catalog = Get-Content -LiteralPath "$PSScriptRoot/provider-sign-in.json" -Raw | ConvertFrom-Json
    $action = $catalog.PSObject.Properties[$Provider].Value
    if (!$action) { exit 1 }

    if ($action.command) {
        . "$PSScriptRoot/../scripts/lib/orchestra.ps1"
        Set-OrchestraPath
        $client = Get-Command $action.command[0] -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($client) {
            # The provider's client owns browser authorization and saves the local session.
            $launch = @{ FilePath = $client.Source; WindowStyle = 'Normal'; PassThru = $true }
            if ($action.command.Count -gt 1) { $launch.ArgumentList = @($action.command | Select-Object -Skip 1) }
            $login = Start-Process @launch
            try {
                if ($action.interactive) { exit 3 }
                $login.WaitForExit()
                if ($login.ExitCode -ne 0) { exit 1 }
            } finally { $login.Dispose() }
            if ($Provider -eq 'copilot') {
                # On Windows the reader may open the Copilot CLI's saved sign-in only after this one-time permission.
                # Asking to sign in grants it; the reading itself is discarded.
                . "$PSScriptRoot/QuotaTools.ps1"
                if ((Test-Path -LiteralPath $bundledNode) -and (Test-Path -LiteralPath $bundledReader)) {
                    $ErrorActionPreference = 'Continue'
                    $null = & $bundledNode $bundledReader --provider copilot --allow-keychain-prompt --json 2>$null
                }
            }
            exit 0
        }
    }

    $destination = [Uri]$action.url
    if (!$destination.IsAbsoluteUri -or $destination.Scheme -ne 'https') { exit 1 }
    Start-Process $destination.AbsoluteUri
    exit 2
} catch { exit 1 }
