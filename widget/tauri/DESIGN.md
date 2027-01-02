# Quota Desk Tauri design

The 440px widget uses a 44px drag bar with a bar-chart mark and five icon controls. A conic ring leads with the highest current usage, and the text beside it uses the same measure (percent used) with the reset countdown and time. When all readings are stale, the summary labels the highest reading as last known.

Provider cards align short window names, 6px meters, percentages used, and countdowns. The cards keep full names for assistive technology and show exact reset times on hover and in subscription details. A shared reset appears once in the card header. Stale cards show an Out of date pill, dim the readings, and surface sign-in when required. At short heights, the provider list scrolls while the update footer stays visible. Every usage row has the same height, with or without the day caption, so bars stay level with their names. A name too long for its column ends in an ellipsis and is given in full on hover and to assistive technology.

A current limit projected to end before its reset carries a warning line under its row (and in the summary when it is the tightest): a triangle icon and words, never colour alone. A firm projection is bold in the warning colour ("Runs out about …"); an early one is plain ink and hedged ("May run out about … · early estimate").

When no provider gives a limit or a balance, one sentence above the cards says what to do next, with its button: sign in or set up when exactly one provider needs it, refresh when a reading failed, or open Settings when none is chosen. When several need signing in or setting up, the sentence points to the buttons on their cards. It stays away while the first reading is under way.

Styles uses a four-column grid of ring-and-bar swatches for the 17 themes. Hover or keyboard focus previews a theme, selection applies it, and Escape restores the committed theme. Windows follows the system color scheme. The widget and dialogs share each theme’s palette, display font, and corner radius.

The main window uses Tauri window transparency and a single CSS border. The style preview dims the rounded card from inside its border. The separate Styles window uses an opaque surface and native decorations.

Subscription details fill the widget and can grow to the monitor work area. The provider heading and actions stay visible while the reading scrolls. Tabs share one row at 440px and form two rows of four on narrower windows; arrow keys, Home and End move between them, and each tab is linked to its panel.

The Quota tab shows a notice first only for a stale reading or a provider incident, then the limits, then plan, credits, source and time of check in small muted text. Each limit leads with used, remaining and the reset, followed by one line on pace; window start, elapsed time and the even-spend guide are secondary. A thin marker on each usage bar shows elapsed window time when available. The start time uses the reported window length and reset time. The even-spend guide divides remaining quota by the time until reset. Run-out estimates use the provider's recorded projection and are not shown for stale readings or while the last refresh failed. The Overview tab states the period totals once, in its headline card.
