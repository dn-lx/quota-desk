param(
    [Parameter(Mandatory)][string]$MakeNsis,
    [Parameter(Mandatory)][string]$WebViewBootstrapper,
    [Parameter(Mandatory)][string]$NodeDistribution,
    [string]$Version = '0.5.6',
    [switch]$TestIdentity,
    [switch]$Sign
)
$ErrorActionPreference = 'Stop'
$WebViewBootstrapper = (Resolve-Path -LiteralPath $WebViewBootstrapper).Path
if ($Version -notmatch '^\d+\.\d+\.\d+$') { throw 'Version must contain three numeric components.' }
$root = Split-Path -Parent $PSScriptRoot
$output = Join-Path $root '.orchestra/release'
$stage = Join-Path $output ('stage-' + [Guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Force $stage
$widgetFile = "$root/.orchestra/widget-tauri/quota-desk.exe"
$widgetVersion = (Get-Item -LiteralPath $widgetFile).VersionInfo.ProductVersion
if ($widgetVersion -ne $Version) { throw "The widget has version $widgetVersion, not $Version. Run widget/Publish-Tauri.ps1 -Version $Version first." }
$sig = Get-AuthenticodeSignature -FilePath $WebViewBootstrapper
if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation') {
    throw 'Use an Authenticode-verified Microsoft WebView2 bootstrapper.'
}
$node = Join-Path $NodeDistribution 'node.exe'
$nodeVersion = & $node -p 'process.versions.node'
if ($LASTEXITCODE -or [version]$nodeVersion -lt [version]'22.19.0') { throw 'Provide a Node.js Windows x64 distribution at version 22.19 or newer.' }

$widget = Join-Path $stage 'widget'
$tauri = Join-Path $stage 'editions/tauri'
$runtime = Join-Path $stage 'runtime'
$libraries = Join-Path $stage 'scripts/lib'
$iconDir = Join-Path $widget 'tauri/src-tauri/icons'
$null = New-Item -ItemType Directory -Force $widget,$tauri,$runtime,$libraries,$iconDir
$scripts = @('Launch.ps1','Settings.ps1','Settings.xaml','Companion.ps1','Companion.cs',
    'QuotaTools.ps1','usage-reader.mjs','Open-ProviderSignIn.ps1','read.ps1','tokens.ps1','status.ps1','update.ps1','startup.ps1','quota.ps1','providers.json','provider-sign-in.json','themes.json')
foreach ($file in $scripts) { Copy-Item -LiteralPath (Join-Path $root "widget/$file") -Destination $widget }
Copy-Item -LiteralPath "$root/widget/logos" -Destination $widget -Recurse
Copy-Item -LiteralPath "$root/widget/tauri/src-tauri/icons/icon.ico" -Destination $iconDir
# A new file name for each version, so Windows cannot show a cached icon on the shortcuts.
$null = New-Item -ItemType Directory -Force (Join-Path $stage 'icons')
Copy-Item -LiteralPath "$root/widget/tauri/src-tauri/icons/icon.ico" -Destination (Join-Path $stage "icons/QuotaDesk-$Version.ico")
Copy-Item -LiteralPath "$root/scripts/lib/orchestra.ps1" -Destination $libraries
$null = New-Item -ItemType File -Path (Join-Path $widget 'installed.marker')
Set-Content -LiteralPath (Join-Path $widget 'version.txt') -Value $Version -Encoding ASCII
Copy-Item -LiteralPath $widgetFile -Destination $tauri
Copy-Item -LiteralPath $node,(Join-Path $NodeDistribution 'LICENSE') -Destination $runtime
# TokScale's npm package has no license file, and its MIT license must travel with every copy.
Copy-Item -LiteralPath "$PSScriptRoot/runtime/TokScale-LICENSE.txt" -Destination $runtime
Copy-Item -LiteralPath "$root/LICENSE" -Destination $stage
Copy-Item -LiteralPath "$PSScriptRoot/runtime/package.json","$PSScriptRoot/runtime/package-lock.json" -Destination $runtime
npm.cmd ci --prefix $runtime --omit=dev --ignore-scripts --no-audit --no-fund
if ($LASTEXITCODE) { throw 'Could not stage TokScale.' }
$empty = & "$runtime/node.exe" "$widget/usage-reader.mjs"
if ($LASTEXITCODE -or $empty -ne '{"providers":[]}') { throw 'The usage reader could not start.' }
& "$runtime/node_modules/@tokscale/cli-win32-x64-msvc/bin/tokscale.exe" --version
if ($LASTEXITCODE) { throw 'Bundled TokScale could not start.' }

$compiler = Join-Path ([Runtime.InteropServices.RuntimeEnvironment]::GetRuntimeDirectory()) 'csc.exe'
$launcher = Join-Path $stage 'Quota Desk.exe'
$icon = Join-Path $iconDir 'icon.ico'
$versionSource = Join-Path $output 'LauncherVersion.cs'
"[assembly: System.Reflection.AssemblyVersion(`"$Version.0`")]", "[assembly: System.Reflection.AssemblyInformationalVersion(`"$Version`")]" |
    Set-Content -LiteralPath $versionSource -Encoding ASCII
