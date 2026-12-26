$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/quota.ps1"
function Assert-Widget($Condition, $Message) {
    if (!$Condition) { throw $Message }
}

$fixture = '{"providers":[{"provider":"codex","state":{"status":"fresh"},"windows":[{"id":"five_hour","kind":"session","percentRemaining":81.5,"resetsAt":"2026-12-02T03:16:01Z"},{"id":"weekly","kind":"weekly","percentRemaining":100},{"id":"missing","percentRemaining":null}]},{"provider":"claude","state":{"status":"stale","stale":true,"authStatus":"expired_refreshable"},"windows":[{"id":"seven_day","percentRemaining":86}]},{"provider":"agy","state":{"status":"fresh"},"windows":[{"id":"gemini_5h","percentRemaining":90},{"id":"claude_gpt_5h","percentRemaining":40}]}]}' | ConvertFrom-Json
$fixture.providers[1].windows[0] | Add-Member -NotePropertyName resetsAt -NotePropertyValue '1970-01-01T00:00:00.000Z'
$cards = @(ConvertTo-WidgetQuota $fixture)
$cards = @(ConvertFrom-WidgetQuotaJson (ConvertTo-Json -InputObject $cards -Depth 5))
Assert-Widget ($cards.Count -eq 4) 'Expected all four subscriptions'
Assert-Widget ($cards[0].Windows.Count -eq 2) 'Missing percentages must be omitted'
Assert-Widget ($cards[0].Windows[0].Kind -eq 'session' -and $cards[0].Windows[1].Kind -eq 'weekly') 'Expected distinct session and weekly window kinds'
Assert-Widget ($cards[0].Windows[0].Used -eq 18.5) 'Expected percentage used'
Assert-Widget ($cards[0].Windows[0].Reset -like 'Resets *') 'Expected a reset time'
Assert-Widget ($cards[0].Windows[0].ResetsAt -ceq '2026-12-02T03:16:01.0000000+00:00') 'Expected an ISO UTC reset time'
Assert-Widget ($cards[0].Windows[1].Used -eq 0) 'Expected real zero usage'
Assert-Widget ($cards[0].Windows[1].ResetsAt -ceq '' -and $cards[0].Windows[1].Reset -eq 'Reset time unavailable') 'Expected no reset when the timestamp is missing'
Assert-Widget ($cards[1].Windows[0].ResetsAt -ceq '' -and $cards[1].Windows[0].Reset -eq 'Reset time unavailable') 'Expected no reset for the 1970 sentinel'
Assert-Widget ($cards[1].Status -eq 'Stale / sign in again') 'Expected sign-in status'
Assert-Widget ($cards[2].Windows[0].Label -ne $cards[2].Windows[1].Label) 'Expected distinct Antigravity pools'
$agy = $fixture.providers | Where-Object provider -eq agy
$agy.windows = @(
    [pscustomobject]@{ id = 'claude_gpt_weekly'; kind = 'weekly'; percentRemaining = 20 }
    [pscustomobject]@{ id = 'gemini_weekly'; kind = 'weekly'; percentRemaining = 30 }
) + $agy.windows
$ordered = @(ConvertTo-WidgetQuota $fixture)[2].Windows
Assert-Widget (($ordered.Used -join ',') -eq '10,70,60,80') 'Antigravity must keep each reading together and list 5-hour before weekly in each group'
Assert-Widget ($cards[3].Status -eq 'Usage unavailable' -and !$cards[3].Windows.Count) 'Missing provider must have no bars'
'Widget fixture checks passed.'

