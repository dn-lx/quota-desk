using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Web.Script.Serialization;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Forms = System.Windows.Forms;

namespace QuotaDesk
{
    public sealed class Companion
    {
        public sealed class Options { public bool mini { get; set; } public bool tray { get; set; } }
        public sealed class Position { public int x { get; set; } public int y { get; set; } }
        public sealed class Prefs { public string style { get; set; } public string @interface { get; set; } public string[] providers { get; set; } }
        public sealed class Snapshot { public string CheckedAt { get; set; } public string AttemptedAt { get; set; } public Card[] Cards { get; set; } }
        public sealed class Card { public string Name { get; set; } public string Status { get; set; } public Reading[] Windows { get; set; } }
        public sealed class Reading { public string Label { get; set; } public string Kind { get; set; } public double Used { get; set; } public string Reset { get; set; } public string ResetsAt { get; set; } }
        public sealed class Theme
        {
            public string name { get; set; }
            public string id { get; set; }
            public string font { get; set; }
            public string colors { get; set; }
            public string providers { get; set; }
            public string lightColors { get; set; }
            public string lightProviders { get; set; }
        }

        private const string Separator = " \u00b7 ";
        private static readonly string[] Defaults = { "Codex / ChatGPT", "Claude", "Antigravity", "GitHub Copilot" };
        private static readonly JavaScriptSerializer Json = new JavaScriptSerializer();
        private readonly string root, data;
        private readonly Theme[] themes;
        private readonly Application app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        private readonly DispatcherTimer timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(2) };
        private readonly Window miniWindow, trayWindow;
        private readonly Forms.NotifyIcon tray;
        private readonly Forms.ToolStripMenuItem miniToggle;
        private Process reader;
        private string signature;
        private DateTime requestedAt;
        private DateTime rebuiltAt;
        private DateTime trayDismissedAt;
        private System.Drawing.Point trayAnchor;
        private bool moving;

        private Companion(string root)
        {
            this.root = root;
            string local = Environment.GetEnvironmentVariable("LOCALAPPDATA") ?? Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            data = Path.Combine(local, "OrchestraWidget");
            themes = Json.Deserialize<Theme[]>(File.ReadAllText(Path.Combine(root, "themes.json")));
            miniWindow = CreateWindow("Quota Desk Mini");
            trayWindow = CreateWindow("Quota Desk Tray");
            miniWindow.ContextMenu = new ContextMenu();
            AddMiniMenu("Open Quota Desk", OpenMain);
            AddMiniMenu("Settings", OpenSettings);
            AddMiniMenu("Hide mini widget", ToggleMini);
            miniWindow.MouseLeftButtonDown += (_, e) =>
            {
                if (e.Source is Button) return;
                moving = true;
                try { miniWindow.DragMove(); SaveLocation(); }
                catch (InvalidOperationException) { }
                finally { moving = false; }
            };
            trayWindow.Deactivated += (_, __) =>
            {
                trayDismissedAt = DateTime.UtcNow;
                trayWindow.Hide();
            };
            trayWindow.KeyDown += (_, e) => { if (e.Key == Key.Escape) trayWindow.Hide(); };
            trayWindow.SizeChanged += (_, __) =>
            {
                if (trayWindow.IsVisible) trayWindow.Dispatcher.BeginInvoke(DispatcherPriority.Loaded, new Action(PlaceTray));
            };
            var menu = new Forms.ContextMenuStrip();
            menu.Items.Add("Open Quota Desk", null, (_, __) => OpenMain());
            miniToggle = new Forms.ToolStripMenuItem("Show mini widget");
            miniToggle.Click += (_, __) => ToggleMini();
            menu.Items.Add(miniToggle);
            menu.Items.Add("Settings", null, (_, __) => OpenSettings());
            menu.Items.Add("Quit", null, (_, __) => { CloseMain(); app.Shutdown(); });
            tray = new Forms.NotifyIcon
            {
                Icon = new System.Drawing.Icon(Path.Combine(root, "tauri", "src-tauri", "icons", "icon.ico")),
                Text = "Quota Desk",
                ContextMenuStrip = menu
            };
            tray.MouseClick += (_, e) => { if (e.Button == Forms.MouseButtons.Left) ToggleTray(); };
            timer.Tick += (_, __) => { if (!moving) Update(); };
        }

