# Security

## Supported version

Only the [latest release](https://github.com/dn-lx/quota-desk/releases/latest) gets fixes. Installed copies update themselves unless you turned that off.

## Report a security problem

Do not describe the problem in a public issue.

1. Open the [Security tab](https://github.com/dn-lx/quota-desk/security). If it shows **Report a vulnerability**, use that button. Only the maintainer sees the report.
2. If there is no button, open an [issue](https://github.com/dn-lx/quota-desk/issues/new) that says only that you want to report a security problem. The maintainer will arrange a private way to talk.

Never send real tokens, keys or sign-in files. Useful details are the version, the steps, and what someone could do with the problem.

There is no promised response time.

## What to know

- The builds are not code-signed yet. See the [code signing policy](docs/CODE_SIGNING_POLICY.md).
- An update is checked against the checksum in the same GitHub release. This finds a damaged download, not a release published by an attacker.
- Problems in [quota-axi](https://github.com/kunchenguid/quota-axi) or [TokScale](https://github.com/junhoyeo/tokscale) themselves should go to those projects. Tell us too if they affect Quota Desk.
