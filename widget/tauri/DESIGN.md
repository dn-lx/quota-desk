# Quota Desk Tauri design

The 440px widget uses a 44px drag bar with a bar-chart mark and five icon controls. A conic ring leads with the highest current usage. When all readings are stale, the summary labels the highest reading as last known.

Provider cards align short window names, 6px meters, percentages used, and countdowns. The cards keep full names for assistive technology and show exact reset times on hover and in subscription details. A shared reset appears once in the card header. Stale cards show an Out of date pill, dim the readings, and surface sign-in when required. At short heights, the provider list scrolls while the update footer stays visible.

Styles uses a four-column grid of ring-and-bar swatches for the 17 themes. Hover or keyboard focus previews a theme, selection applies it, and Escape restores the committed theme. Windows follows the system color scheme. The widget and dialogs share each theme’s palette, display font, and corner radius.

The main window uses Tauri window transparency and a single CSS border. The style preview dims the rounded card from inside its border. The separate Styles window uses an opaque surface and native decorations.

Subscription details fill the widget and can grow to the monitor work area. The provider heading and actions stay visible while the reading scrolls. A thin marker on each usage bar shows elapsed window time when available. The start time uses the reported window length and reset time. The even-spend guide divides remaining quota by the time until reset. Run-out estimates use the provider's recorded projection.
