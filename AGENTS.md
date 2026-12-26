# Quota Desk

Windows desktop widget showing usage and reset times of AI subscriptions.

## Where things are
- `widget/tauri/` the interface (TypeScript, Vite, Tauri). `widget/*.ps1` and `*.cs` readers and helpers.
- `installer/` setup build. `widget/DESIGN.md` and `widget/tauri/DESIGN.md` the look.
- `README.md` has the developer setup.

## Checks
- `powershell -NoProfile -STA -ExecutionPolicy Bypass -File widget/test.ps1`
- In `widget/tauri`: `npm run build`

## Rules
- Work from `develop`. `main` is released code: no direct pushes.
- The app reads usage only. Never read, store or log provider passwords or tokens beyond what the existing readers do.
- Screenshots in the repository use sample data only.
- Make the smallest complete change. Never write secrets into files.
