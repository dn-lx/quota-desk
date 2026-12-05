# Build the Windows installer

Setup closes a running Quota Desk before upgrading or uninstalling.

Use an x64 Windows build machine with the dependencies in the [developer setup guide](../README.md#setup-for-developers), [NSIS](https://nsis.sourceforge.io/Download), an official Windows x64 Node.js distribution with its license, and the [Microsoft WebView2 Evergreen bootstrapper](https://developer.microsoft.com/microsoft-edge/webview2/).

Publish Tauri, then run the installer builder with Windows PowerShell.

```powershell
./widget/Publish-Tauri.ps1
./installer/Build-Installer.ps1 -MakeNsis C:/tools/NSIS/makensis.exe `
  -WebViewBootstrapper C:/tools/MicrosoftEdgeWebview2Setup.exe `
  -NodeDistribution C:/tools/node-win-x64
```

The builder creates `QuotaDesk-0.2.3-x64-Setup.exe` and its SHA-256 checksum under `.orchestra/release`. Use `-Sign` with SignTool and a suitable signing certificate. The per-user installer uses the existing WebView2 runtime or starts Microsoft's bootstrapper. It includes a pinned quota-axi package with the Node.js runtime and their notices. Upgrading removes the old `editions\winui` folder, `widget\wpf`, and `widget\Start-Wpf.ps1`.

Use `-TestIdentity` for install, upgrade, and uninstall checks alongside an existing copy. The separate setup identity keeps desktop entries and program files separate. Run account and first-launch checks in a fresh Windows profile. The app keeps preferences under `%LOCALAPPDATA%/OrchestraWidget` across upgrades and uninstall.

## Publish a release

Create a GitHub release for the version tag and attach a copy of the setup named `QuotaDesk-x64-Setup.exe`, together with its SHA-256 file. The download link in the [project README](../README.md) points at that name in the latest release, so do not mark the release as a pre-release.
