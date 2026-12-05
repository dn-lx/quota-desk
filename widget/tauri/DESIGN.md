# Quota Desk widget design

Surface: Operate. The purpose is to scan usage and reset times in one glance. Retain all four provider logos and show all eleven quota windows at the note's intended size.

- Use one aligned provider column and a fixed numeric column. Give usage values and reset times separate visual weights. Keep the distinction between continuous 5-hour meters and dashed weekly meters.
- Align the close button and bottom legend to the card edges. Use a single toolbar with a visual Style gallery, refresh, pin and close.
- Use semantic surface, text, muted, edge, accent and warning colors per theme. Maintain readable dark, light and high contrast styles. Give themes an illustrated emblem and restrained texture and material treatments that keep quota text readable.
- Use installed Windows font families, with system UI for body copy and tabular digits for usage percentages. Prefer 12px body labels and keep secondary text readable.
- Open Styles in a centered desktop window with the same window chrome, palette, header and tile spacing as Settings. Preview on hover or focus, commit when a style is selected, and restore the active theme on Escape. Respect reduced motion.

Use light or dark provider marks to match the card surface, including in Settings. Give the percentage more weight than the reset time. Space provider cards apart and make each one open usage details with remaining quota, reset times, connection status and provider-specific sign-in. When the usage reader reports an authentication issue, also show the sign-in action on the card. The mini widget uses one gauge per provider to summarize the highest reading.

Windows adapts automatically to the system light or dark mode with Fluent surfaces and subtle elevation. Aurora uses a pale ribbon above quiet cards. Neon Noir uses amber details, asymmetrical corners, and fine interval ticks. Paper uses ruled provider cards. Cyberpunk uses skewed meters and cut corners. Liquid Glass uses layered translucent surfaces. Holographic and Futuristic HUD use technical grids and corner reticles. Black & Gold uses thin, warm metallic details. Minimal reduces the visible framing. Cartoon uses raised, rounded surfaces.
