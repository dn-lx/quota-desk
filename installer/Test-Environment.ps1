param(
    [Parameter(Mandatory)][string]$Setup,
    [Parameter(Mandatory)][ValidateSet('Fresh', 'Choices', 'Folder', 'Upgrade', 'Updater', 'Offline', 'OldWindows')][string]$Scenario
)
# Uses Quota Desk the way a person would, in one kind of environment. Only for throwaway build machines:
# it installs and removes the real product, replaces its settings and stops its programs.
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true') { throw 'Run this on a GitHub build machine only.' }
$Setup = (Resolve-Path -LiteralPath $Setup).Path
$powershell = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell/v1.0/powershell.exe'
$directory = Join-Path $env:LOCALAPPDATA 'Programs\Quota Desk'
$data = Join-Path $env:LOCALAPPDATA 'OrchestraWidget'
$entry = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\Quota Desk'
$run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$failures = 0
# Settings stays off the taskbar, so Windows reports no main window for its process.
Add-Type -Namespace QuotaDeskTest -Name Window -MemberDefinition @'
[DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string windowClass, string title);
[DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr window);
[DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr window, uint message, IntPtr first, IntPtr second);
[DllImport("user32.dll")] static extern bool PostMessage(IntPtr window, uint message, IntPtr first, IntPtr second);
public static bool Checked(int window) { return SendMessage((IntPtr)window, 0xF0, IntPtr.Zero, IntPtr.Zero) == (IntPtr)1; }
public static void Click(int window) { PostMessage((IntPtr)window, 0xF5, IntPtr.Zero, IntPtr.Zero); }
public static bool Visible(string title) { return IsWindowVisible(FindWindow(null, title)); }
'@

# Every check runs, so one build shows all problems at once.
function Test-Step([string]$Name, [scriptblock]$Check) {
    try {
        $detail = & $Check
        "PASS  $Name$(if ($detail) { "  ($detail)" })"
    } catch {
        $script:failures++
        "FAIL  $Name"
        "::error title=$Scenario - ${Name}::$($_.Exception.Message -replace '\r?\n', ' ')"
    }
}
function Assert-That($Condition, [string]$Message) { if (!$Condition) { throw $Message } }
function Wait-Until([int]$Seconds, [scriptblock]$Condition) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    do {
        $value = & $Condition
        if ($value) { return $value }
        Start-Sleep -Milliseconds 500
    } while ($timer.Elapsed.TotalSeconds -lt $Seconds)
}
function Invoke-Setup([string]$File, [string]$Arguments = '/S') {
    $process = Start-Process -FilePath $File -ArgumentList $Arguments -PassThru
    $null = $process.Handle
    if (!$process.WaitForExit(300000)) { $process.Kill(); throw "$File did not finish." }
    $process.ExitCode
}
function Get-Version { (Get-Content -LiteralPath "$directory\widget\version.txt" -Raw).Trim() }
function Get-Script([string]$Name) {
    Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" | Where-Object { $_.CommandLine -like "*$Name*" }
}
# The same command line the widget uses for its readers.
function Read-Script([string]$Name, [string[]]$Arguments = @()) {
    $output = & $powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$directory\widget\$Name" @Arguments
    Assert-That ($LASTEXITCODE -eq 0) "$Name ended with code $LASTEXITCODE."
    $text = $output -join "`n"
    try { $null = $text | ConvertFrom-Json } catch { throw "$Name did not return JSON: $text" }
    $text
}
function Save-Settings {
    $null = New-Item -ItemType Directory -Force $data
    '{"interface":"tauri","x":40,"y":40,"topmost":true,"style":"Paper","providers":["Claude","Codex / ChatGPT"]}' |
        Set-Content -LiteralPath "$data\position.json" -Encoding ASCII
    '{"mini":true,"taskbar":false,"autoUpdate":false}' | Set-Content -LiteralPath "$data\view-options.json" -Encoding ASCII
}
function Assert-Settings {
    $position = Get-Content -LiteralPath "$data\position.json" -Raw | ConvertFrom-Json
    $views = Get-Content -LiteralPath "$data\view-options.json" -Raw | ConvertFrom-Json
    Assert-That ($position.style -eq 'Paper' -and $position.topmost -and $position.providers.Count -eq 2) 'The widget settings changed.'
    Assert-That ($views.mini -and $views.autoUpdate -eq $false) 'The Desktop settings changed.'
}
function Test-Running {
    $widget = Wait-Until 60 { Get-Process quota-desk -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1 }
    Assert-That $widget 'The widget window did not open.'
    Assert-That (Wait-Until 30 { Get-CimInstance Win32_Process -Filter "Name = 'msedgewebview2.exe' and ParentProcessId = $($widget.Id)" }) 'WebView2 did not start.'
    Assert-That (Wait-Until 30 { Get-Script 'Companion.ps1' }) 'The tray icon and mini widget did not start.'
    Start-Sleep -Seconds 10
    Assert-That (!$widget.HasExited) 'The widget closed by itself.'
    Assert-That (Get-Script 'Companion.ps1') 'The tray icon and mini widget closed by themselves.'
}

