# Privacy

Quota Desk has no account, no server of its own, no advertising and no usage tracking. The project never receives your usage, your keys or your files.

To show your usage, the app asks the providers' own programs on your computer. It does not open their saved sign-ins. This page lists what it reads, stores and sends. It was checked on 26 December 2026 against the code and the bundled [TokScale](https://github.com/junhoyeo/tokscale) 4.24.0. It describes version 0.5.6 and newer; version 0.5.5 and older read the saved sign-ins.

## What it reads

**Usage.** Quota Desk asks each provider that is turned on, about every five minutes. Codex, Claude, Antigravity and GitHub Copilot are on at first; you can change this in **Settings → Providers**.

| Provider | How it is asked |
| --- | --- |
| Codex / ChatGPT | The installed Codex program, through its [app server](https://learn.chatgpt.com/docs/app-server) |
| Claude | The installed Claude Code program, with its `/usage` command |
| Antigravity | The installed `agy` program, with its [usage command](https://antigravity.google/docs/cli/reference) |
| GitHub Copilot | The installed GitHub Copilot CLI, with its [quota request](https://docs.github.com/en/copilot/how-tos/copilot-sdk/features/usage-and-billing) |
| Others, off at first | The provider's documented address, with a key that you saved as an environment variable |

Quota Desk starts these programs, and each one uses its own sign-in as it does when you use it yourself. Quota Desk does not read that sign-in. A program can renew its own sign-in or keep its own logs when it runs.

The keys are `OPENCODE_API_KEY`, `MINIMAX_API_KEY`, `DEEPSEEK_API_KEY`, `OPENROUTER_API_KEY`, `ELEVENLABS_API_KEY` and `MOONSHOT_API_KEY` (Kimi). Quota Desk reads them from your environment variables and does not save, print or log them.

**Session logs.** When you open a provider's details, TokScale reads the session logs of Codex, Claude Code, Antigravity, Copilot or Kimi on this computer to count tokens and estimate cost. The logs can contain your conversations. TokScale takes the counts, model names, times and project folder names from them. It does not upload them.

## What it stores

Everything stays on this computer.

| Place | Content |
| --- | --- |
| `%LOCALAPPDATA%\OrchestraWidget` | Your settings and window positions, the last usage reading, 30 days of usage percentages, model prices and the last downloaded update |
| `%LOCALAPPDATA%\local.orchestra.quota` | Browser data of the widget window (WebView2), such as the size of the details window |
| `%APPDATA%\tokscale` | TokScale's settings, public price lists and the counts it took from your session logs. These can include session titles and project folder names. |
| Windows registry | The uninstall entry, and a start entry if you turn on **Start with Windows** |

Uninstalling removes the program and its registry entries. It keeps the three folders above, so a new install finds your settings. Delete them by hand if you want them gone. Version 0.5.5 and older also kept the last usage reading per provider in `%USERPROFILE%\.cache\quota-axi`, which is no longer used.

**The Microsoft Store version** saves its own settings and browser data in its private folder under `%LOCALAPPDATA%\Packages`, starts with Windows through its package instead of the registry, and Windows removes all of that when you uninstall it. If the setup version was used on the same account before, the folders above can still exist and be read; delete them by hand if you want them gone.

## What it sends, and where

As with any connection, the other side sees your IP address.

**To ask for your usage**, about every five minutes, only for providers that are turned on:

| Provider | Address |
| --- | --- |
| Codex / ChatGPT, Claude, Antigravity, GitHub Copilot | Nothing directly. The provider's own program contacts the provider. |
| Kimi | `api.moonshot.ai` |
| OpenCode Go | `opencode.ai` |
| MiniMax | `api.minimax.io` |
| DeepSeek | `api.deepseek.com` |
| OpenRouter | `openrouter.ai` |
| ElevenLabs | `api.elevenlabs.io` |

Each key goes only to its own provider, with the program name QuotaDesk. The replies can include account details. Quota Desk shows and stores only usage, balance, reset times and the plan name.

**Without your keys and without your usage:**

| Address | Why | How often |
| --- | --- | --- |
| `api.github.com`, `github.com` and GitHub's download servers | Look for a new Quota Desk version and download it | Shortly after start, then every hour. Turn it off in **Settings → Desktop → Install updates automatically**, or during setup. The Microsoft Store version never does this; the Store updates it. |
| `status.claude.com`, `status.openai.com`, `www.githubstatus.com` | Show incidents at the providers | At most every five minutes. Turn it off in **Settings → Desktop → Show provider incidents**, or during setup. |
| `raw.githubusercontent.com`, `openrouter.ai`, `models.dev` | Download public price lists for the cost estimate | When you open a provider's details, at most about once an hour |

If you never open a provider's details, the price lists are not downloaded.

Setup shows a summary of this page and offers both switches before it installs anything. An installation without windows (`/S`), such as with WinGet, skips that page and leaves both on unless you switched them off before.

Setup downloads Microsoft's WebView2 only if it is missing. WebView2 is part of Windows and follows [Microsoft's privacy statement](https://privacy.microsoft.com/privacystatement).

## Other companies

What a provider does with these requests is covered by its own privacy policy. The app is independent of all of them.

## Questions

Open an [issue](https://github.com/dn-lx/quota-desk/issues). Issues are public, so leave out tokens, email addresses and anything else that is private.
