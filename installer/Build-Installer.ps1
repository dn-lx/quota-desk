param(
    [Parameter(Mandatory)][string]$MakeNsis,
    [Parameter(Mandatory)][string]$WebViewBootstrapper,
    [Parameter(Mandatory)][string]$NodeDistribution,
    [string]$WinUiDirectory,
    [string]$Version = '0.2.1',
    [switch]$TestIdentity,
    [switch]$Sign
)
$ErrorActionPreference = 'Stop'
$WebViewBootstrapper = (Resolve-Path -LiteralPath $WebViewBootstrapper).Path
if ($Version -notmatch '^\d+\.\d+\.\d+$') { throw 'Version must contain three numeric components.' }
$root = Split-Path -Parent $PSScriptRoot
if (!$WinUiDirectory) { $WinUiDirectory = Join-Path $root '.orchestra/widget-winui' }
$output = Join-Path $root '.orchestra/release'
$stage = Join-Path $output ('stage-' + [Guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Force $stage
$sig = Get-AuthenticodeSignature -FilePath $WebViewBootstrapper
if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation') {
    throw 'Use an Authenticode-verified Microsoft WebView2 bootstrapper.'
}
$node = Join-Path $NodeDistribution 'node.exe'
$nodeVersion = & $node -p 'process.versions.node'
if ($LASTEXITCODE -or [version]$nodeVersion -lt [version]'22.19.0') { throw 'Provide a Node.js Windows x64 distribution at version 22.19 or newer.' }

$widget = Join-Path $stage 'widget'
$tauri = Join-Path $stage 'editions/tauri'
$winui = Join-Path $stage 'editions/winui'
$runtime = Join-Path $stage 'runtime'
$libraries = Join-Path $stage 'scripts/lib'
$iconDir = Join-Path $widget 'tauri/src-tauri/icons'
$null = New-Item -ItemType Directory -Force $widget,$tauri,$winui,$runtime,$libraries,$iconDir
$scripts = @('Launch.ps1','Settings.ps1','Settings.xaml','Start-Wpf.ps1','Companion.ps1','Companion.cs',
    'QuotaTools.ps1','Open-ProviderSignIn.ps1','read.ps1','quota.ps1','providers.json','provider-sign-in.json','themes.json')
foreach ($file in $scripts) { Copy-Item -LiteralPath (Join-Path $root "widget/$file") -Destination $widget }
Copy-Item -LiteralPath "$root/widget/logos","$root/widget/wpf" -Destination $widget -Recurse
Copy-Item -LiteralPath "$root/widget/tauri/src-tauri/icons/icon.ico" -Destination $iconDir
Copy-Item -LiteralPath "$root/scripts/lib/orchestra.ps1" -Destination $libraries
$null = New-Item -ItemType File -Path (Join-Path $widget 'installed.marker')
Copy-Item -LiteralPath "$root/.orchestra/widget-tauri/quota-desk.exe" -Destination $tauri
Get-ChildItem -LiteralPath $WinUiDirectory | Where-Object {
    $_.Name -notlike 'QuotaNote.*' -and $_.Extension -ne '.pdb'
} | Copy-Item -Destination $winui -Recurse
if (!(Test-Path -LiteralPath "$winui/QuotaDesk.exe")) { throw 'Publish WinUI before building the installer.' }
Copy-Item -LiteralPath $node,(Join-Path $NodeDistribution 'LICENSE') -Destination $runtime
Copy-Item -LiteralPath "$PSScriptRoot/runtime/package.json","$PSScriptRoot/runtime/package-lock.json" -Destination $runtime
npm.cmd ci --prefix $runtime --omit=dev --ignore-scripts --no-audit --no-fund
if ($LASTEXITCODE) { throw 'Could not stage quota-axi.' }
& "$runtime/node.exe" "$runtime/node_modules/quota-axi/dist/bin/quota-axi.js" --version
if ($LASTEXITCODE) { throw 'Bundled quota-axi could not start.' }

$compiler = Join-Path ([Runtime.InteropServices.RuntimeEnvironment]::GetRuntimeDirectory()) 'csc.exe'
$launcher = Join-Path $stage 'Quota Desk.exe'
$icon = Join-Path $iconDir 'icon.ico'
& $compiler /nologo /target:winexe /reference:System.Windows.Forms.dll "/win32icon:$icon" "/out:$launcher" (Join-Path $root 'widget\ShortcutLauncher.cs')
if ($LASTEXITCODE) { throw 'Could not compile the installed launcher.' }

$name = if ($TestIdentity) { 'Quota Desk Setup Test' } else { 'Quota Desk' }
$fileName = if ($TestIdentity) { "QuotaDesk-$Version-x64-TestSetup.exe" } else { "QuotaDesk-$Version-x64-Setup.exe" }
$setup = Join-Path $output $fileName
& $MakeNsis "/DPRODUCT=$name" "/DVERSION=$Version" "/DOUTPUT=$setup" "/DSTAGE=$stage" "/DWEBVIEW=$WebViewBootstrapper" (Join-Path $PSScriptRoot 'Setup.nsi')
if ($LASTEXITCODE) { throw 'MakeNSIS failed.' }
if ($Sign) {
    signtool.exe sign /a /fd SHA256 /tr https://timestamp.digicert.com /td SHA256 $setup
    if ($LASTEXITCODE) { throw 'Signing failed.' }
}
$checksum = (Get-FileHash -LiteralPath $setup).Hash.ToLowerInvariant()
"$checksum  $fileName" | Set-Content -LiteralPath "$setup.sha256" -Encoding ASCII
Write-Output $setup