function Test-FirstStart {
    Test-Step 'First start opens Settings' {
        Remove-Item -LiteralPath $data -Recurse -Force -ErrorAction SilentlyContinue
        Start-Process -FilePath "$directory\Quota Desk.exe"
        Assert-That (Wait-Until 60 { [QuotaDeskTest.Window]::Visible('Set up Quota Desk') }) 'The Settings window did not open.'
        Get-Script 'Settings.ps1' | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    }
}
function Test-Start {
    Test-Step 'Widget, tray icon and mini widget start and stay open' {
        Save-Settings
        Start-Process -FilePath "$directory\Quota Desk.exe"
        Test-Running
    }
}
function Test-Readers([switch]$Offline) {
    Test-Step 'Usage reader works without any sign-in' {
        $cards = Read-Script 'read.ps1' '-MaxAgeSeconds', '0' | ConvertFrom-Json
        Assert-That (@($cards).Count -eq 2) "Expected 2 providers, got $(@($cards).Count)."
        ($cards | ForEach-Object { "$($_.Name): $($_.Status)" }) -join '; '
    }
    Test-Step 'Token reader works without any history' { $null = Read-Script 'tokens.ps1' '-Provider', 'codex' }
    Test-Step 'Provider status' {
        $status = Read-Script 'status.ps1' | ConvertFrom-Json
        $names = @($status.PSObject.Properties | ForEach-Object { $_.Name })
        if ($Offline) { Assert-That ($names.Count -eq 0) 'Expected no status without internet.' }
        else { Assert-That ($names.Count -gt 0) 'No status page could be read.' }
        $names -join ', '
    }
    Test-Step 'Provider status can be switched off' {
        '{"mini":true,"providerStatus":false}' | Set-Content -LiteralPath "$data\view-options.json" -Encoding ASCII
        $text = Read-Script 'status.ps1'
        Save-Settings
        Assert-That ($text -eq '{}') "Got $text"
    }
    Test-Step 'Settings load' {
        $output = & $powershell -NoProfile -STA -ExecutionPolicy Bypass -File "$directory\widget\Settings.ps1" -SmokeTest 2>&1
        Assert-That ($LASTEXITCODE -eq 0) ($output -join ' ')
    }
}
function Test-Uninstall {
    Test-Step 'Uninstall removes everything while Quota Desk runs' {
        . "$PSScriptRoot/../widget/startup.ps1"
        Set-Startup $true "$directory\Quota Desk.exe"
        # Keeps the program file locked until the first round of deleting is over, as Windows sometimes does.
        $lock = [IO.File]::Open("$directory\editions\tauri\quota-desk.exe", 'Open', 'Read', 'Read')
        try {
            $code = Invoke-Setup "$directory\Uninstall.exe"
            $null = Wait-Until 60 { !(Test-Path -LiteralPath "$directory\runtime") }
            Start-Sleep -Seconds 2
        } finally { $lock.Dispose() }
        Assert-That ($code -eq 0) "The uninstaller ended with code $code."
        if (!(Wait-Until 60 { !(Test-Path -LiteralPath $directory) })) {
            $left = @(Get-ChildItem -LiteralPath $directory -Recurse -Force | ForEach-Object { $_.FullName.Substring($directory.Length) })
            $programs = @(Get-CimInstance Win32_Process | Where-Object { $_.Name -match 'quota|webview|powershell|node|setup|Un_' } |
                ForEach-Object { "$($_.Name) $($_.ProcessId) parent $($_.ParentProcessId)" })
            throw "Left behind: $($left.Count) items: $(($left | Select-Object -First 12) -join ', '). Running: $($programs -join ', ')"
        }
        Assert-That (!(Test-Path -LiteralPath $entry)) 'The entry in Windows settings was left behind.'
        Assert-That (!(Get-ItemProperty -Path $run -Name 'Quota Desk' -ErrorAction SilentlyContinue)) 'Start with Windows was left behind.'
        Assert-That (!(Get-Process quota-desk -ErrorAction SilentlyContinue)) 'The widget still runs.'
        Assert-That (!(Get-Script 'Companion.ps1')) 'The tray icon still runs.'
    }
}
function Install-Current([string]$Arguments = '/S') {
    Test-Step 'Install' {
        $code = Invoke-Setup $Setup $Arguments
        Assert-That ($code -eq 0) "Setup ended with code $code."
        Assert-That (Test-Path -LiteralPath "$directory\Quota Desk.exe") "Nothing was installed in $directory."
        Get-Version
    }
}

