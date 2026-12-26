# WinGet package

These files describe the v0.5.4 release for [WinGet](https://github.com/microsoft/winget-pkgs). They are prepared but **not submitted**.

To submit a release, on Windows 11:

1. Copy the folder for the new version. Change the version, the date, the download address, the release notes and `InstallerSha256`, which is in the release's `.sha256` file.
2. Push to `develop`. The WinGet package workflow validates the files, installs the published setup with WinGet on a clean computer, starts it and removes it. Steps 3 and 4 do the same by hand.
3. Run `winget validate --manifest packaging/winget/<version>`.
4. Run `winget settings --enable LocalManifestFiles` as administrator, then `winget install --manifest packaging/winget/<version>`.
5. Put the three `.yaml` files in `manifests/d/dn-lx/QuotaDesk/<version>` of a winget-pkgs fork and open a pull request there.

Setup supports `/S` for an installation without windows or questions. Quota Desk updates itself, so the version WinGet knows can be older than the installed one.
