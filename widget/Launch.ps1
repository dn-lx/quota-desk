param([string]$Interface, [switch]$DefineOnly)

function Get-QuotaDeskInterfacePath {
  param([string]$InterfaceId = 'tauri')
  $candidates = @('../editions/tauri/quota-desk.exe', '../.orchestra/widget-tauri/quota-desk.exe', '../.orchestra/widget-tauri/orchestra-quota.exe')
  foreach ($candidate in $candidates) {
    $path = Join-Path $PSScriptRoot $candidate
    if (Test-Path -LiteralPath $path -PathType Leaf) { return (Resolve-Path -LiteralPath $path).Path }
  }
}

if ($DefineOnly) { return }
$ErrorActionPreference = 'Stop'
$powershell = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell/v1.0/powershell.exe'
$folder = Join-Path $env:LOCALAPPDATA 'OrchestraWidget'
$prefs = Join-Path $folder 'position.json'
if (!$Interface) {
  if (!(Test-Path -LiteralPath $prefs) -and (Test-Path -LiteralPath "$PSScriptRoot/installed.marker")) {
    Start-Process -FilePath $powershell -ArgumentList ('-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -FirstRun' -f "$PSScriptRoot/Settings.ps1") -WindowStyle Hidden
    return
  }
}
# Older preferences may name the removed winui or wpf editions; Tauri is the only widget.
$app = Get-QuotaDeskInterfacePath 'tauri'
if (!$app) { throw 'The Quota Desk widget is missing. Reinstall Quota Desk.' }
Start-Process -FilePath $app -ArgumentList ('"{0}"' -f $PSScriptRoot) -WindowStyle Hidden
try {
  $views = Get-Content -LiteralPath (Join-Path $folder 'view-options.json') -Raw | ConvertFrom-Json
  if ($views.mini -or $views.tray) {
    Start-Process -FilePath $powershell -ArgumentList ('-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}"' -f "$PSScriptRoot/Companion.ps1") -WindowStyle Hidden
  }
} catch {}
