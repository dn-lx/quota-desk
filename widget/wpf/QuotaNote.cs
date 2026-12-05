using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

namespace QuotaWidget
{
    public sealed class Note
    {
        private static readonly string[] Names = { "Codex / ChatGPT", "Claude", "Antigravity", "GitHub Copilot" };
        private readonly JavaScriptSerializer json = new JavaScriptSerializer();
        private readonly Window window;
        private readonly Border frame;
        private readonly StackPanel cards;
        private readonly TextBlock heading, styleLabel, status;
        private readonly Button styleButton, pinButton, refreshButton;
        private readonly string root, statePath;
        private readonly bool preview;
        private readonly Dictionary<string, string> providerIds;
        private readonly Dictionary<string, BitmapImage> logos = new Dictionary<string, BitmapImage>();
        private readonly DispatcherTimer timer = new DispatcherTimer { Interval = TimeSpan.FromMinutes(5) };
        private readonly Prefs prefs;
        private Card[] snapshot;
        private Palette palette;
        private Process reader;
        private bool closing;
        private DateTime? lastRead;

        public sealed class Prefs
        {
            public double? x { get; set; }
            public double? y { get; set; }
            public bool topmost { get; set; }
            public string style { get; set; }
            public string @interface { get; set; }
            public string[] providers { get; set; }
        }

        public sealed class Card
        {
            public string Name { get; set; }
            public string Status { get; set; }
            public WindowQuota[] Windows { get; set; }
        }

        public sealed class WindowQuota
        {
            public string Label { get; set; }
            public string Kind { get; set; }
            public double Used { get; set; }
            public string Reset { get; set; }
        }

        private T Part<T>(string name) where T : class { return (T)window.FindName(name); }

        private Note(string root, bool preview)
        {
            this.root = root;
            this.preview = preview;
            statePath = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "OrchestraWidget", "position.json");
            prefs = LoadPrefs();
            using (var stream = File.OpenRead(Path.Combine(root, "wpf", "Note.xaml")))
                window = (Window)XamlReader.Load(stream);
            frame = Part<Border>("Frame");
            cards = Part<StackPanel>("Cards");
            heading = Part<TextBlock>("Heading");
            styleLabel = Part<TextBlock>("StyleLabel");
            status = Part<TextBlock>("Status");
            styleButton = Part<Button>("StyleButton");
            pinButton = Part<Button>("PinButton");
            refreshButton = Part<Button>("RefreshButton");
            providerIds = json.Deserialize<Dictionary<string, string>>(File.ReadAllText(Path.Combine(root, "providers.json")));
            snapshot = Names.Select(name => new Card { Name = name, Status = "Usage unavailable", Windows = new WindowQuota[0] }).ToArray();

            styleButton.Click += (sender, args) => OpenStyles();
            refreshButton.Click += (sender, args) => { var pending = Refresh(); };
            Part<Button>("SettingsButton").Click += (sender, args) => {
                var shell = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
                Process.Start(new ProcessStartInfo(shell, "-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File \"" + Path.Combine(root, "Settings.ps1") + "\" -WidgetProcessId " + Process.GetCurrentProcess().Id + " -Interface wpf") { UseShellExecute = false, CreateNoWindow = true });
            };
            Part<Button>("CloseButton").Click += (sender, args) => window.Close();
            pinButton.Click += (sender, args) => { window.Topmost = !window.Topmost; UpdatePin(); SavePrefs(); };
            Part<Border>("DragArea").MouseLeftButtonDown += (sender, args) =>
            {
                if (args.LeftButton != MouseButtonState.Pressed) return;
                window.DragMove();
                SavePrefs();
            };
            timer.Tick += (sender, args) => { var pending = Refresh(); };
            window.Topmost = prefs.topmost;
            window.ShowActivated = preview;
            if (prefs.x.HasValue && prefs.y.HasValue)
            {
                window.Left = prefs.x.Value;
                window.Top = prefs.y.Value;
            }
            else
            {
                window.Left = SystemParameters.WorkArea.Right - window.Width - 24;
                window.Top = SystemParameters.WorkArea.Top + 24;
            }
            window.SourceInitialized += (sender, args) =>
            {
                var hwnd = new WindowInteropHelper(window).Handle;
                SetWindowLong(hwnd, -20, GetWindowLong(hwnd, -20) | 0x80);
            };
            window.Loaded += (sender, args) =>
            {
                RenderCards();
                if (preview) return;
                timer.Start();
                var pending = Refresh();
            };
            window.Closing += (sender, args) => { closing = true; timer.Stop(); SavePrefs(); StopReader(reader); };
            SelectStyle(Palette.All.FirstOrDefault(p => p.Name == prefs.style) ?? Palette.All[0]);
            SetStatus("Waiting for first reading");
        }

