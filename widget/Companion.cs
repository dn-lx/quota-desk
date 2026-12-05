using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Web.Script.Serialization;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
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
        public sealed class Reading { public string Label { get; set; } public string Kind { get; set; } public double Used { get; set; } public string Reset { get; set; } }
        public sealed class Theme
        {
            public string name { get; set; }
            public string id { get; set; }
            public string colors { get; set; }
            public string providers { get; set; }
            public string lightColors { get; set; }
            public string lightProviders { get; set; }
        }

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
        private DateTime trayDismissedAt;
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
            var cursor = Forms.Cursor.Position;
            var screen = Forms.Screen.FromPoint(cursor);
            trayWindow.Show();
            var hwnd = new WindowInteropHelper(trayWindow).Handle;
            RectPixels rect;
            GetWindowRect(hwnd, out rect);
            Place(trayWindow, cursor.X - (rect.Right - rect.Left) / 2, screen.WorkingArea.Bottom - (rect.Bottom - rect.Top) - 6, screen);
            trayWindow.Activate();
            trayWindow.MoveFocus(new TraversalRequest(FocusNavigationDirection.First));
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
            if (signature != revision)
            {
                signature = revision;
                var previous = snapshot == null || snapshot.Cards == null ? new Card[0] : snapshot.Cards;
                var cards = names.Select(name =>
                {
                    var card = previous.FirstOrDefault(p => p.Name == name);
                    if (card == null) return new Card { Name = name, Status = "Waiting for reading" };
                    if (stale && card.Status == "Current") card.Status = "Stale reading";
                    return card;
                }).ToArray();
                miniWindow.Content = BuildPanel(root, theme, cards, OpenMain, OpenSettings, true, windowsLight);
                trayWindow.Content = BuildPanel(root, theme, cards, OpenMain, OpenSettings, false, windowsLight);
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

            var now = DateTime.UtcNow;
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

        private static FrameworkElement BuildPanel(string root, Theme theme, Card[] cards, Action open, Action settings, bool draggable, bool windowsLight)
        {
            var colors = (windowsLight ? theme.lightColors ?? theme.colors : theme.colors).Split(' ').Select(ColorBrush).ToArray();
            var providerColors = (windowsLight ? theme.lightProviders ?? theme.providers : theme.providers).Split(' ').Select(ColorBrush).ToArray();
            var cardColor = colors[1].Color;
            bool lightCard = (cardColor.R * 299 + cardColor.G * 587 + cardColor.B * 114) > 155000;
            var plate = ColorBrush(lightCard ? "FFFDF8" : "182331");
            var catalog = Json.Deserialize<Dictionary<string, string>>(File.ReadAllText(Path.Combine(root, "providers.json")));
            var grid = new WrapPanel { Width = 66 * Math.Max(1, Math.Min(cards.Length, 7)) };
            if (cards.Length == 0)
                grid.Children.Add(new Button { Content = "Settings", Command = new OpenCommand(settings), MinHeight = 38 });
            foreach (var card in cards)
            {
                var peak = (card.Windows ?? new Reading[0]).OrderByDescending(reading => reading.Used).FirstOrDefault();
                int provider = Array.IndexOf(Defaults, card.Name);
                var readingColor = providerColors[provider < 0 ? 0 : provider % providerColors.Length];
                var children = new Grid { Width = 58, Height = 50, UseLayoutRounding = true, SnapsToDevicePixels = true };
                bool technical = theme.id == "neon" || theme.id == "hud" || theme.id == "hologram" || theme.id == "terminal";
                children.Children.Add(new Gauge(peak == null ? -1 : peak.Used, card.Status != "Current",
                    colors[5], peak != null && peak.Used >= 80 ? colors[7] : readingColor, colors[3], technical));
                string providerId;
                string logoPath = catalog.TryGetValue(card.Name, out providerId)
                    ? Path.Combine(root, "logos", "variants", lightCard ? "light" : "dark", providerId + ".png") : null;
                if (File.Exists(logoPath))
                {
                    var image = new Image { Source = new BitmapImage(new Uri(logoPath)), Height = 17, Width = 17 };
                    RenderOptions.SetBitmapScalingMode(image, BitmapScalingMode.HighQuality);
                    children.Children.Add(new Border
                    {
                        Width = 24, Height = 22, CornerRadius = new CornerRadius(technical ? 4 : 7),
                        Background = plate, BorderBrush = colors[4], BorderThickness = new Thickness(1),
                        VerticalAlignment = VerticalAlignment.Bottom, HorizontalAlignment = HorizontalAlignment.Center,
                        Margin = new Thickness(0, 0, 0, 2), Child = image
                    });
                }
                else
                {
                    string initials = string.Concat(card.Name.Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries)
                        .Take(2).Select(word => word.Substring(0, 1))).ToUpperInvariant();
                    children.Children.Add(new TextBlock { Text = initials.Length == 0 ? "?" : initials, Foreground = colors[2], FontSize = 11,
                        HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(0,0,0,5) });
                }
                var style = new Style(typeof(Button));
                var frame = new FrameworkElementFactory(typeof(Border));
                frame.Name = "FocusFrame";
                frame.SetValue(Border.CornerRadiusProperty, new CornerRadius(Radius(theme.id)));
                frame.SetValue(Border.BackgroundProperty, colors[1]);
                frame.SetValue(Border.BorderBrushProperty, colors[4]);
                frame.SetValue(Border.BorderThicknessProperty, new Thickness(1));
                var presenter = new FrameworkElementFactory(typeof(ContentPresenter));
                presenter.SetValue(FrameworkElement.HorizontalAlignmentProperty, HorizontalAlignment.Center);
                presenter.SetValue(FrameworkElement.VerticalAlignmentProperty, VerticalAlignment.Center);
                frame.AppendChild(presenter);
                var template = new ControlTemplate(typeof(Button)) { VisualTree = frame };
                foreach (var property in new[] { UIElement.IsMouseOverProperty, UIElement.IsKeyboardFocusedProperty })
                {
                    var trigger = new Trigger { Property = property, Value = true };
                    trigger.Setters.Add(new Setter(Border.BorderBrushProperty, colors[6], "FocusFrame"));
                    trigger.Setters.Add(new Setter(Border.BorderThicknessProperty, new Thickness(2), "FocusFrame"));
                    template.Triggers.Add(trigger);
                }
                style.Setters.Add(new Setter(Control.TemplateProperty, template));
                string details = card.Name + "\n" + (peak == null ? card.Status :
                    string.Format(CultureInfo.CurrentCulture, "{0:0.#}% used · {1}\n{2}\n{3}", peak.Used, peak.Label, peak.Reset, card.Status));
                var cell = new Button { Style = style, Content = children, Width = 62, Height = 52, Margin = new Thickness(2),
                    ToolTip = details, Command = new OpenCommand(open) };
                AutomationProperties.SetName(cell, details.Replace('\n', ' '));
                AutomationProperties.SetHelpText(cell, "Open Quota Desk");
                ToolTipService.SetShowsToolTipOnKeyboardFocus(cell, true);
                grid.Children.Add(cell);
            }
            return new Border { Background = colors[0], BorderBrush = colors[4], BorderThickness = new Thickness(1),
                Padding = new Thickness(draggable ? 8 : 5, 6, draggable ? 8 : 5, 6),
                CornerRadius = new CornerRadius(Radius(theme.id)), Child = grid };
        }

        private static double Radius(string theme)
        {
            if (theme == "terminal" || theme == "contrast" || theme == "hologram" || theme == "cyberpunk" || theme == "hud") return 2;
            return theme == "cartoon" || theme == "glass" ? 13 : 7;
        }

        private static SolidColorBrush ColorBrush(string value)
        {
            return new SolidColorBrush((Color)ColorConverter.ConvertFromString("#" + value));
        }

        public static void Preview(string root, string output)
        {
            Directory.CreateDirectory(output);
            var themes = Json.Deserialize<Theme[]>(File.ReadAllText(Path.Combine(root, "themes.json")));
            var cards = Defaults.Select((name, i) => new Card { Name = name, Status = i == 2 ? "Stale reading" : "Current",
                Windows = new[] { new Reading { Label = new[] { "Weekly", "Weekly", "Claude + GPT / weekly", "Premium requests" }[i],
                    Used = new[] {37, 50, 89, 89}[i], Reset = "Resets Wed 2 Dec, 04:16" } } }).ToArray();
            foreach (var theme in themes)
            foreach (bool windowsLight in theme.id == "windows" ? new[] { false, true } : new[] { false })
            foreach (int dpi in new[] { 96, 120, 144 })
            {
                var panel = BuildPanel(root, theme, cards, () => {}, () => {}, true, windowsLight);
                panel.Measure(new Size(450, 180));
                panel.Arrange(new Rect(panel.DesiredSize));
                panel.UpdateLayout();
                double scale = dpi / 96.0;
                var bitmap = new RenderTargetBitmap((int)Math.Ceiling(panel.ActualWidth * scale),
                    (int)Math.Ceiling(panel.ActualHeight * scale), dpi, dpi, PixelFormats.Pbgra32);
                bitmap.Render(panel);
                var encoder = new PngBitmapEncoder();
                encoder.Frames.Add(BitmapFrame.Create(bitmap));
                string name = theme.name + (windowsLight ? " Light" : "");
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
            private readonly bool stale, technical;
            private readonly Brush track, fill, ink;
            public Gauge(double used, bool stale, Brush track, Brush fill, Brush ink, bool technical)
            { this.used = used; this.stale = stale; this.track = track; this.fill = fill; this.ink = ink; this.technical = technical; }

            protected override void OnRender(DrawingContext dc)
            {
                const int segments = 12;
                var cap = technical ? PenLineCap.Flat : PenLineCap.Round;
                var inactive = new Pen(track, 2) { StartLineCap = cap, EndLineCap = cap };
                var active = new Pen(fill, 2.7) { StartLineCap = cap, EndLineCap = cap };
                for (int i = 0; i < segments; i++)
                {
                    double angle = Math.PI - (i + 0.5) * Math.PI / segments;
                    double cos = Math.Cos(angle), sin = Math.Sin(angle);
                    double x = 29 + cos * 20, y = 29 - sin * 20;
                    double length = i == 0 || i == segments - 1 ? 5 : 4;
                    dc.DrawLine(inactive, new Point(x, y), new Point(x + length * cos, y - length * sin));
                    double fraction = Math.Min(1, used * segments / 100 - i);
                    if (fraction > 0) dc.DrawLine(active, new Point(x, y),
                        new Point(x + length * fraction * cos, y - length * fraction * sin));
                }
                if (used < 0) dc.DrawLine(new Pen(ink, 2), new Point(25, 23), new Point(33, 23));
                else if (stale) dc.DrawEllipse(null, new Pen(ink, 1.4), new Point(29, 23), 3, 3);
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
