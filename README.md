<img src="docs/images/icon.png" width="96" alt="Quota Desk icon">

# Quota Desk

Quota Desk is a Windows desktop widget that shows how much of your AI subscriptions you have used and when each limit resets. It reads Codex / ChatGPT, Claude, Antigravity and GitHub Copilot out of the box.

Quota Desk is an independent project. It is not affiliated with Anthropic, OpenAI, Google or GitHub.

<p>
  <a href="https://apps.microsoft.com/detail/9PHG8GBRNJQ1"><b>⬇ Get Quota Desk from the Microsoft Store</b></a>
  <br>
  <sub>Windows 11 (x64) · or the <a href="https://github.com/dn-lx/quota-desk/releases/latest/download/QuotaDesk-x64-Setup.exe">setup file</a> (<a href="https://github.com/dn-lx/quota-desk/releases/latest">release notes and checksum</a>)</sub>
</p>

<img src="docs/images/widget.png" width="440" alt="The Quota Desk widget: the tightest limit at the top, then 5-hour, weekly and monthly usage for each provider">

All screenshots show sample data.

## Install

**From the Microsoft Store (recommended).** Get [Quota Desk](https://apps.microsoft.com/detail/9PHG8GBRNJQ1). Microsoft signs it, so Windows shows no warning, and the Store keeps it up to date. Then continue with step 4.

**With the setup file.**

1. Download [QuotaDesk-x64-Setup.exe](https://github.com/dn-lx/quota-desk/releases/latest/download/QuotaDesk-x64-Setup.exe) and open it.
2. The setup file is not code-signed yet, so Windows SmartScreen may warn you. If you trust this repository, select **More info**, then **Run anyway**.
3. Follow the setup. The desktop shortcut is optional. No administrator rights are needed.
4. Open **Quota Desk** from Start, then sign in to your providers through their own programs. The card says when a program is missing or needs a sign-in, and has a button for it.

Both versions include the Node.js runtime that the usage reader needs. If WebView2 is missing, the setup file starts Microsoft's installer for it. To update by hand, run the newer setup over an app that was installed with the setup file; your preferences are kept. To remove either version, use **Settings → Apps** in Windows. The Store version's settings go with it; those of the setup version stay until you delete them.

## Usage details and updates

Click a subscription to open its details in a window of its own, which you can pin on top. Beside the quota limits it has tabs for tokens and estimated cost per model, day, hour, project and month, and for active time. A tab appears only when there is something to show. These come from the session logs on this computer, read by [TokScale](https://github.com/junhoyeo/tokscale), so they still work when a provider is signed out. Cost is an estimate at API list prices, not what your subscription charges. TokScale downloads public price lists; Quota Desk never signs in to TokScale or submits your usage.

**Overview** leads with what the period cost and whether that is up or down on the week before, then shows what prompt caching saved, where the tokens went, cost per day split by model, and plain sentences on what stands out (top model and project, busiest weekday and hour, cost per working hour). **Hours** adds a week-by-hour heatmap.

The Store updates the Store version. A copy installed with the setup file checks GitHub for a newer release shortly after it starts and every hour, installs it and restarts. The download is checked against the release's checksum. The setup file is not code-signed, so this trusts whoever can publish releases here. To switch it off, open **Settings**, then **Desktop**, and clear **Install updates automatically**.

## Mini widget, taskbar and tray

Turn these on in **Settings → Desktop**.

| View | Preview |
| --- | --- |
| **Mini widget**: floats anywhere on screen. Drag it from any point. | <img src="docs/images/mini.png" width="272" alt="Floating mini widget with one usage ring per provider"> |
| **Show on the taskbar**: places the mini widget at the right end of the taskbar, next to the clock area. | <img src="docs/images/taskbar.png" width="249" alt="Mini widget in its taskbar form"> |
| **System tray icon**: always in the notification area. Click it to open Quota Desk. | |

These views show each provider's weekly quota (the highest one when there are several), or its highest-used quota when it has no weekly limit. Hover over a gauge or focus it with the keyboard to see every reported limit and reset countdown.

## Details and styles

Select a provider in the widget to see its plan, reset times, pace and an estimate of when a limit runs out. **Style** offers 17 themes.

<p>
  <img src="docs/images/details.png" width="320" alt="Subscription details with usage, remaining share, reset time and pace for each limit">
  <img src="docs/images/styles.png" width="302" alt="The style gallery with 17 themes">
</p>

## Providers and privacy

Quota Desk reads usage only in ways the providers offer themselves. It never opens the sign-in that another app saved.

| Provider | What you need |
| --- | --- |
| Codex / ChatGPT | The [Codex](https://developers.openai.com/codex/cli) app or command-line program, signed in |
| Claude | [Claude Code](https://code.claude.com/docs/en/setup), signed in |
| Antigravity | The [Antigravity](https://antigravity.google/docs/install/) `agy` program, signed in |
| GitHub Copilot | The [GitHub Copilot CLI](https://docs.github.com/en/copilot/how-tos/copilot-cli/set-up-copilot-cli), signed in |
| OpenCode Go, MiniMax, OpenRouter, ElevenLabs | Your key for that provider, saved as a Windows environment variable |
| DeepSeek, Kimi | The same. These show the balance of the developer platform; a Kimi membership cannot be read. |

The first four are on at first. Turn the others on in **Settings → Providers**; the details of each provider name its variable. Cursor, Grok, Z.ai, Alibaba and Devin were removed in version 0.5.6, because they offer no such way for a personal plan.

The [privacy page](docs/PRIVACY.md) lists everything Quota Desk reads, stores and sends. Missing readings show as unavailable and cached readings as out of date. Usage refreshes every five minutes, and preferences are stored under `%LOCALAPPDATA%/OrchestraWidget`, or in the app's private folder with the Store version.

**History.** Each reading is also kept for 30 days in `history.jsonl` in that folder, on this computer only. The Quota tab uses it to chart how each limit was used up and where earlier windows ended.

**Provider status.** Every few minutes Quota Desk reads the public status pages of Claude (status.claude.com), OpenAI (status.openai.com) and GitHub (githubstatus.com). An incident shows as a mark on the provider's card and in its details. These are plain page reads: nothing about you or your usage is sent. To switch them off, open **Settings**, then **Desktop**, and clear **Show provider incidents**.

## Troubleshooting

| Problem | What to do |
| --- | --- |
| Windows warns about setup | The setup file is not signed yet; the Microsoft Store version is. Download only from this repository. To check the file, run `Get-FileHash QuotaDesk-x64-Setup.exe` in PowerShell and compare the result with the `.sha256` file of the [release](https://github.com/dn-lx/quota-desk/releases/latest). |
| A provider asks you to sign in | Select **Sign in** on its card, finish in the provider's app, then select **Refresh**. |
| "Provider app not found" | Quota Desk asks the provider's own program for your usage. Install the one listed under [Providers and privacy](#providers-and-privacy), then select **Refresh**. |
| "Usage unavailable" or "Out of date" | Check that the provider's own app works and that you are online, then select **Refresh**. A full reading can take up to a minute. |
| A provider is missing | Turn it on in **Settings → Providers**. |
| No token or cost tabs | They need session logs from that provider on this computer. |
| Quota Desk is not on screen | Click its icon in the notification area, or open it again from Start. |
| Setup says to close Quota Desk | Restart Windows and run setup again. |

## Report a problem

Open a [bug report](https://github.com/dn-lx/quota-desk/issues/new?template=bug_report.yml). Say what you did, what happened and which version you use; **Settings** shows the version. Issues are public, so never include tokens, keys, sign-in files or your email address. For a security problem, follow [SECURITY.md](SECURITY.md).

## Code signing policy

Quota Desk plans to use free code signing from [SignPath Foundation](https://signpath.org/). It is not active yet, so the setup file is unsigned. Microsoft signs the Store version. See the [code signing policy](docs/CODE_SIGNING_POLICY.md).

## Run from source

Open [Launch.cmd](widget/Launch.cmd). To add **Quota Desk** to the desktop and Start menu from the checkout:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File widget/Install-Shortcuts.ps1
```

To pin it, search for **Quota Desk** in Start, right-click the app and select **Pin to taskbar**. If you move the checkout, run the shortcut installer again.

## Setup for developers

Windows PowerShell 5.1 and .NET Framework provide WPF for Settings, the mini widget and the tray icon from a fresh checkout. The usage reader needs Node.js 22.19 or newer on PATH, and the programs of the providers you want to read.

For the widget, install Node.js, Rust, Microsoft C++ Build Tools and WebView2. Run `npm ci` in `widget/tauri`, then run [Publish-Tauri.ps1](widget/Publish-Tauri.ps1) from the repository root. Native builds are stored locally under `.orchestra`. See the [installer build guide](installer/README.md) to create and publish a release.

## Verification

Run `node --test widget/usage-reader.test.mjs` for the usage reader, [test.ps1](widget/test.ps1) with Windows PowerShell `-STA` for quota fixtures, and [test-companion.ps1](widget/test-companion.ps1) for the mini widget. GitHub runs these checks for every change on `develop` and `main`. The Tauri browser checks cover all 17 themes, contrast, keyboard focus and layout; see the [Tauri build and preview guide](widget/tauri/README.md).

To send a change, read [CONTRIBUTING.md](CONTRIBUTING.md). Changes in each version are in [CHANGELOG.md](CHANGELOG.md). Provider icon licensing is in [widget/logos/LICENSE](widget/logos/LICENSE).
