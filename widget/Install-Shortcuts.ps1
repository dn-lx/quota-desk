$ErrorActionPreference = 'Stop'
$launcherFolder = Join-Path $env:LOCALAPPDATA 'QuotaDesk/Launcher'
$launcher = Join-Path $launcherFolder 'Quota Desk.exe'
$icon = Join-Path $PSScriptRoot 'tauri/src-tauri/icons/icon.ico'
$script = Join-Path $PSScriptRoot 'Launch.ps1'
$source = Join-Path $PSScriptRoot 'ShortcutLauncher.cs'
$compiler = Join-Path ([Runtime.InteropServices.RuntimeEnvironment]::GetRuntimeDirectory()) 'csc.exe'

$shell = New-Object -ComObject WScript.Shell
$shortcuts = foreach ($folder in @('DesktopDirectory', 'Programs')) {
    $directory = [Environment]::GetFolderPath($folder)
    if (!$directory) { throw "Windows did not provide a location for $folder." }
    $path = Join-Path $directory 'Quota Desk.lnk'
    $shortcut = $shell.CreateShortcut($path)
    if ((Test-Path -LiteralPath $path) -and $shortcut.TargetPath -ne $launcher) {
        throw "A different shortcut already uses the name Quota Desk in $directory."
    }
    $shortcut
}

$null = New-Item -ItemType Directory -Force $launcherFolder
$stagedLauncher = Join-Path $launcherFolder ("launcher-{0}.exe" -f [Guid]::NewGuid())
try {
    & $compiler /nologo /target:winexe /reference:System.Windows.Forms.dll "/win32icon:$icon" "/out:$stagedLauncher" $source
    if ($LASTEXITCODE -ne 0) { throw 'Could not build the Quota Desk shortcut launcher.' }
    Move-Item -LiteralPath $stagedLauncher -Destination $launcher -Force
} finally {
    if (Test-Path -LiteralPath $stagedLauncher) { Remove-Item -LiteralPath $stagedLauncher }
}
[IO.File]::WriteAllText((Join-Path $launcherFolder 'widget-path.txt'), $script)
foreach ($shortcut in $shortcuts) {
    $shortcut.TargetPath = $launcher
    $shortcut.WorkingDirectory = $PSScriptRoot
    $shortcut.IconLocation = "$launcher,0"
    $shortcut.Description = 'Open Quota Desk'
    $shortcut.Save()
}
Write-Output 'Created Quota Desk shortcuts on the desktop and in Start.'
