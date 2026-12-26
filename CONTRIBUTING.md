# Contributing to Quota Desk

Thank you for helping. Quota Desk is open source under the [MIT licence](LICENSE), and your changes are shared under the same licence.

## Report a bug or suggest something

Open an [issue](https://github.com/dn-lx/quota-desk/issues). Issues are public, so never include tokens, keys, sign-in files or your email address. For a security problem, follow [SECURITY.md](SECURITY.md) instead.

For a larger change, open an issue first so we can agree on it before you spend time on it.

## Set up

You need Windows 11. The README lists the tools under [Setup for developers](README.md#setup-for-developers).

## Make a change

1. Fork the repository and start a branch from `develop`. `main` holds released code only.
2. Make the smallest complete change.
3. Run the checks from the repository root:

   ```powershell
   powershell -NoProfile -STA -ExecutionPolicy Bypass -File widget/test.ps1
   powershell -NoProfile -STA -ExecutionPolicy Bypass -File widget/test-details.ps1
   powershell -NoProfile -STA -ExecutionPolicy Bypass -File widget/test-companion.ps1
   ```

   If you changed the interface, also run `npm ci` and `npm run build` in `widget/tauri`.
4. Open a pull request to `develop`. Say what changed and how you tested it. GitHub runs the checks again.

## Rules for the code

- Quota Desk only reads usage. Read it only through a provider's own program or a documented address with the user's own key. Never open the sign-in that another app saved, and never store or log a key.
- If a change contacts a new address or stores something new, add it to the [privacy page](docs/PRIVACY.md).
- Screenshots use sample data only.
- Never put secrets into files.
