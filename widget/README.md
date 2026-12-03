# Subscription usage widget

Double-click **Launch.cmd** on Windows. The launcher prefers the [Tauri note](tauri/README.md) when it has been built. The desktop note shows quota usage for Codex / ChatGPT, Claude, Antigravity and GitHub Copilot. It reads the accounts already signed into the orchestra's quota-axi and Antigravity tools.

Drag **Quota usage** to move the note. Windows can place other apps over it by default. Select **On top** to keep it above those apps. The note stays out of the taskbar and remembers its position and pin setting.

Select **Style** to see a gallery of Modern, Neon Noir, Brick, Cartoon, Terminal, Paper, High Contrast, Starship, Old Age and Aurora. Neon Noir evokes a neon-lit console, Starship uses a space cockpit palette, and Old Age uses parchment and serif type. The note remembers your choice.

Five-hour windows use solid lines and weekly windows use dashed lines. Each meter shows the percentage used and its reset time in your Windows time zone. Leave the widget open for updates every five minutes, or select **Refresh**.

If a provider asks you to sign in, sign in through its client and select **Refresh**. The note labels stale readings. If a refresh fails, it keeps the earlier display and shows when it was last checked.

To open the note automatically at Windows sign-in, create a shortcut to **Launch.cmd** in the folder opened by entering `shell:startup` in the Windows Run dialog.

The interface uses C# and WinUI 3. The app is published with its .NET and Windows App SDK runtimes. **Launch.cmd** opens WinUI when it has been built and opens the WPF version on a fresh checkout. Close the WinUI note before republishing it. To build with a .NET 10 SDK, publish and then run the native preview check:

```powershell
./widget/Publish-WinUI.ps1
./widget/Test-WinUI.ps1
```

The preview check uses fixture data and writes one PNG per style to `.orchestra/winui-previews`. It also checks text contrast and layout.

Run the quota data and WPF fallback checks from the repository root:

```powershell
powershell -NoProfile -STA -ExecutionPolicy Bypass -File widget/test.ps1
```

Provider logos are from [Lobe Icons](https://github.com/lobehub/lobe-icons), using the dark PNG assets from version 1.97.0.