        public static void Run(string root)
        {
            var companion = new Companion(root);
            try
            {
                if (companion.Update())
                {
                    companion.timer.Start();
                    companion.app.Run();
                }
            }
            finally
            {
                companion.timer.Stop();
                companion.tray.Visible = false;
                companion.tray.Icon.Dispose();
                companion.tray.ContextMenuStrip.Dispose();
                companion.tray.Dispose();
                if (companion.reader != null) companion.reader.Dispose();
            }
        }

        private static Window CreateWindow(string title)
        {
            return new Window
            {
                Title = title, ShowInTaskbar = false, Topmost = true, WindowStyle = WindowStyle.None,
                ResizeMode = ResizeMode.NoResize, SizeToContent = SizeToContent.WidthAndHeight,
                AllowsTransparency = true, Background = Brushes.Transparent
            };
        }

        private void AddMiniMenu(string title, Action run)
        {
            var item = new MenuItem { Header = title };
            item.Click += (_, __) => run();
            miniWindow.ContextMenu.Items.Add(item);
        }

        private void ToggleMini()
        {
            var options = Load<Options>("view-options.json") ?? new Options();
            options.mini = !options.mini;
            Save("view-options.json", options);
            Update();
        }

        private void ToggleTray()
        {
            if (trayWindow.IsVisible) { trayWindow.Hide(); return; }
            if (DateTime.UtcNow - trayDismissedAt < TimeSpan.FromMilliseconds(200)) return;
            trayAnchor = Forms.Cursor.Position;
            trayWindow.Show();
            PlaceTray();
            var screen = Forms.Screen.FromPoint(trayAnchor);
            var transform = PresentationSource.FromVisual(trayWindow).CompositionTarget.TransformFromDevice;
            trayWindow.MaxHeight = (screen.WorkingArea.Height - 12) * transform.M22;
            trayWindow.UpdateLayout();
            PlaceTray();
            trayWindow.Activate();
            trayWindow.MoveFocus(new TraversalRequest(FocusNavigationDirection.First));
        }

        private void PlaceTray()
        {
            if (!trayWindow.IsVisible) return;
            var screen = Forms.Screen.FromPoint(trayAnchor);
            RectPixels rect;
            if (GetWindowRect(new WindowInteropHelper(trayWindow).Handle, out rect))
                Place(trayWindow, trayAnchor.X - (rect.Right - rect.Left) / 2, screen.WorkingArea.Bottom - (rect.Bottom - rect.Top) - 6, screen);
        }

