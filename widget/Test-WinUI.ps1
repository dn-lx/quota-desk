param([string]$OutputDirectory = (Join-Path $PSScriptRoot '../.orchestra/winui-previews'), [string]$Executable)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/Launch.ps1" -DefineOnly
$app = if ($Executable) { (Resolve-Path -LiteralPath $Executable).Path } else { Get-QuotaDeskInterfacePath winui }
if (!$app) { throw 'Build Quota Desk for WinUI using Publish-WinUI.ps1 before running this check.' }
$folder = (New-Item -ItemType Directory -Force $OutputDirectory).FullName
$report = Join-Path $folder 'passed.txt'
if (Test-Path -LiteralPath $report) { Remove-Item -LiteralPath $report }
$process = Start-Process -FilePath $app -ArgumentList ('"{0}" --preview-all "{1}"' -f $PSScriptRoot, $folder) -PassThru
if (!$process.WaitForExit(60000)) {
    $process.Kill()
    throw 'The preview run timed out'
}
if ($process.ExitCode -ne 0 -or !(Test-Path -LiteralPath $report)) {
    $log = Join-Path $env:LOCALAPPDATA 'OrchestraWidget/winui-error.log'
    if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log }
    throw "WinUI preview check failed (exit $($process.ExitCode))"
}
Get-Content -LiteralPath $report