& $compiler /nologo /target:winexe /reference:System.Windows.Forms.dll "/win32icon:$icon" "/out:$launcher" (Join-Path $root 'widget\ShortcutLauncher.cs') $versionSource
if ($LASTEXITCODE) { throw 'Could not compile the installed launcher.' }

# Setup's side and header pictures, drawn from the app icon.
Add-Type -AssemblyName System.Drawing
$art = Join-Path $output 'art'
$null = New-Item -ItemType Directory -Force $art
$logo = [Drawing.Image]::FromFile((Join-Path $root 'docs/images/icon.png'))
foreach ($picture in @(
    @{ Name = 'side'; Width = 164; Height = 314; Back = '#13234a'; X = 34; Y = 40; Size = 96 }
    @{ Name = 'header'; Width = 150; Height = 57; Back = '#ffffff'; X = 98; Y = 6; Size = 45 }
)) {
    $bitmap = [Drawing.Bitmap]::new($picture.Width, $picture.Height, [Drawing.Imaging.PixelFormat]::Format24bppRgb)
    $canvas = [Drawing.Graphics]::FromImage($bitmap)
    $canvas.InterpolationMode = 'HighQualityBicubic'
    $canvas.Clear([Drawing.ColorTranslator]::FromHtml($picture.Back))
    $canvas.DrawImage($logo, $picture.X, $picture.Y, $picture.Size, $picture.Size)
    $bitmap.Save((Join-Path $art ($picture.Name + '.bmp')), [Drawing.Imaging.ImageFormat]::Bmp)
    $canvas.Dispose()
    $bitmap.Dispose()
}
$logo.Dispose()

$name = if ($TestIdentity) { 'Quota Desk Setup Test' } else { 'Quota Desk' }
$fileName = if ($TestIdentity) { "QuotaDesk-$Version-x64-TestSetup.exe" } else { "QuotaDesk-$Version-x64-Setup.exe" }
$setup = Join-Path $output $fileName
& $MakeNsis "/DPRODUCT=$name" "/DVERSION=$Version" "/DOUTPUT=$setup" "/DSTAGE=$stage" "/DART=$art" "/DWEBVIEW=$WebViewBootstrapper" (Join-Path $PSScriptRoot 'Setup.nsi')
if ($LASTEXITCODE) { throw 'MakeNSIS failed.' }
if ($Sign) {
    signtool.exe sign /a /fd SHA256 /tr https://timestamp.digicert.com /td SHA256 $setup
    if ($LASTEXITCODE) { throw 'Signing failed.' }
}
$checksum = (Get-FileHash -LiteralPath $setup).Hash.ToLowerInvariant()
"$checksum  $fileName" | Set-Content -LiteralPath "$setup.sha256" -Encoding ASCII
Write-Output $setup
