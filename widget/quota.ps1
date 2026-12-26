# Shared by the widget and its local checks. Compatible with Windows PowerShell 5.1.
$script:Providers = [ordered]@{
    codex = 'Codex / ChatGPT'
    claude = 'Claude'
    agy = 'Antigravity'
    copilot = 'GitHub Copilot'
}
$script:WindowNames = @{
    five_hour = '5-hour session'
    seven_day = 'Weekly'
    weekly = 'Weekly'
    gemini_5h = 'Gemini / 5-hour'
    gemini_weekly = 'Gemini / weekly'
    claude_gpt_5h = 'Claude and GPT / 5-hour'
    claude_gpt_weekly = 'Claude and GPT / weekly'
    premium_interactions = 'Premium requests'
    chat = 'Chat'
    completions = 'Completions'
}

function Get-WidgetQuotaDate($Value) {
    $date = [DateTimeOffset]::MinValue
    if ($Value -is [string] -and [DateTimeOffset]::TryParse($Value,
            [Globalization.CultureInfo]::InvariantCulture,
            [Globalization.DateTimeStyles]::AssumeLocal, [ref]$date) -and $date.Year -gt 1971) {
        return $date
    }
}

function Test-WidgetQuotaNumber($Value) {
    return ($Value -is [int] -or $Value -is [long] -or $Value -is [double] -or $Value -is [decimal]) -and
        ![double]::IsNaN($Value) -and ![double]::IsInfinity($Value)
}

function ConvertTo-WidgetQuota($Reading) {
    foreach ($id in $script:Providers.Keys) {
        $provider = $Reading.providers | Where-Object { $_.provider -eq $id } | Select-Object -First 1
        $signIn = $provider.state.status -eq 'auth_required' -or
            $provider.state.authStatus -match 'expired|missing|invalid|required|unauth'
        $sourceWindows = $provider.windows
        if ($id -eq 'agy') {
            $order = @('gemini_5h', 'gemini_weekly', 'claude_gpt_5h', 'claude_gpt_weekly')
            $sourceWindows = @(
                foreach ($windowId in $order) { $sourceWindows | Where-Object id -eq $windowId }
                $sourceWindows | Where-Object { $_.id -notin $order }
            )
        }
        $windows = @(
            foreach ($window in $sourceWindows) {
                $remaining = $window.percentRemaining
                if (!(Test-WidgetQuotaNumber $remaining) -or $remaining -lt 0 -or $remaining -gt 100) { continue }

                $windowId = if ($window.id -is [string]) { $window.id } else { '' }
                $label = $script:WindowNames[$windowId]
                if (!$label -and $window.label -is [string]) { $label = $window.label }
                if (!$label) { $label = ($windowId -replace '[_-]', ' ').Trim() }
                if (!$label) { $label = 'Usage' }

                $reset = Get-WidgetQuotaDate $window.resetsAt
                $resetText = 'Reset time unavailable'
                $resetsAt = ''
                if ($reset) {
                    $resetText = 'Resets ' + $reset.ToLocalTime().ToString('ddd d MMM, HH:mm')
                    $resetsAt = $reset.ToUniversalTime().ToString('o')
                }
                $pace = $window.pace
                $runsOut = Get-WidgetQuotaDate $pace.projectedExhaustedAt
                [pscustomobject]@{
                    Label = $label
                    Kind = if ($window.kind -is [string]) { $window.kind } else { '' }
                    Used = 100 - $remaining
                    Reset = $resetText
                    ResetsAt = $resetsAt
                    WindowSeconds = if ((Test-WidgetQuotaNumber $window.windowSeconds) -and $window.windowSeconds -gt 0) { $window.windowSeconds } else { 0 }
                    BurnMultiple = if ((Test-WidgetQuotaNumber $pace.burnMultiple) -and $pace.burnMultiple -ge 0) { $pace.burnMultiple } else { $null }
                    ElapsedPercent = if ((Test-WidgetQuotaNumber $pace.elapsedPercent) -and $pace.elapsedPercent -ge 0 -and $pace.elapsedPercent -le 100) { $pace.elapsedPercent } else { $null }
                    RunsOutAt = if ($runsOut) { $runsOut.ToUniversalTime().ToString('o') } else { '' }
                    PaceStatus = if ($pace.status -is [string] -and $pace.status -in @('ahead','behind','on_pace')) { $pace.status.ToLowerInvariant() } else { '' }
                    Confidence = if ($pace.projectionConfidence -is [string]) { $pace.projectionConfidence } else { '' }
                }
            }
        )
        $credits = $provider.credits
        $creditText = if ($credits.unlimited -is [bool] -and $credits.unlimited) { 'Unlimited' }
            elseif (Test-WidgetQuotaNumber $credits.remaining) {
                $unit = if ($credits.unit -is [string] -and $credits.unit.Trim()) { $credits.unit } else { 'credits' }
                [string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0} {1}', $credits.remaining, $unit)
            } else { '' }
        $status = if (!$windows.Count) {
            if ($signIn) { 'Sign in to read usage' }
            elseif ($provider.state.status -eq 'program_missing') { 'Provider app not found' }
            elseif ($creditText -and $provider.state.status -eq 'fresh') { 'Current' }
            else { 'Usage unavailable' }
        } elseif ($provider.state.stale -eq $true -or $provider.state.status -ne 'fresh' -or $signIn) {
            if ($signIn) { 'Stale / sign in again' } else { 'Stale or unverified reading' }
        } else { 'Current' }

        $refreshed = Get-WidgetQuotaDate $provider.state.refreshedAt
        [pscustomobject]@{
            Name = $script:Providers[$id]
            Status = $status
            Windows = $windows
            Plan = if ($provider.plan -is [string]) { $provider.plan } else { '' }
            Source = if ($provider.source -is [string]) { $provider.source } else { '' }
            RefreshedAt = if ($refreshed) { $refreshed.ToUniversalTime().ToString('o') } else { '' }
            Credits = $creditText
        }
    }
}

function ConvertFrom-WidgetQuotaJson([string]$Json) {
    $cards = ConvertFrom-Json -InputObject $Json -ErrorAction Stop
    if ($cards -isnot [array] -or $cards.Count -ne $script:Providers.Count) {
        throw 'Invalid reader output'
    }
    $cards
}
