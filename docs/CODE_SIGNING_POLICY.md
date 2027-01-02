# Code signing policy

**Status: planned, not active.** The setup file is not signed today, so Windows SmartScreen may warn you when you open it. Microsoft signs the version in the [Microsoft Store](https://apps.microsoft.com/detail/9PHG8GBRNJQ1).

The project plans to use [SignPath Foundation](https://signpath.org/), which offers free code signing to open-source projects. It has not been accepted yet, and no certificate has been issued. Once it is, this page, the [project README](../README.md#code-signing-policy) and every signed release will say:

> Free code signing provided by [SignPath.io](https://signpath.io/), certificate by [SignPath Foundation](https://signpath.org/).

Windows will then show SignPath Foundation as the publisher of Quota Desk.

## What will be signed

Only the Quota Desk setup file and the programs built from the source code in this repository. Setup also contains software from other projects, such as Node.js, TokScale and Microsoft's WebView2 installer. Quota Desk will not sign those files as its own.

Every program built from this repository carries the product name Quota Desk and the version of its release. The build stops if they differ.

## How a release is built

1. The [installer workflow](../.github/workflows/release.yml) builds setup on a GitHub runner from the tagged source code. Tools and packages have fixed versions and checksums. Two parts come from the runner or from Microsoft without a fixed version: the Rust compiler, and the WebView2 installer, whose Microsoft signature is checked.
2. The workflow installs, starts, updates and uninstalls the finished setup, then writes its SHA-256 checksum.
3. A version tag creates a draft release. A person checks it and publishes it.

Releases up to v0.5.3 were built by hand, before this workflow existed.

Once signing is active, every signing request will need manual approval, and builds from a personal computer will not be signed.

## Roles

| Role | Who |
| --- | --- |
| Author, reviewer and approver | [dn-lx](https://github.com/dn-lx) |

Changes from anyone else are reviewed before they are merged. Everyone with one of these roles must use two-factor login for GitHub and, once it is used, for SignPath.

## Privacy

See the [privacy policy](PRIVACY.md) for what Quota Desk reads, stores and sends.

## Report a problem

If a file claims to be Quota Desk and looks wrong, follow [SECURITY.md](../SECURITY.md).
