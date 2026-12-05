# Quota Desk design

The full widget gives the Quota Desk heading visual weight and aligns the toolbar with the right edge. Each provider has a logo and a distinct heading. Align window names, usage meters, percentages, and reset timing, and keep both Antigravity model groups in 5-hour, then weekly order.

All widgets expose the same 17 themes. Use the same theme names in persisted preferences and Style galleries. Treat each miniature Style preview as a sample of the theme's surface, mark, and meters.

The floating pill uses a 28px ring around each provider logo, with the percentage used beside it. Drag from any part of the pill across the full display area. The optional taskbar strip uses a 23px ring and a compact, rounded theme surface centred vertically just left of the notification area. Dim stale arcs and use muted ink for stale percentages below the warning threshold. A warning dot marks stale usage or an exhausted secondary limit. An unavailable reading shows an empty ring and a dash.

The mini widget and 320px tray panel show the highest-used weekly window per provider, or the highest-used window overall for providers without a weekly quota. The tray panel gives each provider a logo badge, name, 4px meter and right-aligned percentage. Show the selected window's short name and countdown beneath the meter, with an Out of date prefix when stale or the provider status when usage is unavailable. The list scrolls when needed. Tooltips and accessible names list every window with the selected window first.

## Settings

The shared Windows Settings window has Providers and Desktop tabs. Keep Save and Cancel in view and let individual tabs scroll only when the screen height requires it.

- Use the Windows system typeface, an ink-blue surface, and mint for selection and focus. Respect Windows high contrast and retain the standard window controls.
- List the default provider logos first, then the rest of the catalog, with a count beside the heading. A hint under the providers points to Style on the widget for themes.
- Use standard radio and checkbox semantics and keep their full row interactive. Escape closes without saving. Enable Save when a selection changes and reopen the widget after saving.
