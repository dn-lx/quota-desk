# Build the Windows installer

Setup closes a running Quota Desk before upgrading or uninstalling.

GitHub builds setup for every change on `develop`: open the newest **Installer** run under [Actions](https://github.com/dn-lx/quota-desk/actions/workflows/release.yml) and download `QuotaDesk-x64-Setup`. It carries the version number in `Build-Installer.ps1`, so a test build can have the same number as the last release.

To build on your own computer, use x64 Windows with the dependencies in the [developer setup guide](../README.md#setup-for-developers). `Get-BuildTools.ps1` downloads Node.js and NSIS in fixed versions, checks their SHA-256 checksums, and fetches Microsoft's WebView2 bootstrapper.

```powershell
$tools = ./installer/Get-BuildTools.ps1
./widget/Publish-Tauri.ps1
./installer/Build-Installer.ps1 -MakeNsis $tools.MakeNsis `
  -WebViewBootstrapper $tools.WebView -NodeDistribution $tools.Node
```

The builder creates `QuotaDesk-<version>-x64-Setup.exe` and its SHA-256 checksum under `.orchestra/release`. Use `-Sign` with SignTool and a suitable signing certificate. The per-user installer uses the existing WebView2 runtime or starts Microsoft's bootstrapper. It includes a pinned quota-axi package with the Node.js runtime and their notices. Upgrading removes the old `editions\winui` folder, `widget\wpf`, and `widget\Start-Wpf.ps1`.

`Test-Setup.ps1` installs, starts, updates and removes a finished setup without any window. Run it only where Quota Desk is not installed.

Use `-TestIdentity` for install, upgrade, and uninstall checks alongside an existing copy. The separate setup identity keeps desktop entries and program files separate. Run account and first-launch checks in a fresh Windows profile. The app keeps preferences under `%LOCALAPPDATA%/OrchestraWidget` across upgrades and uninstall.

## Publish a release

1. On `develop`, set the new version in `Build-Installer.ps1`, which all programs take it from, and add it to [CHANGELOG.md](../CHANGELOG.md). Merge `develop` into `main`.
2. On `main`, push a tag with the same version, such as `v1.2.3`. The Installer workflow builds setup, tests it on several kinds of Windows computers ([Test-Environment.ps1](Test-Environment.ps1)), then creates a **draft** release with `QuotaDesk-x64-Setup.exe` and `QuotaDesk-x64-Setup.exe.sha256`.
3. Install that setup on a Windows 11 PC, write the release notes and publish the draft.

Publishing sends the update to every installed copy within about an hour. Keep both file names, because the updater and the download link in the [project README](../README.md) use them. Do not mark the release as a pre-release, or neither will find it.
