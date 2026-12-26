param([string]$Destination = (Join-Path $PSScriptRoot '../.orchestra/tools'), [switch]$NodeOnly)
# Downloads the pinned build tools and checks them against the checksums below. Change a version and its checksum together.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$tools = @(
    # Checksum: https://nodejs.org/en/blog/release/v22.24.0
    @{ Folder = 'node-v22.24.0-win-x64'; Url = 'https://nodejs.org/dist/v22.24.0/node-v22.24.0-win-x64.zip'
        Sha256 = '4263b6f719b291ceec663d4416100e745429f3981e76eb97d362409e635e3366' }
    # The copy of NSIS that Tauri publishes for its own installers, because SourceForge downloads are not stable enough for a build.
    @{ Folder = 'nsis-3.13'; Url = 'https://github.com/tauri-apps/binary-releases/releases/download/nsis-3.13/nsis-3.13.zip'
        Sha256 = 'ba63dffc4410ee89193e1cb5a41989991bd77c61068da17e3156d136b7b0b3d8' }
)
if ($NodeOnly) { $tools = $tools[0..0] }
$null = New-Item -ItemType Directory -Force $Destination
$Destination = (Resolve-Path -LiteralPath $Destination).Path
foreach ($tool in $tools) {
    if (Test-Path -LiteralPath (Join-Path $Destination $tool.Folder)) { continue }
    $archive = Join-Path $Destination ($tool.Folder + '.zip')
    Invoke-WebRequest -Uri $tool.Url -OutFile $archive -UseBasicParsing
    if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne $tool.Sha256) {
        Remove-Item -LiteralPath $archive -Force
        throw "$($tool.Url) does not match its checksum."
    }
    Expand-Archive -LiteralPath $archive -DestinationPath $Destination
    Remove-Item -LiteralPath $archive -Force
}
$result = @{ Node = Join-Path $Destination $tools[0].Folder }
if (!$NodeOnly) {
    # Microsoft replaces this file without a version, so Build-Installer.ps1 checks its signature instead.
    $webView = Join-Path $Destination 'MicrosoftEdgeWebview2Setup.exe'
    Invoke-WebRequest -Uri 'https://go.microsoft.com/fwlink/p/?LinkId=2124703' -OutFile $webView -UseBasicParsing
    $result.MakeNsis = Join-Path $Destination "$($tools[1].Folder)\makensis.exe"
    $result.WebView = $webView
}
[pscustomobject]$result
