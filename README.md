# Quota Desk

Quota Desk is a Windows desktop widget for checking AI subscription usage and reset times. Choose between Tauri, WinUI 3, and WPF in the widget's Settings.

## Download for Windows

Get the **Windows 11 x64 setup** from [GitHub Releases](https://github.com/dn-lx/quota-desk/releases). Run the setup file, then open Quota Desk from Start. Setup includes the quota reader and its runtime. Connect your chosen accounts through their provider apps. The first release is an unsigned preview.

Open **Settings → Desktop** to enable the floating mini widget, the icon near the taskbar clock, or both. The mini gauge shows the highest reported usage for each selected provider. Hover over a gauge or focus it with the keyboard to see which limit it represents.

## Run from source

Open [Launch.cmd](widget/Launch.cmd), then select the gear to choose an interface and manage providers. Use **Style** on the widget to choose from the 16 themes available in each interface.

To add **Quota Desk** to the desktop and Start menu, run this from the checkout:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File widget/Install-Shortcuts.ps1
```

In Windows Start, search for **Quota Desk**, right-click the app, and select **Pin to taskbar**. If you move the checkout, run the shortcut installer again to update the launcher.

The default subscriptions are Codex / ChatGPT, Claude, Antigravity and GitHub Copilot. Additional providers in widget/providers.json start disabled. Enabling one reads the account configured in quota-axi. Sign in through the provider client. Missing readings show unavailable, and cached readings show stale.

## Setup for developers

Windows PowerShell 5.1 and .NET Framework provide WPF from a fresh checkout. Install quota-axi and, for direct Antigravity readings, agy. Existing Orchestra tool directories and PATH are supported. Credentials remain with those tools.

For WinUI, install a .NET 10 SDK and run [Publish-WinUI.ps1](widget/Publish-WinUI.ps1). For Tauri, install Node.js, Rust, Microsoft C++ Build Tools, and WebView2. Run `npm ci` in `widget/tauri`, then run [Publish-Tauri.ps1](widget/Publish-Tauri.ps1) from the repository root. Native builds are stored locally under `.orchestra`.

## Verification

Run [test.ps1](widget/test.ps1) with Windows PowerShell `-STA` for quota fixtures and WPF themes. Run [Test-WinUI.ps1](widget/Test-WinUI.ps1) after publishing WinUI. The Tauri browser checks cover sixteen themes, contrast, keyboard focus, and layout. See the [Tauri build and preview guide](widget/tauri/README.md).

Quota Desk reads existing preferences from `%LOCALAPPDATA%/OrchestraWidget/position.json`. It refreshes every five minutes. Use the widget's controls to refresh immediately or keep it on top.

Provider icon licensing is in widget/logos/LICENSE.

See the [Windows installer build guide](installer/README.md) to create and verify a release package.