# OpenCode's sign-in file is redirected for the providers that read it, and only for them.
. "$PSScriptRoot/../scripts/lib/orchestra.ps1"
$sandbox = Join-Path ([IO.Path]::GetTempPath()) ("QuotaDesk-opencode-{0}" -f [Guid]::NewGuid())
$saved = $env:USERPROFILE, $env:LOCALAPPDATA, $env:XDG_DATA_HOME, $env:ORCH_TOOLS_DIR
try {
    $null = New-Item -ItemType Directory -Force "$sandbox\home\.local\share\opencode", "$sandbox\local"
    $env:USERPROFILE = "$sandbox\home"; $env:LOCALAPPDATA = "$sandbox\local"; $env:ORCH_TOOLS_DIR = $sandbox
    Remove-Item Env:XDG_DATA_HOME -ErrorAction SilentlyContinue
    Assert-Widget (!(Get-OpenCodeDataHome)) 'No redirect without an OpenCode sign-in file'
    [IO.File]::WriteAllText("$sandbox\home\.local\share\opencode\auth.json", '{}')
    Assert-Widget ((Get-OpenCodeDataHome) -eq "$sandbox\home\.local\share") 'Expected the OpenCode data folder'
    # A stand-in reader that reports which data folder each requested provider saw.
    [IO.File]::WriteAllText("$sandbox\reader.ps1", '$rows = foreach ($id in $args[2] -split ",") { @{ provider = $id; seen = [string]$env:XDG_DATA_HOME } }; @{ providers = @($rows) } | ConvertTo-Json -Depth 4')
    $shell = (Get-Process -Id $PID).Path
    function Invoke-Stub { & $shell -NoProfile -ExecutionPolicy Bypass -File "$sandbox\reader.ps1" @args }
    $reading = Get-QuotaReading @('codex', 'opencode-go', 'devin', 'zai') 'Invoke-Stub' 'reader'
    $seen = @{}; foreach ($row in $reading.providers) { $seen[$row.provider] = $row.seen }
    Assert-Widget ($seen.Count -eq 4) 'Expected one merged reading'
    Assert-Widget ($seen['codex'] -eq '' -and $seen['devin'] -eq '') 'Other providers must keep their own data folder'
    Assert-Widget ($seen['opencode-go'] -eq "$sandbox\home\.local\share" -and $seen['zai'] -eq $seen['opencode-go']) 'OpenCode readers must see the sign-in folder'
    Assert-Widget (!$env:XDG_DATA_HOME) 'The redirect must not stay set'
    $only = Get-QuotaReading @('opencode-go') 'Invoke-Stub' 'reader'
    Assert-Widget (@($only.providers).Count -eq 1 -and $only.providers[0].seen) 'OpenCode alone must be redirected'
    foreach ($reply in 'not json', '{"schemaVersion":5}') {
        $stub = 'if ($args[2] -eq "opencode-go") { Get-Content "$PSScriptRoot\reply.txt" -Raw } else { Get-Content "$PSScriptRoot\codex.json" -Raw }'
        [IO.File]::WriteAllText("$sandbox\reader.ps1", $stub)
        [IO.File]::WriteAllText("$sandbox\reply.txt", $reply)
        [IO.File]::WriteAllText("$sandbox\codex.json", '{"providers":[{"provider":"codex"}]}')
        $kept = Get-QuotaReading @('codex', 'opencode-go') 'Invoke-Stub' 'reader'
        Assert-Widget (@($kept.providers).Count -eq 1 -and $kept.providers[0].provider -eq 'codex') 'A failed OpenCode read must keep the other readings'
        Assert-Widget (!$env:XDG_DATA_HOME) 'The redirect must not stay set after a failure'
    }
    [IO.File]::WriteAllText("$sandbox\reader.ps1", '@{ providers = @(@{ provider = "agy"; seen = [string]$env:AGY_CLI_DISABLE_AUTO_UPDATE }) } | ConvertTo-Json -Depth 4')
    $quiet = Get-QuotaReading @('agy') 'Invoke-Stub' 'reader'
    Assert-Widget ($quiet.providers[0].seen -eq 'true') 'The reading must not let agy start its updater'
    Assert-Widget ($env:AGY_CLI_DISABLE_AUTO_UPDATE -ne 'true') 'The updater setting must not stay set'
    $null = New-Item -ItemType Directory -Force "$sandbox\local\opencode"
    [IO.File]::WriteAllText("$sandbox\local\opencode\auth.json", '{}')
    Assert-Widget (!(Get-OpenCodeDataHome)) 'A file the reader already finds needs no redirect'
} finally {
    $env:USERPROFILE, $env:LOCALAPPDATA, $env:XDG_DATA_HOME, $env:ORCH_TOOLS_DIR = $saved
    Remove-Item -LiteralPath $sandbox -Recurse -Force -ErrorAction SilentlyContinue
}
'OpenCode sign-in folder checks passed.'

