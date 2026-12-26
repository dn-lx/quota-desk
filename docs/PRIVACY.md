# Privacy

Quota Desk has no account, no server of its own, no advertising and no usage tracking. The project never receives your usage, your sign-ins or your files.

To show your usage, the app does read sign-ins that are already on your computer and sends them to the provider they belong to. This page lists what it reads, stores and sends. It was checked on 25 December 2026 against the code and the two bundled readers, [quota-axi](https://github.com/kunchenguid/quota-axi) 0.1.70 and [TokScale](https://github.com/junhoyeo/tokscale) 4.24.0.

## What it reads

**Sign-ins.** quota-axi reads the sign-in of each provider that is turned on. Codex, Claude, Antigravity and GitHub Copilot are on at first; you can change this in **Settings → Providers**.

| Provider | Read on this computer |
| --- | --- |
| Codex / ChatGPT | `.codex\auth.json`, then Pi's `auth.json`. If those do not work, it asks the installed Codex program. |
| Claude | The `CLAUDE_CODE_OAUTH_TOKEN` variable or `.claude\.credentials.json` |
| Antigravity | No sign-in file. It asks the installed `agy` program or a running Antigravity on this computer. |
| GitHub Copilot | The Copilot sign-in file, the Copilot entry in Windows Credential Manager (only after you select **Sign in**), or the GitHub CLI's `hosts.yml` |
| Others, off at first | The sign-in of that provider's app, OpenCode or Pi, or the key you saved as an environment variable. See the [quota-axi list](https://github.com/kunchenguid/quota-axi#provider-credential-sources). |

Quota Desk and quota-axi do not save, print or log passwords, tokens or keys, and do not change these sign-ins. When a Claude sign-in has expired, Quota Desk runs Claude Code's own `claude doctor` command, and Claude Code renews it. The Codex and Grok programs can renew their own sign-ins in the same way.

**Session logs.** When you open a provider's details, TokScale reads the session logs of Codex, Claude Code, Antigravity, Copilot, Kimi or Grok on this computer to count tokens and estimate cost. The logs can contain your conversations. TokScale takes the counts, model names, times and project folder names from them. It does not upload them.

## What it stores

Everything stays on this computer.

| Place | Content |
| --- | --- |
| `%LOCALAPPDATA%\OrchestraWidget` | Your settings and window positions, the last usage reading, 30 days of usage percentages, model prices and the last downloaded update |
| `%LOCALAPPDATA%\local.orchestra.quota` | Browser data of the widget window (WebView2), such as the size of the details window |
| `%USERPROFILE%\.cache\quota-axi` | The last usage reading per provider, without tokens or account names |
| `%APPDATA%\tokscale` | TokScale's settings, public price lists and the counts it took from your session logs. These can include session titles and project folder names. |
| Windows registry | The uninstall entry, and a start entry if you turn on **Start with Windows** |

Uninstalling removes the program and its registry entries. It keeps the four folders above, so a new install finds your settings. Delete them by hand if you want them gone.

## What it sends, and where

As with any connection, the other side sees your IP address.

**With your sign-in**, about every five minutes, only for providers that are turned on:

| Provider | Address |
| --- | --- |
| Claude | `api.anthropic.com/api/oauth/usage` and `/api/oauth/profile` |
| Codex / ChatGPT | `chatgpt.com/backend-api/wham/usage`, or `/backend-api/codex/usage` if the first does not answer |
| GitHub Copilot | `api.github.com/copilot_internal/user` |
| Antigravity | Nothing directly. Its own program contacts Google. |
| Cursor | `api2.cursor.sh` |
| Grok | `grok.com`, `cli-chat-proxy.grok.com`, `api.x.ai` |
| Kimi | `api.kimi.com` or `api.kimi.ai` |
| Z.ai | `api.z.ai` or `open.bigmodel.cn` |
| Alibaba | Nothing directly. Its own `bl` program contacts Alibaba. |
| OpenCode Go | `opencode.ai` |
| MiniMax | `api.minimax.io` or `api.minimaxi.com` |
| DeepSeek | `api.deepseek.com` |
| OpenRouter | `openrouter.ai` |
| ElevenLabs | `api.elevenlabs.io` |
| Devin | `server.codeium.com` |

Each sign-in goes only to its own provider, and the request asks for usage and plan information. The replies can include account details such as your email address. Quota Desk does not show or store them. For Claude and Copilot, quota-axi sends the program name of Claude Code or the Copilot CLI with the request, not the name Quota Desk. If you have set a proxy in the standard proxy variables, quota-axi uses it.

**Without your sign-in and without your usage:**

| Address | Why | How often |
| --- | --- | --- |
| `api.github.com`, `github.com` and GitHub's download servers | Look for a new Quota Desk version and download it | Shortly after start, then every hour. Turn it off in **Settings → Desktop → Install updates automatically**, or during setup. |
| `status.claude.com`, `status.openai.com`, `www.githubstatus.com` | Show incidents at the providers | At most every five minutes. Turn it off in **Settings → Desktop → Show provider incidents**, or during setup. |
| `raw.githubusercontent.com`, `openrouter.ai`, `models.dev` | Download public price lists for the cost estimate | When you open a provider's details, at most about once an hour |

If you never open a provider's details, the price lists are not downloaded.

Setup shows a summary of this page and offers both switches before it installs anything. An installation without windows (`/S`), such as with WinGet, skips that page and leaves both on unless you switched them off before.

Setup downloads Microsoft's WebView2 only if it is missing. WebView2 is part of Windows and follows [Microsoft's privacy statement](https://privacy.microsoft.com/privacystatement).

## Other companies

What a provider does with these requests is covered by its own privacy policy. The app is independent of all of them.

## Questions

Open an [issue](https://github.com/dn-lx/quota-desk/issues). Issues are public, so leave out tokens, email addresses and anything else that is private.