# Clicks through setup's windows. $Off names the choices to switch off on the privacy page.
function Invoke-SetupWindow([string[]]$Off, [hashtable]$Expected) {
    Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
    $process = Start-Process -FilePath $Setup -PassThru
    $null = $process.Handle
    function Find-Control([string]$Name, [int]$Seconds = 30) {
        $found = Wait-Until $Seconds {
            $process.Refresh()
            if ($process.HasExited -or $process.MainWindowHandle -eq 0) { return }
            [Windows.Automation.AutomationElement]::FromHandle($process.MainWindowHandle).FindAll([Windows.Automation.TreeScope]::Descendants,
                [Windows.Automation.Condition]::TrueCondition) |
                Where-Object { $_.Current.Name.Replace('&', '') -like $Name -and $_.Current.IsEnabled -and !$_.Current.IsOffscreen } | Select-Object -First 1
        }
        Assert-That $found "Setup does not show '$Name'."
        $found.Current.NativeWindowHandle
    }
    function Invoke-Button([string]$Name, [int]$Seconds = 30) {
        [QuotaDeskTest.Window]::Click((Find-Control $Name $Seconds))
    }
    try {
        Invoke-Button 'Next >'
        $null = Find-Control '*Read the privacy policy*'
        foreach ($name in 'Install updates automatically', 'Show provider incidents') {
            $checked = [QuotaDeskTest.Window]::Checked((Find-Control $name))
            Assert-That ($checked -eq $Expected[$name]) "'$name' is $(if ($checked) { 'on' } else { 'off' })."
            if ($Off -contains $name) {
                Invoke-Button $name
                Assert-That (Wait-Until 10 { ![QuotaDeskTest.Window]::Checked((Find-Control $name)) }) "'$name' stays on."
            }
        }
        Invoke-Button 'Next >'
        Invoke-Button 'Install'
        if ([QuotaDeskTest.Window]::Checked((Find-Control '*Run Quota Desk' 180))) { Invoke-Button '*Run Quota Desk' }
        Invoke-Button 'Finish'
        Assert-That ($process.WaitForExit(30000)) 'Setup did not close.'
        Assert-That ($process.ExitCode -eq 0) "Setup ended with code $($process.ExitCode)."
    } finally { if (!$process.HasExited) { $process.Kill() } }
}

$windows = Get-CimInstance Win32_OperatingSystem
"$($windows.Caption) build $($windows.BuildNumber), $env:PROCESSOR_ARCHITECTURE, $((Get-Culture).Name), $((Get-TimeZone).Id)"

