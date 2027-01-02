# Microsoft Store listing

Plain text only: the Store shows no formatting and allows no links in the description.

## Description

```text
Quota Desk is a desktop widget that shows how much of your AI subscriptions you have used and when each limit resets.

AT A GLANCE
The limit that runs out first is at the top. Below it are the 5-hour, weekly and monthly limits of each provider, with a countdown to the reset. Usage refreshes every five minutes.

WILL IT LAST?
The widget warns you when a limit is likely to run out before it resets. Open a provider to see your pace and the estimate. Token counts and estimated cost per model, day and project come from the session logs on your PC.

SMALL OR LARGE
Keep the full widget on your desktop, use the mini widget that floats on your screen or sits on the taskbar, or open it from the tray icon. Choose from 17 styles.

WHAT YOU NEED
Quota Desk asks the providers' own programs, so you need the ones you use, installed and signed in: Codex, Claude Code, Antigravity (agy) or GitHub Copilot CLI. A card tells you when a program is missing or needs a sign-in.
OpenRouter, DeepSeek, Kimi, MiniMax, ElevenLabs and OpenCode Go work with your own API key, saved as a Windows environment variable.

PRIVATE
There is no account, no advertising and no usage tracking. Quota Desk has no server and does not open the sign-ins that other programs saved. The privacy policy lists every address it contacts.

GOOD TO KNOW
Cost is an estimate at API list prices, not what your subscription charges. Quota Desk is an independent open source project. It is not affiliated with Anthropic, OpenAI, Google or GitHub.
```

## What's new in this version

Version 0.5.7:

```text
- The widget warns you when a limit is likely to run out before it resets, and says when.
- When no usage can be shown, one sentence says what to do next, with the button for it.
- The details window puts the limits first and all tabs in one row.
- A failed refresh is shown as failed, with the last reading.
```

## Product features

One per field:

```text
Usage and reset times of several AI subscriptions in one widget
The limit that runs out first, always at the top
Pace, and an estimate of when a limit runs out
Tokens and estimated cost per model, day and project
Mini widget for your screen or the taskbar
Tray icon and optional start with Windows
17 styles, including high contrast
No account, no advertising and no usage tracking
```

## Short description

```text
See how much of your AI subscriptions you have used and when each limit resets, in a widget on your desktop. For Codex, Claude, Antigravity, GitHub Copilot and more.
```

## Search terms

One per field:

```text
AI usage
quota widget
usage limits
token usage
desktop widget
rate limit
AI subscriptions
```

## Images

1920×1080, with sample data only. `widget/tauri/store-screenshots.mjs` takes them again.

| File | Caption |
| --- | --- |
| `1-widget.png` | Usage and reset times of your subscriptions in one widget |
| `2-details.png` | Pace, reset times, tokens and estimated cost |
| `3-styles.png` | 17 styles |
| `4-mini.png` | Mini widget for your screen or the taskbar |
| `icon-300.png` | Store logo, 1:1 app tile icon (300×300); no caption |

## Other fields

| Field | Value |
| --- | --- |
| Price and markets | Free, all markets |
| Category | Developer tools |
| Website | `https://quota-desk.dnlx.net/` |
| Support contact | `https://github.com/dn-lx/quota-desk/issues` |
| Privacy policy | `https://github.com/dn-lx/quota-desk/blob/main/docs/PRIVACY.md` |
| Restricted capability `runFullTrust` | Quota Desk is a desktop app packaged as MSIX. Full trust is needed to run its Win32 desktop process, its PowerShell and Node.js helpers inside the package, and the command-line programs of the AI providers that the user has installed, which it asks for the user's usage. |
| Notes for certification | No account is needed to start the app. On first start, the Settings window opens; click Start Quota Desk to open the widget. Usage numbers appear only when a provider's own program (Codex, Claude Code, Antigravity or GitHub Copilot CLI) is installed and signed in. Without one, each card correctly shows that the program is missing or needs a sign-in, and Refresh, Style, Settings, the mini widget and the tray icon can still be tested. To close the app, use Quit in the tray icon's menu. |
