param(
    [int]$WidgetProcessId,
    [switch]$SmokeTest,
    [switch]$FirstRun,
    [string]$PreviewDirectory,
    [string]$PreviewStyle = 'Modern'
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/QuotaTools.ps1"
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase

$statePath = Join-Path $env:LOCALAPPDATA 'OrchestraWidget/position.json'
$viewPath = Join-Path (Split-Path -Parent $statePath) 'view-options.json'
$catalog = Get-Content -LiteralPath "$PSScriptRoot/providers.json" -Raw | ConvertFrom-Json
$providerNames = @($catalog.PSObject.Properties.Name)
$logos = [ordered]@{
    'Codex / ChatGPT' = 'openai.png'
    'Claude' = 'claude-color.png'
    'Antigravity' = 'antigravity-color.png'
    'GitHub Copilot' = 'githubcopilot.png'
}

function Read-Preferences {
    if (Test-Path -LiteralPath $statePath) {
        return (Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json)
    }
    return [pscustomobject]@{}
}

function Write-Preferences($prefs, $target = $statePath) {
    $folder = Split-Path -Parent $target
    $null = New-Item -ItemType Directory -Force $folder
    $pending = Join-Path $folder ("prefs-{0}.tmp" -f [Guid]::NewGuid())
    try {
        [IO.File]::WriteAllText($pending, ($prefs | ConvertTo-Json -Depth 20))
        if ([IO.File]::Exists($target)) {
            [IO.File]::Replace($pending, $target, [NullString]::Value)
        } else {
            [IO.File]::Move($pending, $target)
        }
    } finally {
        if (Test-Path -LiteralPath $pending) { Remove-Item -LiteralPath $pending }
    }
}

function Save-Selection([string[]]$selectedProviders) {
    $prefs = Read-Preferences
    if ($null -eq $prefs) { $prefs = [pscustomobject]@{} }
    $prefs | Add-Member -NotePropertyName interface -NotePropertyValue 'tauri' -Force
    $prefs | Add-Member -NotePropertyName providers -NotePropertyValue $selectedProviders -Force
    Write-Preferences $prefs
}

function New-Text($text, $size, $weight) {
    $label = [Windows.Controls.TextBlock]::new()
    $label.Text = $text
    $label.FontSize = $size
    $label.FontWeight = $weight
    return $label
}

if ($SmokeTest) {
    $initialPrefs = [pscustomobject]@{ providers = @('Claude','OpenRouter'); style = $PreviewStyle }
} else {
    try { $initialPrefs = Read-Preferences } catch { $initialPrefs = [pscustomobject]@{} }
}
$initialProviders = if ($null -eq $initialPrefs.providers) { @($logos.Keys) } else { @($initialPrefs.providers) }
$unknownProviders = @($initialProviders | Where-Object { $_ -notin $providerNames })

$stream = [IO.File]::OpenRead((Join-Path $PSScriptRoot 'Settings.xaml'))
try { $window = [Windows.Markup.XamlReader]::Load($stream) } finally { $stream.Dispose() }
if ($FirstRun) { $window.Title = 'Set up Quota Desk' }
if ([Windows.SystemParameters]::HighContrast) {
    $colors = @{
        Canvas = [Windows.SystemColors]::WindowBrush
        Surface = [Windows.SystemColors]::ControlBrush
        Hover = [Windows.SystemColors]::ControlBrush
        Line = [Windows.SystemColors]::WindowTextBrush
        Ink = [Windows.SystemColors]::WindowTextBrush
        Muted = [Windows.SystemColors]::WindowTextBrush
        Accent = [Windows.SystemColors]::WindowTextBrush
        AccentInk = [Windows.SystemColors]::WindowBrush
        Warning = [Windows.SystemColors]::WindowTextBrush
        Hairline = [Windows.SystemColors]::WindowTextBrush
        Track = [Windows.SystemColors]::WindowBrush
        CanvasInk = [Windows.SystemColors]::WindowTextBrush
        CanvasMuted = [Windows.SystemColors]::WindowTextBrush
        CanvasWarning = [Windows.SystemColors]::WindowTextBrush
    }
    foreach ($name in $colors.Keys) { $window.Resources[$name] = $colors[$name] }
} else {
    $palette = Get-Content -LiteralPath "$PSScriptRoot/themes.json" -Raw | ConvertFrom-Json
    $styleName = if ($initialPrefs.style) { $initialPrefs.style } else { 'Modern' }
    $theme = $palette | Where-Object name -eq $styleName | Select-Object -First 1
    if ($theme) {
        $colorString = $theme.colors
        if ($theme.id -eq 'windows' -and $theme.lightColors) {
            try {
                $appsLight = (Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name 'AppsUseLightTheme' -ErrorAction SilentlyContinue).AppsUseLightTheme
                # Windows leaves the value out until the mode is changed; missing means light.
                if ($appsLight -ne 0) { $colorString = $theme.lightColors }
            } catch {}
        }
        $c = ($colorString -split ' ') | ForEach-Object { [Windows.Media.ColorConverter]::ConvertFromString('#' + $_) }
        # [0]=surface/canvas, [1]=card, [2]=ink, [3]=muted, [4]=edge, [5]=track, [6]=accent, [7]=warn
        function Mix-Color($a, $b, [double]$t) {
            [Windows.Media.Color]::FromRgb(
                [byte]([int]$a.R + ([int]$b.R - [int]$a.R) * $t),
                [byte]([int]$a.G + ([int]$b.G - [int]$a.G) * $t),
                [byte]([int]$a.B + ([int]$b.B - [int]$a.B) * $t))
        }
        function Get-Luminance($col) {
            $r = $col.R / 255.0; $g = $col.G / 255.0; $b = $col.B / 255.0
            $rl = if ($r -le 0.04045) { $r / 12.92 } else { [Math]::Pow(($r + 0.055) / 1.055, 2.4) }
            $gl = if ($g -le 0.04045) { $g / 12.92 } else { [Math]::Pow(($g + 0.055) / 1.055, 2.4) }
            $bl = if ($b -le 0.04045) { $b / 12.92 } else { [Math]::Pow(($b + 0.055) / 1.055, 2.4) }
            return 0.2126 * $rl + 0.7152 * $gl + 0.0722 * $bl
        }
        $canvasCol = $c[0]
        $surfaceCol = $c[1]
        $inkCol = $c[2]
        $mutedCol = $c[3]
        $lineCol = $c[4]
        $accentCol = $c[6]
        $warnCol = $c[7]
        $trackCol = $c[5]
        $hoverCol = Mix-Color $surfaceCol $inkCol 0.05
        $hairCol = [Windows.Media.Color]::FromArgb(128, $lineCol.R, $lineCol.G, $lineCol.B)
        $accentInkCol = if ((Get-Luminance $accentCol) -gt 0.35) {
            [Windows.Media.Color]::FromRgb(16, 21, 28)
        } else {
            [Windows.Media.Color]::FromRgb(255, 255, 255)
        }
        # Brick puts cream cards on a blue window, so window text needs its own colours (as in the widget).
        $brick = $theme.id -eq 'brick'
        $canvasInkCol = if ($brick) { [Windows.Media.Color]::FromRgb(255, 246, 214) } else { $inkCol }
        $canvasMutedCol = if ($brick) { [Windows.Media.Color]::FromRgb(222, 235, 255) } else { $mutedCol }
        $map = @{
            CanvasInk = $canvasInkCol
            CanvasMuted = $canvasMutedCol
            CanvasWarning = if ($brick) { $accentCol } else { $warnCol }
            Canvas    = $canvasCol
            Surface   = $surfaceCol
            Hover     = $hoverCol
            Line      = $lineCol
            Ink       = $inkCol
            Muted     = $mutedCol
            Accent    = $accentCol
            AccentInk = $accentInkCol
            Warning   = $warnCol
            Hairline  = $hairCol
            Track     = $trackCol
        }
        foreach ($key in $map.Keys) {
            $brush = [Windows.Media.SolidColorBrush]::new($map[$key])
            $brush.Freeze()
            $window.Resources[$key] = $brush
        }
        $sharpThemes = 'terminal','contrast','hologram','cyberpunk','hud','brick'
        $cardRadius = if ($theme.id -in $sharpThemes) { 5 } elseif ($theme.id -eq 'windows') { 10 } elseif ($theme.id -eq 'gilt') { 6 } else { 12 }
        $window.Resources['CardRadius'] = [Windows.CornerRadius]::new($cardRadius)
        $window.Resources['RowRadius'] = [Windows.CornerRadius]::new([Math]::Max(3, $cardRadius - 4))
        # WPF falls back by itself; listing every installed font first slows the window down.
        if ($theme.font) { $window.FontFamily = [Windows.Media.FontFamily]::new("$($theme.font), Segoe UI") }
        # The same soft accent glow the widget has in its top-left corner.
        $glow = [Windows.Media.RadialGradientBrush]::new(
            [Windows.Media.Color]::FromArgb(41, $accentCol.R, $accentCol.G, $accentCol.B),
            [Windows.Media.Color]::FromArgb(0, $accentCol.R, $accentCol.G, $accentCol.B))
        $glow.Center = $glow.GradientOrigin = [Windows.Point]::new(0.12, -0.06)
        $glow.RadiusX = 0.7
        $glow.RadiusY = 0.36
        $glow.Freeze()
        $window.Resources['Glow'] = $glow
    }
}
$window.Height = [Math]::Min($window.Height, [Windows.SystemParameters]::WorkArea.Height - 16)
$window.Width = [Math]::Min($window.Width, [Windows.SystemParameters]::WorkArea.Width - 16)
$iconUri = [Uri]::new((Join-Path $PSScriptRoot 'tauri/src-tauri/icons/icon.ico'))
$window.Icon = [Windows.Media.Imaging.BitmapFrame]::Create($iconUri)
$window.FindName('HeaderMark').Source = [Windows.Media.Imaging.BitmapDecoder]::Create($iconUri, 'None', 'OnLoad').Frames |
    Where-Object PixelWidth -eq 64 | Select-Object -First 1
$window.FindName('TitleBar').Add_MouseLeftButtonDown({ $window.DragMove() })
$window.FindName('CloseWindow').Add_Click({ $window.Close() })
$save = $window.FindName('Save')
$cancel = $window.FindName('Cancel')
$status = $window.FindName('Status')
# The installer writes version.txt; a checkout has none.
$versionFile = "$PSScriptRoot/version.txt"
$window.FindName('Version').Text = if (Test-Path -LiteralPath $versionFile) {
    'Version ' + (Get-Content -LiteralPath $versionFile -Raw).Trim()
} else { 'Development build' }
$count = $window.FindName('ProviderCount')
$mini = $window.FindName('ShowMini')
$taskbar = $window.FindName('ShowTaskbar')
$autoUpdate = $window.FindName('AutoUpdate')
$providerStatus = $window.FindName('ProviderStatus')
$startWindows = $window.FindName('StartWithWindows')
. "$PSScriptRoot/startup.ps1"
$installed = Test-Path -LiteralPath "$PSScriptRoot/installed.marker"
$initialStartup = $installed -and !$SmokeTest -and (Get-Startup)
$startWindows.IsChecked = $initialStartup
$startWindows.IsEnabled = $installed
$initialViews = $null
if (!$SmokeTest) {
    try { $initialViews = Get-Content -LiteralPath $viewPath -Raw | ConvertFrom-Json } catch {}
}
$mini.IsChecked = [bool]$initialViews.mini
$taskbar.IsChecked = [bool]$initialViews.taskbar
$autoUpdate.IsChecked = $initialViews.autoUpdate -ne $false
# The Microsoft Store updates its own copies, and only Windows can switch the startup of a Store copy.
if (Test-Path -LiteralPath "$PSScriptRoot/store.marker") {
    $window.FindName('UpdatesHeading').Visibility = 'Collapsed'
    $window.FindName('UpdatesCard').Visibility = 'Collapsed'
    $startWindows.Visibility = 'Collapsed'
    $window.FindName('StartupSettings').Visibility = 'Visible'
    $window.FindName('StartupSettings').Add_Click({ Start-Process 'ms-settings:startupapps' })
    $installed = $false   # Leaves the registry entry of a normal copy alone.
}
$providerStatus.IsChecked = $initialViews.providerStatus -ne $false
$window.FindName('ProviderGuide').Add_Click({
    Start-Process 'https://github.com/dn-lx/quota-desk#providers-and-privacy'
})
if ($FirstRun) {
    $save.Content = '_Start Quota Desk'
}

$list = $window.FindName('ProviderList')
$checks = [ordered]@{}
$connectionLabels = @{}
$hasReader = $SmokeTest -or [bool](Get-QuotaDeskNode)
$tileColor = $window.FindResource('Surface').Color
$logoSide = if ($tileColor.R * 299 + $tileColor.G * 587 + $tileColor.B * 114 -gt 150000) { 'light' } else { 'dark' }
foreach ($name in $providerNames) {
    $check = [Windows.Controls.CheckBox]::new()
    $check.Style = $window.FindResource('Provider')
    $check.IsChecked = $name -in $initialProviders
    [Windows.Automation.AutomationProperties]::SetName($check, $name)
    $row = [Windows.Controls.DockPanel]::new()
    $logoPath = Join-Path $PSScriptRoot "logos/variants/$logoSide/$($catalog.$name).png"
    $icon = $null
    $badgeBox = [Windows.Controls.Border]::new()
    $badgeBox.Width = $badgeBox.Height = 24
    $badgeBox.CornerRadius = [Windows.CornerRadius]::new(6)
    $badgeBox.Margin = [Windows.Thickness]::new(0,0,11,0)
    $badgeBox.VerticalAlignment = 'Center'
    $badgeBox.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, 'Hover')
    $null = $row.Children.Add($badgeBox)
    if (Test-Path -LiteralPath $logoPath -PathType Leaf) {
        $icon = [Windows.Controls.Image]::new()
        $icon.Source = [Windows.Media.Imaging.BitmapFrame]::Create([Uri]::new($logoPath))
        [Windows.Media.RenderOptions]::SetBitmapScalingMode($icon, [Windows.Media.BitmapScalingMode]::HighQuality)
        $icon.Width = $icon.Height = 15
        $badgeBox.Child = $icon
    }
    $provider = New-Text $name 13 'Normal'
    $provider.TextTrimming = 'CharacterEllipsis'
    $provider.VerticalAlignment = 'Center'
    $description = New-Text 'Checking connection' 11.5 'Normal'
    $description.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'Muted')
    $description.TextTrimming = 'CharacterEllipsis'
    $connectionLabels[$name] = $description
    if ($name -notin $initialProviders) { $description.Visibility = 'Collapsed' }
    $labels = [Windows.Controls.StackPanel]::new()
    $labels.VerticalAlignment = 'Center'
    $null = $labels.Children.Add($provider)
    $null = $labels.Children.Add($description)
    $null = $row.Children.Add($labels)
    $check.Content = $row
    $checks[$name] = $check
}