switch ($Scenario) {
    'Fresh' {
        foreach ($test in 'test', 'test-details', 'test-companion') {
            Test-Step "widget/$test.ps1" {
                $output = & $powershell -NoProfile -STA -ExecutionPolicy Bypass -File "$PSScriptRoot/../widget/$test.ps1" 2>&1
                Assert-That ($LASTEXITCODE -eq 0) ($output -join ' ')
            }
        }
        Install-Current; Test-FirstStart; Test-Start; Test-Readers; Test-Uninstall
    }
    'Choices' {
        $names = 'Install updates automatically', 'Show provider incidents'
        Test-Step 'Setup shows the privacy page and saves its choices' {
            Remove-Item -LiteralPath $data -Recurse -Force -ErrorAction SilentlyContinue
            Invoke-SetupWindow $names @{ $names[0] = $true; $names[1] = $true }
            $views = Get-Content -LiteralPath "$data\view-options.json" -Raw | ConvertFrom-Json
            Assert-That ($views.autoUpdate -eq $false -and $views.providerStatus -eq $false) 'The choices were not saved.'
        }
        Test-FirstStart
        # The first start test begins without settings, so these are saved again.
        $null = New-Item -ItemType Directory -Force $data
        '{"mini":true,"autoUpdate":false}' | Set-Content -LiteralPath "$data\view-options.json" -Encoding ASCII
        Test-Step 'Setup shows earlier choices again and keeps the other settings' {
            Invoke-SetupWindow @($names[1]) @{ $names[0] = $false; $names[1] = $true }
            $views = Get-Content -LiteralPath "$data\view-options.json" -Raw | ConvertFrom-Json
            Assert-That ($views.mini -and $views.autoUpdate -eq $false -and $views.providerStatus -eq $false) 'The settings are wrong.'
        }
        Test-Step 'A silent update leaves the choices alone' {
            Assert-That ((Invoke-Setup $Setup) -eq 0) 'Setup failed.'
            $views = Get-Content -LiteralPath "$data\view-options.json" -Raw | ConvertFrom-Json
            Assert-That ($views.mini -and $views.autoUpdate -eq $false -and $views.providerStatus -eq $false) 'The settings changed.'
        }
        Test-Uninstall
    }
    'Folder' {
        # A Windows user name may hold accents, other alphabets, spaces and an apostrophe.
        $person = Join-Path $env:SystemDrive ("Zo$([char]0xEB) O'Neil & $([char]0x41B)$([char]0x438) $([char]0x674E)")
        $env:LOCALAPPDATA = (New-Item -ItemType Directory -Force "$person\AppData\Local").FullName
        $directory = Join-Path $env:LOCALAPPDATA 'Programs\Quota Desk'
        $data = Join-Path $env:LOCALAPPDATA 'OrchestraWidget'
        Install-Current "/S /D=$directory"; Test-FirstStart; Test-Start; Test-Readers; Test-Uninstall
    }
    'Upgrade' {
        $old = Join-Path $env:RUNNER_TEMP 'published.exe'
        Invoke-WebRequest 'https://github.com/dn-lx/quota-desk/releases/latest/download/QuotaDesk-x64-Setup.exe' -OutFile $old -UseBasicParsing
        Test-Step 'Install the published version' {
            $code = Invoke-Setup $old
            Assert-That ($code -eq 0) "Setup ended with code $code."
            Get-Version
        }
        Test-Start
        Install-Current
        Test-Step 'Upgrade keeps the settings' { Assert-Settings }
        Test-Step 'Upgrade keeps one icon' { Assert-That (@(Get-ChildItem -LiteralPath "$directory\icons").Count -eq 1) 'Old icons were left behind.' }
        Test-Start; Test-Readers; Test-Uninstall
    }
    'Updater' {
        Install-Current
        Test-Start
        Test-Step 'The updater installs the latest release and reopens Quota Desk' {
            '{"mini":true,"taskbar":false}' | Set-Content -LiteralPath "$data\view-options.json" -Encoding ASCII
            Set-Content -LiteralPath "$directory\widget\version.txt" -Value '0.0.1' -Encoding ASCII
            $before = (Get-Process quota-desk).Id
            $answer = Read-Script 'update.ps1' | ConvertFrom-Json
            Assert-That $answer.Updating 'No update was found.'
            Assert-That (Wait-Until 180 { (Test-Path -LiteralPath "$directory\widget\version.txt") -and (Get-Version) -eq $answer.Updating }) 'The new version was not installed.'
            Assert-That (Wait-Until 120 { Get-Process quota-desk -ErrorAction SilentlyContinue | Where-Object Id -ne $before }) 'Quota Desk did not reopen.'
            Test-Running
            $answer.Updating
        }
        Test-Step 'The updater leaves a current version alone' {
            Assert-That (!(Read-Script 'update.ps1' | ConvertFrom-Json).Updating) 'It wants to update again.'
        }
        # The published version cannot remove files that only this build has, so end on this build.
        Install-Current
        Test-Start
        Test-Uninstall
    }
    'Offline' {
        Install-Current
        foreach ($program in $powershell, "$directory\runtime\node.exe", "$directory\runtime\node_modules\@tokscale\cli-win32-x64-msvc\bin\tokscale.exe") {
            $null = New-NetFirewallRule -DisplayName 'Quota Desk offline test' -Direction Outbound -Action Block -Program ([IO.Path]::GetFullPath($program))
        }
        Set-NetFirewallProfile -All -Enabled True
        Test-FirstStart; Test-Start; Test-Readers -Offline
        Test-Step 'The updater fails quietly' {
            '{"mini":true}' | Set-Content -LiteralPath "$data\view-options.json" -Encoding ASCII
            $ErrorActionPreference = 'Continue'   # Its error text is expected here.
            $null = & $powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$directory\widget\update.ps1" 2>$null
            Assert-That ($LASTEXITCODE -ne 0) 'It reported success without internet.'
            Assert-That (Get-Process quota-desk -ErrorAction SilentlyContinue) 'The widget closed.'
        }
        Test-Uninstall
    }
    'OldWindows' {
        Test-Step 'Setup refuses Windows older than 11' {
            Assert-That ([int]$windows.BuildNumber -lt 22000) 'This machine is not an older Windows.'
            $code = Invoke-Setup $Setup
            Assert-That (!(Test-Path -LiteralPath $directory) -and !(Test-Path -LiteralPath $entry)) 'Setup installed files anyway.'
            Assert-That ($code -ne 0) 'Setup reported success.'
            "code $code"
        }
    }
}
if ($failures) { "$failures failed."; exit 1 }
"All $Scenario checks passed."
exit 0
