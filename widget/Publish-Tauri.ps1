param([switch]$PortableToolchain, [string]$Destination = (Join-Path $PSScriptRoot '../.orchestra/widget-tauri'))
$ErrorActionPreference = 'Stop'
if ($PortableToolchain) {
    $root = Join-Path $env:LOCALAPPDATA 'orch-tools'
    $sdk = Join-Path $root 'widget-xwin/sdk'
    $llvm = Join-Path $root 'widget-llvm/bin'
    $env:CARGO_HOME = Join-Path $root 'widget-rust/cargo'
    $env:RUSTUP_HOME = Join-Path $root 'widget-rust/rustup'
    $env:PATH = (Join-Path $env:CARGO_HOME bin) + ";$llvm;" + $env:PATH
    $env:LIB = (@("$sdk/crt/lib/x86_64", "$sdk/sdk/lib/um/x86_64", "$sdk/sdk/lib/ucrt/x86_64") -join ';')
    $env:INCLUDE = (@("$sdk/crt/include", "$sdk/sdk/include/um", "$sdk/sdk/include/shared", "$sdk/sdk/include/ucrt") -join ';')
    $linker = Join-Path $llvm lld-link.exe
    if (!(Test-Path -LiteralPath $linker)) {
        $sysroot = rustc --print sysroot
        $linkerSource = Join-Path $sysroot 'lib/rustlib/x86_64-pc-windows-msvc/bin/rust-lld.exe'
        Copy-Item -LiteralPath $linkerSource -Destination $linker
    }
    $env:RC = Join-Path $llvm llvm-rc.exe
    $env:CC = (Join-Path $llvm clang.exe) + ' --driver-mode=cl --target=x86_64-pc-windows-msvc'
    $env:CXX = $env:CC
    $env:AR = Join-Path $llvm llvm-lib.exe
    $env:CARGO_TARGET_X86_64_PC_WINDOWS_MSVC_LINKER = $linker
}
$project = Join-Path $PSScriptRoot tauri
Push-Location $project
try {
    npm.cmd run build
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    cargo build --manifest-path src-tauri/Cargo.toml --release --locked
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    $Destination = [IO.Path]::GetFullPath($Destination)
    $null = New-Item -ItemType Directory -Force $destination
    $metadata = cargo metadata --manifest-path src-tauri/Cargo.toml --format-version 1 --no-deps --locked | ConvertFrom-Json
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    $executable = Join-Path $metadata.target_directory 'release/orchestra-quota.exe'
    Copy-Item -LiteralPath $executable -Destination $destination -Force
} finally { Pop-Location }
