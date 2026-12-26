param([Parameter(Mandatory)][string]$Setup, [string]$Product = 'Quota Desk')
# Installs, starts and removes Quota Desk without any window or question, as WinGet and the updater do.
# For build machines and spare Windows profiles: it refuses to touch an existing copy.
$ErrorActionPreference = 'Stop'
$directory = Join-Path $env:LOCALAPPDATA "Programs\$Product"
$entry = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\$Product"
$shortcut = Join-Path ([Environment]::GetFolderPath('Programs')) "$Product.lnk"
function Assert-Setup($Condition, $Message) { if (!$Condition) { throw $Message } }
function Invoke-Silent([string]$File) {
    $process = Start-Process -FilePath $File -ArgumentList '/S' -PassThru
    $null = $process.Handle   # Keeps the exit code readable after the process ends.
    if (!$process.WaitForExit(300000)) { $process.Kill(); throw "$File did not finish. A silent run must not wait for an answer." }
    Assert-Setup ($process.ExitCode -eq 0) "$File ended with code $($process.ExitCode)."
}

# A message box without a silent answer would stop an unattended install.
$boxes = @(Select-String -LiteralPath "$PSScriptRoot/Setup.nsi" -Pattern '^\s*MessageBox')
Assert-Setup ($boxes.Count -and !($boxes | Where-Object Line -notmatch '/SD ')) 'Every MessageBox in Setup.nsi needs an /SD answer.'

Assert-Setup (!(Test-Path -LiteralPath $directory) -and !(Test-Path -LiteralPath $entry)) "$Product is already installed here."
Invoke-Silent (Resolve-Path -LiteralPath $Setup).Path
foreach ($file in 'Quota Desk.exe', 'Uninstall.exe', 'LICENSE', 'editions\tauri\quota-desk.exe', 'widget\update.ps1', 'widget\installed.marker',
    'runtime\node.exe', 'runtime\LICENSE', 'runtime\TokScale-LICENSE.txt', 'runtime\node_modules\quota-axi\LICENSE') {
    Assert-Setup (Test-Path -LiteralPath (Join-Path $directory $file)) "Setup did not install $file."
}
$installed = Get-ItemProperty -LiteralPath $entry
$version = (Get-Content -LiteralPath (Join-Path $directory 'widget\version.txt') -Raw).Trim()
Assert-Setup ($installed.DisplayVersion -eq $version) 'The version in Windows does not match the installed files.'
foreach ($file in $Setup, "$directory\Quota Desk.exe", "$directory\Uninstall.exe", "$directory\editions\tauri\quota-desk.exe") {
    $info = (Get-Item -LiteralPath $file).VersionInfo
    Assert-Setup ("$($info.ProductVersion)".Trim() -eq $version -and "$($info.ProductName)".Trim() -like 'Quota Desk*') "$file says $($info.ProductName) $($info.ProductVersion), not Quota Desk $version."
}
Assert-Setup ($installed.QuietUninstallString -eq "`"$directory\Uninstall.exe`" /S") 'The silent uninstall command is missing.'
Assert-Setup (Test-Path -LiteralPath $shortcut) 'The Start menu shortcut is missing.'

$widget = Start-Process -FilePath (Join-Path $directory 'editions\tauri\quota-desk.exe') -ArgumentList "`"$directory\widget`"" -PassThru
Start-Sleep -Seconds 10
Assert-Setup (!$widget.HasExited) 'The installed widget closed right after it started.'

# Installing over a running copy is what an update does.
Invoke-Silent (Resolve-Path -LiteralPath $Setup).Path
Assert-Setup ($widget.WaitForExit(5000)) 'Setup did not close the running widget.'

Invoke-Silent (Join-Path $directory 'Uninstall.exe')
# The uninstaller continues from a temporary copy, so its files disappear a moment later.
$timeout = [Diagnostics.Stopwatch]::StartNew()
while ((Test-Path -LiteralPath $directory) -and $timeout.Elapsed.TotalSeconds -lt 60) { Start-Sleep -Milliseconds 500 }
Assert-Setup (!(Test-Path -LiteralPath $directory)) "Files were left behind: $((Get-ChildItem -LiteralPath $directory -Recurse -File -ErrorAction SilentlyContinue | Select-Object -First 5 -ExpandProperty FullName) -join ', ')"
Assert-Setup (!(Test-Path -LiteralPath $entry)) 'The entry in Windows settings was left behind.'
Assert-Setup (!(Test-Path -LiteralPath $shortcut)) 'The Start menu shortcut was left behind.'
"Silent install, start, update and uninstall passed for $Product $version."