# One list: the providers shown on the widget come first, each group in catalogue order.
function Update-Order {
    $ordered = @($providerNames | Where-Object { $checks[$_].IsChecked }) +
        @($providerNames | Where-Object { !$checks[$_].IsChecked })
    $rows = @($ordered | ForEach-Object { $checks[$_] })
    $current = @($list.Children)
    $moved = $current.Count -ne $rows.Count
    for ($i = 0; !$moved -and $i -lt $rows.Count; $i++) { $moved = ![object]::ReferenceEquals($current[$i], $rows[$i]) }
    if (!$moved) { return }
    $focused = $rows | Where-Object { $_.IsKeyboardFocused } | Select-Object -First 1
    $scroller = $list.Parent.Parent.Parent
    $offset = if ($scroller -is [Windows.Controls.ScrollViewer]) { $scroller.VerticalOffset }
    $list.Children.Clear()
    foreach ($row in $rows) {
        $row.Uid = ''
        $null = $list.Children.Add($row)
    }
    if ($rows.Count) { $rows[$rows.Count - 1].Uid = 'last' }
    if ($focused) {
        $list.UpdateLayout()
        $byMouse = $focused.IsMouseCaptureWithin -or [Windows.Input.Mouse]::LeftButton -eq 'Pressed'
        $null = $focused.Focus()
        # A mouse click keeps the list where it was; the keyboard follows the row it moved.
        if ($byMouse -and $null -ne $offset) { $scroller.ScrollToVerticalOffset($offset) }
    }
}

