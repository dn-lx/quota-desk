using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text.Json;
using Microsoft.UI;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Imaging;
using Microsoft.UI.Xaml.Shapes;
using Windows.Foundation;
using Windows.Graphics;
using Windows.Graphics.Imaging;
using Windows.Storage;
using Windows.Storage.Streams;
using Microsoft.UI.Text;
using Microsoft.UI.Xaml.Automation.Peers;
using Path = System.IO.Path;

namespace OrchestraQuota;

internal static class Program
{
    [STAThread]
    private static void Main(string[] args)
    {
        if (args.Length == 0 || !Directory.Exists(args[0])) return;
        string? preview = args.Length == 3 && args[1] == "--preview-all" ? Path.GetFullPath(args[2]) : null;
        using var mutex = new Mutex(false, @"Local\OrchestraQuotaWinUI");
        bool acquired = false;
        try
        {
            if (preview == null)
            {
                try { acquired = mutex.WaitOne(0); }
                catch (AbandonedMutexException) { acquired = true; }
                if (!acquired) return;
            }
            WinRT.ComWrappersSupport.InitializeComWrappers();
            Application.Start(initialization =>
            {
                SynchronizationContext.SetSynchronizationContext(
                    new DispatcherQueueSynchronizationContext(DispatcherQueue.GetForCurrentThread()));
                _ = new QuotaApp(Path.GetFullPath(args[0]), preview);
            });
        }
        catch (Exception ex)
        {
            ReportFailure(ex);
            Environment.ExitCode = 1;
        }
        finally { if (acquired) mutex.ReleaseMutex(); }
    }

    internal static void ReportFailure(Exception ex)
    {
        try
        {
            var folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "OrchestraWidget");
            Directory.CreateDirectory(folder);
            File.WriteAllText(Path.Combine(folder, "winui-error.log"), ex.GetType().Name + ": " + ex.Message);
        }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
    }
}

internal sealed class QuotaApp(string root, string? previews) : Application
{
    private QuotaWindow? note;
    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        UnhandledException += (_, e) => Program.ReportFailure(e.Exception);
        note = new QuotaWindow(root, previews);
        note.Open();
    }
}