        private bool Update()
        {
            var options = Load<Options>("view-options.json") ?? new Options();
            if (!options.mini && !options.tray)
            {
                if (timer.IsEnabled) app.Shutdown();
                return false;
            }
            var prefs = Load<Prefs>("position.json") ?? new Prefs();
            var snapshot = Load<Snapshot>("usage-snapshot.json");
            string[] names = prefs.providers ?? Defaults;
            bool stale = snapshot != null && DateTimeOffset.UtcNow - ParseDate(snapshot.CheckedAt) > TimeSpan.FromMinutes(6);
            var theme = themes.FirstOrDefault(x => x.name == prefs.style) ?? themes[0];
            bool windowsLight = theme.id == "windows" && IsWindowsLight();
            string revision = (snapshot == null ? "" : (snapshot.AttemptedAt ?? snapshot.CheckedAt)) +
                "|" + stale + "|" + prefs.style + "|" + windowsLight + "|" + string.Join("|", names);
            var now = DateTime.UtcNow;
            if (signature != revision || now - rebuiltAt >= TimeSpan.FromSeconds(58) || now < rebuiltAt)
            {
                signature = revision;
                rebuiltAt = now;
                var previous = snapshot == null || snapshot.Cards == null ? new Card[0] : snapshot.Cards;
                var cards = names.Select(name =>
                {
                    var card = previous.FirstOrDefault(p => p.Name == name);
                    if (card == null) return new Card { Name = name, Status = "Waiting for reading" };
                    if (stale && card.Status == "Current") card.Status = "Stale reading";
                    return card;
                }).ToArray();
                ReplacePanel(miniWindow, BuildPanel(root, theme, cards, OpenMain, OpenSettings, true, windowsLight));
                ReplacePanel(trayWindow, BuildPanel(root, theme, cards, OpenMain, OpenSettings, false, windowsLight));
            }
            tray.Visible = options.tray;
            miniToggle.Text = options.mini ? "Hide mini widget" : "Show mini widget";
            if (!options.tray && trayWindow.IsVisible) trayWindow.Hide();
            if (options.mini && !miniWindow.IsVisible)
            {
                var saved = Load<Position>("mini-position.json");
                var screen = saved == null ? Forms.Screen.PrimaryScreen : Forms.Screen.FromPoint(new System.Drawing.Point(saved.x, saved.y));
                miniWindow.Show();
                Place(miniWindow, saved == null ? screen.WorkingArea.Right : saved.x,
                    saved == null ? screen.WorkingArea.Top + 35 : saved.y, screen);
            }
            else if (!options.mini && miniWindow.IsVisible) miniWindow.Hide();
            if (miniWindow.IsVisible)
            {
                RectPixels bounds;
                if (GetWindowRect(new WindowInteropHelper(miniWindow).Handle, out bounds))
                {
                    var screen = Forms.Screen.FromRectangle(System.Drawing.Rectangle.FromLTRB(bounds.Left, bounds.Top, bounds.Right, bounds.Bottom));
                    if (!screen.WorkingArea.Contains(System.Drawing.Rectangle.FromLTRB(bounds.Left, bounds.Top, bounds.Right, bounds.Bottom)))
                        Place(miniWindow, bounds.Left, bounds.Top, screen);
                }
            }

            if (reader != null && (reader.HasExited || now - requestedAt > TimeSpan.FromSeconds(75)))
            {
                if (!reader.HasExited) { try { reader.Kill(); } catch (InvalidOperationException) { } }
                reader.Dispose();
                reader = null;
            }
            if (reader == null && (now - requestedAt).TotalSeconds >= 300)
            {
                requestedAt = now;
                reader = StartScript("read.ps1", "-MaxAgeSeconds 290");
            }
            return true;
        }

        private static DateTimeOffset ParseDate(string value)
        {
            DateTimeOffset time;
            return DateTimeOffset.TryParse(value, CultureInfo.InvariantCulture, DateTimeStyles.None, out time) ? time : DateTimeOffset.MinValue;
        }

        private T Load<T>(string file) where T : class
        {
            try { return Json.Deserialize<T>(File.ReadAllText(Path.Combine(data, file))); }
            catch (IOException) { return null; }
            catch (UnauthorizedAccessException) { return null; }
            catch (ArgumentException) { return null; }
            catch (InvalidOperationException) { return null; }
        }

        private void Save(string file, object value)
        {
            Directory.CreateDirectory(data);
            var path = Path.Combine(data, file);
            var temporary = path + "." + Guid.NewGuid().ToString("N");
            try
            {
                File.WriteAllText(temporary, Json.Serialize(value));
                if (File.Exists(path)) File.Replace(temporary, path, null);
                else File.Move(temporary, path);
            }
            finally { if (File.Exists(temporary)) File.Delete(temporary); }
        }

        private void SaveLocation()
        {
            RectPixels rect;
            if (GetWindowRect(new WindowInteropHelper(miniWindow).Handle, out rect))
                Save("mini-position.json", new Position { x = rect.Left, y = rect.Top });
        }

        private static void Place(Window window, int x, int y, Forms.Screen screen)
        {
            var hwnd = new WindowInteropHelper(window).Handle;
            RectPixels rect;
            if (!GetWindowRect(hwnd, out rect)) return;
            var work = screen.WorkingArea;
            x = Math.Max(work.Left + 6, Math.Min(x, work.Right - (rect.Right - rect.Left) - 6));
            y = Math.Max(work.Top + 6, Math.Min(y, work.Bottom - (rect.Bottom - rect.Top) - 6));
            SetWindowPos(hwnd, IntPtr.Zero, x, y, 0, 0, 0x0015);
        }

