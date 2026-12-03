param([string]$Dotnet)
$ErrorActionPreference = 'Stop'
if (!$Dotnet) {
    $localSdk = Join-Path $env:LOCALAPPDATA 'orch-tools/widget-dotnet/dotnet.exe'
    if (Test-Path -LiteralPath $localSdk) { $Dotnet = $localSdk }
    else { $Dotnet = (Get-Command dotnet -ErrorAction Stop).Source }
}
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
$destination = Join-Path $PSScriptRoot '../.orchestra/widget-winui'
& $Dotnet publish "$PSScriptRoot/winui/QuotaNote.csproj" -c Release -o $destination
exit $LASTEXITCODE
