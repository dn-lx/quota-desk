# Quota Desk Tauri design

The 440px widget uses a 44px drag bar with a bar-chart mark and five icon controls. A conic ring leads with the highest current usage. When all readings are stale, the summary labels the highest reading as last known.

Provider cards align short window names, 6px meters, percentages used, and countdowns. The cards keep full names for assistive technology and show exact reset times on hover and in subscription details. A shared reset appears once in the card header. Stale cards show an Out of date pill, dim the readings, and surface sign-in when required. At short heights, the provider list scrolls while the update footer stays visible.

Styles uses a four-column grid of ring-and-bar swatches for the 17 themes. Hover or keyboard focus previews a theme, selection applies it, and Escape restores the committed theme. Windows follows the system color scheme. The widget and dialogs share each theme’s palette, display font, and corner radius.