        [DllImport("user32.dll")] private static extern int GetWindowLong(IntPtr hwnd, int index);
        [DllImport("user32.dll")] private static extern int SetWindowLong(IntPtr hwnd, int index, int flags);

        private Prefs LoadPrefs()
        {
            try { if (!preview && File.Exists(statePath)) return json.Deserialize<Prefs>(File.ReadAllText(statePath)) ?? new Prefs(); }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
            catch (ArgumentException) { }
            catch (InvalidOperationException) { }
            return new Prefs();
        }

        private void SavePrefs()
        {
            if (preview) return;
            try
            {
                prefs.x = window.Left;
                prefs.y = window.Top;
                prefs.topmost = window.Topmost;
                prefs.style = palette.Name;
                Directory.CreateDirectory(Path.GetDirectoryName(statePath));
                var temp = statePath + ".tmp";
                File.WriteAllText(temp, json.Serialize(prefs));
                if (File.Exists(statePath)) File.Replace(temp, statePath, null);
                else File.Move(temp, statePath);
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }

        private void OpenStyles()
        {
            var menu = new ContextMenu { PlacementTarget = styleButton, Placement = System.Windows.Controls.Primitives.PlacementMode.Bottom };
            var committed = palette;
            bool chosen = false;
            foreach (var rawChoice in Palette.All)
            {
                var choice = rawChoice.Resolve();
                var sample = new StackPanel { Orientation = Orientation.Horizontal };
                var chart = new StackPanel { Margin = new Thickness(4) };
                chart.Children.Add(new Border { Width = 12, Height = 3, Background = choice.Accent, HorizontalAlignment = HorizontalAlignment.Left });
                chart.Children.Add(new Gauge(choice.Track, choice.Providers[0], 65, false, choice.Ornament) { Width = 32, Height = 3, Margin = new Thickness(0,3,0,2) });
                chart.Children.Add(new Gauge(choice.Track, choice.Providers[1], 48, true, choice.Ornament) { Width = 32, Height = 3 });
                sample.Children.Add(new Border { Background = choice.Card, BorderBrush = choice.Track, BorderThickness = new Thickness(1),
                    CornerRadius = new CornerRadius(Math.Min(choice.Radius, 5)), Child = chart });
                var label = Label(choice.Name, 12, SystemColors.MenuTextBrush);
                label.Margin = new Thickness(7,0,0,0);
                sample.Children.Add(label);
                var item = new MenuItem { Header = sample, IsCheckable = true, IsChecked = choice.Name == palette.Name };
                System.Windows.Automation.AutomationProperties.SetName(item, choice.Name);
                item.MouseEnter += (sender, args) => { if (palette.Name != choice.Name) SelectStyle(choice); };
                item.Click += (sender, args) => { chosen = true; SelectStyle(choice); SavePrefs(); };
                menu.Items.Add(item);
            }
            menu.Closed += (sender, args) => { if (!chosen && palette.Name != committed.Name) SelectStyle(committed); };
            styleButton.ContextMenu = menu;
            menu.IsOpen = true;
        }

        private void SelectStyle(Palette choice)
        {
            choice = choice.Resolve();
            palette = choice;
            window.Resources["Paper"] = choice.Paper;
            window.Resources["Card"] = choice.Card;
            window.Resources["Ink"] = choice.Ink;
            window.Resources["Muted"] = choice.Muted;
            window.Resources["Track"] = choice.Track;
            window.Resources["Accent"] = choice.Accent;
            frame.CornerRadius = new CornerRadius(choice.Radius + 3);
            heading.FontFamily = new FontFamily(choice.Font);
            styleLabel.Text = choice.Name.ToUpperInvariant();
            styleButton.ToolTip = "Change style. Current: " + choice.Name;
            UpdatePin();
            RenderCards();
        }

        private void UpdatePin()
        {
            pinButton.Content = window.Topmost ? "Pinned" : "On top";
            pinButton.ToolTip = window.Topmost ? "Always on top is enabled" : "Keep the note above other windows";
            pinButton.BorderBrush = window.Topmost ? palette.Accent : palette.Track;
        }

        private Rect WorkArea()
        {
            var source = PresentationSource.FromVisual(window);
            if (source == null) return SystemParameters.WorkArea;
            var monitor = System.Windows.Forms.Screen.FromHandle(new WindowInteropHelper(window).Handle).WorkingArea;
            var transform = source.CompositionTarget.TransformFromDevice;
            return new Rect(transform.Transform(new Point(monitor.Left, monitor.Top)),
                            transform.Transform(new Point(monitor.Right, monitor.Bottom)));
        }

        private void RenderCards()
        {
            var work = WorkArea();
            int rows = snapshot.Sum(c => c.Windows.Length);
            // The note fits the monitor without hiding data behind a scrollbar.
            double rowHeight = rows == 0 ? 31 : Math.Max(23, Math.Min(31, Math.Floor((work.Height - 218) / rows)));
            cards.Children.Clear();
            for (int i = 0; i < snapshot.Length; i++)
            {
                var card = snapshot[i];
                if (!preview && prefs.providers != null && !prefs.providers.Contains(card.Name)) continue;
                var hue = palette.Providers[i % palette.Providers.Length];
                var panel = new StackPanel();
                var cardThickness = palette.Ornament == "cyberpunk" ? new Thickness(3, 1, 1, 1)
                    : (palette.Ornament == "studs" || palette.Ornament == "outline" ? new Thickness(2) : new Thickness(1));
                var cardBorder = palette.Ornament == "cyberpunk" ? hue : palette.Track;
                var border = new Border
                {
                    Background = palette.Card, CornerRadius = new CornerRadius(palette.Radius),
                    BorderBrush = cardBorder,
                    BorderThickness = cardThickness, Padding = new Thickness(12, 5, 12, 6),
                    Margin = new Thickness(0, 0, 0, 7), Child = panel
                };
                var header = new DockPanel { Height = 25 };
                var cardColor = ((SolidColorBrush)palette.Card).Color;
                bool lightCard = cardColor.R * 299 + cardColor.G * 587 + cardColor.B * 114 > 155000;
                string providerId;
                if (providerIds.TryGetValue(card.Name, out providerId))
                {
                    string logoPath = Path.Combine(root, "logos", "variants", lightCard ? "light" : "dark", providerId + ".png");
                    if (File.Exists(logoPath))
                    {
                        BitmapImage bitmap;
                        if (!logos.TryGetValue(logoPath, out bitmap)) logos[logoPath] = bitmap = new BitmapImage(new Uri(logoPath));
                        var image = new Image { Width = 16, Height = 16, Source = bitmap, Stretch = Stretch.Uniform };
                        RenderOptions.SetBitmapScalingMode(image, BitmapScalingMode.HighQuality);
                        var logo = new Border
                        {
                            Width = 21, Height = 21, CornerRadius = new CornerRadius(5), Margin = new Thickness(0, 0, 7, 0),
                            Background = lightCard ? Brushes.FloralWhite : Brushes.MidnightBlue, BorderBrush = palette.Track,
                            BorderThickness = new Thickness(1), Child = image
                        };
                        DockPanel.SetDock(logo, Dock.Left);
                        header.Children.Add(logo);
                    }
                }
                if (card.Status != "Current")
                {
                    var badge = Label(card.Status, 9.5, palette.Warning);
                    badge.FontWeight = FontWeights.SemiBold;
                    badge.MaxWidth = 130;
                    DockPanel.SetDock(badge, Dock.Right);
                    header.Children.Add(badge);
                }
                else if (palette.Ornament != "plain" && palette.Ornament != "outline" && palette.Ornament != "windows")
                {
                    var emblem = new Ornament(palette.Accent, palette.Ornament) { Width = 43, Height = 15, Opacity = .8 };
                    DockPanel.SetDock(emblem, Dock.Right);
                    header.Children.Add(emblem);
                }
                var title = Label(card.Name, 15, hue);
                title.FontWeight = FontWeights.SemiBold;
                title.FontFamily = new FontFamily(palette.Font);
                header.Children.Add(title);
                panel.Children.Add(header);
                foreach (var quota in card.Windows) panel.Children.Add(QuotaRow(quota, hue, rowHeight));
                cards.Children.Add(border);
            }
            if (!window.IsLoaded) return;
            window.UpdateLayout();
            window.Left = Math.Max(work.Left, Math.Min(window.Left, work.Right - window.ActualWidth));
            window.Top = Math.Max(work.Top, Math.Min(window.Top, work.Bottom - window.ActualHeight));
        }

        private static TextBlock Label(string text, double size, Brush ink)
        {
            return new TextBlock { Text = text, FontSize = size, Foreground = ink,
                TextTrimming = TextTrimming.CharacterEllipsis, VerticalAlignment = VerticalAlignment.Center };
        }

        private UIElement QuotaRow(WindowQuota quota, Brush hue, double height)
        {
            var grid = new Grid { Height = height };
            grid.ColumnDefinitions.Add(new ColumnDefinition());
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(110) });
            grid.RowDefinitions.Add(new RowDefinition());
            grid.RowDefinitions.Add(new RowDefinition());
            var name = Label(quota.Label, 11, palette.Ink);
            grid.Children.Add(name);