function Update-Connections {
    $snapshot = $null
    try {
        $snapshotPath = Join-Path (Split-Path -Parent $statePath) 'usage-snapshot.json'
        $snapshot = Get-Content -LiteralPath $snapshotPath -Raw | ConvertFrom-Json
    } catch {}
    foreach ($name in $checks.Keys) {
        $reading = $snapshot.Cards | Where-Object Name -eq $name | Select-Object -First 1
        $message = if (!$hasReader) {
            'Node.js is missing. See the setup guide.'
        } elseif ($reading.Status -match 'sign in') {
            'Sign-in needed. Open the provider client.'
        } elseif ($reading.Status -eq 'Current') {
            'Ready'
        } elseif ($reading.Status) { $reading.Status } else { 'Connect your account in the provider client.' }
        $short = if (!$hasReader) {
            'Node.js missing'
        } elseif ($reading.Status -match 'sign in') {
            'Needs sign-in'
        } elseif ($reading.Status -eq 'Current') {
            'Connected'
        } elseif ($reading.Status) { $reading.Status } else { 'Not connected' }
        $checks[$name].ToolTip = $message
        if ($connectionLabels.ContainsKey($name)) {
            $firstRunHint = $FirstRun -and $logos.Contains($name) -and $checks[$name].IsChecked -and $short -ne 'Connected'
            $connectionLabels[$name].Text = if ($firstRunHint) { $message } else { $short }
            $connectionLabels[$name].TextWrapping = if ($firstRunHint) { 'Wrap' } else { 'NoWrap' }
            $connectionLabels[$name].TextTrimming = if ($firstRunHint) { 'None' } else { 'CharacterEllipsis' }
            $connectionLabels[$name].Visibility = if ($checks[$name].IsChecked -or $reading) { 'Visible' } else { 'Collapsed' }
        }
    }
}