        private void OpenMain()
        {
            if (trayWindow.IsVisible) trayWindow.Hide();
            var main = FindWindow(null, "Quota Desk");
            if (main == IntPtr.Zero) { using (StartScript("Launch.ps1", "")) { } }
            else { ShowWindow(main, 9); SetForegroundWindow(main); }
        }

        private void OpenSettings()
        {
            if (trayWindow.IsVisible) trayWindow.Hide();
            uint pid;
            GetWindowThreadProcessId(FindWindow(null, "Quota Desk"), out pid);
            var prefs = Load<Prefs>("position.json");
            string edition = prefs == null ? "tauri" : prefs.@interface;
            if (edition != "winui" && edition != "wpf") edition = "tauri";
            using (StartScript("Settings.ps1", "-WidgetProcessId " + pid + " -Interface " + edition)) { }
        }

        private static void CloseMain()
        {
            var main = FindWindow(null, "Quota Desk");
            if (main != IntPtr.Zero) PostMessage(main, 0x0010, IntPtr.Zero, IntPtr.Zero);
        }

        private Process StartScript(string script, string args)
        {
            return Process.Start(new ProcessStartInfo
            {
                FileName = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe"),
                Arguments = "-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File \"" +
                    Path.Combine(root, script) + "\" " + args,
                WorkingDirectory = root, UseShellExecute = false, CreateNoWindow = true
            });
        }

        private static bool IsWindowsLight()
        {
            var setting = Microsoft.Win32.Registry.GetValue(
                @"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize",
                "AppsUseLightTheme", 1);
            return !Equals(setting, 0);
        }

        private static void ReplacePanel(Window window, FrameworkElement content)
        {
            var previous = window.Content as Border;
            var oldScroll = previous == null ? null : previous.Child as ScrollViewer;
            var focused = window.IsKeyboardFocusWithin ? Keyboard.FocusedElement as Button : null;
            window.Content = content;

            var body = ((Border)content).Child;
            var scroll = body as ScrollViewer;
            if (oldScroll != null && scroll != null) scroll.ScrollToVerticalOffset(oldScroll.VerticalOffset);
            if (focused == null) return;

            var id = AutomationProperties.GetAutomationId(focused);
            var rows = (Panel)(scroll == null ? body : scroll.Content);
            var replacement = rows.Children.OfType<Button>().FirstOrDefault(button => AutomationProperties.GetAutomationId(button) == id);
            window.UpdateLayout();
            if (replacement != null) replacement.Focus();
            else window.MoveFocus(new TraversalRequest(FocusNavigationDirection.First));
        }

