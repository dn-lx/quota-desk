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
                if (($remaining -isnot [ValueType]) -or ($remaining -is [bool]) -or
                    [double]::IsNaN($remaining) -or $remaining -lt 0 -or $remaining -gt 100) { continue }

                $label = $script:WindowNames[[string]$window.id]
                if (!$label) { $label = [string]$window.label }
                if (!$label) { $label = ([string]$window.id -replace '[_-]', ' ').Trim() }
                if (!$label) { $label = 'Usage' }

                $reset = [DateTimeOffset]::MinValue
                $resetText = 'Reset time unavailable'
                $resetsAt = ''
                if ([DateTimeOffset]::TryParse([string]$window.resetsAt,
                        [Globalization.CultureInfo]::InvariantCulture,
                        [Globalization.DateTimeStyles]::AssumeLocal, [ref]$reset) -and $reset.Year -gt 1971) {
                    $resetText = 'Resets ' + $reset.ToLocalTime().ToString('ddd d MMM, HH:mm')
                    $resetsAt = $reset.ToUniversalTime().ToString('o')
                }
                [pscustomobject]@{ Label = $label; Kind = [string]$window.kind; Used = 100 - $remaining; Reset = $resetText; ResetsAt = $resetsAt }
            }
        )
        $status = if (!$windows.Count) {
            if ($signIn) { 'Sign in to read usage' } else { 'Usage unavailable' }
        } elseif ($provider.state.stale -eq $true -or $provider.state.status -ne 'fresh' -or $signIn) {
            if ($signIn) { 'Stale / sign in again' } else { 'Stale or unverified reading' }
        } else { 'Current' }

        [pscustomobject]@{ Name = $script:Providers[$id]; Status = $status; Windows = $windows }
    }
}

function ConvertFrom-WidgetQuotaJson([string]$Json) {
    $cards = ConvertFrom-Json -InputObject $Json -ErrorAction Stop
    if ($cards -isnot [array] -or $cards.Count -ne $script:Providers.Count) {
        throw 'Invalid reader output'
    }
    $cards
}