function Get-SelectedProviders {
    foreach ($name in $providerNames) {
        if ($checks[$name].IsChecked) { $name }
    }
}

function Update-Selection {
    $chosen = @(Get-SelectedProviders)
    $count.Text = "$($chosen.Count) selected"
    $original = @($providerNames | Where-Object { $_ -in $initialProviders })
    $selectionChanged = ($chosen -join [char]0) -cne ($original -join [char]0)
    $viewsChanged = ($mini.IsChecked -ne [bool]$initialViews.mini) -or
        ($taskbar.IsChecked -ne [bool]$initialViews.taskbar) -or
        ($autoUpdate.IsChecked -ne ($initialViews.autoUpdate -ne $false)) -or
        ($providerStatus.IsChecked -ne ($initialViews.providerStatus -ne $false)) -or
        ($startWindows.IsChecked -ne $initialStartup)
    $save.IsEnabled = $FirstRun -or $selectionChanged -or $viewsChanged
    $status.Text = if ($chosen.Count -eq 0) { 'Choose a provider to show usage on the widget.' } else { '' }
}

function Update-Providers {
    Update-Order
    Update-Selection
    if (!$SmokeTest) { Update-Connections }
}

foreach ($check in $checks.Values) {
    $check.Add_Checked({ Update-Providers })
    $check.Add_Unchecked({ Update-Providers })
}
foreach ($toggle in @($mini, $taskbar, $autoUpdate, $providerStatus, $startWindows)) {
    $toggle.Add_Checked({ Update-Selection })
    $toggle.Add_Unchecked({ Update-Selection })
}
Update-Order
Update-Selection
if ($SmokeTest) {
    if ($checks.Count -ne $providerNames.Count -or
        !$checks.Claude.IsChecked -or !$checks.OpenRouter.IsChecked -or $save.IsEnabled) {
        throw 'Settings did not reflect the test preferences.'
    }
    $checks.Claude.IsChecked = $false
    if (!$save.IsEnabled -or $count.Text -ne '1 selected') { throw 'Changing providers did not enable Save.' }
    $checks.Claude.IsChecked = $true
    if ($save.IsEnabled -or $count.Text -ne '2 selected') { throw 'Reverting providers did not reset Save.' }
    function Get-ListNames { @($list.Children | ForEach-Object { [Windows.Automation.AutomationProperties]::GetName($_) }) }
    $names = Get-ListNames
    if ($names.Count -ne $providerNames.Count -or ($names[0..1] -join ',') -ne 'Claude,OpenRouter') { throw 'Selected providers are not listed first.' }
    $checks.ElevenLabs.IsChecked = $true
    if (((Get-ListNames)[0..2] -join ',') -ne 'Claude,OpenRouter,ElevenLabs') { throw 'A newly selected provider did not move up.' }
    $checks.ElevenLabs.IsChecked = $false
    $names = Get-ListNames
    if (($names[0..2] -join ',') -ne 'Claude,OpenRouter,Codex / ChatGPT') { throw 'An unselected provider did not move back down.' }
    if (@($list.Children | Where-Object Uid -eq 'last').Count -ne 1 -or $list.Children[$list.Children.Count - 1].Uid -ne 'last') { throw 'Only the final row may hide its divider.' }
    $tabControl = $window.FindName('SettingsTabs')
    foreach ($index in 0..1) {
        $tabControl.SelectedIndex = $index
        if ($tabControl.SelectedIndex -ne $index) { throw "Settings tab $index could not be selected." }
    }
    if ($taskbar.IsChecked -or $taskbar.IsEnabled) { throw 'Taskbar placement must default to off and be disabled with the mini widget off.' }
    foreach ($toggle in @($mini, $taskbar, $autoUpdate, $providerStatus, $startWindows)) {
        if ($toggle -eq $taskbar) {
            $mini.IsChecked = $true
            if (!$taskbar.IsEnabled) { throw 'Enabling the mini widget did not enable taskbar placement.' }
        }
        $previous = $toggle.IsChecked
        $toggle.IsChecked = -not $previous
        if ($toggle -eq $taskbar) { $mini.IsChecked = $false }
        if (!$save.IsEnabled) { throw 'Changing a Desktop toggle did not enable Save.' }
        $toggle.IsChecked = $previous
        if ($save.IsEnabled) { throw 'Reverting a Desktop toggle did not reset Save.' }
    }
    $temp = Join-Path ([IO.Path]::GetTempPath()) ("QuotaDesk-settings-{0}.json" -f [Guid]::NewGuid())
    $statePath = $temp
    try {
        Write-Preferences ([pscustomobject]@{ x = 89; style = 'Neon Noir'; topmost = $true })
        Save-Selection @()
        $saved = Read-Preferences
        if ($saved.interface -ne 'tauri' -or $null -eq $saved.providers -or $saved.providers.Count -ne 0 -or
            $saved.x -ne 89 -or $saved.style -ne 'Neon Noir' -or !$saved.topmost) {
            throw 'Saving settings did not preserve existing widget preferences.'
        }
    } finally { Remove-Item -LiteralPath $temp -ErrorAction SilentlyContinue }

    if ($PreviewDirectory) {
        $output = (New-Item -ItemType Directory -Force $PreviewDirectory).FullName
        $tabs = $window.FindName('SettingsTabs')
        $view = $window.Content
        $width = [int]$window.Width
        $height = [int]$window.Height
        foreach ($index in 0..1) {
            $tabs.SelectedIndex = $index
            $view.Measure([Windows.Size]::new($width, $height))
            $view.Arrange([Windows.Rect]::new(0,0,$width,$height))
            $view.UpdateLayout()
            $bitmap = [Windows.Media.Imaging.RenderTargetBitmap]::new($width, $height, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
            $bitmap.Render($view)
            $png = [Windows.Media.Imaging.PngBitmapEncoder]::new()
            $png.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
            $file = [IO.File]::Create((Join-Path $output @('Providers.png','Desktop.png')[$index]))
            try { $png.Save($file) } finally { $file.Dispose() }
        }
    }
    Write-Output 'Quota Desk Settings loaded, selection changes worked, and existing preferences were preserved.'
    return
}
Update-Connections
$connectionTimer = [Windows.Threading.DispatcherTimer]::new()
$connectionTimer.Interval = [TimeSpan]::FromSeconds(3)
$connectionTimer.Add_Tick({ Update-Connections })
if ($FirstRun) {
    $shell = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell/v1.0/powershell.exe'
    Start-Process $shell -ArgumentList ('-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}"' -f "$PSScriptRoot/read.ps1") -WindowStyle Hidden
}

# Compiled only when needed: it takes about a second.
function Add-WindowHelper {
    if ('QuotaDeskSettingsWindow' -as [type]) { return }
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;

public static class QuotaDeskSettingsWindow
{
    delegate bool WindowVisitor(IntPtr hwnd, IntPtr parameter);

    [DllImport("user32.dll")] static extern bool EnumWindows(WindowVisitor visitor, IntPtr parameter);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr hwnd, StringBuilder text, int limit);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string windowClass, string title);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool ShowWindowAsync(IntPtr hwnd, int command);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool BringWindowToTop(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr hwnd, uint message, IntPtr wp, IntPtr lp);

    public static void ShowExisting()
    {
        var hwnd = FindWindow(null, "Quota Desk Settings");
        if (hwnd == IntPtr.Zero) hwnd = FindWindow(null, "Set up Quota Desk");
        if (hwnd == IntPtr.Zero) return;
        if (IsIconic(hwnd)) ShowWindowAsync(hwnd, 9); // SW_RESTORE
        if (!SetForegroundWindow(hwnd)) BringWindowToTop(hwnd);
    }

    public static bool CloseWidget(int pid)
    {
        bool posted = false;
        EnumWindows(delegate(IntPtr hwnd, IntPtr unused)
        {
            uint owner;
            GetWindowThreadProcessId(hwnd, out owner);
            if (owner != pid) return true;
            var title = new StringBuilder(32);
            GetWindowText(hwnd, title, title.Capacity);
            string text = title.ToString();
            if (text != "Quota Desk" && text != "Subscription usage") return true;
            posted = PostMessage(hwnd, 0x10, IntPtr.Zero, IntPtr.Zero);
            return false;
        }, IntPtr.Zero);
        return posted;
    }
}
'@
}

