param(
    [Parameter(Mandatory)][string]$Stage,
    # From Partner Center, Product identity. These are not secret; every Store package contains them.
    [string]$IdentityName = 'dnlx.QuotaDesk',
    [string]$Publisher = 'CN=2E541208-03B8-4DEB-92E1-C9DC9CE685DE',
    [string]$PublisherName = 'dnlx'
)
# Packs the files that Build-Installer.ps1 staged as an unsigned Microsoft Store package. The Store signs it.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$version = (Get-Content -LiteralPath "$Stage/widget/version.txt" -Raw).Trim()
$output = Join-Path $root '.orchestra/store'
$content = Join-Path $output ('content-' + [Guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Force "$content/Assets"
Copy-Item -Path "$Stage/*" -Destination $content -Recurse
$null = New-Item -ItemType File -Path "$content/widget/store.marker"

$manifest = Get-Content -LiteralPath "$PSScriptRoot/AppxManifest.xml" -Raw
$values = @{ IdentityName = $IdentityName; Publisher = $Publisher; PublisherName = $PublisherName; Version = $version }
foreach ($name in $values.Keys) { $manifest = $manifest.Replace("{$name}", [Security.SecurityElement]::Escape($values[$name])) }
[IO.File]::WriteAllText("$content/AppxManifest.xml", $manifest)

Add-Type -AssemblyName System.Drawing
$logo = [Drawing.Image]::FromFile("$root/docs/images/icon.png")
foreach ($picture in @{ Name = 'StoreLogo'; Size = 50 }, @{ Name = 'Square44x44Logo'; Size = 44 }, @{ Name = 'Square150x150Logo'; Size = 150 }) {
    $bitmap = [Drawing.Bitmap]::new($picture.Size, $picture.Size)
    $canvas = [Drawing.Graphics]::FromImage($bitmap)
    $canvas.InterpolationMode = 'HighQualityBicubic'
    $canvas.DrawImage($logo, 0, 0, $picture.Size, $picture.Size)
    $bitmap.Save("$content/Assets/$($picture.Name).png", [Drawing.Imaging.ImageFormat]::Png)
    $canvas.Dispose()
    $bitmap.Dispose()
}
$logo.Dispose()

# The Store copy has its own Quota Desk.exe. This compiler misreads paths with forward slashes.
$compiler = Join-Path ([Runtime.InteropServices.RuntimeEnvironment]::GetRuntimeDirectory()) 'csc.exe'
$versionSource = Join-Path $output 'StoreVersion.cs'
"[assembly: System.Reflection.AssemblyVersion(`"$version.0`")]", "[assembly: System.Reflection.AssemblyInformationalVersion(`"$version`")]" |
    Set-Content -LiteralPath $versionSource -Encoding ASCII
& $compiler /nologo /target:winexe /platform:x64 /reference:System.Windows.Forms.dll "/win32icon:$root\widget\tauri\src-tauri\icons\icon.ico" `
    "/out:$content\Quota Desk.exe" "$PSScriptRoot\StoreLauncher.cs" $versionSource | Out-Host
if ($LASTEXITCODE) { throw 'Could not compile the Store launcher.' }

$makeAppx = Get-ChildItem -Path "${env:ProgramFiles(x86)}/Windows Kits/10/bin/10.*/x64/makeappx.exe" |
    Sort-Object { [version]$_.Directory.Parent.Name } | Select-Object -Last 1
if (!$makeAppx) { throw 'Install the Windows SDK first.' }
$package = Join-Path $output "QuotaDesk-$version-x64.msix"
& $makeAppx.FullName pack /o /h SHA256 /d $content /p $package | Select-Object -Last 5 | Out-Host
if ($LASTEXITCODE) { throw 'MakeAppx failed.' }
Remove-Item -LiteralPath $content -Recurse -Force
Write-Output $package
