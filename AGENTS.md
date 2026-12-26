# Quota Desk

Windows desktop widget showing usage and reset times of AI subscriptions.

## Where things are
- `widget/tauri/` the interface (TypeScript, Vite, Tauri). `widget/*.ps1` and `*.cs` readers and helpers.
- `installer/` setup build. `widget/DESIGN.md` and `widget/tauri/DESIGN.md` the look.
- `README.md` has the developer setup.

## Checks
- `powershell -NoProfile -STA -ExecutionPolicy Bypass -File widget/test.ps1`
- `node --test widget/usage-reader.test.mjs`
- In `widget/tauri`: `npm run build`

## Rules
- Work from `develop`. `main` is released code: no direct pushes.
- The app reads usage only. Read it only through a provider's own program or a documented address with the user's own key. Never open another app's saved sign-in; never store or log a key.
- Screenshots in the repository use sample data only.
- Make the smallest complete change. Never write secrets into files.