            var percent = Label(quota.Used.ToString("0.#", CultureInfo.CurrentCulture) + "% used", 11,
                quota.Used >= 80 ? palette.Warning : palette.Ink);
            percent.FontWeight = FontWeights.SemiBold;
            percent.TextAlignment = TextAlignment.Right;
            Grid.SetColumn(percent, 1);
            grid.Children.Add(percent);

            var gauge = new Gauge(palette.Track, quota.Used >= 80 ? palette.Warning : hue, quota.Used,
                quota.Kind == "weekly", palette.Ornament)
            {
                Height = palette.Ornament == "studs" ? 6 : 4, VerticalAlignment = VerticalAlignment.Center,
                Margin = new Thickness(1, 0, 12, 0)
            };
            Grid.SetRow(gauge, 1);
            grid.Children.Add(gauge);

            string reset = quota.Reset ?? "";
            var time = Label(reset.StartsWith("Resets ", StringComparison.Ordinal) ? reset.Substring(7) : reset, 10, palette.Muted);
            time.ToolTip = reset;
            AutomationProperties.SetName(time, reset);
            time.TextAlignment = TextAlignment.Right;
            Grid.SetRow(time, 1); Grid.SetColumn(time, 1);
            grid.Children.Add(time);
            return grid;
        }

        private void SetStatus(string copy)
        {
            status.Text = copy;
            status.ToolTip = copy;
            Part<StackPanel>("Legend").Visibility = copy.StartsWith("Refresh failed", StringComparison.Ordinal)
                ? Visibility.Collapsed : Visibility.Visible;
        }

        private async Task Refresh()
        {
            if (reader != null || closing) return;
            refreshButton.IsEnabled = false;
            SetStatus("Refreshing usage...");
            Process process = null;
            Task wait = null;
            try
            {
                var shell = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
                process = Process.Start(new ProcessStartInfo(shell,
                    "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File \"" + Path.Combine(root, "read.ps1") + "\"")
                {
                    UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true,
                    StandardOutputEncoding = Encoding.UTF8, WorkingDirectory = root
                });
                reader = process;
                var output = process.StandardOutput.ReadToEndAsync();
                wait = Task.Run(() => process.WaitForExit());
                var completed = Task.WhenAll(output, wait);
                using (var timeout = new System.Threading.CancellationTokenSource())
                {
                    if (await Task.WhenAny(completed, Task.Delay(60000, timeout.Token)) != completed)
                    {
                        StopReader(process);
                        throw new TimeoutException();
                    }
                    timeout.Cancel();
                    await completed;
                }
                if (closing) return;
                var incoming = json.Deserialize<Card[]>(await output);
                if (process.ExitCode != 0 || !ValidRead(incoming)) throw new InvalidDataException();
                snapshot = incoming;
                RenderCards();
                lastRead = DateTime.Now;
                SetStatus("Last checked " + lastRead.Value.ToString("HH:mm"));
            }
            catch
            {
                if (!closing) SetStatus(lastRead.HasValue
                    ? "Refresh failed. Showing reading from " + lastRead.Value.ToString("HH:mm")
                    : "Refresh failed. Check quota setup and try again.");
            }
            finally
            {
                reader = null;
                if (process != null)
                {
                    if (wait == null || wait.IsCompleted) process.Dispose();
                    else DisposeAfterExit(process, wait);
                }
                if (!closing) refreshButton.IsEnabled = true;
            }
        }

        private static void DisposeAfterExit(Process process, Task wait)
        {
            wait.ContinueWith(_ => process.Dispose(), TaskScheduler.Default);
        }

        private static bool ValidRead(Card[] incoming)
        {
            return incoming != null && incoming.Length <= 15 && incoming.Select((card, i) =>
                card != null && !string.IsNullOrEmpty(card.Name) && card.Windows != null &&
                card.Windows.All(q => q != null && q.Used >= 0 && q.Used <= 100)).All(valid => valid);
        }

        private static void StopReader(Process process)
        {
            if (process == null) return;
            try
            {
                if (process.HasExited) return;
                using (Process.Start(new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "taskkill.exe"),
                       "/PID " + process.Id + " /T /F") { UseShellExecute = false, CreateNoWindow = true })) { }
            }
            catch (InvalidOperationException) { }
            catch (System.ComponentModel.Win32Exception) { }
        }

        public static void Run(string root)
        {
            var application = new Application();
            application.Run(new Note(root, false).window);
        }

        public static void Smoke(string root, string previewDirectory)
        {
            var note = new Note(root, true);
            note.snapshot = Names.Select((name, i) => new Card {
                Name = name, Status = "Current", Windows = Enumerable.Range(0, new[] {2, 2, 4, 3}[i])
                    .Select(n => new WindowQuota {
                        Label = i == 2 ? (n < 2 ? "Gemini" : "Claude and GPT") + (n % 2 == 0 ? " / 5-hour" : " / weekly") :
                            i == 3 ? new[] { "Chat", "Completions", "Premium requests" }[n] : n == 0 ? "5-hour session" : "Weekly",
                        Used = Math.Min(96, 13 * i + 13 * n + 24), Kind = i == 3 ? "monthly" : n % 2 == 0 ? "session" : "weekly", Reset = "Resets Wed 2 Dec, 04:16"
                    }).ToArray() }).ToArray();
            note.window.Show();
            note.SetStatus("Last checked 08:42");
            foreach (var theme in Palette.All)
            {
                note.SelectStyle(theme);
                note.window.Dispatcher.Invoke(DispatcherPriority.Background, new Action(() => {}));
                if (note.cards.Children.Count != 4 || note.cards.Children.Cast<Border>()
                    .Sum(card => ((StackPanel)card.Child).Children.Count - 1) != 11 ||
                    note.window.ActualHeight > note.WorkArea().Height + 1)
                    throw new InvalidOperationException("Quota cards do not fit: " + theme.Name);
                if (!string.IsNullOrEmpty(previewDirectory))
                {
                    Directory.CreateDirectory(previewDirectory);
                    var bitmap = new RenderTargetBitmap((int)Math.Ceiling(note.window.ActualWidth), (int)Math.Ceiling(note.window.ActualHeight),
                        96, 96, PixelFormats.Pbgra32);
                    bitmap.Render(note.window);
                    var png = new PngBitmapEncoder();
                    png.Frames.Add(BitmapFrame.Create(bitmap));
                    using (var file = File.Create(Path.Combine(previewDirectory, theme.Name + ".png"))) png.Save(file);
                }
            }
            note.window.Close();
            Console.WriteLine("WPF launch and no-scroll layout passed for " + Palette.All.Length + " styles.");
        }
    }

    internal sealed class Gauge : FrameworkElement
    {
        private readonly Brush track, active;
        private readonly double ratio;
        private readonly bool dashed;
        private readonly string ornament;
        public Gauge(Brush track, Brush active, double usage, bool dashed, string ornament)
        {
            this.track = track; this.active = active; this.dashed = dashed; this.ornament = ornament;
            ratio = Math.Min(1, Math.Max(0, usage / 100));
        }
        protected override void OnRender(DrawingContext dc)
        {
            double width = ActualWidth, height = ActualHeight;
            if (width <= 0 || height <= 0) return;
            double radius = ornament == "outline" || ornament == "glass" ? height / 2 :
                ornament == "terminal" || ornament == "hologram" || ornament == "cyberpunk" ? 0 : 1;
            double step = dashed ? 12 : width;
            for (double x = 0; x < width; x += step)
            {
                double segment = Math.Min(dashed ? 8 : width, width - x);
                dc.DrawRoundedRectangle(track, null, new Rect(x, 0, segment, height), radius, radius);
                double filled = Math.Min(segment, width * ratio - x);
                if (filled > 0) dc.DrawRoundedRectangle(active, null, new Rect(x, 0, filled, height), radius, radius);
                if (ornament == "studs")
                    for (double dot = x + 3; dot < x + filled - 1; dot += 7)
                        dc.DrawEllipse(track, null, new Point(dot, 2), 1, 1);
            }
        }
    }

    internal sealed class Ornament : FrameworkElement
    {
        private readonly Brush ink;
        private readonly string style;
        public Ornament(Brush ink, string style) { this.ink = ink; this.style = style; }
        protected override void OnRender(DrawingContext dc)
        {
            var pen = new Pen(ink, 1);
            if (style == "antique")
            {
                dc.DrawLine(pen, new Point(2, 7), new Point(39, 7));
                dc.DrawEllipse(null, pen, new Point(23, 7), 7, 4);
                dc.DrawEllipse(ink, null, new Point(23, 7), 1.4, 1.4);
            }
            else if (style == "stars")
            {
                dc.DrawLine(pen, new Point(2, 11), new Point(14, 11));
                dc.DrawLine(pen, new Point(14, 11), new Point(25, 4));
                dc.DrawEllipse(ink, null, new Point(26, 4), 2, 2);
                dc.DrawEllipse(null, pen, new Point(36, 9), 3, 3);
            }
            else
            {
                dc.DrawLine(pen, new Point(3, 10), new Point(35, 10));
                dc.DrawLine(pen, new Point(11, 6), new Point(42, 6));
            }
        }
    }
}
