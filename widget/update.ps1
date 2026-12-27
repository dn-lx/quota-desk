param([switch]$DefineOnly)
# Installs a newer Quota Desk release from GitHub. Only an installed copy updates itself.
# The checksum comes from the same release, so it catches a damaged download, not a hostile one.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$repository = 'dn-lx/quota-desk'
$setupName = 'QuotaDesk-x64-Setup.exe'

function Test-NewerVersion([string]$Tag, [string]$Current) {
    $latest = $null
    $installed = $null
    [version]::TryParse($Tag.TrimStart('v'), [ref]$latest) -and
        [version]::TryParse($Current.Trim(), [ref]$installed) -and $latest -gt $installed
}

function Test-Checksum([string]$File, [string]$ChecksumText) {
    $expected = ($ChecksumText.Trim() -split '\s+')[0]
    $expected -match '^[0-9a-fA-F]{64}$' -and (Get-FileHash -LiteralPath $File -Algorithm SHA256).Hash -eq $expected
}

if ($DefineOnly) { return }

function Write-Result([string]$Updating) {
    [Console]::WriteLine((ConvertTo-Json @{ Updating = $Updating } -Compress))
}

# The Microsoft Store updates its own copies.
if (Test-Path -LiteralPath "$PSScriptRoot/store.marker") { Write-Result ''; exit 0 }
$folder = Join-Path $env:LOCALAPPDATA 'OrchestraWidget'
$versionFile = Join-Path $PSScriptRoot 'version.txt'
if (!(Test-Path -LiteralPath "$PSScriptRoot/installed.marker") -or !(Test-Path -LiteralPath $versionFile)) { Write-Result ''; exit 0 }
try {
    $options = Get-Content -LiteralPath (Join-Path $folder 'view-options.json') -Raw | ConvertFrom-Json
    if ($options.autoUpdate -eq $false) { Write-Result ''; exit 0 }
} catch {}

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = 'SilentlyContinue'
$headers = @{ 'User-Agent' = 'QuotaDesk'; Accept = 'application/vnd.github+json' }
$release = Invoke-RestMethod -Uri "https://api.github.com/repos/$repository/releases/latest" -Headers $headers -TimeoutSec 30
$tag = [string]$release.tag_name
if (!(Test-NewerVersion $tag (Get-Content -LiteralPath $versionFile -Raw))) { Write-Result ''; exit 0 }

# A release that fails to install is tried once a day, not on every start.
$state = Join-Path $folder 'update-attempt.txt'
if ((Test-Path -LiteralPath $state) -and (Get-Content -LiteralPath $state -Raw).Trim() -eq $tag -and
    ((Get-Date) - (Get-Item -LiteralPath $state).LastWriteTime).TotalHours -lt 24) { Write-Result ''; exit 0 }

$download = Join-Path $folder 'update'
$null = New-Item -ItemType Directory -Force $download
$setup = Join-Path $download $setupName
$base = "https://github.com/$repository/releases/download/$tag"
Invoke-WebRequest -Uri "$base/$setupName" -OutFile $setup -UseBasicParsing -TimeoutSec 100
Invoke-WebRequest -Uri "$base/$setupName.sha256" -OutFile "$setup.sha256" -UseBasicParsing -TimeoutSec 30
if (!(Test-Checksum $setup (Get-Content -LiteralPath "$setup.sha256" -Raw))) {
    Remove-Item -LiteralPath $setup -Force
    throw 'The downloaded update does not match its checksum.'
}
Set-Content -LiteralPath $state -Value $tag -Encoding ASCII

# Setup closes Quota Desk, this script included, so a separate process installs and reopens it.
$app = Join-Path (Split-Path -Parent $PSScriptRoot) 'Quota Desk.exe'
$command = "Start-Process -FilePath '{0}' -ArgumentList '/S' -Wait; Start-Process -FilePath '{1}'" -f $setup.Replace("'", "''"), $app.Replace("'", "''")
Write-Result $tag.TrimStart('v')
Start-Process -FilePath (Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell/v1.0/powershell.exe') `
    -ArgumentList "-NoProfile -WindowStyle Hidden -Command `"$command`"" -WindowStyle Hidden
