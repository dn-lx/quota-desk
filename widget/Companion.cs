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
using System.Windows.Controls.Primitives;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Forms = System.Windows.Forms;
using Pixels = System.Drawing;

namespace QuotaDesk
{
    public sealed class Companion
    {
        public sealed class Options { public bool mini { get; set; } public bool tray { get; set; } public bool taskbar { get; set; } }
        public sealed class Position { public int x { get; set; } public int y { get; set; } }
        public sealed class Prefs { public string style { get; set; } public string @interface { get; set; } public string[] providers { get; set; } public bool topmost { get; set; } }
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
        private const uint NoSize = 0x0001, NoMove = 0x0002, NoZOrder = 0x0004, NoActivate = 0x0010;
        private const int ExtendedStyle = -20, ToolWindow = 0x0080, NoActivateStyle = 0x08000000;
        private static readonly IntPtr Topmost = new IntPtr(-1), NotTopmost = new IntPtr(-2), Bottom = new IntPtr(1);
        private static readonly string[] Defaults = { "Codex / ChatGPT", "Claude", "Antigravity", "GitHub Copilot" };
        private static readonly JavaScriptSerializer Json = new JavaScriptSerializer();
        private readonly string root, data;
        private readonly Theme[] themes;
        private readonly Application app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        private readonly DispatcherTimer timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(2) };
        private readonly DispatcherTimer dockTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(350) };
        private readonly Window miniWindow, trayWindow;
        private readonly Forms.NotifyIcon tray;
        private readonly Forms.ToolStripMenuItem miniToggle, trayTaskbarToggle;
        private readonly MenuItem miniTaskbarToggle;
        private readonly DispatcherTimer raiseTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(80) };
        private IntPtr raised;
        private bool raisedHadFocus, raisedWasMinimized, buttonWasDown;
        private DateTime raiseDeadline;
        private Process reader;
        private string signature;
        private DateTime requestedAt;
        private DateTime rebuiltAt;
        private DateTime trayDismissedAt;
        private Pixels.Point trayAnchor;
        private Theme miniTheme;
        private Card[] miniCards;
        private bool miniLight, miniDirty, taskbarRequested;
        private double dockHeight;
        private int floatingStyle;
        private Point? dragStart;
        private Pixels.Point dragCursor;
        private Pixels.Point dragLocation;
        private bool moving;

        private Companion(string root)
        {
            this.root = root;
            string local = Environment.GetEnvironmentVariable("LOCALAPPDATA") ?? Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            data = Path.Combine(local, "OrchestraWidget");
            themes = Json.Deserialize<Theme[]>(File.ReadAllText(Path.Combine(root, "themes.json")));
            miniWindow = CreateWindow("Quota Desk Mini");
            miniWindow.ShowActivated = false;
            trayWindow = CreateWindow("Quota Desk Tray");
            miniWindow.ContextMenu = new ContextMenu();
            AddMiniMenu("Open Quota Desk", OpenMain);
            AddMiniMenu("Settings", OpenSettings);
            AddMiniMenu("Hide mini widget", ToggleMini);
            miniTaskbarToggle = AddMiniMenu("Show on taskbar", ToggleTaskbar);
            miniTaskbarToggle.IsCheckable = true;
            miniWindow.PreviewMouseLeftButtonDown += BeginDrag;
            miniWindow.PreviewMouseMove += MoveDrag;
            miniWindow.PreviewMouseLeftButtonUp += EndDrag;
            miniWindow.LostMouseCapture += (_, __) =>
            {
                if (!miniWindow.IsMouseCaptureWithin) FinishDrag();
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
            trayTaskbarToggle = new Forms.ToolStripMenuItem("Show on taskbar") { CheckOnClick = true };
            trayTaskbarToggle.Click += (_, __) => ToggleTaskbar();
            menu.Items.Add(trayTaskbarToggle);
            menu.Items.Add("Settings", null, (_, __) => OpenSettings());
            menu.Items.Add("Quit", null, (_, __) => { CloseMain(); app.Shutdown(); });
            tray = new Forms.NotifyIcon
            {
                Icon = new System.Drawing.Icon(Path.Combine(root, "tauri", "src-tauri", "icons", "icon.ico")),
                Text = "Quota Desk",
                ContextMenuStrip = menu
            };
            tray.MouseClick += (_, e) => { if (e.Button == Forms.MouseButtons.Left) ToggleTray(); };
            timer.Tick += (_, __) => { if (!dragStart.HasValue) Update(); };
            dockTimer.Tick += (_, __) => RefreshMini();
            raiseTimer.Tick += (_, __) => WatchRaised();
        }

        public static void Run(string root)
        {
            // Use one physical coordinate space for shell, monitor, cursor and mini window rectangles.
            SetThreadDpiAwarenessContext(new IntPtr(-4)); // Per-monitor aware v2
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
                companion.dockTimer.Stop();
                companion.SendBack();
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

        private MenuItem AddMiniMenu(string title, Action run)
        {
            var item = new MenuItem { Header = title };
            item.Click += (_, __) => run();
            miniWindow.ContextMenu.Items.Add(item);
            return item;
        }

        private void ToggleMini()
        {
            var options = Load<Options>("view-options.json") ?? new Options();
            options.mini = !options.mini;
            Save("view-options.json", options);
            Update();
        }

        private void ToggleTaskbar()
        {
            var options = Load<Options>("view-options.json") ?? new Options();
            if (!options.mini) return;
            options.taskbar = !options.taskbar;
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
                miniTheme = theme;
                miniCards = cards;
                miniLight = windowsLight;
                miniDirty = true;
                ReplacePanel(trayWindow, BuildPanel(root, theme, cards, OpenMain, OpenSettings, false, windowsLight, 0));
            }
            tray.Visible = options.tray;
            miniToggle.Text = options.mini ? "Hide mini widget" : "Show mini widget";
            miniTaskbarToggle.IsChecked = trayTaskbarToggle.Checked = options.taskbar;
            trayTaskbarToggle.Enabled = options.mini;
            if (!options.tray && trayWindow.IsVisible) trayWindow.Hide();
            taskbarRequested = options.taskbar;
            if (options.mini) RefreshMini();
            else
            {
                dockTimer.Stop();
                if (miniWindow.IsVisible) miniWindow.Hide();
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

        private void BeginDrag(object sender, MouseButtonEventArgs e)
        {
            if (dockHeight > 0) return;
            RectPixels rect;
            if (!GetCursorPos(out dragCursor) || !GetWindowRect(new WindowInteropHelper(miniWindow).Handle, out rect)) return;
            dragStart = e.GetPosition(miniWindow);
            dragLocation = new Pixels.Point(rect.Left, rect.Top);
            // A button can take over capture and complete a normal click until the threshold is crossed.
            Mouse.Capture(miniWindow, CaptureMode.SubTree);
        }

        private void MoveDrag(object sender, MouseEventArgs e)
        {
            if (!dragStart.HasValue || e.LeftButton != MouseButtonState.Pressed) return;
            if (!moving)
            {
                var delta = e.GetPosition(miniWindow) - dragStart.Value;
                if (Math.Abs(delta.X) <= SystemParameters.MinimumHorizontalDragDistance &&
                    Math.Abs(delta.Y) <= SystemParameters.MinimumVerticalDragDistance) return;
                if (!Mouse.Capture(miniWindow)) return;
                moving = true;
            }
            e.Handled = true;
            Pixels.Point cursor;
            if (GetCursorPos(out cursor))
                SetWindowPos(new WindowInteropHelper(miniWindow).Handle, IntPtr.Zero,
                    dragLocation.X + cursor.X - dragCursor.X, dragLocation.Y + cursor.Y - dragCursor.Y, 0, 0,
                    NoSize | NoZOrder | NoActivate);
        }

        private void EndDrag(object sender, MouseButtonEventArgs e)
        {
            if (moving) e.Handled = true;
            FinishDrag();
            if (miniWindow.IsMouseCaptured) miniWindow.ReleaseMouseCapture();
        }

        private void FinishDrag()
        {
            dragStart = null;
            if (!moving) return;
            moving = false;
            var hwnd = new WindowInteropHelper(miniWindow).Handle;
            RectPixels rect;
            if (!GetWindowRect(hwnd, out rect)) return;
            var location = ClampFloating(rect.Bounds);
            MoveFloating(hwnd, rect.Bounds, location);
            if (GetWindowRect(hwnd, out rect))
                Save("mini-position.json", new Position { x = rect.Left, y = rect.Top });
        }

        private static Pixels.Point ClampFloating(Pixels.Rectangle bounds)
        {
            var screens = Forms.Screen.AllScreens;
            if (screens.Any(screen => screen.Bounds.Contains(bounds))) return bounds.Location;
            // A widget can span a seam if its entire rectangle is on the combined desktop.
            using (var uncovered = new Pixels.Region(bounds))
            using (var identity = new Pixels.Drawing2D.Matrix())
            {
                foreach (var screen in screens) uncovered.Exclude(screen.Bounds);
                if (uncovered.GetRegionScans(identity).Length == 0) return bounds.Location;
            }
            var nearest = Forms.Screen.FromRectangle(bounds).Bounds;
            return new Pixels.Point(Math.Max(nearest.Left, Math.Min(bounds.Left, nearest.Right - bounds.Width)),
                Math.Max(nearest.Top, Math.Min(bounds.Top, nearest.Bottom - bounds.Height)));
        }

        private static void MoveFloating(IntPtr hwnd, Pixels.Rectangle current, Pixels.Point location)
        {
            if (current.Location != location)
                SetWindowPos(hwnd, IntPtr.Zero, location.X, location.Y, 0, 0, NoSize | NoZOrder | NoActivate);
        }

        private void ShowFloatingMini(IntPtr hwnd, bool restore)
        {
            dockTimer.Stop();
            SetMiniLayout(hwnd, 0);
            var saved = restore ? Load<Position>("mini-position.json") : null;
            RectPixels rect;
            // Size on the saved monitor before clamping, since its DPI can differ from the taskbar's.
            if (saved != null && GetWindowRect(hwnd, out rect))
                MoveFloating(hwnd, rect.Bounds, new Pixels.Point(saved.x, saved.y));
            if (!miniWindow.IsVisible) miniWindow.Show();
            miniWindow.UpdateLayout();
            if (!GetWindowRect(hwnd, out rect)) return;
            var current = rect.Bounds;
            var target = current;
            if (restore)
            {
                var work = Forms.Screen.PrimaryScreen.WorkingArea;
                target.Location = saved == null
                    ? new Pixels.Point(work.Right - target.Width - 6, work.Top + 35)
                    : new Pixels.Point(saved.x, saved.y);
            }
            MoveFloating(hwnd, current, ClampFloating(target));
        }

        public static Pixels.Point? TaskbarPosition(Pixels.Rectangle taskbar, Pixels.Rectangle notification,
            Pixels.Size widget, Pixels.Rectangle screen)
        {
            if (taskbar.Width <= taskbar.Height || taskbar.Height <= 0 || !screen.Contains(taskbar) ||
                notification.Width <= 0 || notification.Height <= 0 || !taskbar.IntersectsWith(notification) ||
                notification.Left <= taskbar.Left || notification.Left >= taskbar.Right ||
                widget.Width <= 0 || widget.Height <= 0 || widget.Height > taskbar.Height) return null;

            var location = new Pixels.Point(notification.Left - Math.Max(1, taskbar.Height / 16) - widget.Width,
                taskbar.Top + (taskbar.Height - widget.Height) / 2);
            return taskbar.Contains(new Pixels.Rectangle(location, widget)) ? (Pixels.Point?)location : null;
        }

        private void RefreshMini()
        {
            var hwnd = new WindowInteropHelper(miniWindow).EnsureHandle();
            bool restore = dockHeight > 0 || !miniWindow.IsVisible;
            var taskbar = taskbarRequested ? FindWindow("Shell_TrayWnd", null) : IntPtr.Zero;
            var notification = taskbar == IntPtr.Zero ? IntPtr.Zero : FindWindowEx(taskbar, IntPtr.Zero, "TrayNotifyWnd", null);
            RectPixels barRect, notificationRect;
            if (notification == IntPtr.Zero || !GetWindowRect(taskbar, out barRect) ||
                !GetWindowRect(notification, out notificationRect) || barRect.Bounds.Width <= barRect.Bounds.Height ||
                barRect.Bounds.Height <= 0 || notificationRect.Bounds.Width <= 0 || notificationRect.Bounds.Height <= 0)
            {
                ShowFloatingMini(hwnd, restore);
                return;
            }

            var screen = Forms.Screen.FromHandle(taskbar).Bounds;
            var toDevice = HwndSource.FromHwnd(hwnd).CompositionTarget.TransformToDevice;
            double height = Math.Floor(barRect.Bounds.Height * (5.0 / 6)) / toDevice.M22;
            if (height < 16)
            {
                ShowFloatingMini(hwnd, restore);
                return;
            }
            SetMiniLayout(hwnd, height);
            if (!dockTimer.IsEnabled) dockTimer.Start();
            if (!screen.Contains(barRect.Bounds) || IsFullscreen(hwnd, screen))
            {
                if (miniWindow.IsVisible) miniWindow.Hide();
                return;
            }

            Pixels.Size size;
            RectPixels current;
            miniWindow.UpdateLayout();
            if (miniWindow.IsVisible && GetWindowRect(hwnd, out current)) size = current.Bounds.Size;
            else
            {
                var panel = (FrameworkElement)miniWindow.Content;
                panel.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity));
                size = new Pixels.Size((int)Math.Ceiling(panel.DesiredSize.Width * toDevice.M11),
                    (int)Math.Round(panel.DesiredSize.Height * toDevice.M22));
            }
            var location = TaskbarPosition(barRect.Bounds, notificationRect.Bounds, size, screen);
            if (!location.HasValue)
            {
                ShowFloatingMini(hwnd, restore);
                return;
            }
            if (!GetWindowRect(hwnd, out current) || current.Bounds.Location != location.Value)
                SetWindowPos(hwnd, Topmost, location.Value.X, location.Value.Y, 0, 0, NoSize | NoActivate);
            var dockScale = HwndSource.FromHwnd(hwnd).CompositionTarget.TransformToDevice.M22;
            if (dockScale != toDevice.M22) SetMiniLayout(hwnd, height * toDevice.M22 / dockScale);
            if (!miniWindow.IsVisible) miniWindow.Show();

            // WPF can round the measured width when the HWND is sized or moved to another DPI.
            miniWindow.UpdateLayout();
            if (GetWindowRect(hwnd, out current))
            {
                var actual = TaskbarPosition(barRect.Bounds, notificationRect.Bounds, current.Bounds.Size, screen);
                if (!actual.HasValue)
                {
                    ShowFloatingMini(hwnd, restore);
                    return;
                }
                if (current.Bounds.Location != actual.Value)
                    SetWindowPos(hwnd, Topmost, actual.Value.X, actual.Value.Y, 0, 0, NoSize | NoActivate);
            }
            SetWindowPos(hwnd, Topmost, 0, 0, 0, 0, NoActivate | NoMove | NoSize);
        }

        private void SetMiniLayout(IntPtr hwnd, double height)
        {
            if (dockHeight == height && !miniDirty) return;
            if ((dockHeight > 0) != (height > 0))
            {
                int style = GetWindowLong(hwnd, ExtendedStyle);
                int flags = ToolWindow | NoActivateStyle;
                if (height > 0) floatingStyle = style & flags;
                SetWindowLong(hwnd, ExtendedStyle, height > 0 ? style | flags : (style & ~flags) | floatingStyle);
            }
            dockHeight = height;
            miniDirty = false;
            ReplacePanel(miniWindow, BuildPanel(root, miniTheme, miniCards, OpenMain, OpenSettings, true, miniLight, height));
        }

        private static bool IsFullscreen(IntPtr mini, Pixels.Rectangle screen)
        {
            var foreground = GetForegroundWindow();
            RectPixels rect;
            if (foreground == IntPtr.Zero || foreground == mini || foreground == GetDesktopWindow() ||
                foreground == GetShellWindow() || !GetWindowRect(foreground, out rect) || !rect.Bounds.Contains(screen))
                return false;
            var cls = new StringBuilder(128);
            GetClassName(foreground, cls, cls.Capacity);
            switch (cls.ToString())
            {
                case "Progman":
                case "WorkerW":
                case "Shell_TrayWnd":
                case "Shell_SecondaryTrayWnd":
                    return false;
            }
            uint pid;
            GetWindowThreadProcessId(foreground, out pid);
            try
            {
                using (var process = Process.GetProcessById((int)pid))
                {
                    switch (process.ProcessName)
                    {
                        case "StartMenuExperienceHost":
                        case "ShellExperienceHost":
                        case "SearchHost":
                            return false;
                    }
                }
            }
            catch (ArgumentException) { }
            catch (InvalidOperationException) { }
            catch (System.ComponentModel.Win32Exception) { }
            return true;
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

        // Explorer keeps thumbnail windows with the same title, so match the widget by class too.
        private static IntPtr FindMain()
        {
            return FindWindow("Tauri Window", "Quota Desk");
        }

        private void OpenMain()
        {
            if (trayWindow.IsVisible) trayWindow.Hide();
            // A clicked cell would otherwise keep its focus outline on the taskbar.
            if (miniWindow.IsKeyboardFocusWithin)
            {
                FocusManager.SetFocusedElement(miniWindow, null);
                Keyboard.ClearFocus();
            }
            var main = FindMain();
            if (main != IntPtr.Zero && main == raised) { Raise(main); return; }
            SendBack();
            if (main == IntPtr.Zero) { using (StartScript("Launch.ps1", "")) { } }
            if (main != IntPtr.Zero && IsWindowVisible(main)) Raise(main);
            else
            {
                // The widget shows its window once it has loaded; bring it forward then.
                raiseDeadline = DateTime.UtcNow.AddSeconds(20);
                raiseTimer.Start();
            }
        }

        // Brings the widget above every other window until the user turns to something else.
        private void Raise(IntPtr main)
        {
            if (raised != main)
            {
                raised = main;
                raisedHadFocus = false;
                raisedWasMinimized = IsIconic(main);
            }
            if (IsIconic(main)) ShowWindow(main, 9);
            SetWindowPos(main, Topmost, 0, 0, 0, 0, NoMove | NoSize | NoActivate);
            SetForegroundWindow(main);
            buttonWasDown = true;
            raiseTimer.Start();
        }

        private void WatchRaised()
        {
            if (raised == IntPtr.Zero)
            {
                var main = FindMain();
                if (main != IntPtr.Zero && IsWindowVisible(main)) Raise(main);
                else if (DateTime.UtcNow > raiseDeadline) raiseTimer.Stop();
                return;
            }
            if (!IsWindow(raised) || IsIconic(raised))
            {
                raisedWasMinimized = false;
                SendBack();
                return;
            }

            uint widget, own;
            GetWindowThreadProcessId(raised, out widget);
            using (var current = Process.GetCurrentProcess()) own = (uint)current.Id;
            var foreground = GetForegroundWindow();
            uint active = 0;
            if (foreground != IntPtr.Zero) GetWindowThreadProcessId(foreground, out active);
            if (active == widget) raisedHadFocus = true;

            bool down = ((GetAsyncKeyState(1) | GetAsyncKeyState(2)) & 0x8000) != 0;
            bool pressed = down && !buttonWasDown;
            buttonWasDown = down;
            // Windows can refuse to focus the widget; a click elsewhere still has to send it back.
            Pixels.Point cursor;
            uint under = widget;
            if (pressed && !raisedHadFocus && GetCursorPos(out cursor))
            {
                var clicked = GetAncestor(WindowFromPoint(cursor), 2);
                under = 0; // no window found there counts as outside the widget
                if (clicked != IntPtr.Zero) GetWindowThreadProcessId(clicked, out under);
            }
            if (LeftWidget(widget, own, active, under, raisedHadFocus)) SendBack();
        }

        public static bool LeftWidget(uint widget, uint companion, uint foreground, uint pressedOn, bool hadFocus)
        {
            if (hadFocus) return foreground != 0 && foreground != widget && foreground != companion;
            return pressedOn != widget && pressedOn != companion;
        }

        private void SendBack()
        {
            raiseTimer.Stop();
            var main = raised;
            raised = IntPtr.Zero;
            if (main == IntPtr.Zero || !IsWindow(main)) return;
            // A pinned widget stays on top, as the user asked it to.
            var prefs = Load<Prefs>("position.json");
            if (prefs != null && prefs.topmost) return;
            SetWindowPos(main, NotTopmost, 0, 0, 0, 0, NoMove | NoSize | NoActivate);
            if (raisedWasMinimized) ShowWindow(main, 7); // minimize without taking the focus
            else SetWindowPos(main, Bottom, 0, 0, 0, 0, NoMove | NoSize | NoActivate);
        }

        private void OpenSettings()
        {
            if (trayWindow.IsVisible) trayWindow.Hide();
            uint pid;
            GetWindowThreadProcessId(FindMain(), out pid);
            using (StartScript("Settings.ps1", "-WidgetProcessId " + pid)) { }
        }

        private static void CloseMain()
        {
            var main = FindMain();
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

        public static Reading SelectReading(IEnumerable<Reading> windows)
        {
            return (windows ?? Enumerable.Empty<Reading>())
                .OrderByDescending(reading => string.Equals(reading.Kind, "weekly", StringComparison.OrdinalIgnoreCase))
                .ThenByDescending(reading => reading.Used)
                .FirstOrDefault();
        }

        // Antigravity also reports a Claude+GPT pool; the strip and tray show its Gemini quota only.
        public static Reading[] CompactReadings(string provider, Reading[] windows)
        {
            var readings = windows ?? new Reading[0];
            if (provider != "Antigravity") return readings;
            return readings.Where(reading => (reading.Label ?? "").StartsWith("Gemini / ", StringComparison.Ordinal)).ToArray();
        }

        private static FrameworkElement BuildPanel(string root, Theme theme, Card[] cards, Action open, Action settings,
            bool mini, bool windowsLight, double taskbarHeight)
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
            bool docked = taskbarHeight > 0;
            double ringSize = docked ? Math.Min(23, taskbarHeight - 8) : 28;
            var buttonStyle = PanelButtonStyle(colors[6], raised, radius);
            Panel rows = mini
                ? (Panel)new UniformGrid { Columns = Math.Max(1, docked ? cards.Length : Math.Min(cards.Length, 7)),
                    VerticalAlignment = VerticalAlignment.Center }
                : new StackPanel();
            if (cards.Length == 0)
            {
                var button = new Button
                {
                    Style = buttonStyle, Content = "Settings", Command = new OpenCommand(settings),
                    Foreground = colors[2], FontSize = 12.5, MinHeight = docked ? taskbarHeight - 4 : mini ? 28 : 38,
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
                var windows = CompactReadings(card.Name, card.Windows);
                var peak = SelectReading(windows);
                int provider = Array.IndexOf(Defaults, card.Name);
                if (provider < 0) provider = extraProvider++;
                bool stale = peak != null && card.Status != "Current";
                bool warn = peak != null && peak.Used >= 80;
                var fill = warn ? colors[7] : providerColors[provider % providerColors.Length];
                var percent = new TextBlock
                {
                    Text = peak == null ? "-" : peak.Used.ToString("0.#", CultureInfo.CurrentCulture) + "%",
                    FontSize = mini ? 11.5 : 12.5, FontWeight = FontWeights.SemiBold,
                    Foreground = warn ? colors[7] : peak == null || peak.Used == 0 || stale ? colors[3] : colors[2],
                    VerticalAlignment = VerticalAlignment.Center
                };
                string providerId;
                string logoPath = catalog.TryGetValue(card.Name, out providerId)
                    ? Path.Combine(root, "logos", "variants", variant, providerId + ".png") : null;
                var logo = ProviderLogo(logoPath, card.Name, colors[2], mini ? ringSize * 0.44 : 15);
                var reset = peak == null ? DateTimeOffset.MinValue : ParseDate(peak.ResetsAt);
                string countdown = peak == null ? "" : Countdown(peak.Used, reset, now);
                string details = card.Name + "\n" + card.Status;
                if (peak != null)
                {
                    var readings = new[] { peak }.Concat(windows.Where(reading => reading != peak));
                    details = card.Name + "\n" + string.Join("\n", readings.Select(reading =>
                    {
                        var time = ParseDate(reading.ResetsAt);
                        string exactReset = time.Year <= 1971 ? "Reset time unavailable" :
                            "Resets " + time.ToLocalTime().ToString("ddd d MMM, HH:mm", CultureInfo.CurrentCulture);
                        return reading.Label + Separator + reading.Used.ToString("0.#", CultureInfo.CurrentCulture) +
                            "% used" + Separator + Countdown(reading.Used, time, now) + Separator + exactReset;
                    })) + "\n" + (stale ? "Out of date" + Separator : "") + card.Status;
                }

                FrameworkElement content;
                if (mini)
                {
                    bool warningDot = stale || windows.Any(reading => reading != peak && reading.Used >= 100);
                    content = MiniCell(logo, percent, peak, stale, warningDot, ringSize, colors[5], fill, colors[7], surface);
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
                Padding = docked ? new Thickness(5, 1, 5, 1) :
                    mini ? new Thickness(6, 4, 6, 4) : new Thickness(12, 6, 12, 10),
                CornerRadius = new CornerRadius(docked ? Math.Min(radius, 8) : mini ? (cards.Length <= 7 ? 21 : 17) : radius),
                Child = mini ? (UIElement)rows : new ScrollViewer
                {
                    Content = rows, Focusable = false, MaxHeight = 440, VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
                    HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled
                }
            };
            if (!mini) frame.Width = 320;
            if (docked) frame.Height = taskbarHeight;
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

        private static FrameworkElement ProviderLogo(string path, string name, Brush ink, double size)
        {
            if (File.Exists(path))
            {
                var image = new Image { Source = new BitmapImage(new Uri(path)), Height = size, Width = size };
                RenderOptions.SetBitmapScalingMode(image, BitmapScalingMode.HighQuality);
                return image;
            }

            string initials = string.Concat(name.Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries)
                .Take(2).Select(word => word.Substring(0, 1))).ToUpperInvariant();
            return new TextBlock
            {
                Text = initials.Length == 0 ? "?" : initials, Foreground = ink, FontSize = size * (2.0 / 3),
                FontWeight = FontWeights.SemiBold, HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center
            };
        }

        private static FrameworkElement MiniCell(FrameworkElement logo, TextBlock percent, Reading peak, bool stale,
            bool warningDot, double ringSize, Brush track, SolidColorBrush fill, Brush warn, Brush surface)
        {
            var ring = new Grid { Width = ringSize, Height = ringSize };
            ring.Children.Add(new Gauge(peak == null ? 0 : peak.Used, warningDot,
                track, new SolidColorBrush(fill.Color) { Opacity = stale ? 0.5 : 1 }, warn, surface));
            ring.Children.Add(logo);
            percent.Margin = new Thickness(5, 0, 0, 0);
            var cell = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(1, 0, 4, 0) };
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
                    new Reading { Label = "5-hour session", Kind = "session", Used = 51, ResetsAt = now.AddHours(5).ToString("o") },
                    new Reading { Label = "Weekly", Kind = "weekly", Used = 21, ResetsAt = now.AddDays(6).AddHours(1).ToString("o") }
                } },
                new Card { Name = Defaults[1], Status = "Stale / sign in again", Windows = new[]
                {
                    new Reading { Label = "Weekly", Kind = "weekly", Used = 62, ResetsAt = now.AddDays(2).AddHours(18).ToString("o") }
                } },
                new Card { Name = Defaults[2], Status = "Current", Windows = new[]
                {
                    new Reading { Label = "Gemini / 5-hour", Kind = "session", Used = 100, ResetsAt = now.AddHours(2).ToString("o") },
                    new Reading { Label = "Gemini / weekly", Kind = "weekly", Used = 86, ResetsAt = now.AddDays(3).AddMinutes(1).ToString("o") }
                } },
                new Card { Name = Defaults[3], Status = "Current", Windows = new[]
                {
                    new Reading { Label = "Premium requests", Kind = "monthly", Used = 0, ResetsAt = "" }
                } }
            };
            foreach (var theme in themes)
            foreach (bool windowsLight in theme.id == "windows" ? new[] { false, true } : new[] { false })
            foreach (int dpi in new[] { 96, 120, 144 })
            foreach (string form in new[] { "", " Tray", " Taskbar" })
            {
                var panel = BuildPanel(root, theme, cards, () => {}, () => {}, form != " Tray", windowsLight,
                    form == " Taskbar" ? 40 : 0);
                panel.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity));
                panel.Arrange(new Rect(panel.DesiredSize));
                panel.UpdateLayout();
                double scale = dpi / 96.0;
                var bitmap = new RenderTargetBitmap((int)Math.Ceiling(panel.ActualWidth * scale),
                    (int)Math.Ceiling(panel.ActualHeight * scale), dpi, dpi, PixelFormats.Pbgra32);
                bitmap.Render(panel);
                var encoder = new PngBitmapEncoder();
                encoder.Frames.Add(BitmapFrame.Create(bitmap));
                string name = theme.name + (windowsLight ? " Light" : "") + form;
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
            private readonly bool warningDot;
            private readonly Brush track, fill, warn, surface;
            public Gauge(double used, bool warningDot, Brush track, Brush fill, Brush warn, Brush surface)
            {
                this.used = used;
                this.warningDot = warningDot;
                this.track = track;
                this.fill = fill;
                this.warn = warn;
                this.surface = surface;
            }

            protected override void OnRender(DrawingContext dc)
            {
                double scale = ActualWidth / 34;
                double radius = 15 * scale;
                var center = new Point(ActualWidth / 2, ActualHeight / 2);
                dc.DrawEllipse(null, new Pen(track, 4 * scale), center, radius, radius);
                if (used >= 100)
                {
                    dc.DrawEllipse(null, new Pen(fill, 4 * scale), center, radius, radius);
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
                    dc.DrawGeometry(null, new Pen(fill, 4 * scale), arc);
                }
                if (warningDot) dc.DrawEllipse(warn, new Pen(surface, 2 * scale), new Point(30 * scale, 5 * scale), 3 * scale, 3 * scale);
            }
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct RectPixels
        {
            public int Left, Top, Right, Bottom;
            public Pixels.Rectangle Bounds { get { return Pixels.Rectangle.FromLTRB(Left, Top, Right, Bottom); } }
        }
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern IntPtr FindWindow(string cls, string name);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string cls, string name);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int GetClassName(IntPtr window, StringBuilder cls, int size);
        [DllImport("user32.dll")] private static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] private static extern IntPtr GetShellWindow();
        [DllImport("user32.dll")] private static extern IntPtr GetDesktopWindow();
        [DllImport("user32.dll")] private static extern bool GetCursorPos(out Pixels.Point point);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int GetWindowLong(IntPtr window, int index);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int SetWindowLong(IntPtr window, int index, int value);
        [DllImport("user32.dll")] private static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
        [DllImport("user32.dll")] private static extern bool SetForegroundWindow(IntPtr window);
        [DllImport("user32.dll")] private static extern bool ShowWindow(IntPtr window, int mode);
        [DllImport("user32.dll")] private static extern bool GetWindowRect(IntPtr window, out RectPixels rect);
        [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr window, out uint pid);
        [DllImport("user32.dll")] private static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);
        [DllImport("user32.dll")] private static extern bool PostMessage(IntPtr window, uint message, IntPtr wp, IntPtr lp);
        [DllImport("user32.dll")] private static extern bool IsWindow(IntPtr window);
        [DllImport("user32.dll")] private static extern bool IsWindowVisible(IntPtr window);
        [DllImport("user32.dll")] private static extern bool IsIconic(IntPtr window);
        [DllImport("user32.dll")] private static extern short GetAsyncKeyState(int key);
        [DllImport("user32.dll")] private static extern IntPtr WindowFromPoint(Pixels.Point point);
        [DllImport("user32.dll")] private static extern IntPtr GetAncestor(IntPtr window, uint flags);
    }
}