. "$PSScriptRoot/QuotaTools.ps1"
function New-TestProcess($Name, $Path, $CommandLine) {
    [pscustomobject]@{ Name = $Name; ExecutablePath = $Path; CommandLine = $CommandLine }
}
$desktop = @(
    New-TestProcess 'claude.exe' 'C:\Program Files\WindowsApps\Claude_1.0_x64__abc\app\Claude.exe' ''
    New-TestProcess 'claude.exe' 'C:\Users\a\AppData\Local\Claude-Data\claude_abc\claude-code\2.0.0\claude.exe' ''
    New-TestProcess 'node.exe' 'C:\node\node.exe' 'node server.js'
)
Assert-Widget (!(Test-ClaudeCliRunning $desktop)) 'The desktop app must not block a renewal'
Assert-Widget (!(Test-ClaudeCliRunning @())) 'No processes must not block a renewal'
Assert-Widget (Test-ClaudeCliRunning ($desktop + (New-TestProcess 'claude.exe' 'C:\Users\a\.local\bin\claude.exe' ''))) 'A command-line session blocks a renewal'
Assert-Widget (Test-ClaudeCliRunning @(New-TestProcess 'node.exe' 'C:\node\node.exe' 'node C:\npm\node_modules\@anthropic-ai\claude-code\cli.js')) 'An npm session blocks a renewal'

function New-ExpiredReading {
    '{"providers":[{"provider":"codex","state":{"status":"fresh"},"windows":[]},{"provider":"claude","state":{"status":"unavailable","stale":true,"authStatus":"expired_refreshable"},"windows":[{"id":"seven_day","percentRemaining":43}]}]}' | ConvertFrom-Json
}
$script:renewals = 0
$script:cliRunning = $false
$script:renewalWorks = $true
function Test-ClaudeCliRunning { $script:cliRunning }
function Invoke-ClaudeSignInRenewal { $script:renewals++; $script:renewalWorks }
function Get-QuotaReading { '{"providers":[{"provider":"claude","state":{"status":"fresh"},"windows":[{"id":"seven_day","percentRemaining":40}]}]}' | ConvertFrom-Json }
function Get-ClaudeCard($Reading) { ConvertTo-WidgetQuota $Reading | Where-Object Name -eq 'Claude' }

$renewed = Update-ClaudeReading (New-ExpiredReading)
Assert-Widget ($script:renewals -eq 1 -and (Get-ClaudeCard $renewed).Status -eq 'Current') 'An expired token must be renewed and read again'
Assert-Widget (@($renewed.providers).Count -eq 2) 'The other readings must be kept'
$null = Update-ClaudeReading $renewed
Assert-Widget ($script:renewals -eq 1) 'A current token needs no renewal'
$script:cliRunning = $true
$waiting = Update-ClaudeReading (New-ExpiredReading)
Assert-Widget ($script:renewals -eq 1 -and (Get-ClaudeCard $waiting).Status -eq 'Stale or unverified reading') 'An open session must not be raced or ask for a sign-in'
$script:cliRunning = $false
$script:renewalWorks = $false
$failed = Update-ClaudeReading (New-ExpiredReading)
Assert-Widget ((Get-ClaudeCard $failed).Status -eq 'Stale / sign in again') 'A failed renewal must offer sign-in'
Assert-Widget ($null -eq (Update-ClaudeReading $null)) 'A failed reading stays empty'
'Claude sign-in renewal checks passed.'

. "$PSScriptRoot/update.ps1" -DefineOnly
Assert-Widget (Test-NewerVersion 'v0.3.0' '0.2.9') 'A higher release is an update'
Assert-Widget (!(Test-NewerVersion 'v0.2.9' "0.2.9`r`n")) 'The installed release is not an update'
Assert-Widget (!(Test-NewerVersion 'v0.2.0' '0.2.9')) 'An older release is not an update'
Assert-Widget (!(Test-NewerVersion 'nightly' '0.2.9')) 'A tag that is not a version is ignored'
$file = [IO.Path]::GetTempFileName()
try {
    [IO.File]::WriteAllText($file, 'setup')
    $hash = (Get-FileHash -LiteralPath $file).Hash.ToLowerInvariant()
    Assert-Widget (Test-Checksum $file "$hash  QuotaDesk-x64-Setup.exe`n") 'A matching checksum is accepted'
    Assert-Widget (!(Test-Checksum $file ('0' * 64))) 'A wrong checksum is refused'
    Assert-Widget (!(Test-Checksum $file 'not a checksum')) 'A malformed checksum is refused'
} finally { Remove-Item -LiteralPath $file -Force }
'Update checks passed.'

