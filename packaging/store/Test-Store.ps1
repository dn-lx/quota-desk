param([Parameter(Mandatory)][string]$Package)
# Installs the Store package, uses it the way a person would and removes it. Only for throwaway build machines:
# it trusts a test certificate and replaces the settings of Quota Desk.
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true') { throw 'Run this on a GitHub build machine only.' }
$Package = (Resolve-Path -LiteralPath $Package).Path
$data = Join-Path $env:LOCALAPPDATA 'OrchestraWidget'
$agy = Join-Path $env:LOCALAPPDATA 'agy\bin'
$agyData = Join-Path $env:LOCALAPPDATA 'agy-test'
$run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$failures = 0
$started = Get-Date
Add-Type -Namespace QuotaDeskTest -Name Window -MemberDefinition @'
[DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string windowClass, string title);
[DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr window);
[DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, int id);
[DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);
[DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern int GetPackageFamilyName(IntPtr process, ref uint length, System.Text.StringBuilder name);
public static bool Visible(string title) { return IsWindowVisible(FindWindow(null, title)); }
public static string Family(int id)
{
    IntPtr process = OpenProcess(0x1000, false, id);
    try
    {
        uint length = 256;
        var name = new System.Text.StringBuilder(256);
        return GetPackageFamilyName(process, ref length, name) == 0 ? name.ToString() : "";
    }
    finally { CloseHandle(process); }
}
'@

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
[ComImport, Guid("2e941141-7f97-4756-ba1d-9decde894a3d"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IApplicationActivationManager
{
    [PreserveSig] int ActivateApplication([MarshalAs(UnmanagedType.LPWStr)] string id, [MarshalAs(UnmanagedType.LPWStr)] string arguments, int options, out uint process);
}
public static class QuotaDeskStart
{
    // The call the Start menu makes. It reports why a start failed.
    public static uint Start(string id)
    {
        var manager = (IApplicationActivationManager)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("45BA127D-10A8-46EA-8AB7-56EA9078943C")));
        uint process;
        Marshal.ThrowExceptionForHR(manager.ActivateApplication(id, null, 0, out process));
        return process;
    }
}
'@

function Test-Step([string]$Name, [scriptblock]$Check) {
    try {
        $detail = & $Check
        "PASS  $Name$(if ($detail) { "  ($detail)" })"
    } catch {
        $script:failures++
        "FAIL  $Name"
        "::error title=Store - ${Name}::$($_.Exception.Message -replace '\r?\n', ' ')"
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
function Get-Script([string]$Name) {
    Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" | Where-Object { $_.CommandLine -like "*$Name*" }
}
function Start-FromMenu { $null = [QuotaDeskStart]::Start("$($app.PackageFamilyName)!QuotaDesk") }
function Show-Diagnosis {
    '--- Started and ended programs'
    Get-WinEvent -FilterHashtable @{ LogName = 'Security'; Id = 4688, 4689; StartTime = $started } -ErrorAction SilentlyContinue |
        Sort-Object TimeCreated | ForEach-Object {
            $fields = @{}
            ([xml]$_.ToXml()).Event.EventData.Data | ForEach-Object { $fields[$_.Name] = $_.'#text' }
            if ("$($fields.NewProcessName)$($fields.ProcessName)$($fields.CommandLine)" -match 'quota|powershell|WerFault|conhost') {
                $time = $_.TimeCreated.ToString('HH:mm:ss.fff')
                if ($_.Id -eq 4688) { "$time start $($fields.NewProcessId) by $($fields.ParentProcessName) $($fields.ProcessId): $($fields.CommandLine)" }
                else { "$time end   $($fields.ProcessId) $($fields.ProcessName) status $($fields.Status)" }
            }
        } | Select-Object -First 60
    '--- Programs'
    Get-CimInstance Win32_Process | Where-Object { $_.Name -match 'quota|webview|powershell|node|explorer|cmd' } |
        ForEach-Object { "$($_.Name) $($_.ProcessId) parent $($_.ParentProcessId): $($_.CommandLine)" }
    foreach ($log in 'Microsoft-Windows-AppModel-Runtime/Admin', 'Microsoft-Windows-TWinUI/Operational', 'Application') {
        "--- $log"
        Get-WinEvent -FilterHashtable @{ LogName = $log; StartTime = $started; Level = 1, 2, 3 } -MaxEvents 8 -ErrorAction SilentlyContinue |
            ForEach-Object { "$($_.TimeCreated) $($_.Id) $($_.Message -replace '\s+', ' ')" }
    }
}
function Read-Snapshot { try { Get-Content -LiteralPath "$data\usage-snapshot.json" -Raw | ConvertFrom-Json } catch {} }
# Runs commands as Quota Desk's own scripts run: inside the package.
function Invoke-Inside([string]$Commands) {
    $answer = Join-Path $env:RUNNER_TEMP ([Guid]::NewGuid().ToString('N') + '.txt')
    $file = "$answer.ps1"
    "try { `$result = & { $Commands } | Out-String } catch { `$result = 'ERROR ' + `$_ }; [IO.File]::WriteAllText('$answer', `$result)" |
        Set-Content -LiteralPath $file -Encoding UTF8
    Invoke-CommandInDesktopPackage -PackageFamilyName $app.PackageFamilyName -AppId QuotaDesk -PreventBreakaway `
        -Command "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Args "-NoProfile -STA -ExecutionPolicy Bypass -File `"$file`""
    Assert-That (Wait-Until 90 { Test-Path -LiteralPath $answer }) 'No answer from inside the package.'
    Start-Sleep -Milliseconds 500
    $text = (Get-Content -LiteralPath $answer -Raw)
    Assert-That ($text -notlike 'ERROR *') $text
    "$text".Trim()
}

$windows = Get-CimInstance Win32_OperatingSystem
"$($windows.Caption) build $($windows.BuildNumber)"
$unlock = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock'
$null = New-Item -Path $unlock -Force
Set-ItemProperty -Path $unlock -Name AllowDevelopmentWithoutDevLicense -Value 1 -Type DWord

$null = auditpol /set /subcategory:"{0CCE922B-69AE-11D9-BED3-505054503030}" /success:enable
$null = auditpol /set /subcategory:"{0CCE922C-69AE-11D9-BED3-505054503030}" /success:enable
$null = New-Item -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System\Audit' -Force
Set-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System\Audit' -Name ProcessCreationIncludeCmdLine_Enabled -Value 1 -Type DWord
$certificate = New-SelfSignedCertificate -Type Custom -Subject 'CN=Quota Desk Test' -KeyUsage DigitalSignature -CertStoreLocation Cert:\CurrentUser\My `
    -TextExtension '2.5.29.37={text}1.3.6.1.5.5.7.3.3', '2.5.29.19={text}'
$public = Join-Path $env:RUNNER_TEMP 'store-test.cer'
$null = Export-Certificate -Cert $certificate -FilePath $public
$null = Import-Certificate -FilePath $public -CertStoreLocation Cert:\LocalMachine\TrustedPeople
$signTool = Get-ChildItem -Path "${env:ProgramFiles(x86)}/Windows Kits/10/bin/10.*/x64/signtool.exe" | Select-Object -Last 1
$signed = Join-Path $env:RUNNER_TEMP 'QuotaDesk-test.msix'
Copy-Item -LiteralPath $Package -Destination $signed -Force
& $signTool.FullName sign /fd SHA256 /sha1 $certificate.Thumbprint $signed | Out-Host
if ($LASTEXITCODE) { throw 'Signing for the test failed.' }

# A stand-in for Antigravity's program that saves a file, as a program does when it renews a sign-in.
$null = New-Item -ItemType Directory -Force $agy, $agyData
Set-Content -LiteralPath "$agyData\existing.txt" -Value 'old' -Encoding ASCII
Set-Content -LiteralPath "$agy\reply.json" -Encoding ASCII -Value '{"status":"SUCCESS","command":{"data":{"groups":[{"buckets":[{"id":"gemini-weekly","remaining_fraction":0.4,"reset_time":"2099-01-01T00:00:00Z"}]}]}}}'
Set-Content -LiteralPath "$agy\agy.cmd" -Encoding ASCII -Value '@echo off', 'echo new>"%LOCALAPPDATA%\agy-test\created.txt"',
    'echo new>"%LOCALAPPDATA%\agy-test\existing.txt"', 'if "%*"=="usage --json" type "%~dp0reply.json"'
Remove-Item -LiteralPath $data -Recurse -Force -ErrorAction SilentlyContinue

Test-Step 'Install' {
    Add-AppxPackage -Path $signed
    $script:app = Get-AppxPackage -Name 'dn-lx.QuotaDesk.Test'
    Assert-That $app 'Windows did not register the package.'
    "$($app.Version), $($app.InstallLocation)"
}
if (!$app) { exit 1 }
$inside = $app.InstallLocation

Test-Step 'First start from the Start menu opens Settings' {
    Start-FromMenu
    Assert-That (Wait-Until 90 { [QuotaDeskTest.Window]::Visible('Set up Quota Desk') }) 'The Settings window did not open.'
}
if ($failures) {
    Show-Diagnosis
    '--- The launch script inside the package'
    Test-Step 'Launch script' { Invoke-Inside "& '$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe' -NoProfile -STA -ExecutionPolicy Bypass -File '$inside\widget\Launch.ps1' 2>&1; `$LASTEXITCODE" }
    '--- The launcher outside the package'
    Test-Step 'Launcher' { $p = Start-Process "$inside\Quota Desk.exe" -PassThru; Start-Sleep 8; Get-Script 'widget' | ForEach-Object CommandLine }
    exit 1
}
Test-Step 'First reading asks the provider programs and saves its result' {
    $snapshot = Wait-Until 90 { Read-Snapshot }
    Assert-That $snapshot 'No reading was saved.'
    $card = $snapshot.Cards | Where-Object Name -eq 'Antigravity'
    Assert-That ($card.Status -eq 'Current' -and $card.Windows[0].Used -eq 60) "Antigravity: $($card.Status)"
    ($snapshot.Cards | ForEach-Object { "$($_.Name): $($_.Status)" }) -join '; '
}
Test-Step 'What a provider program saves is visible outside the package' {
    Assert-That (Test-Path -LiteralPath "$agyData\created.txt") 'A new file stayed inside the package.'
    Assert-That ((Get-Content -LiteralPath "$agyData\existing.txt" -Raw).Trim() -eq 'new') 'A changed file stayed inside the package.'
}
Get-Script 'Settings.ps1' | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

Test-Step 'Widget, tray icon and mini widget start and stay open' {
    $null = New-Item -ItemType Directory -Force $data
    '{"interface":"tauri","x":40,"y":40,"topmost":true,"style":"Paper","providers":["Antigravity","Claude","Codex / ChatGPT","GitHub Copilot"]}' |
        Set-Content -LiteralPath "$data\position.json" -Encoding ASCII
    '{"mini":true,"taskbar":false}' | Set-Content -LiteralPath "$data\view-options.json" -Encoding ASCII
    Start-FromMenu
    $widget = Wait-Until 90 { Get-Process quota-desk -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1 }
    Assert-That $widget 'The widget window did not open.'
    Assert-That ([QuotaDeskTest.Window]::Family($widget.Id) -eq $app.PackageFamilyName) 'The widget does not run inside the package.'
    Assert-That (Wait-Until 30 { Get-CimInstance Win32_Process -Filter "Name = 'msedgewebview2.exe' and ParentProcessId = $($widget.Id)" }) 'WebView2 did not start.'
    Assert-That (Wait-Until 30 { Get-Script 'Companion.ps1' }) 'The tray icon and mini widget did not start.'
    Start-Sleep -Seconds 15
    Assert-That (!$widget.HasExited) 'The widget closed by itself.'
    Assert-That (Get-Script 'Companion.ps1') 'The tray icon and mini widget closed by themselves.'
}
Test-Step 'Opening it again from the Start menu keeps it running' {
    Start-FromMenu
    Start-Sleep -Seconds 15
    Assert-That (Get-Process quota-desk -ErrorAction SilentlyContinue) 'The widget closed.'
    "$(@(Get-Process quota-desk).Count) widget, $(@(Get-Process 'Quota Desk').Count) launchers"
}
Test-Step 'The widget refreshes its reading by itself' {
    $since = [DateTimeOffset]::UtcNow
    $snapshot = Wait-Until 120 { $now = Read-Snapshot; if ($now -and [DateTimeOffset]$now.CheckedAt -gt $since) { $now } }
    Assert-That $snapshot 'No newer reading was saved.'
    ($snapshot.Cards | ForEach-Object { "$($_.Name): $($_.Status)" }) -join '; '
}
if ($failures) { Show-Diagnosis }
Test-Step 'Token reader works' {
    $text = Invoke-Inside "& '$inside\widget\tokens.ps1' -Provider codex"
    $null = $text | ConvertFrom-Json
}
Test-Step 'The updater leaves a Store copy alone' {
    $text = Invoke-Inside "& '$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe' -NoProfile -ExecutionPolicy Bypass -File '$inside\widget\update.ps1'"
    Assert-That (($text | ConvertFrom-Json).Updating -eq '') $text
    Assert-That (!(Test-Path -LiteralPath "$data\update")) 'It downloaded something.'
}
Test-Step 'Settings load without the update choice' {
    Invoke-Inside "& '$inside\widget\Settings.ps1' -SmokeTest"
}
Test-Step 'Start with Windows can be switched on and off' {
    $text = Invoke-Inside ". '$inside\widget\startup.ps1'; Get-Startup; Set-Startup `$true; Get-Startup; Set-Startup `$false; Get-Startup"
    Assert-That (($text -split '\s+') -join ',' -eq 'False,True,False') "Got $text"
    Assert-That (!(Get-ItemProperty -Path $run -Name 'Quota Desk' -ErrorAction SilentlyContinue)) 'It used the registry entry of the normal setup.'
}
Test-Step 'Uninstall closes and removes Quota Desk' {
    Remove-AppxPackage -Package $app.PackageFullName
    Assert-That (!(Get-AppxPackage -Name 'dn-lx.QuotaDesk.Test')) 'The package is still registered.'
    Assert-That (Wait-Until 30 { !(Get-Process quota-desk -ErrorAction SilentlyContinue) }) 'The widget still runs.'
    Assert-That (Wait-Until 30 { !(Get-Script 'Companion.ps1') }) 'The tray icon still runs.'
}
if ($failures) { "$failures failed."; exit 1 }
'All Store package checks passed.'
