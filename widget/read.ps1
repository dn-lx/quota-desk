param([ValidateRange(0,300)][int]$MaxAgeSeconds = 20)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)

function Read-QuotaSnapshot($path, $key) {
    try {
        $snapshot = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
        if ($snapshot.Key -eq $key) { return $snapshot }
    } catch {}
}

function Get-QuotaAge($snapshot) {
    $stamp = if ($snapshot.AttemptedAt) { $snapshot.AttemptedAt } else { $snapshot.CheckedAt }
    $attempt = [DateTimeOffset]::MinValue
    if (![DateTimeOffset]::TryParse([string]$stamp, [ref]$attempt)) { return [double]::PositiveInfinity }
    return ([DateTimeOffset]::UtcNow - $attempt).TotalSeconds
}

function Restore-QuotaCard($card, $snapshot) {
    # One failed reading keeps that provider's last figures for a day, marked as out of date.
    if ($card.Status -ne 'Usage unavailable') { return $card }
    $before = $snapshot.Cards | Where-Object { $_.Name -eq $card.Name -and ($_.Windows -or $_.Credits) } | Select-Object -First 1
    $read = Get-WidgetQuotaDate $before.RefreshedAt
    if (!$read -or ([DateTimeOffset]::UtcNow - $read).TotalHours -gt 24) { return $card }
    $before.Status = 'Stale or unverified reading'
    return $before
}

function Add-QuotaHistory($folder, $cards) {
    # Thirty days of readings, so the details can show how each limit was used up. A line is added when
    # a figure changes and at least every 30 minutes, which keeps the file small.
    try {
        $path = Join-Path $folder 'history.jsonl'
        $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
        $last = @{}
        if (Test-Path -LiteralPath $path) {
            foreach ($line in @(Get-Content -LiteralPath $path -Tail 80)) {
                try { $entry = $line | ConvertFrom-Json; $last[[string]$entry.p] = $entry } catch {}
            }
        }
        $lines = @(foreach ($card in $cards) {
            if ($card.Status -ne 'Current' -or !$card.Windows) { continue }
            $values = [ordered]@{}
            foreach ($window in $card.Windows) { $values[[string]$window.Label] = [int][Math]::Round([double]$window.Used) }
            $before = $last[[string]$card.Name]
            if ($before -and ($now - [long]$before.t) -lt 1800 -and
                ($before.w | ConvertTo-Json -Compress) -eq ($values | ConvertTo-Json -Compress)) { continue }
            [ordered]@{ t = $now; p = [string]$card.Name; w = $values } | ConvertTo-Json -Compress -Depth 3
        })
        if ($lines.Count) { [IO.File]::AppendAllText($path, (($lines -join "`n") + "`n")) }
        if ((Get-Item -LiteralPath $path).Length -gt 1.5MB) {
            $since = $now - 30 * 86400
            $kept = @(Get-Content -LiteralPath $path | Where-Object { $_ -match '"t":(\d+)' -and [long]$Matches[1] -ge $since })
            $temp = "$path.tmp"
            [IO.File]::WriteAllText($temp, (($kept -join "`n") + "`n"))
            Move-Item -LiteralPath $temp -Destination $path -Force
        }
    } catch {}
}

try {
    . "$PSScriptRoot/quota.ps1"
    . "$PSScriptRoot/QuotaTools.ps1"
    Initialize-QuotaDeskPath
    # A key saved to the user environment after the widget started is picked up on the next reading.
    foreach ($variable in 'OPENCODE_API_KEY', 'MINIMAX_API_KEY', 'DEEPSEEK_API_KEY', 'OPENROUTER_API_KEY', 'ELEVENLABS_API_KEY', 'MOONSHOT_API_KEY') {
        if (![Environment]::GetEnvironmentVariable($variable)) {
            $saved = [Environment]::GetEnvironmentVariable($variable, 'User')
            if ($saved) { [Environment]::SetEnvironmentVariable($variable, $saved) }
        }
    }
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
    $folder = Split-Path -Parent $path
    $cache = Join-Path $folder 'usage-snapshot.json'
    $key = $script:Providers.Keys -join ','
    $snapshot = Read-QuotaSnapshot $cache $key
    if ((Get-QuotaAge $snapshot) -lt $MaxAgeSeconds) {
        ConvertTo-Json -InputObject @($snapshot.Cards) -Depth 5 -Compress
        exit 0
    }

    $mutex = [Threading.Mutex]::new($false, 'Local\QuotaDeskRead')
    $locked = $false
    try {
        try { $locked = $mutex.WaitOne([TimeSpan]::FromSeconds(50)) }
        catch [Threading.AbandonedMutexException] { $locked = $true }
        if (!$locked) { exit 1 }
        $snapshot = Read-QuotaSnapshot $cache $key
        if ((Get-QuotaAge $snapshot) -ge $MaxAgeSeconds) {
            $node = Get-QuotaDeskNode
            $reading = if ($node) { Get-UsageReading @($script:Providers.Keys) $node }
            $attemptedAt = [DateTimeOffset]::UtcNow.ToString('o')
            $checkedAt = $attemptedAt
            if ($reading -and $reading.providers) {
                $cards = @(ConvertTo-WidgetQuota $reading | ForEach-Object { Restore-QuotaCard $_ $snapshot })
            } elseif ($snapshot -and $node) {
                $cards = @($snapshot.Cards)
                $checkedAt = $snapshot.CheckedAt
                foreach ($card in $cards) {
                    if ($card.Status -eq 'Current') { $card.Status = 'Stale or unverified reading' }
                }
            } else {
                $cards = @(ConvertTo-WidgetQuota $null)
                if (!$node) { foreach ($card in $cards) { $card.Status = 'Node.js missing' } }
            }
            $snapshot = @{ Key = $key; CheckedAt = $checkedAt; AttemptedAt = $attemptedAt; Cards = $cards }
            $null = New-Item -ItemType Directory -Force $folder
            $temp = Join-Path $folder ('usage-{0}.tmp' -f [Guid]::NewGuid())
            try {
                [IO.File]::WriteAllText($temp, ($snapshot | ConvertTo-Json -Depth 7 -Compress))
                if (Test-Path -LiteralPath $cache) { [IO.File]::Replace($temp, $cache, [NullString]::Value) }
                else { [IO.File]::Move($temp, $cache) }
            } finally { Remove-Item -LiteralPath $temp -ErrorAction SilentlyContinue }
            if ($reading -and $reading.providers) { Add-QuotaHistory $folder $cards }
        }
        ConvertTo-Json -InputObject @($snapshot.Cards) -Depth 5 -Compress
    } finally {
        if ($locked) { $mutex.ReleaseMutex() }
        $mutex.Dispose()
    }
} catch {
    exit 1
}