internal sealed class QuotaWindow
{
    private const double Width = 480;
    private readonly Window window = new() { Title = "Quota Desk" };
    private readonly StackPanel root = new() { Spacing = 8, Padding = new Thickness(12, 10, 12, 8) };
    private readonly CancellationTokenSource stop = new();
    private readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromMinutes(5) };
    private readonly string widgetRoot;
    private readonly string? previews;
    private readonly IntPtr hwnd;
    private readonly AppWindow host;
    private readonly Position saved;
    private readonly Dictionary<string, string> providerIds;
    private readonly Dictionary<string, BitmapImage> logos = new();
    private Theme theme;
    private Provider[] providers = QuotaData.Empty();
    private TextBlock status = null!;
    private StackPanel legend = null!;
    private StackPanel providerCards = null!;
    private Button refresh = null!;
    private Button styleSelector = null!;
    private Button pin = null!;
    private bool busy;
    private bool pinned;
    private string statusCopy = "Waiting for first reading";
    private DateTime? lastRead;

    internal QuotaWindow(string widgetRoot, string? previews)
    {
        this.widgetRoot = widgetRoot;
        this.previews = previews;
        saved = previews == null ? QuotaData.Load() : new(null, null, false, "Modern");
        theme = Theme.All.FirstOrDefault(x => x.Name == saved.style) ?? Theme.All[0];
        pinned = saved.topmost;
        hwnd = WinRT.Interop.WindowNative.GetWindowHandle(window);
        host = AppWindow.GetFromWindowId(Win32Interop.GetWindowIdFromWindow(hwnd));
        var presenter = OverlappedPresenter.Create();
        presenter.IsResizable = false;
        presenter.IsMaximizable = false;
        presenter.IsMinimizable = false;
        presenter.IsAlwaysOnTop = pinned;
        presenter.SetBorderAndTitleBar(false, false);
        host.SetPresenter(presenter);
        try { host.IsShownInSwitchers = false; } catch { }
        if (saved.x is double x && saved.y is double y && double.IsFinite(x) && double.IsFinite(y))
            host.Move(new PointInt32((int)x, (int)y));
        else
        {
            var work = DisplayArea.Primary.WorkArea;
            host.Move(new PointInt32(work.X + work.Width - (int)(Width * Scale) - 24, work.Y + 24));
        }
        providerIds = JsonSerializer.Deserialize<Dictionary<string, string>>(File.ReadAllText(Path.Combine(widgetRoot, "providers.json"))) ?? new();
        window.Content = root;
        window.Closed += (_, _) => { timer.Stop(); Save(); stop.Cancel(); };
        timer.Tick += async (_, _) => await RefreshAsync();
    }

    private double Scale => Math.Max(96, Native.GetDpiForWindow(hwnd)) / 96d;

    internal void Open()
    {
        if (previews != null) providers = QuotaData.Fixture();
        Render();
        window.Activate();
        FitWindow();
        if (previews == null)
        {
            timer.Start();
            _ = RefreshAsync();
        }
        else _ = SavePreviewsAsync();
    }

    private void Save()
    {
        if (previews == null)
            QuotaData.Save(new(host.Position.X, host.Position.Y, pinned, theme.Name, saved.@interface, saved.providers));
    }

    private void FitWindow()
    {
        var work = DisplayArea.GetFromWindowId(host.Id, DisplayAreaFallback.Nearest).WorkArea;
        root.Measure(new Size(Width, double.PositiveInfinity));
        var measured = root.DesiredSize;
        double scale = Scale;
        var width = (int)Math.Ceiling(Width * scale);
        var height = (int)Math.Ceiling(measured.Height * scale);
        if (previews != null && height > work.Height)
            throw new InvalidOperationException("The preview exceeds the working area.");
        height = Math.Min(height, work.Height);
        var x = Math.Clamp(host.Position.X, work.X, Math.Max(work.X, work.X + work.Width - width));
        var y = Math.Clamp(host.Position.Y, work.Y, Math.Max(work.Y, work.Y + work.Height - height));
        host.MoveAndResize(new RectInt32(x, y, width, height));
    }

    private void Render()
    {
        var active = theme.Resolve();
        try
        {
            if (hwnd != IntPtr.Zero)
            {
                int cornerPref = active.Artwork is "terminal" or "contrast" or "hud" or "hologram" ? 1 : 2;
                Native.DwmSetWindowAttribute(hwnd, 33, ref cornerPref, sizeof(int));
            }
        }
        catch { }
        root.RequestedTheme = active.Light ? ElementTheme.Light : ElementTheme.Dark;
        root.Background = Theme.Brush(active.Canvas);
        root.Children.Clear();
        root.Children.Add(Header(active));
        providerCards = new StackPanel { Spacing = 6 };
        var work = DisplayArea.GetFromWindowId(host.Id, DisplayAreaFallback.Nearest).WorkArea;
        int count = providers.Sum(p => p.Windows.Length);
        double rowHeight = count == 0 ? 33 : Math.Clamp((work.Height / Scale - 236) / count, 25, 33);
        for (int i = 0; i < providers.Length; i++)
            if (previews != null || saved.providers == null || saved.providers.Contains(providers[i].Name)) providerCards.Children.Add(ProviderCard(providers[i], i, rowHeight, active));
        root.Children.Add(providerCards);
        root.Children.Add(Footer(active));
        UpdateStatus();
    }

    private UIElement Header(Theme active)
    {
        var grid = new Grid { ColumnSpacing = 8 };
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        grid.ColumnDefinitions.Add(new ColumnDefinition());
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

        var mark = ThemeArtwork.Tile(active);
        MakeDraggable(mark);
        grid.Children.Add(mark);

        var text = new StackPanel { VerticalAlignment = VerticalAlignment.Center, Spacing = 2,
            Background = Theme.Brush(active.Canvas) };
        var title = Text("Quota Desk", active.HeaderInk, active.Face == "Georgia" ? 22 : 24, true);
        title.FontFamily = new FontFamily(active.Face);
        text.Children.Add(title);
        text.Children.Add(Text(active.Name.ToUpperInvariant(), active.Accent, 10, true));
        Grid.SetColumn(text, 1);
        MakeDraggable(text);
        grid.Children.Add(text);

        var toolbar = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 4,
            VerticalAlignment = VerticalAlignment.Center };
        var select = Control("Style " + (char)0x25BE, "Choose widget style", 52, active);
        var picker = new Flyout { Placement = Microsoft.UI.Xaml.Controls.Primitives.FlyoutPlacementMode.Bottom };
        var swatches = new Grid { ColumnSpacing = 6, RowSpacing = 5, Width = 336 };
        swatches.ColumnDefinitions.Add(new ColumnDefinition());
        swatches.ColumnDefinitions.Add(new ColumnDefinition());
        for (int i = 0; i < (Theme.All.Length + 1) / 2; i++)
            swatches.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        var committed = theme;
        bool chosen = false;
        for (int i = 0; i < Theme.All.Length; i++)
        {
            var choice = Theme.All[i];
            var resolvedChoice = choice.Resolve();
            var tile = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6 };
            tile.Children.Add(ThemeArtwork.Preview(resolvedChoice));
            tile.Children.Add(Text(choice.Name, resolvedChoice.HeaderInk, 12, true));
            var item = new Button
            {
                Content = tile, Padding = new Thickness(5, 0, 5, 0), Height = 40, HorizontalAlignment = HorizontalAlignment.Stretch,
                HorizontalContentAlignment = HorizontalAlignment.Left, Background = Theme.Brush(resolvedChoice.Canvas),
                BorderBrush = Theme.Brush(choice == theme ? resolvedChoice.Accent : resolvedChoice.Border),
                BorderThickness = new Thickness(choice == theme ? 2 : 1)
            };
            item.Resources["ButtonBackgroundPointerOver"] = Theme.Brush(resolvedChoice.Canvas);
            item.Resources["ButtonBorderBrushPointerOver"] = Theme.Brush(resolvedChoice.Accent);
            AutomationProperties.SetName(item, choice.Name + (choice == theme ? ", selected" : ""));
            item.PointerEntered += (_, _) =>
            {
                if (theme != choice)
                {
                    theme = choice;
                    var a = choice.Resolve();
                    root.RequestedTheme = a.Light ? ElementTheme.Light : ElementTheme.Dark;
                    root.Background = Theme.Brush(a.Canvas);
                }
            };
            item.Click += (_, _) => { chosen = true; picker.Hide(); theme = choice; Render(); FitWindow(); Save(); };
            Grid.SetRow(item, i / 2);
            Grid.SetColumn(item, i % 2);
            swatches.Children.Add(item);
        }
        picker.Closed += (_, _) =>
        {
            if (!chosen && theme != committed)
            {
                theme = committed;
                var a = committed.Resolve();
                root.RequestedTheme = a.Light ? ElementTheme.Light : ElementTheme.Dark;
                root.Background = Theme.Brush(a.Canvas);
            }
        };
        picker.Content = swatches;
        select.Flyout = picker;
        styleSelector = select;
        refresh = Control("Refresh", "Check quota now", 58, active);
        refresh.IsEnabled = !busy;
        refresh.Click += async (_, _) => await RefreshAsync();
        pin = Control(pinned ? "Pinned" : "On top", "Keep widget on top", 55, active);
        AutomationProperties.SetHelpText(pin, pinned ? "Enabled" : "Disabled");
        if (pinned) pin.BorderBrush = Theme.Brush(active.Accent);
        pin.Click += (_, _) =>
        {
            pinned = !pinned;
            ((OverlappedPresenter)host.Presenter).IsAlwaysOnTop = pinned;
            pin.Content = pinned ? "Pinned" : "On top";
            pin.BorderBrush = Theme.Brush(pinned ? active.Accent : active.Border);
            AutomationProperties.SetHelpText(pin, pinned ? "Enabled" : "Disabled");
            Save();
        };
        var settings = Control(((char)0x2699).ToString(), "Settings", 32, active);
        settings.Click += (_, _) => {
            var info = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "WindowsPowerShell/v1.0/powershell.exe")) { UseShellExecute = false, CreateNoWindow = true };
            foreach (var arg in new[] { "-NoProfile", "-STA", "-WindowStyle", "Hidden", "-ExecutionPolicy", "Bypass", "-File", Path.Combine(widgetRoot,"Settings.ps1"), "-WidgetProcessId", Environment.ProcessId.ToString(), "-Interface", "winui" }) info.ArgumentList.Add(arg);
            Process.Start(info);
        };
        var close = Control(((char)0xD7).ToString(), "Close widget", 32, active);
        close.FontSize = 17;
        close.Click += (_, _) => window.Close();
        foreach (var button in new[] {select, refresh, pin, settings, close}) toolbar.Children.Add(button);
        Grid.SetColumn(toolbar, 2);
        grid.Children.Add(toolbar);
        return new Border { Child = grid, BorderBrush = Theme.Brush(active.Border),
            BorderThickness = new Thickness(0, 0, 0, 1), Padding = new Thickness(0, 0, 0, 8) };
    }

    private void MakeDraggable(UIElement target)
    {
        target.PointerPressed += (_, args) =>
        {
            if (!args.GetCurrentPoint(target).Properties.IsLeftButtonPressed) return;
            args.Handled = true;
            Native.ReleaseCapture();
            Native.GetCursorPos(out var point);
            var position = (point.X & 0xFFFF) | ((point.Y & 0xFFFF) << 16);
            Native.SendMessage(hwnd, 0xA1, (nint)2, (nint)position);
            Save();
        };
    }

    private Button Control(string caption, string name, int width, Theme active)
    {
        var button = new Button
        {
            Content = caption, HorizontalContentAlignment = HorizontalAlignment.Center,
            Padding = new Thickness(0), Width = width, Height = 32, FontSize = 11,
            Foreground = Theme.Brush(active.HeaderInk),
            Background = Theme.Brush(active.Canvas), BorderBrush = Theme.Brush(active.Border),
            BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(Math.Clamp(active.Radius, 3, 8))
        };
        AutomationProperties.SetName(button, name);
        ToolTipService.SetToolTip(button, name);
        return button;
    }

    private UIElement ProviderCard(Provider provider, int index, double rowHeight, Theme active)
    {
        string hue = active.Providers[index % active.Providers.Length];
        var panel = new StackPanel();
        var upper = new Grid { Height = 26, ColumnSpacing = 7 };
        upper.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        upper.ColumnDefinitions.Add(new ColumnDefinition());
        upper.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        var cardColor = Theme.Color(active.Card);
        bool lightCard = cardColor.R * 299 + cardColor.G * 587 + cardColor.B * 114 > 155000;
        if (providerIds.TryGetValue(provider.Name, out var providerId))
        {
            string path = Path.Combine(widgetRoot, "logos", "variants", lightCard ? "light" : "dark", providerId + ".png");
            if (File.Exists(path))
            {
                if (!logos.TryGetValue(path, out var bitmap)) logos[path] = bitmap = new BitmapImage(new Uri(path));
                upper.Children.Add(new Border
                {
                    Width = 21, Height = 21, CornerRadius = new CornerRadius(5), VerticalAlignment = VerticalAlignment.Center,
                    Background = Theme.Brush(lightCard ? "FFFDF8" : "182331"), BorderBrush = Theme.Brush(active.Border),
                    BorderThickness = new Thickness(1),
                    Child = new Image { Width = 16, Height = 16, Source = bitmap, Stretch = Stretch.Uniform }
                });
            }
        }

        var name = Text(provider.Name, hue, 15, true);
        name.FontFamily = new FontFamily(active.Face);
        Grid.SetColumn(name, 1);
        upper.Children.Add(name);
        if (provider.Status != "Current")
        {
            var hint = Text(provider.Status, active.Warning, 10, true);
            Grid.SetColumn(hint, 2);
            upper.Children.Add(hint);
        }
        panel.Children.Add(upper);
        foreach (var quota in provider.Windows) panel.Children.Add(Row(quota, hue, rowHeight, active));
        Thickness thickness = active.Artwork is "brick" or "cartoon" or "contrast"
            ? new Thickness(2)
            : new Thickness(1);
        Brush borderBrush = active.Artwork is "cyberpunk" or "terminal" ? Theme.Brush(hue) : Theme.Brush(active.Border);
        return new Border
        {
            CornerRadius = new CornerRadius(active.Radius), Background = Theme.Brush(active.Card),
            BorderBrush = borderBrush, BorderThickness = thickness,
            Padding = new Thickness(12, 5, 12, 6), Child = panel
        };
    }

    private UIElement Row(Quota quota, string tone, double height, Theme active)
    {
        var grid = new Grid { Height = height, ColumnSpacing = 10 };
        grid.ColumnDefinitions.Add(new ColumnDefinition());
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(114) });
        grid.RowDefinitions.Add(new RowDefinition());
        grid.RowDefinitions.Add(new RowDefinition());
        string meterColor = quota.Used >= 80 ? active.Warning : tone;
        grid.Children.Add(Text(quota.Label, active.Ink, 12));
        var used = Text(quota.Used.ToString("0.#") + "% used", quota.Used >= 80 ? active.Warning : active.Ink, 12, true);
        used.HorizontalAlignment = HorizontalAlignment.Right;
        Grid.SetColumn(used, 1);
        grid.Children.Add(used);

        var bar = new Canvas { Height = active.Artwork is "brick" or "glass" or "cartoon" ? 6 : 4, VerticalAlignment = VerticalAlignment.Center };
        bar.SizeChanged += (_, args) => PaintGauge(bar, quota, meterColor, args.NewSize.Width, active);
        Grid.SetRow(bar, 1);
        grid.Children.Add(bar);

        string reset = quota.Reset.StartsWith("Resets ", StringComparison.Ordinal) ? quota.Reset[7..] : quota.Reset;
        var date = Text(reset, active.Muted, 11);
        date.HorizontalAlignment = HorizontalAlignment.Right;
        ToolTipService.SetToolTip(date, quota.Reset);
        AutomationProperties.SetName(date, quota.Reset);
        Grid.SetRow(date, 1);
        Grid.SetColumn(date, 1);
        grid.Children.Add(date);
        return grid;
    }

    private void PaintGauge(Canvas bar, Quota quota, string color, double width, Theme active)
    {
        bar.Children.Clear();
        if (width <= 0) return;
        double step = quota.Kind == "weekly" ? 11 : width;
        double fill = width * quota.Used / 100;
        var background = Theme.Brush(active.Track);
        var foreground = Theme.Brush(color);
        for (double x = 0; x < width; x += step)
        {
            double length = Math.Min(width - x, quota.Kind == "weekly" ? 7 : width);
            AddSegment(bar, x, length, background);
            double activeWidth = Math.Min(length, fill - x);
            if (activeWidth > 0) AddSegment(bar, x, activeWidth, foreground);
            if (active.Artwork == "brick")
                for (double dot = x + 3; dot < x + activeWidth - 1; dot += 7)
                {
                    var round = new Ellipse { Width = 2, Height = 2, Fill = background };
                    Canvas.SetLeft(round, dot);
                    Canvas.SetTop(round, 1);
                    bar.Children.Add(round);
                }
        }
    }

    private static void AddSegment(Canvas bar, double x, double width, Brush color)
    {
        var part = new Rectangle { Width = width, Height = bar.Height, RadiusX = 1, RadiusY = 1, Fill = color };
        Canvas.SetLeft(part, x);
        bar.Children.Add(part);
    }

    private UIElement Footer(Theme active)
    {
        var grid = new Grid { ColumnSpacing = 5, Margin = new Thickness(1, 0, 1, 0), MinHeight = 17 };
        grid.ColumnDefinitions.Add(new ColumnDefinition());
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        status = Text("", active.HeaderMuted, 10);
        AutomationProperties.SetLiveSetting(status, AutomationLiveSetting.Polite);
        grid.Children.Add(status);
        legend = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 5, VerticalAlignment = VerticalAlignment.Center };
        legend.Children.Add(new Rectangle { Width = 13, Height = 2, Fill = Theme.Brush(active.HeaderMuted) });
        legend.Children.Add(Text("5-hour", active.HeaderMuted, 10));
        var dash = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 2 };
        for (int i = 0; i < 3; i++)
            dash.Children.Add(new Rectangle { Width = 3, Height = 2, Fill = Theme.Brush(active.HeaderMuted) });
        legend.Children.Add(dash);
        legend.Children.Add(Text("Weekly", active.HeaderMuted, 10));
        Grid.SetColumn(legend, 1);
        grid.Children.Add(legend);
        return grid;
    }

    private static TextBlock Text(string text, string color, double size, bool emphasis = false) => new()
    {
        Text = text, Foreground = Theme.Brush(color), FontSize = size,
        FontWeight = emphasis ? FontWeights.SemiBold : FontWeights.Normal, TextTrimming = TextTrimming.CharacterEllipsis,
        VerticalAlignment = VerticalAlignment.Center
    };

    private void UpdateStatus()
    {
        status.Text = statusCopy;
        ToolTipService.SetToolTip(status, statusCopy);
        legend.Visibility = statusCopy.StartsWith("Refresh failed", StringComparison.Ordinal)
            ? Visibility.Collapsed : Visibility.Visible;
    }

    private async Task RefreshAsync()
    {
        if (busy || stop.IsCancellationRequested) return;
        busy = true;
        refresh.IsEnabled = false;
        statusCopy = "Refreshing usage...";
        UpdateStatus();
        try
        {
            var found = await QuotaData.ReadAsync(widgetRoot, stop.Token);
            if (stop.IsCancellationRequested) return;
            providers = found;
            lastRead = DateTime.Now;
            statusCopy = "Last checked " + lastRead.Value.ToString("HH:mm");
            Render();
            FitWindow();
        }
        catch
        {
            if (stop.IsCancellationRequested) return;
            statusCopy = lastRead.HasValue ? "Refresh failed. Showing reading from " + lastRead.Value.ToString("HH:mm")
                : "Refresh failed. Check quota setup.";
            UpdateStatus();
        }
        finally
        {
            busy = false;
            if (!stop.IsCancellationRequested) refresh.IsEnabled = true;
        }
    }

    private async Task SaveVisualAsync(UIElement target, string path)
    {
        var bitmap = new RenderTargetBitmap();
        await bitmap.RenderAsync(target);
        var pixels = await bitmap.GetPixelsAsync();
        var bytes = new byte[pixels.Length];
        using (var reader = DataReader.FromBuffer(pixels)) reader.ReadBytes(bytes);
        File.WriteAllBytes(path, []);
        var file = await StorageFile.GetFileFromPathAsync(path);
        using var output = await file.OpenAsync(FileAccessMode.ReadWrite);
        var encoder = await BitmapEncoder.CreateAsync(BitmapEncoder.PngEncoderId, output);
        encoder.SetPixelData(BitmapPixelFormat.Bgra8, BitmapAlphaMode.Premultiplied,
            (uint)bitmap.PixelWidth, (uint)bitmap.PixelHeight, Scale * 96, Scale * 96, bytes);
        await encoder.FlushAsync();
    }

    private async Task SavePreviewsAsync()
    {
        try
        {
            var folder = Directory.CreateDirectory(previews!).FullName;
            statusCopy = "Last checked 08:42";
            foreach (var style in Theme.All)
            {
                style.VerifyContrast();
                if (style.Artwork == "windows") Theme.WindowsLight.VerifyContrast();
                theme = style;
                Render();
                FitWindow();
                await Task.Delay(350);
                root.UpdateLayout();
                if (providerCards.Children.Count != 4 || providers.Sum(p => p.Windows.Length) != 11 ||
                    root.ActualHeight + 1 < root.DesiredSize.Height)
                    throw new InvalidOperationException("Quota data does not fit: " + style.Name);

                await SaveVisualAsync(root, Path.Combine(folder, style.Name + ".png"));
            }
            theme = Theme.All[0];
            Render();
            FitWindow();
            var picker = (Flyout)styleSelector.Flyout;
            picker.ShowAt(styleSelector);
            await Task.Delay(350);
            await SaveVisualAsync((UIElement)picker.Content, Path.Combine(folder, "Style gallery.png"));
            picker.Hide();
            File.WriteAllText(Path.Combine(folder, "passed.txt"), $"{Theme.All.Length} styles, four providers, eleven visible quota rows.");
        }
        catch (Exception ex) { Program.ReportFailure(ex); Environment.ExitCode = 1; }
        finally { window.Close(); }
    }
}

internal static class Native
{
    [StructLayout(LayoutKind.Sequential)] internal struct ScreenPoint { public int X, Y; }
    [DllImport("user32.dll")] internal static extern bool GetCursorPos(out ScreenPoint point);
    [DllImport("user32.dll")] internal static extern uint GetDpiForWindow(IntPtr hwnd);
    [DllImport("user32.dll")] internal static extern bool ReleaseCapture();
    [DllImport("user32.dll")] internal static extern IntPtr SendMessage(IntPtr hwnd, int message, IntPtr wparam, IntPtr lparam);
    [DllImport("dwmapi.dll")] internal static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int size);
}
