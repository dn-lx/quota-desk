$ErrorActionPreference = 'Stop'
& "$PSScriptRoot/Companion.ps1" -DefineOnly

function Assert-Companion($Condition, $Message) {
    if (!$Condition) { throw $Message }
}

$serializer = [Web.Script.Serialization.JavaScriptSerializer]::new()
$fixture = @'
{"Cards":[
  {"Name":"Codex","Windows":[{"Label":"5-hour session","Kind":"session","Used":51},{"Label":"Weekly","Kind":"WEEKLY","Used":21}]},
  {"Name":"Antigravity","Windows":[{"Kind":"weekly","Used":21},{"Kind":"Weekly","Used":33},{"Kind":"session","Used":100}]},
  {"Name":"Copilot","Windows":[{"Kind":"monthly","Used":14},{"Kind":"monthly","Used":62}]},
  {"Name":"No data","Windows":[]}
]}
'@
$snapshot = $serializer.Deserialize($fixture, [QuotaDesk.Companion+Snapshot])
Assert-Companion ([QuotaDesk.Companion]::SelectReading($snapshot.Cards[0].Windows).Used -eq 21) 'Weekly must take precedence over a higher 5-hour limit.'
Assert-Companion ([QuotaDesk.Companion]::SelectReading($snapshot.Cards[1].Windows).Used -eq 33) 'The highest weekly usage must win.'
Assert-Companion ([QuotaDesk.Companion]::SelectReading($snapshot.Cards[2].Windows).Used -eq 62) 'Without weekly readings, the highest usage must win.'
Assert-Companion ($null -eq [QuotaDesk.Companion]::SelectReading($snapshot.Cards[3].Windows)) 'An empty list must have no selected reading.'
Assert-Companion ($null -eq [QuotaDesk.Companion]::SelectReading($null)) 'Missing windows must have no selected reading.'

$pools = $serializer.Deserialize(@'
{"Cards":[{"Name":"Antigravity","Windows":[
  {"Label":"Gemini / 5-hour","Kind":"session","Used":8},{"Label":"Gemini / weekly","Kind":"weekly","Used":3},
  {"Label":"Claude and GPT / 5-hour","Kind":"session","Used":0},{"Label":"Claude and GPT / weekly","Kind":"weekly","Used":61}]},
 {"Name":"Antigravity","Windows":[{"Label":"Claude and GPT / weekly","Kind":"weekly","Used":61}]}]}
'@, [QuotaDesk.Companion+Snapshot])
$gemini = [QuotaDesk.Companion]::CompactReadings('Antigravity', $pools.Cards[0].Windows)
Assert-Companion ($gemini.Count -eq 2 -and [QuotaDesk.Companion]::SelectReading($gemini).Used -eq 3) 'Antigravity must show Gemini quota only.'
Assert-Companion ([QuotaDesk.Companion]::CompactReadings('Antigravity', $pools.Cards[1].Windows).Count -eq 0) 'Without a Gemini reading, Antigravity must show none.'
Assert-Companion ([QuotaDesk.Companion]::CompactReadings('Claude', $pools.Cards[0].Windows).Count -eq 4) 'Other providers must keep every reading.'

$screen = [Drawing.Rectangle]::FromLTRB(0, 0, 1920, 1080)
$taskbar = [Drawing.Rectangle]::FromLTRB(0, 1032, 1920, 1080)
$notification = [Drawing.Rectangle]::FromLTRB(1641, 1032, 1920, 1080)
$size = [Drawing.Size]::new(220, 40)
$position = [QuotaDesk.Companion]::TaskbarPosition($taskbar, $notification, $size, $screen)
Assert-Companion ($null -ne $position) 'Expected to dock on the horizontal taskbar.'
$placed = [Drawing.Rectangle]::new($position, $size)
Assert-Companion ($taskbar.Contains($placed) -and $placed.Right -le 1641 -and $placed.Top -eq 1036) 'Expected a centred strip just before the notification area.'
$vertical = [Drawing.Rectangle]::FromLTRB(1872, 0, 1920, 1080)
$verticalNotification = [Drawing.Rectangle]::FromLTRB(1872, 900, 1920, 1080)
Assert-Companion ($null -eq [QuotaDesk.Companion]::TaskbarPosition($vertical, $verticalNotification, $size, $screen)) 'A vertical taskbar must fall back to floating.'
Assert-Companion ($null -eq [QuotaDesk.Companion]::TaskbarPosition($taskbar, [Drawing.Rectangle]::Empty, $size, $screen)) 'A missing notification area must fall back to floating.'
$offscreen = [Drawing.Rectangle]::FromLTRB(0, 1078, 1920, 1126)
$offscreenNotification = [Drawing.Rectangle]::FromLTRB(1641, 1078, 1920, 1126)
Assert-Companion ($null -eq [QuotaDesk.Companion]::TaskbarPosition($offscreen, $offscreenNotification, $size, $screen)) 'An off-screen taskbar must have no visible dock position.'

$legacy = $serializer.Deserialize('{"mini":true,"tray":false}', [QuotaDesk.Companion+Options])
Assert-Companion (!$legacy.taskbar) 'Older view options must default taskbar placement to off.'
$options = $serializer.Deserialize('{"mini":true,"taskbar":true,"autoUpdate":false,"providerStatus":false}', [QuotaDesk.Companion+Options])
$options.mini = !$options.mini
$roundTrip = $serializer.Deserialize($serializer.Serialize($options), [QuotaDesk.Companion+Options])
Assert-Companion (!$roundTrip.mini -and $roundTrip.taskbar) 'Toggling mini must preserve the taskbar preference.'
Assert-Companion ($roundTrip.autoUpdate -eq $false -and $roundTrip.providerStatus -eq $false) 'Toggling mini must keep the choices made in Settings.'
# The raised widget goes back only when the user turns to another program.
$left = { param($foreground, $pressedOn, $hadFocus) [QuotaDesk.Companion]::LeftWidget(10, 20, $foreground, $pressedOn, $hadFocus) }
Assert-Companion (!(& $left 10 10 $true)) 'Using the widget must keep it on top.'
Assert-Companion (!(& $left 20 10 $true) -and !(& $left 0 10 $true)) 'The mini widget or a passing focus change must keep it on top.'
Assert-Companion (& $left 30 10 $true) 'Focus on another program must send the widget back.'
Assert-Companion (!(& $left 30 10 $false) -and !(& $left 30 20 $false)) 'Without focus, clicks on the widgets must keep it on top.'
Assert-Companion (& $left 30 30 $false) 'Without focus, a click elsewhere must send the widget back.'
'Companion checks passed.'
