# WinGet package

These files describe the v0.5.4 release for [WinGet](https://github.com/microsoft/winget-pkgs). Quota Desk is not in the WinGet package list: the request of 26 December 2026, [microsoft/winget-pkgs#518100](https://github.com/microsoft/winget-pkgs/pull/518100), was closed on 31 December 2026 without being merged, in favour of the Microsoft Store.

To submit a release, on Windows 11:

1. Copy the folder for the new version. Change the version, the date, the download address, the release notes and `InstallerSha256`, which is in the release's `.sha256` file.
2. Push to `develop`. On a clean computer, the WinGet package workflow validates the files, lets WinGet download and verify the published setup, installs and starts it, and removes it with WinGet.
3. Run `winget validate --manifest packaging/winget/<version>`.
4. Run `winget settings --enable LocalManifestFiles` as administrator, then `winget install --manifest packaging/winget/<version>`. Windows SmartScreen asks about the unsigned setup: select **More info**, then **Run anyway**. It does not ask when people install from the WinGet package list, because WinGet marks those files as trusted.
5. Put the three `.yaml` files in `manifests/d/dn-lx/QuotaDesk/<version>` of a winget-pkgs fork and open a pull request there.

Setup supports `/S` for an installation without windows or questions. Quota Desk updates itself, so the version WinGet knows can be older than the installed one.
