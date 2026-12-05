# Using Quota Desk

Open **Quota Desk** from its desktop shortcut or double-click **Launch.cmd** on Windows. The widget shows quota usage for Codex / ChatGPT, Claude, Antigravity, and GitHub Copilot by default. It reads the accounts signed in to quota-axi and Antigravity.

Drag the **Quota Desk** heading to move the widget. Select **On top** to keep it above other apps. Quota Desk remembers its position and always-on-top setting.

Select the gear to change the interface or choose providers. The launcher opens your saved interface and can use WPF on a fresh checkout. See the [developer setup guide](../README.md#setup-for-developers) for the Tauri and WinUI builds.

Select **Style** to choose from 17 themes. In the Tauri interface the chooser opens in a centered window. Hover or use the keyboard to preview on the widget, then select a style to apply it. Quota Desk remembers your choice when you switch interfaces.

In **Settings → Desktop**, enable **Show mini widget** for a floating strip, **Show system tray icon** for access near the clock, or both. Drag the strip from its background to move it. Each ring wraps around a provider logo and shows the highest reported percentage used. A warning dot marks stale usage, and a dash marks an unavailable reading. Select the tray icon for a list of providers with usage bars, reset countdowns, and reading status.

Each meter shows the percentage used and its reset timing. Exact reset times use your Windows time zone. Leave the widget open for updates every five minutes, or select **Refresh**.

In Tauri, select a provider card to see remaining quota, reset times and connection status. Select **Sign in** to open the provider's browser sign-in, local client flow or setup guide. If the provider requires a local client or API key, follow the instructions in the details panel, then select **Refresh**. If a refresh fails, the widget keeps the earlier reading and shows when it was last checked.

To open the note automatically at Windows sign-in, create a shortcut to **Launch.cmd** in the folder opened by entering `shell:startup` in the Windows Run dialog.

Close the WinUI widget before republishing it. To build it with a .NET 10 SDK and run the native preview check, use these commands:

```powershell
./widget/Publish-WinUI.ps1
./widget/Test-WinUI.ps1
```

The preview check uses fixture data and writes one PNG per style to `.orchestra/winui-previews`. It also checks text contrast and layout.

Run the quota data and WPF fallback checks from the repository root:

```powershell
powershell -NoProfile -STA -ExecutionPolicy Bypass -File widget/test.ps1
```

Provider logos use the light and dark PNG assets from [Lobe Icons 1.97.0](https://github.com/lobehub/lobe-icons).