$cancel.Add_Click({ $window.Close() })
$window.Add_PreviewKeyDown({
    param($sender, $eventArgs)
    if ($eventArgs.Key -eq 'Escape') {
        $eventArgs.Handled = $true
        $window.Close()
    }
})
$save.Add_Click({
    $save.IsEnabled = $false
    $window.Cursor = [Windows.Input.Cursors]::Wait
    try {
        $process = if ($WidgetProcessId -gt 0) { Get-Process -Id $WidgetProcessId -ErrorAction SilentlyContinue }
        if ($process) {
            Add-WindowHelper
            if (!$process.HasExited -and ![QuotaDeskSettingsWindow]::CloseWidget($WidgetProcessId)) {
                throw 'Could not close the widget. Open Settings from the widget gear and try again.'
            }
            if (!$process.WaitForExit(7000)) { throw 'The widget is still closing. Try saving again in a moment.' }
        }
        # Closing the widget saves its latest position and theme.
        $enabled = @(Get-SelectedProviders) + $unknownProviders
        Save-Selection $enabled
        Write-Preferences @{ mini = [bool]$mini.IsChecked; taskbar = [bool]$taskbar.IsChecked; autoUpdate = [bool]$autoUpdate.IsChecked; providerStatus = [bool]$providerStatus.IsChecked } $viewPath
        if ($installed -and $startWindows.IsChecked -ne $initialStartup) {
            Set-Startup ([bool]$startWindows.IsChecked) (Join-Path (Split-Path -Parent $PSScriptRoot) 'Quota Desk.exe')
        }
        & "$PSScriptRoot/Launch.ps1"
        $window.Close()
    } catch {
        $status.Text = $_.Exception.Message
        $save.IsEnabled = $true
    } finally {
        $window.ClearValue([Windows.FrameworkElement]::CursorProperty)
    }
})

$mutex = [Threading.Mutex]::new($false, 'Local\QuotaDeskSettings')
$lockTaken = $false
try {
    try { $lockTaken = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $lockTaken = $true }
    if ($lockTaken) {
        $connectionTimer.Start()
        $null = $window.ShowDialog()
    } else {
        Add-WindowHelper
        [QuotaDeskSettingsWindow]::ShowExisting()
    }
} finally {
    $connectionTimer.Stop()
    if ($lockTaken) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
