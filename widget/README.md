# Using Quota Desk

Open **Quota Desk** from its desktop shortcut or double-click **Launch.cmd** on Windows. The widget shows quota usage for Codex / ChatGPT, Claude, Antigravity, and GitHub Copilot by default. It asks the providers' own programs, so each one must be installed and signed in.

Drag the **Quota Desk** heading to move the widget. Select **On top** to keep it above other apps. Quota Desk remembers its position and always-on-top setting.

Select the gear to choose providers. The launcher always opens the Tauri widget; older preferences that name another interface also start Tauri. See the [developer setup guide](../README.md#setup-for-developers) for the Tauri build.

Select **Style** to choose from 17 themes. The chooser opens in a centered window. Hover or use the keyboard to preview on the widget, then select a style to apply it.

In **Settings → Desktop**, enable **Mini widget** for a floating strip. Drag anywhere on the floating strip to move it, or enable **Show on the taskbar** to place it just left of the notification area. Click a provider to bring Quota Desk to the front; click anywhere else and it goes back, unless you pinned it. The mini widget shows each provider's highest-used weekly quota, or its highest-used quota overall when there is no weekly window. For Antigravity it shows the Gemini quota only; the Claude+GPT pool stays visible in the full widget. Tooltips list those limits, and a warning dot marks stale usage or another limit at 100%. A dash marks an unavailable reading. The tray icon is always in the notification area; click it to open Quota Desk, which then stays open like any other window.

Each meter shows the percentage used and its reset timing. Exact reset times use your Windows time zone. Leave the widget open for updates every five minutes, or select **Refresh**.

In the widget, select a provider card to see remaining quota, reset times and connection status. Select **Sign in** to open the provider's browser sign-in, local client flow or setup guide. If the provider requires a local client or API key, follow the instructions in the details panel, then select **Refresh**. If a refresh fails, the widget keeps the earlier reading and shows when it was last checked.

To open the note automatically at Windows sign-in, create a shortcut to **Launch.cmd** in the folder opened by entering `shell:startup` in the Windows Run dialog.

Run the quota data checks from the repository root:

```powershell
powershell -NoProfile -STA -ExecutionPolicy Bypass -File widget/test.ps1
```

Provider logos use the light and dark PNG assets from [Lobe Icons 1.97.0](https://github.com/lobehub/lobe-icons).
