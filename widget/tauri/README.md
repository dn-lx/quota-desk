# Tauri quota note

This version keeps the quota reader in the parent folder. TypeScript renders the note, CSS defines sixteen styles, and Tauri provides the borderless Windows window and local bridge. The fixture preview has no access to provider accounts.

## Design and verification

[DESIGN.md](DESIGN.md) records the widget's visual choices. The work uses Orchestra's [designer skill](../../.agents/skills/orch-designer/SKILL.md) with the starter's targeted rendered verification. The local UI/UX Pro Max query supported tabular percentages, readable line height and named contrast pairs. Impeccable's Operate guidance informed the fixed reading order and compact toolbar. The theme marks are original vectors, and the provider logos are the existing vendored assets. The style dialog uses a native HTML dialog with keyboard dismissal and focus return.

## Build and preview

Install Node.js, the Rust MSVC toolchain, Microsoft C++ Build Tools, and WebView2 as described in the [Tauri prerequisites](https://v2.tauri.app/start/prerequisites/). From this folder, run `npm ci`. From the repository root, `./widget/Publish-Tauri.ps1` builds the frontend and copies the native executable to `.orchestra/widget-tauri`. Close an already running Tauri note before replacing its executable. On this workstation the optional `-PortableToolchain` uses the user-local Rust, LLVM and Microsoft build libraries under `orch-tools`.

To verify only the web view, run `npm run build` then `npm run preview -- --host 127.0.0.1 --port 4217 --strictPort`. Run `node verify.mjs` in another shell from this folder. It uses fixed quota data, checks all sixteen styles for contrast, clipping and layout, checks keyboard focus/dismissal and a narrow window, and saves PNGs to `.orchestra/tauri-previews`.

The browser preview verifies the rendered frontend. The desktop launch is the check for the quota bridge, pinning and window behavior.
