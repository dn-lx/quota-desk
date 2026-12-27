# Microsoft Store package

A test of Quota Desk as a Microsoft Store app. Nothing has been submitted. The **Store package** workflow builds the package, uses it on a Windows build machine and runs Microsoft's certification tool.

`Build-Store.ps1` packs the files that `installer/Build-Installer.ps1` staged and adds `widget/store.marker`. With that file:

- `Quota Desk.exe` keeps every program it starts inside the package, because Windows refuses to run the package's programs from outside it. It stays open until they have closed, because Windows closes them when it ends. Opening the app again while it runs leaves one more such launcher until then.
- `widget/update.ps1` does nothing and Settings hides the choice, because the Store installs updates.
- **Start with Windows** uses the startup task in the package.

## Before a submission

1. Reserve the name in Partner Center and pass its identity to `Build-Store.ps1` (`-IdentityName`, `-Publisher`, `-PublisherName`).
2. Explain two restricted capabilities to Microsoft. `runFullTrust`: it is a desktop app. `unvirtualizedResources`: the providers' own programs run inside the package, and what they save, such as a renewed sign-in, must stay visible to them outside Quota Desk.
3. Test on a Windows 11 PC with an account that is not an administrator and with real sign-ins. The build machine has neither.