        private static FrameworkElement BuildPanel(string root, Theme theme, Card[] cards, Action open, Action settings, bool mini, bool windowsLight)
        {
            var colors = (windowsLight ? theme.lightColors ?? theme.colors : theme.colors).Split(' ').Select(ColorBrush).ToArray();
            var providerColors = (windowsLight ? theme.lightProviders ?? theme.providers : theme.providers).Split(' ').Select(ColorBrush).ToArray();
            // Brick's ink, muted text and provider colors are designed for its cream card.
            var surface = theme.id == "brick" ? colors[1] : colors[0];
            var raised = new SolidColorBrush(Color.FromRgb(
                Mix(colors[1].Color.R, colors[2].Color.R),
                Mix(colors[1].Color.G, colors[2].Color.G),
                Mix(colors[1].Color.B, colors[2].Color.B)));
            var logoBackground = mini ? surface.Color : raised.Color;
            string variant = logoBackground.R * 299 + logoBackground.G * 587 + logoBackground.B * 114 > 155000 ? "light" : "dark";
            var catalog = Json.Deserialize<Dictionary<string, string>>(File.ReadAllText(Path.Combine(root, "providers.json")));

            double radius = Radius(theme.id);
            var buttonStyle = PanelButtonStyle(colors[6], raised, radius);
            Panel rows = mini
                ? (Panel)new UniformGrid { Columns = Math.Max(1, Math.Min(cards.Length, 7)) }
                : new StackPanel();
            if (cards.Length == 0)
            {
                var button = new Button
                {
                    Style = buttonStyle, Content = "Settings", Command = new OpenCommand(settings),
                    Foreground = colors[2], FontSize = 12.5, MinHeight = 38,
                    HorizontalContentAlignment = HorizontalAlignment.Center, Padding = new Thickness(12, 0, 12, 0)
                };
                AutomationProperties.SetAutomationId(button, "Settings");
                AutomationProperties.SetName(button, "Settings");
                rows.Children.Add(button);
            }

            var hairline = new SolidColorBrush(colors[4].Color) { Opacity = 0.5 };
            var now = DateTimeOffset.UtcNow;
            int extraProvider = Defaults.Length;
            foreach (var card in cards)
            {
                var peak = (card.Windows ?? new Reading[0]).OrderByDescending(reading => reading.Used).FirstOrDefault();
                int provider = Array.IndexOf(Defaults, card.Name);
                if (provider < 0) provider = extraProvider++;
                bool stale = peak != null && card.Status != "Current";
                bool warn = peak != null && peak.Used >= 80;
                var fill = warn ? colors[7] : providerColors[provider % providerColors.Length];
                var percent = new TextBlock
                {
                    Text = peak == null ? "-" : peak.Used.ToString("0.#", CultureInfo.CurrentCulture) + "%",
                    FontSize = 12.5, FontWeight = FontWeights.SemiBold,
                    Foreground = peak == null || peak.Used == 0 ? colors[3] : warn ? colors[7] : colors[2],
                    VerticalAlignment = VerticalAlignment.Center, Opacity = stale ? 0.5 : 1
                };
                string providerId;
                string logoPath = catalog.TryGetValue(card.Name, out providerId)
                    ? Path.Combine(root, "logos", "variants", variant, providerId + ".png") : null;
                var logo = ProviderLogo(logoPath, card.Name, colors[2]);
                var reset = peak == null ? DateTimeOffset.MinValue : ParseDate(peak.ResetsAt);
                string countdown = peak == null ? "" : Countdown(peak.Used, reset, now);
                string details = card.Name + "\n" + card.Status;
                if (peak != null)
                {
                    string exactReset = reset.Year <= 1971 ? "Reset time unavailable" :
                        "Resets " + reset.ToLocalTime().ToString("ddd d MMM, HH:mm", CultureInfo.CurrentCulture);
                    details = card.Name + "\n" + percent.Text + " used" + Separator + peak.Label + "\n" +
                        exactReset + Separator + countdown + "\n" + (stale ? "Out of date" + Separator : "") + card.Status;
                }

                FrameworkElement content;
                if (mini)
                {
                    content = MiniCell(logo, percent, peak, stale, colors[5], fill, colors[7], surface);
                }
                else
                {
                    if (rows.Children.Count > 0) rows.Children.Add(new Border { Background = hairline, Height = 1 });
                    string subtitle = peak == null ? card.Status :
                        (stale ? "Out of date" + Separator : "") + ShortLabel(peak.Label) + Separator + countdown;
                    content = TrayRow(logo, card.Name, percent, subtitle, peak, stale, fill, colors, raised, radius);
                }

                var cell = new Button
                {
                    Style = buttonStyle, Content = content, ToolTip = details, Command = new OpenCommand(open),
                    Padding = new Thickness(0),
                    HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Center
                };
                AutomationProperties.SetAutomationId(cell, card.Name);
                AutomationProperties.SetName(cell, details.Replace('\n', ' '));
                AutomationProperties.SetHelpText(cell, "Open Quota Desk");
                ToolTipService.SetShowsToolTipOnKeyboardFocus(cell, true);
                rows.Children.Add(cell);
            }

            var frame = new Border
            {
                Background = surface, BorderBrush = colors[4], BorderThickness = new Thickness(1),
                Padding = mini ? new Thickness(9, 7, 9, 7) : new Thickness(12, 6, 12, 10),
                CornerRadius = new CornerRadius(mini ? (cards.Length <= 7 ? 27 : 22) : radius),
                Child = mini ? (UIElement)rows : new ScrollViewer
                {
                    Content = rows, Focusable = false, MaxHeight = 440, VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
                    HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled
                }
            };
            if (!mini) frame.Width = 320;
            TextElement.SetFontFamily(frame, new FontFamily(theme.font + ", Segoe UI"));
            Typography.SetNumeralAlignment(frame, FontNumeralAlignment.Tabular);
            return frame;
        }

