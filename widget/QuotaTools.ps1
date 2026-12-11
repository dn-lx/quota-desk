$bundledNode = Join-Path $PSScriptRoot '../runtime/node.exe'
$bundledReader = Join-Path $PSScriptRoot '../runtime/node_modules/quota-axi/dist/bin/quota-axi.js'
function Test-ClaudeCliRunning {
    # A command-line Claude Code session renews the shared sign-in itself, and the renewal token works only
    # once, so a second renewal beside it could sign the user out. The desktop app and the sessions it hosts
    # do not renew that sign-in. An unreadable process list counts as running.
    param($Processes)
    if (!$PSBoundParameters.ContainsKey('Processes')) {
        try { $Processes = @(Get-CimInstance Win32_Process -Filter "Name='claude.exe' OR Name='node.exe'" -ErrorAction Stop) }
        catch { return $true }
    }
    foreach ($process in $Processes) {
        if ($process.Name -eq 'node.exe') {
            if ($process.CommandLine -match '@anthropic-ai[\\/]claude-code[\\/]') { return $true }
        } elseif ($process.ExecutablePath -notmatch '\\(WindowsApps|AnthropicClaude|Claude-Data|Roaming\\Claude)\\') {
            return $true
        }
    }
    return $false
}

function Invoke-ClaudeSignInRenewal {
    # `claude doctor` makes Claude Code renew its own expired access token. It sends no model request and
    # opens no browser; Quota Desk never handles the token. The process is never killed, because stopping
    # it halfway through a renewal could lose the sign-in.
    $clients = @(Get-Command claude -CommandType Application -All -ErrorAction SilentlyContinue)
    $client = @($clients | Where-Object { $_.Source -like '*.exe' }) + $clients | Select-Object -First 1
    if (!$client) { return $false }
    try {
        $start = [Diagnostics.ProcessStartInfo]::new($client.Source, 'doctor')
        $start.UseShellExecute = $false
        $start.CreateNoWindow = $true
        $start.RedirectStandardInput = $true
        $start.RedirectStandardOutput = $true
        $start.RedirectStandardError = $true
        $process = [Diagnostics.Process]::Start($start)
        $process.StandardInput.Close()
        $null = $process.StandardOutput.ReadToEndAsync()
        $null = $process.StandardError.ReadToEndAsync()
        return $process.WaitForExit(45000)
    } catch { return $false }
}

function Update-ClaudeReading($Reading, [string]$NodeExecutable, [string]$ReaderScript) {
    # The access token lasts a few hours. The reader can renew it on macOS and Linux but not on Windows,
    # so an expired one is renewed here and Claude is read again.
    $claude = $Reading.providers | Where-Object { $_.provider -eq 'claude' } | Select-Object -First 1
    if ($claude.state.authStatus -ne 'expired_refreshable') { return $Reading }
    if (Test-ClaudeCliRunning) {
        # The open session will renew it, so there is nothing for the user to sign in to.
        $claude.state.authStatus = 'renewal_pending'
        return $Reading
    }
    if (!(Invoke-ClaudeSignInRenewal)) { return $Reading }
    $again = Get-QuotaReading @('claude') $NodeExecutable $ReaderScript
    $renewed = $again.providers | Where-Object { $_.provider -eq 'claude' } | Select-Object -First 1
    if ($renewed) {
        $Reading.providers = @($Reading.providers | Where-Object { $_.provider -ne 'claude' }) + @($renewed)
    }
    return $Reading
}

function Get-QuotaDeskTools {
    . "$PSScriptRoot/../scripts/lib/orchestra.ps1"
    Set-OrchestraPath
    [pscustomobject]@{
        Reader = [bool]((Test-Path -LiteralPath $bundledNode) -and (Test-Path -LiteralPath $bundledReader)) -or
            [bool](Get-Command quota-axi -ErrorAction SilentlyContinue)
        Antigravity = [bool](Get-Command agy -ErrorAction SilentlyContinue)
    }
}
