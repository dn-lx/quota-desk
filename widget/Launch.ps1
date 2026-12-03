$ErrorActionPreference = 'Stop'
$path = Join-Path $env:LOCALAPPDATA 'OrchestraWidget/position.json'
$interface = 'tauri'
try { $saved = Get-Content $path -Raw | ConvertFrom-Json; if ($saved.interface) { $interface = $saved.interface } } catch {}
switch ($interface) {
  tauri { $exe = Join-Path $PSScriptRoot '../.orchestra/widget-tauri/orchestra-quota.exe' }
  winui { $exe = Join-Path $PSScriptRoot '../.orchestra/widget-winui/QuotaNote.exe' }
  wpf { $exe = $null }
  default { throw 'Unknown widget interface' }
}
if ($exe -and (Test-Path $exe)) {
  Start-Process -FilePath $exe -ArgumentList ('"{0}"' -f $PSScriptRoot) -WindowStyle Hidden
} else {
  Start-Process -FilePath "$env:SystemRoot/System32/WindowsPowerShell/v1.0/powershell.exe" -ArgumentList ('-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}"' -f "$PSScriptRoot/Start-Wpf.ps1") -WindowStyle Hidden
}