        private static Style PanelButtonStyle(Brush accent, Brush hover, double radius)
        {
            var style = new Style(typeof(Button));
            var frame = new FrameworkElementFactory(typeof(Border));
            frame.Name = "FocusFrame";
            frame.SetValue(Border.CornerRadiusProperty, new CornerRadius(radius));
            frame.SetValue(Border.BackgroundProperty, Brushes.Transparent);
            frame.SetValue(Border.BorderBrushProperty, Brushes.Transparent);
            frame.SetValue(Border.BorderThicknessProperty, new Thickness(2));
            frame.SetBinding(Border.PaddingProperty, new System.Windows.Data.Binding("Padding")
            {
                RelativeSource = System.Windows.Data.RelativeSource.TemplatedParent
            });
            var presenter = new FrameworkElementFactory(typeof(ContentPresenter));
            presenter.SetBinding(FrameworkElement.HorizontalAlignmentProperty, new System.Windows.Data.Binding("HorizontalContentAlignment")
            {
                RelativeSource = System.Windows.Data.RelativeSource.TemplatedParent
            });
            presenter.SetBinding(FrameworkElement.VerticalAlignmentProperty, new System.Windows.Data.Binding("VerticalContentAlignment")
            {
                RelativeSource = System.Windows.Data.RelativeSource.TemplatedParent
            });
            frame.AppendChild(presenter);
            var template = new ControlTemplate(typeof(Button)) { VisualTree = frame };
            var hovered = new Trigger { Property = UIElement.IsMouseOverProperty, Value = true };
            hovered.Setters.Add(new Setter(Border.BackgroundProperty, hover, "FocusFrame"));
            template.Triggers.Add(hovered);
            var focused = new Trigger { Property = UIElement.IsKeyboardFocusedProperty, Value = true };
            focused.Setters.Add(new Setter(Border.BorderBrushProperty, accent, "FocusFrame"));
            template.Triggers.Add(focused);
            style.Setters.Add(new Setter(Control.TemplateProperty, template));
            style.Setters.Add(new Setter(Control.FocusVisualStyleProperty, null));
            return style;
        }

