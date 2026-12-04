param([ValidateSet('tauri','winui','wpf')][string]$Interface, [switch]$DefineOnly)

function Get-QuotaDeskInterfacePath {
  param([Parameter(Mandatory)][ValidateSet('tauri','winui','wpf')][string]$InterfaceId)
  $candidates = switch ($InterfaceId) {
    tauri { '../editions/tauri/quota-desk.exe'; '../.orchestra/widget-tauri/quota-desk.exe'; '../.orchestra/widget-tauri/orchestra-quota.exe' }
    winui { '../editions/winui/QuotaDesk.exe'; '../.orchestra/widget-winui/QuotaDesk.exe'; '../.orchestra/widget-winui/QuotaNote.exe' }
    wpf { 'Start-Wpf.ps1' }
  }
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
  try { $Interface = (Get-Content -LiteralPath $prefs -Raw | ConvertFrom-Json).interface } catch {}
  if ($Interface -notin @('tauri','winui','wpf')) { $Interface = 'tauri' }
}
$app = Get-QuotaDeskInterfacePath $Interface
if (!$app) { $app = Get-QuotaDeskInterfacePath wpf }
if (!$app) { throw 'Reinstall Quota Desk to restore the WPF launcher.' }

if ($app.EndsWith('.ps1', [StringComparison]::OrdinalIgnoreCase)) {
  Start-Process -FilePath $powershell -ArgumentList ('-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}"' -f $app) -WindowStyle Hidden
} else {
  Start-Process -FilePath $app -ArgumentList ('"{0}"' -f $PSScriptRoot) -WindowStyle Hidden
}
try {
  $views = Get-Content -LiteralPath (Join-Path $folder 'view-options.json') -Raw | ConvertFrom-Json
  if ($views.mini -or $views.tray) {
    Start-Process -FilePath $powershell -ArgumentList ('-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}"' -f "$PSScriptRoot/Companion.ps1") -WindowStyle Hidden
  }
} catch {}
