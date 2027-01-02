# Changelog

Copied from the [release notes](https://github.com/dn-lx/quota-desk/releases). Dates are the release dates in UTC.

## [0.5.7](https://github.com/dn-lx/quota-desk/releases/tag/v0.5.7) - 2027-01-02

- The widget warns you when a limit is likely to run out before it resets, and says when.
- When no usage can be shown, one sentence says what to do next, with the button for it.
- The details window puts the limits first and its eight tabs in one row. The arrow keys move between them.
- A failed refresh is shown as failed, with the last reading, and no longer looks finished.
- Quota Desk is also in the [Microsoft Store](https://apps.microsoft.com/detail/9PHG8GBRNJQ1), and its website has a new address: [quota-desk.dnlx.net](https://quota-desk.dnlx.net/).

## [0.5.6](https://github.com/dn-lx/quota-desk/releases/tag/v0.5.6) - 2026-12-26

- Quota Desk no longer reads the sign-ins that other apps saved. It asks each provider's own program, or uses a documented address with your own key.
- Claude needs Claude Code, and GitHub Copilot needs the GitHub Copilot CLI. A card now says when the program is missing and has a button to set it up.
- Readings are much faster, because all providers are asked at the same time.
- OpenRouter, DeepSeek and Kimi show your balance. Kimi and OpenCode Go now need a key; a Kimi membership can no longer be read.
- Cursor, Grok, Z.ai, Alibaba and Devin were removed, because they offer no such way to read a personal plan.

## [0.5.5](https://github.com/dn-lx/quota-desk/releases/tag/v0.5.5) - 2026-12-26

- Setup has a new Privacy page. It explains what Quota Desk reads and sends, and lets you turn off automatic updates and provider incidents before anything is installed.
- Automatic updates keep the choices you already made.
- Setup, the launcher and the widget now all show the same version number in Windows.

## [0.5.4](https://github.com/dn-lx/quota-desk/releases/tag/v0.5.4) - 2026-12-26

- Settings has a new switch, Show provider incidents, that stops Quota Desk from reading the status pages of Claude, OpenAI and GitHub.
- Turning the mini widget or its taskbar placement on or off from the tray icon no longer turns automatic updates back on.
- Setup can install, update and uninstall without asking anything, and the licenses of the bundled programs are now included.
- Releases are now built and tested on GitHub, including on Windows 11 for ARM and with German, Turkish and Arabic settings.

## [0.5.3](https://github.com/dn-lx/quota-desk/releases/tag/v0.5.3) - 2026-12-19

- Weekly usage bars now mark today's place in the window: a tick with "Now: day 5 of 7". The details view shows the same.

## [0.5.2](https://github.com/dn-lx/quota-desk/releases/tag/v0.5.2) - 2026-12-11

- An expired Claude sign-in token is now renewed automatically, so Quota Desk no longer keeps asking you to sign in again.

## [0.5.1](https://github.com/dn-lx/quota-desk/releases/tag/v0.5.1) - 2026-12-09

- Running widgets check for a new release every hour instead of every six hours.

## [0.5.0](https://github.com/dn-lx/quota-desk/releases/tag/v0.5.0) - 2026-12-09

- Each quota limit now has a chart of its recent use and where earlier windows ended (30 days of readings, kept only on this computer).
- Provider status: an incident at Claude, OpenAI or GitHub shows on the provider's card and in its details.
- A new Overview tab leads with cost and its trend, what the cache saved, where tokens went, cost per day by model and plain-language findings; Hours gains a week-by-hour heatmap.
- Token reports have an All time period beside Today, 7 days and 30 days.

## [0.4.3](https://github.com/dn-lx/quota-desk/releases/tag/v0.4.3) - 2026-12-08

- Settings and Styles no longer add taskbar icons (their minimize buttons are gone; close them instead).
- Settings opens faster.
- Slow connections no longer cut off the update download.

## [0.4.2](https://github.com/dn-lx/quota-desk/releases/tag/v0.4.2) - 2026-12-08

- Quota Desk opened from the tray icon stays open when you click elsewhere.

## [0.4.1](https://github.com/dn-lx/quota-desk/releases/tag/v0.4.1) - 2026-12-08

- Clicking the system tray icon opens Quota Desk. The icon is always shown, and the small tray panel is gone.
- Settings shows the installed version.

## [0.4.0](https://github.com/dn-lx/quota-desk/releases/tag/v0.4.0) - 2026-12-07

- Details window is wider, resizable and remembers its size.
- New Overview tab with cost, token and activity analytics from TokScale.
- The Quota tab is hidden when there is no quota data.
- Refresh button in the details header; Sign in is on the widget's card only.
- Settings: Start with Windows.
- Updates replace the shortcut icons.

## [0.3.1](https://github.com/dn-lx/quota-desk/releases/tag/v0.3.1) - 2026-12-07

The new Quota Desk icon now appears in setup, the uninstaller and the widget and Settings headers.

## [0.3.0](https://github.com/dn-lx/quota-desk/releases/tag/v0.3.0) - 2026-12-07

- Details window: tabs for tokens and estimated cost per model, day, hour, project and month, plus active time (read locally by TokScale). Pin it on top; no taskbar button.
- Signed out? The last 7 days of local usage are still shown.
- Matching headers on Styles and Settings, and a minimize button on the widget.
- Installed copies now update themselves from GitHub releases (switch off under Settings > Desktop).
- New icon.

Unsigned build. If you have an older version, install this one by hand once; later releases install automatically.

## [0.2.7](https://github.com/dn-lx/quota-desk/releases/tag/v0.2.7) - 2026-12-06

### Fixed

- GitHub Copilot now shows its usage right after you sign in. A full reading of all four providers can take over a minute, and Quota Desk used to give up at 60 seconds; it now waits up to 150.

## [0.2.6](https://github.com/dn-lx/quota-desk/releases/tag/v0.2.6) - 2026-12-06

### Fixed

- A terminal window no longer flashes on screen during a refresh. Antigravity's command-line tool checks for updates in the background and opens a console while doing it; Quota Desk now turns that check off for its own readings. Running `agy` yourself still updates it as before.

## [0.2.5](https://github.com/dn-lx/quota-desk/releases/tag/v0.2.5) - 2026-12-05

Windows x64 installer.

- The taskbar widget and tray panel now show Gemini quota only for Antigravity; the full widget still lists the Claude+GPT pool

## [0.2.4](https://github.com/dn-lx/quota-desk/releases/tag/v0.2.4) - 2026-12-05

Windows x64 installer.

- Settings shows one provider list with your selected ones on top
- OpenCode Go, Z.ai and Copilot sign-in fixed
- Clicking the taskbar widget brings Quota Desk to the front; click elsewhere to send it back
- Settings window follows the widget theme

## [0.2.1-preview](https://github.com/dn-lx/quota-desk/releases/tag/v0.2.1-preview) - 2026-12-05

Quota Desk 0.2.1 is an unsigned preview for Windows 11 x64. Close Quota Desk before installing over an earlier version. Setup keeps your widget preferences.

- Click a provider card to see quota used, quota remaining, reset times, and connection status.
- Sign-in actions are available for all 15 providers. Some providers require their own app or an API key to connect usage.
- The Style chooser opens in a centered window with live previews for all 17 themes.
- Provider logos have light and dark variants, and the widget cards have more space.

Download the Windows setup file below. Its SHA-256 checksum is included alongside it.

## [0.2.0-preview](https://github.com/dn-lx/quota-desk/releases/tag/v0.2.0-preview) - 2026-12-04

### Download for Windows 11 x64

Download and run **QuotaDesk-0.2.0-x64-Setup.exe**, then open **Quota Desk** from Start. This preview installer is unsigned. The SHA-256 checksum is attached.

- A redesigned dashboard and 16 themes in Tauri, WinUI 3, and WPF.
- Antigravity shows each 5-hour limit before its weekly limit.
- Settings → Desktop turns on the always-on-top mini widget and the system tray icon near the clock.
- Setup includes the quota reader and its runtime. First launch guides you through choosing and connecting providers.

Install, first launch, live usage, reinstall, and uninstall were exercised on a Windows 11 PC with an isolated settings folder. A clean Windows VM and signing are pending.