        private static FrameworkElement ProviderLogo(string path, string name, Brush ink)
        {
            if (File.Exists(path))
            {
                var image = new Image { Source = new BitmapImage(new Uri(path)), Height = 15, Width = 15 };
                RenderOptions.SetBitmapScalingMode(image, BitmapScalingMode.HighQuality);
                return image;
            }

            string initials = string.Concat(name.Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries)
                .Take(2).Select(word => word.Substring(0, 1))).ToUpperInvariant();
            return new TextBlock
            {
                Text = initials.Length == 0 ? "?" : initials, Foreground = ink, FontSize = 10,
                FontWeight = FontWeights.SemiBold, HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center
            };
        }

        private static FrameworkElement MiniCell(FrameworkElement logo, TextBlock percent, Reading peak, bool stale,
            Brush track, SolidColorBrush fill, Brush warn, Brush surface)
        {
            var ring = new Grid { Width = 34, Height = 34 };
            ring.Children.Add(new Gauge(peak == null ? 0 : peak.Used, stale,
                track, new SolidColorBrush(fill.Color) { Opacity = stale ? 0.5 : 1 }, warn, surface));
            ring.Children.Add(logo);
            percent.Margin = new Thickness(7, 0, 0, 0);
            var cell = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(2, 0, 7, 0) };
            cell.Children.Add(ring);
            cell.Children.Add(percent);
            return cell;
        }

        private static FrameworkElement TrayRow(FrameworkElement logo, string name, TextBlock percent, string subtitle,
            Reading peak, bool stale, Brush fill, SolidColorBrush[] colors, Brush raised, double radius)
        {
            var row = new Grid { Margin = new Thickness(0, 5, 0, 5), MinHeight = 38 };
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(22) });
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto, MinWidth = 40 });
            row.Children.Add(new Border
            {
                Width = 22, Height = 22, CornerRadius = new CornerRadius(Math.Min(6, radius)),
                VerticalAlignment = VerticalAlignment.Center, Background = raised, Child = logo
            });

            var column = new StackPanel { Margin = new Thickness(11, 0, 11, 0), VerticalAlignment = VerticalAlignment.Center };
            column.Children.Add(new TextBlock
            {
                Text = name, Foreground = colors[2], FontSize = 12.5, FontWeight = FontWeights.SemiBold, TextTrimming = TextTrimming.CharacterEllipsis
            });
            var bar = new Grid { Height = 4, Margin = new Thickness(0, 4, 0, 3) };
            bar.Children.Add(new Border { Background = colors[5], CornerRadius = new CornerRadius(2) });
            if (peak != null && peak.Used > 0)
            {
                double used = Math.Min(100, peak.Used);
                bar.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(used, GridUnitType.Star) });
                bar.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(100 - used, GridUnitType.Star) });
                Grid.SetColumnSpan(bar.Children[0], 2);
                bar.Children.Add(new Border { Background = fill, CornerRadius = new CornerRadius(2), Opacity = stale ? 0.5 : 1 });
            }
            column.Children.Add(bar);
            column.Children.Add(new TextBlock
            {
                Text = subtitle, Foreground = colors[3], FontSize = 11, TextTrimming = TextTrimming.CharacterEllipsis
            });
            Grid.SetColumn(column, 1);
            row.Children.Add(column);
            percent.TextAlignment = TextAlignment.Right;
            Grid.SetColumn(percent, 2);
            row.Children.Add(percent);
            return row;
        }

        private static string Countdown(double used, DateTimeOffset reset, DateTimeOffset now)
        {
            if (reset.Year <= 1971) return used == 0 ? "not started" : "-";
            var remaining = reset - now;
            if (remaining <= TimeSpan.Zero) return "due";
            if (remaining.TotalHours < 1) return remaining.Minutes + "m";
            if (remaining.TotalDays < 1) return remaining.Hours + "h " + remaining.Minutes + "m";
            return remaining.Days + "d " + remaining.Hours + "h";
        }

        private static string ShortLabel(string label)
        {
            switch (label)
            {
                case "5-hour session": return "5-hour";
                case "Gemini / 5-hour": return "Gemini 5h";
                case "Gemini / weekly": return "Gemini week";
                case "Claude and GPT / 5-hour": return "Claude+GPT 5h";
                case "Claude and GPT / weekly": return "Claude+GPT week";
                case "Premium requests": return "Premium";
                default: return label;
            }
        }

        private static double Radius(string theme)
        {
            if (theme == "terminal" || theme == "contrast" || theme == "hologram" ||
                theme == "cyberpunk" || theme == "hud" || theme == "brick") return 4;
            if (theme == "windows") return 10;
            return theme == "gilt" ? 6 : 14;
        }

        private static byte Mix(byte card, byte ink)
        {
            return (byte)Math.Round(card * 0.95 + ink * 0.05);
        }

        private static SolidColorBrush ColorBrush(string value)
        {
            return new SolidColorBrush((Color)ColorConverter.ConvertFromString("#" + value));
        }

        public static void Preview(string root, string output)
        {
            Directory.CreateDirectory(output);
            var themes = Json.Deserialize<Theme[]>(File.ReadAllText(Path.Combine(root, "themes.json")));
            var now = DateTimeOffset.UtcNow;
            var cards = new[]
            {
                new Card { Name = Defaults[0], Status = "Current", Windows = new[]
                {
                    new Reading { Label = "5-hour session", Used = 0, ResetsAt = now.AddHours(5).ToString("o") },
                    new Reading { Label = "Weekly", Used = 13, ResetsAt = now.AddDays(6).AddHours(1).ToString("o") }
                } },
                new Card { Name = Defaults[1], Status = "Stale / sign in again", Windows = new[]
                {
                    new Reading { Label = "Weekly", Used = 62, ResetsAt = now.AddDays(2).AddHours(18).ToString("o") }
                } },
                new Card { Name = Defaults[2], Status = "Current", Windows = new[]
                {
                    new Reading { Label = "Gemini / weekly", Used = 86, ResetsAt = now.AddDays(3).AddMinutes(1).ToString("o") }
                } },
                new Card { Name = Defaults[3], Status = "Current", Windows = new[]
                {
                    new Reading { Label = "Premium requests", Used = 0, ResetsAt = "" }
                } }
            };
            foreach (var theme in themes)
            foreach (bool windowsLight in theme.id == "windows" ? new[] { false, true } : new[] { false })
            foreach (int dpi in new[] { 96, 120, 144 })
            foreach (bool mini in new[] { true, false })
            {
                var panel = BuildPanel(root, theme, cards, () => {}, () => {}, mini, windowsLight);
                panel.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity));
                panel.Arrange(new Rect(panel.DesiredSize));
                panel.UpdateLayout();
                double scale = dpi / 96.0;
                var bitmap = new RenderTargetBitmap((int)Math.Ceiling(panel.ActualWidth * scale),
                    (int)Math.Ceiling(panel.ActualHeight * scale), dpi, dpi, PixelFormats.Pbgra32);
                bitmap.Render(panel);
                var encoder = new PngBitmapEncoder();
                encoder.Frames.Add(BitmapFrame.Create(bitmap));
                string name = theme.name + (windowsLight ? " Light" : "") + (mini ? "" : " Tray");
                using (var stream = File.Create(Path.Combine(output, name + "-" + dpi + ".png"))) encoder.Save(stream);
            }
        }

        private sealed class OpenCommand : ICommand
        {
            private readonly Action run;
            public OpenCommand(Action run) { this.run = run; }
            public event EventHandler CanExecuteChanged { add {} remove {} }
            public bool CanExecute(object parameter) { return true; }
            public void Execute(object parameter) { run(); }
        }

        private sealed class Gauge : FrameworkElement
        {
            private readonly double used;
            private readonly bool stale;
            private readonly Brush track, fill, warn, surface;
            public Gauge(double used, bool stale, Brush track, Brush fill, Brush warn, Brush surface)
            {
                this.used = used;
                this.stale = stale;
                this.track = track;
                this.fill = fill;
                this.warn = warn;
                this.surface = surface;
            }

            protected override void OnRender(DrawingContext dc)
            {
                const double radius = 15;
                var center = new Point(17, 17);
                dc.DrawEllipse(null, new Pen(track, 4), center, radius, radius);
                if (used >= 100)
                {
                    dc.DrawEllipse(null, new Pen(fill, 4), center, radius, radius);
                }
                else if (used > 0)
                {
                    double angle = used * Math.PI / 50;
                    var end = new Point(center.X + radius * Math.Sin(angle), center.Y - radius * Math.Cos(angle));
                    var arc = new StreamGeometry();
                    using (var path = arc.Open())
                    {
                        path.BeginFigure(new Point(center.X, center.Y - radius), false, false);
                        path.ArcTo(end, new Size(radius, radius), 0, used > 50, SweepDirection.Clockwise, true, false);
                    }
                    dc.DrawGeometry(null, new Pen(fill, 4), arc);
                }
                if (stale) dc.DrawEllipse(warn, new Pen(surface, 2), new Point(30, 5), 3, 3);
            }
        }

        [StructLayout(LayoutKind.Sequential)] private struct RectPixels { public int Left, Top, Right, Bottom; }
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern IntPtr FindWindow(string cls, string name);
        [DllImport("user32.dll")] private static extern bool SetForegroundWindow(IntPtr window);
        [DllImport("user32.dll")] private static extern bool ShowWindow(IntPtr window, int mode);
        [DllImport("user32.dll")] private static extern bool GetWindowRect(IntPtr window, out RectPixels rect);
        [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr window, out uint pid);
        [DllImport("user32.dll")] private static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);
        [DllImport("user32.dll")] private static extern bool PostMessage(IntPtr window, uint message, IntPtr wp, IntPtr lp);
    }
}
