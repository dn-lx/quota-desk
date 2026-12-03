# Windows subscription usage widget

Three selectable interfaces: C# WPF, C# WinUI 3, and TypeScript/CSS in Tauri.

Open widget/Launch.cmd. The settings wheel opens the shared interface selector and provider catalog. Apply and reopen saves the choice and restarts the note. Use Style to select an appearance within the active interface. Available themes vary by interface.

The default subscriptions are Codex / ChatGPT, Claude, Antigravity and GitHub Copilot. Additional providers in widget/providers.json start disabled. Enabling one reads the account configured in quota-axi. Sign in through the provider client. Missing readings show unavailable, and cached readings show stale.

## Setup

Windows PowerShell 5.1 and .NET Framework provide WPF from a fresh checkout. Install quota-axi and, for direct Antigravity readings, agy. Existing Orchestra tool directories and PATH are supported. Credentials remain with those tools.

For WinUI, install a .NET 10 SDK and run widget/Publish-WinUI.ps1. For Tauri, install Node.js, Rust, Microsoft C++ Build Tools, and WebView2. Run npm ci in widget/tauri, then widget/Publish-Tauri.ps1 from the repository root. Native build outputs are stored under .orchestra and excluded from Git. Settings checks the chosen executable before closing the current note.

## Verification

Run widget/test.ps1 with Windows PowerShell -STA for quota fixtures and all WPF themes. Run widget/Test-WinUI.ps1 after publishing WinUI. The Tauri browser checks in widget/tauri/verify.mjs cover sixteen themes, contrast, keyboard focus and layout. See widget/tauri/README.md for preview instructions.

Settings are saved in %LOCALAPPDATA%/OrchestraWidget/position.json. Automatic refresh runs every five minutes. Manual refresh and keeping the note on top are supported.

Provider icon licensing is in widget/logos/LICENSE.
