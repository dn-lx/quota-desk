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
& "$PSScriptRoot/Start-Wpf.ps1" -SmokeTest
'Widget fixture and Windows launch checks passed.'
