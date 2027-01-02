# Microsoft Store package

Quota Desk as a Microsoft Store app, public since January 2027: [Quota Desk, 9PHG8GBRNJQ1](https://apps.microsoft.com/detail/9PHG8GBRNJQ1). The **Store package** workflow builds the package, uses it on a Windows build machine and runs Microsoft's certification tool.

`Build-Store.ps1` packs the files that `installer/Build-Installer.ps1` staged and adds `widget/store.marker`. With that file:

- `Quota Desk.exe` is built from `StoreLauncher.cs`. It keeps Quota Desk's own programs inside the package, because Windows refuses to run them from outside it, and stays open until they have closed, because Windows closes them when it ends. Opening the app again while it runs leaves one more such launcher until then.
- The providers' own programs are started outside the package. Inside it, Windows would keep what they save, such as a renewed sign-in, in a private copy.
- Quota Desk's own settings are in that private storage, so Windows removes them with the app.
- `widget/update.ps1` does nothing and Settings hides the choice, because the Store installs updates.
- **Start with Windows** uses the startup task in the package.

## Submit a version

1. The name is reserved as [Quota Desk, 9PHG8GBRNJQ1](https://partner.microsoft.com/dashboard/products/9PHG8GBRNJQ1/overview). `Build-Store.ps1` already uses its identity.
2. Raise the version in `installer/Build-Installer.ps1`. The Store refuses a version that it already has.
3. Download `QuotaDesk-Store` from the newest successful [Store package](https://github.com/dn-lx/quota-desk/actions/workflows/store.yml) run and upload the `.msix` in Partner Center. It is unsigned: the Store signs it.
4. Texts, images and answers for the other pages are in [LISTING.md](LISTING.md).

Avoid the capability `unvirtualizedResources`, which [Microsoft rarely approves](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/app-capability-declarations).

Not tested yet: a Windows 11 PC with an account that is not an administrator, and real provider sign-ins. The build machine has neither.