$localAppData = $env:LOCALAPPDATA
$env:LOCALAPPDATA = Join-Path ([IO.Path]::GetTempPath()) ("QuotaDesk-status-{0}" -f [Guid]::NewGuid())
try {
    $statusReads = @{ Count = 0 }
    function Invoke-RestMethod { $statusReads.Count++; throw 'No network in tests.' }
    $options = Join-Path $env:LOCALAPPDATA 'OrchestraWidget/view-options.json'
    $null = New-Item -ItemType Directory -Force (Split-Path -Parent $options)
    $null = & "$PSScriptRoot/status.ps1"
    Assert-Widget ($statusReads.Count -eq 3) 'Status pages are read by default'
    [IO.File]::WriteAllText($options, '{"mini":true,"providerStatus":null}')
    $null = & "$PSScriptRoot/status.ps1"
    Assert-Widget ($statusReads.Count -eq 6) 'Status pages are read when the choice was never made'
    [IO.File]::WriteAllText($options, '{"mini":true,"providerStatus":false}')
    Assert-Widget ((& "$PSScriptRoot/status.ps1") -ceq '{}') 'Switched-off status checks report nothing'
    Assert-Widget ($statusReads.Count -eq 6) 'Switched-off status checks must not contact the status pages'
} finally {
    Remove-Item -LiteralPath Function:\Invoke-RestMethod
    Remove-Item -LiteralPath $env:LOCALAPPDATA -Recurse -Force -ErrorAction SilentlyContinue
    $env:LOCALAPPDATA = $localAppData
}
'Provider status checks passed.'

$localAppData = $env:LOCALAPPDATA
$env:LOCALAPPDATA = Join-Path ([IO.Path]::GetTempPath()) ("QuotaDesk-choices-{0}" -f [Guid]::NewGuid())
try {
    $choices = "$PSScriptRoot/../installer/Setup-Choices.ps1"
    $options = Join-Path $env:LOCALAPPDATA 'OrchestraWidget/view-options.json'
    & $choices
    Assert-Widget ($LASTEXITCODE -eq 13) 'Setup offers both choices as on at first'
    & $choices -Updates 1 -Incidents 1
    Assert-Widget ($LASTEXITCODE -eq 0 -and !(Test-Path -LiteralPath $options)) 'Setup writes nothing when nothing changed'
    & $choices -Updates 0 -Incidents 1
    Assert-Widget ($LASTEXITCODE -eq 0 -and (Get-Content -LiteralPath $options -Raw | ConvertFrom-Json).autoUpdate -eq $false) 'Setup saves switched-off updates'
    & $choices
    Assert-Widget ($LASTEXITCODE -eq 12) 'Setup shows the saved choice again'
    [IO.File]::WriteAllText($options, '{"mini":true,"taskbar":true,"autoUpdate":false}')
    & $choices -Updates 1 -Incidents 0
    $saved = Get-Content -LiteralPath $options -Raw | ConvertFrom-Json
    Assert-Widget ($saved.mini -and $saved.taskbar -and $saved.autoUpdate -and $saved.providerStatus -eq $false) 'Setup keeps the other Desktop settings'
    [IO.File]::WriteAllText($options, 'damaged')
    & $choices -Updates 0 -Incidents 0
    & $choices
    Assert-Widget ($LASTEXITCODE -eq 10) 'Setup replaces a damaged file'
} finally {
    Remove-Item -LiteralPath $env:LOCALAPPDATA -Recurse -Force -ErrorAction SilentlyContinue
    $env:LOCALAPPDATA = $localAppData
}
'Setup choice checks passed.'

$testKey = 'HKCU:\Software\QuotaDeskStartupTest'
try {
    . "$PSScriptRoot/startup.ps1" -Key $testKey
    if (Get-Startup) { throw 'Startup must default to off.' }
    Set-Startup $true 'C:\Apps\Quota Desk.exe'
    if (!(Get-Startup) -or (Get-ItemProperty "$testKey\Run").'Quota Desk' -ne '"C:\Apps\Quota Desk.exe"') { throw 'Startup was not added.' }
    $null = New-Item -Path "$testKey\Explorer\StartupApproved\Run" -Force
    $null = New-ItemProperty -Path "$testKey\Explorer\StartupApproved\Run" -Name 'Quota Desk' -Value ([byte[]](3,0,0,0)) -PropertyType Binary
    if (Get-Startup) { throw 'A Task Manager veto was ignored.' }
    Set-Startup $true 'C:\Apps\Quota Desk.exe'
    if (!(Get-Startup)) { throw 'Turning startup on did not clear the veto.' }
    Set-Startup $false
    if (Get-Startup) { throw 'Startup was not removed.' }
} finally {
    Remove-Item -Path $testKey -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Output 'Startup checks passed.'
