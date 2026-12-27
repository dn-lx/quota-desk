# Microsoft Store package

A test of Quota Desk as a Microsoft Store app. Nothing has been submitted. The **Store package** workflow builds the package, uses it on a Windows build machine and runs Microsoft's certification tool.

`Build-Store.ps1` packs the files that `installer/Build-Installer.ps1` staged and adds `widget/store.marker`. With that file:

- `Quota Desk.exe` is built from `StoreLauncher.cs`. It keeps Quota Desk's own programs inside the package, because Windows refuses to run them from outside it, and stays open until they have closed, because Windows closes them when it ends. Opening the app again while it runs leaves one more such launcher until then.
- The providers' own programs are started outside the package. Inside it, Windows would keep what they save, such as a renewed sign-in, in a private copy.
- Quota Desk's own settings are in that private storage, so Windows removes them with the app.
- `widget/update.ps1` does nothing and Settings hides the choice, because the Store installs updates.
- **Start with Windows** uses the startup task in the package.

## Before a submission

1. Reserve the name in Partner Center and pass its identity to `Build-Store.ps1` (`-IdentityName`, `-Publisher`, `-PublisherName`).
2. Explain the restricted capability `runFullTrust` to Microsoft: Quota Desk is a desktop app. Avoid `unvirtualizedResources`, which [Microsoft rarely approves](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/app-capability-declarations).
3. Test on a Windows 11 PC with an account that is not an administrator and with real sign-ins. The build machine has neither.
