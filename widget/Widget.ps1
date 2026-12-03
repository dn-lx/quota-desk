param([switch]$SmokeTest)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
. "$PSScriptRoot/quota.ps1"
. "$PSScriptRoot/themes.ps1"
[Windows.Forms.Application]::EnableVisualStyles()

Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using System.Drawing;
using System.Drawing.Drawing2D;

public sealed class QuotaCard : Panel {
    public void RoundCorners(int radius) {
        if (radius <= 0) return;
        int d = radius * 2;
        using (var shape = new GraphicsPath()) {
            shape.AddArc(0, 0, d, d, 180, 90);
            shape.AddArc(Width - d, 0, d, d, 270, 90);
            shape.AddArc(Width - d, Height - d, d, d, 0, 90);
            shape.AddArc(0, Height - d, d, d, 90, 90);
            shape.CloseFigure();
            Region = new Region(shape);
        }
    }
}

public sealed class QuotaNote : Form {
    protected override CreateParams CreateParams {
        get {
            var parameters = base.CreateParams;
            parameters.ExStyle |= 0x80; // WS_EX_TOOLWINDOW
            return parameters;
        }
    }

    [DllImport("user32.dll")] private static extern bool ReleaseCapture();
    [DllImport("user32.dll")] private static extern IntPtr SendMessage(IntPtr hwnd, int message, IntPtr wparam, IntPtr lparam);

    public void DragNote() {
        ReleaseCapture();
        var cursor = Cursor.Position;
        int position = (cursor.X & 0xFFFF) | ((cursor.Y & 0xFFFF) << 16);
        SendMessage(Handle, 0xA1, (IntPtr)2, (IntPtr)position); // WM_NCLBUTTONDOWN, HTCAPTION
    }
}
"@

$form = [QuotaNote]::new()
$form.Text = 'Subscription usage'
$form.ClientSize = [Drawing.Size]::new(388, 600)
$form.FormBorderStyle = 'None'
$form.ShowInTaskbar = $false
$form.StartPosition = 'Manual'
$form.AutoScaleMode = 'Dpi'
$form.Font = [Drawing.Font]::new('Segoe UI', 9)
$script:styleName = 'Modern'
$script:theme = $script:Themes[$script:styleName]
$form.Padding = [Windows.Forms.Padding]::new(1)
$form.KeyPreview = $true

$statePath = Join-Path $env:LOCALAPPDATA 'OrchestraWidget/position.json'
$position = $null
if (!$SmokeTest -and (Test-Path -LiteralPath $statePath)) {
    try {
        $state = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
        $candidate = [Drawing.Point]::new([int]$state.x, [int]$state.y)
        foreach ($screen in [Windows.Forms.Screen]::AllScreens) {
            $area = $screen.WorkingArea
            if ($area.Contains($candidate) -and ($candidate.X + 150) -le $area.Right -and
                ($candidate.Y + 50) -le $area.Bottom) {
                $position = $candidate
                break
            }
        }
        $form.TopMost = $state.topmost -eq $true
        if ($state.style -and $script:Themes.Contains([string]$state.style)) {
            $script:styleName = [string]$state.style
        }
    } catch { }
}
$workArea = if ($position) { [Windows.Forms.Screen]::FromPoint($position).WorkingArea } else {
    [Windows.Forms.Screen]::PrimaryScreen.WorkingArea
}
$form.Height = [Math]::Min($form.Height, $workArea.Height - 24)
if (!$position) {
    $position = [Drawing.Point]::new(($workArea.Right - $form.Width - 24), ($workArea.Top + 24))
}
# Keep the entire note reachable if the screen layout has changed.
$form.Location = [Drawing.Point]::new(
    [Math]::Max($workArea.Left, [Math]::Min($position.X, $workArea.Right - $form.Width)),
    [Math]::Max($workArea.Top, [Math]::Min($position.Y, $workArea.Bottom - $form.Height)))

function Save-WidgetPosition {
    if ($SmokeTest) { return }
    try {
        $null = [IO.Directory]::CreateDirectory((Split-Path -Parent $statePath))
        @{ x = $form.Left; y = $form.Top; topmost = $form.TopMost; style = $script:styleName } |
            ConvertTo-Json -Compress | Set-Content -LiteralPath $statePath -Encoding ascii
    } catch { }
}

$header = [Windows.Forms.Panel]::new()
$header.Dock = 'Top'
$header.Height = 57
$header.Cursor = [Windows.Forms.Cursors]::SizeAll
$title = [Windows.Forms.Label]::new()
$title.Text = 'Quota usage'
$title.AutoSize = $true
$title.Location = [Drawing.Point]::new(15, 16)
$title.Cursor = $header.Cursor
$drag = {
    if ($_.Button -eq 'Left') {
        $form.DragNote()
        Save-WidgetPosition
    }
}
$header.Add_MouseDown($drag)
$title.Add_MouseDown($drag)

function New-NoteButton([string]$Text, [string]$Name, [int]$Left, [int]$Width) {
    $button = [Windows.Forms.Button]::new()
    $button.Text = $Text
    $button.AccessibleName = $Name
    $button.Location = [Drawing.Point]::new($Left, 15)
    $button.Size = [Drawing.Size]::new($Width, 32)
    $button.FlatStyle = 'Flat'
    $button.Anchor = 'Top, Right'
    $button.Cursor = [Windows.Forms.Cursors]::Hand
    $button
}

$toolbar = [Windows.Forms.Panel]::new()
$toolbar.Size = [Drawing.Size]::new(219, 32)
$toolbar.Anchor = 'Top, Right'
$styleButton = New-NoteButton ('Style ' + [char]0x25BE) 'Select widget style' 0 52
$refresh = New-NoteButton 'Refresh' 'Refresh' 58 62
$pin = New-NoteButton 'On top' 'Keep on top' 126 55
$close = New-NoteButton ([string][char]0x00D7) 'Close widget' 187 32
$close.Font = [Drawing.Font]::new('Segoe UI', 13)
foreach ($button in @($styleButton, $refresh, $pin, $close)) { $button.Top = 0 }
$toolbar.Controls.AddRange(@($styleButton, $refresh, $pin, $close))
$tooltips = [Windows.Forms.ToolTip]::new()
$tooltips.SetToolTip($close, 'Close widget')
$tooltips.SetToolTip($refresh, 'Check usage now')
function Update-PinButton {
    $pin.ForeColor = if ($form.TopMost) { $script:theme.Accents['Codex / ChatGPT'] } else { $script:theme.Text }
    $pin.AccessibleDescription = if ($form.TopMost) { 'On' } else { 'Off' }
    $tooltips.SetToolTip($pin, $(if ($form.TopMost) { 'Keep on top: on' } else { 'Keep on top: off' }))
}
$pin.Add_Click({ $form.TopMost = !$form.TopMost; Update-PinButton; Save-WidgetPosition })
$close.Add_Click({ $form.Close() })
$header.Controls.AddRange(@($title, $toolbar))
$headerRule = [Windows.Forms.Panel]::new()
$headerRule.Height = 1
$header.Controls.Add($headerRule)
function Update-WidgetHeader {
    $right = $header.ClientSize.Width - 12
    $toolbar.Location = [Drawing.Point]::new(($right - $toolbar.Width), 13)
    $headerRule.Bounds = [Drawing.Rectangle]::new(12, 51, ($right - 12), 1)
}
$header.Add_SizeChanged({ Update-WidgetHeader })
Update-WidgetHeader

$footerBar = [Windows.Forms.Panel]::new()
$footerBar.Dock = 'Bottom'
$footerBar.Height = 30
$footer = [Windows.Forms.Label]::new()
$footer.Dock = 'Fill'
$footer.Padding = [Windows.Forms.Padding]::new(16, 0, 0, 0)
$footer.TextAlign = 'MiddleLeft'
$footer.AccessibleName = 'Refresh status'

$legend = [Windows.Forms.Panel]::new()
$legend.AccessibleName = 'Legend: solid is 5-hour, dashed is weekly'
$legend.Size = [Drawing.Size]::new(138, 30)
$legend.Anchor = 'Top, Right'
$footerBar.Controls.AddRange(@($footer, $legend))
$legend.BringToFront()
function Update-WidgetLegend {
    $legend.Left = $footerBar.ClientSize.Width - $legend.Width - 12
    $textWidth = [Windows.Forms.TextRenderer]::MeasureText($footer.Text, $footer.Font).Width
    $legend.Visible = $textWidth + $footer.Padding.Left + 8 -le $legend.Left
}
$footerBar.Add_SizeChanged({ Update-WidgetLegend })
$footer.Add_TextChanged({ Update-WidgetLegend })

$list = [Windows.Forms.Panel]::new()
$list.Dock = 'Fill'
$form.Controls.AddRange(@($list, $footerBar, $header))
$script:heading = $null
$script:titleTypeface = $null
$detail = [Drawing.Font]::new('Segoe UI', 8)
$bold = [Drawing.Font]::new('Segoe UI Semibold', 9)
$legend.Add_Paint({
    param($sender, $eventArgs)
    $graphics = $eventArgs.Graphics
    $muted = $script:theme.Muted
    $brush = [Drawing.SolidBrush]::new($muted)
    try {
        $graphics.FillRectangle($brush, 0, 14, 14, 2)
        foreach ($x in @(68, 74, 80)) { $graphics.FillRectangle($brush, $x, 14, 4, 2) }
        [Windows.Forms.TextRenderer]::DrawText($graphics, '5-hour', $detail, [Drawing.Point]::new(18, 8), $muted)
        [Windows.Forms.TextRenderer]::DrawText($graphics, 'Weekly', $detail, [Drawing.Point]::new(88, 8), $muted)
    } finally { $brush.Dispose() }
})
$logoFiles = @{
    'Codex / ChatGPT' = 'openai.png'
    'Claude' = 'claude-color.png'
    'Antigravity' = 'antigravity-color.png'
    'GitHub Copilot' = 'githubcopilot.png'
}
$logos = @{}
foreach ($entry in $logoFiles.GetEnumerator()) {
    $logos[$entry.Key] = [Drawing.Image]::FromFile((Join-Path "$PSScriptRoot/logos" $entry.Value))
}

function Add-WidgetLabel($Parent, [string]$Text, [int]$X, [int]$Y) {
    $label = [Windows.Forms.Label]::new()
    $label.AutoSize = $true
    $label.Text = $Text
    $label.Location = [Drawing.Point]::new($X, $Y)
    $label.UseMnemonic = $false
    $Parent.Controls.Add($label)
    return $label
}

function Show-WidgetQuota($Cards) {
    $script:visibleCards = @($Cards)
    $theme = $script:theme
    $list.SuspendLayout()
    try {
        while ($list.Controls.Count) {
            $old = $list.Controls[0]
            $list.Controls.RemoveAt(0)
            $old.Dispose()
        }
        $rowHeight = 32
        $totalRows = 0
        foreach ($provider in $Cards) { $totalRows += $provider.Windows.Count }
        $workArea = [Windows.Forms.Screen]::FromControl($form).WorkingArea
        $available = $workArea.Height - $header.Height - $footerBar.Height - 30 - ($Cards.Count * 39)
        if ($totalRows) {
            $rowHeight = [Math]::Max(26, [Math]::Min($rowHeight, [Math]::Floor($available / $totalRows)))
        }
        $nextTop = 0
        $cardWidth = $form.ClientSize.Width - 26
        foreach ($provider in $Cards) {
            $card = [QuotaCard]::new()
            $card.BackColor = $theme.Card
            $card.Location = [Drawing.Point]::new(12, $nextTop)
            $card.Size = [Drawing.Size]::new($cardWidth, (31 + $rowHeight * $provider.Windows.Count))
            $card.RoundCorners($theme.Radius)
            $hue = $theme.Accents[$provider.Name]

            $logo = [Windows.Forms.PictureBox]::new()
            $logo.Image = $logos[$provider.Name]
            $logo.BackColor = Color '#222834'
            $logo.SizeMode = 'Zoom'
            $logo.Bounds = [Drawing.Rectangle]::new(10, 7, 17, 17)
            $card.Controls.Add($logo)
            $name = Add-WidgetLabel $card $provider.Name 32 5
            $name.Font = $script:heading
            $name.ForeColor = $hue
            if ($provider.Status -ne 'Current') {
                $status = Add-WidgetLabel $card $provider.Status 0 8
                $status.ForeColor = $theme.Warning
                $status.Font = $detail
                $status.Left = $cardWidth - $status.PreferredWidth - 10
            }

            $rowTop = 26
            foreach ($window in $provider.Windows) {
                $label = Add-WidgetLabel $card $window.Label 9 $rowTop
                $percent = Add-WidgetLabel $card ('{0:0.#}% used' -f $window.Used) 0 $rowTop
                $percent.Font = $bold
                $percent.Left = $cardWidth - 124
                if ($window.Used -ge 80) { $percent.ForeColor = $theme.Warning }

                $meter = [Windows.Forms.Panel]::new()
                $meter.Bounds = [Drawing.Rectangle]::new(12, ($rowTop + 19), ($cardWidth - 140), $theme.Meter)
                $meter.Tag = @{
                    Ratio = $window.Used / 100
                    Track = $theme.Track
                    Studs = $theme.Studs
                    Highlight = $theme.Card
                    Dashed = $window.Kind -eq 'weekly'
                    Color = if ($window.Used -ge 80) { $theme.Warning } else { $hue }
                }
                $meter.Add_Paint({
                    param($sender, $eventArgs)
                    $width = $sender.ClientSize.Width
                    $height = $sender.ClientSize.Height
                    $filled = [int][Math]::Round($width * $sender.Tag.Ratio)
                    $step = if ($sender.Tag.Dashed) { 12 } else { $width }
                    $trackBrush = [Drawing.SolidBrush]::new($sender.Tag.Track)
                    $fillBrush = [Drawing.SolidBrush]::new($sender.Tag.Color)
                    try {
                        for ($x = 0; $x -lt $width; $x += $step) {
                            $segment = if ($sender.Tag.Dashed) { [Math]::Min(8, $width - $x) } else { $width }
                            $eventArgs.Graphics.FillRectangle($trackBrush, $x, 0, $segment, $height)
                            $active = [Math]::Min($segment, $filled - $x)
                            if ($active -gt 0) { $eventArgs.Graphics.FillRectangle($fillBrush, $x, 0, $active, $height) }
                            if ($sender.Tag.Studs -and $active -gt 3) {
                                $pen = [Drawing.Pen]::new($sender.Tag.Highlight)
                                try {
                                    for ($stud = $x + 3; $stud -lt ($x + $active); $stud += 8) {
                                        $eventArgs.Graphics.DrawLine($pen, $stud, 1, $stud + 1, 1)
                                    }
                                } finally { $pen.Dispose() }
                            }
                        }
                    } finally {
                        $fillBrush.Dispose()
                        $trackBrush.Dispose()
                    }
                })
                $card.Controls.Add($meter)

                $resetText = if ($window.Reset -eq 'Reset time unavailable') { 'Reset unknown' } else { $window.Reset -replace '^Resets ', '' }
                $reset = Add-WidgetLabel $card $resetText 0 ($rowTop + 16)
                $reset.Font = $detail
                $reset.Left = $cardWidth - 124
                $reset.ForeColor = $theme.Muted
                $reset.AccessibleName = $window.Reset
                # Use fixed columns and align both values to the same right edge.
                $label.AutoSize = $false
                $label.Size = [Drawing.Size]::new(($cardWidth - 137), 16)
                foreach ($line in @($percent, $reset)) {
                    $line.AutoSize = $false
                    $line.Size = [Drawing.Size]::new(114, 16)
                    $line.TextAlign = 'TopRight'
                }
                $rowTop += $rowHeight
            }
            $list.Controls.Add($card)
            $nextTop += $card.Height + 7
        }
        $form.Height = [Math]::Min($workArea.Height, $header.Height + $footerBar.Height + $nextTop + 2)
        $form.Top = [Math]::Max($workArea.Top, [Math]::Min($form.Top, $workArea.Bottom - $form.Height))
    } finally { $list.ResumeLayout() }
}

$styleMenu = [Windows.Forms.ContextMenuStrip]::new()
foreach ($name in $script:Themes.Keys) {
    $item = [Windows.Forms.ToolStripMenuItem]::new($name)
    $item.Add_Click({
        param($sender, $eventArgs)
        Set-WidgetStyle $sender.Text
        Save-WidgetPosition
    })
    $null = $styleMenu.Items.Add($item)
}
$styleButton.Add_Click({
    $styleMenu.Show($styleButton, [Drawing.Point]::new(0, $styleButton.Height))
})

function Set-WidgetStyle([string]$Name) {
    $script:styleName = $Name
    $script:theme = $script:Themes[$Name]
    $theme = $script:theme
    $form.BackColor = $theme.Paper
    $form.ForeColor = $theme.Text
    $headerRule.BackColor = $theme.Edge
    $footer.ForeColor = $theme.Muted
    $legend.Invalidate()
    foreach ($button in @($styleButton, $refresh, $pin, $close)) {
        $button.FlatAppearance.BorderColor = $theme.Track
        $button.FlatAppearance.MouseOverBackColor = $theme.Paper
        $button.BackColor = $theme.Card
        $button.ForeColor = $theme.Text
    }
    $styleButton.FlatAppearance.BorderColor = $theme.Edge
    Update-PinButton
    $tooltips.SetToolTip($styleButton, "Change style (current: $Name)")
    $styleButton.AccessibleDescription = "Current style: $Name"
    foreach ($item in $styleMenu.Items) { $item.Checked = $item.Text -eq $Name }

    $oldTitle = $script:titleTypeface
    $oldHeading = $script:heading
    $script:titleTypeface = [Drawing.Font]::new($theme.Font, 15, [Drawing.FontStyle]::Bold)
    $script:heading = [Drawing.Font]::new($theme.Font, 11, [Drawing.FontStyle]::Bold)
    $title.Font = $script:titleTypeface
    try { Show-WidgetQuota $script:visibleCards }
    finally {
        if ($oldTitle) { $oldTitle.Dispose() }
        if ($oldHeading) { $oldHeading.Dispose() }
    }
}

$script:worker = $null
$script:lastRead = $null
$poll = [Windows.Forms.Timer]::new()
$poll.Interval = 250
$refreshTimer = [Windows.Forms.Timer]::new()
$refreshTimer.Interval = 300000

function Stop-WidgetReader {
    $poll.Stop()
    if (!$script:worker) { return }
    try {
        if (!$script:worker.HasExited) {
            # Include quota-axi and agy descendants when cancelling the reader.
            $killInfo = [Diagnostics.ProcessStartInfo]::new("$env:SystemRoot/System32/taskkill.exe",
                "/PID $($script:worker.Id) /T /F")
            $killInfo.UseShellExecute = $false
            $killInfo.CreateNoWindow = $true
            $killer = [Diagnostics.Process]::Start($killInfo)
            try { $null = $killer.WaitForExit(3000) } finally { $killer.Dispose() }
            if (!$script:worker.HasExited) { $script:worker.Kill() }
        }
    } catch {
        # The reader can exit between HasExited and termination.
    } finally {
        $script:worker.Dispose()
        $script:worker = $null
    }
}

function Set-WidgetFailure {
    $footer.Text = if ($script:lastRead) {
        'Refresh failed. Showing earlier reading from ' + $script:lastRead.ToString('HH:mm')
    } else { 'Refresh failed. Check quota setup and try again.' }
    $refresh.Enabled = $true
}

function Start-WidgetRefresh {
    if ($script:worker) { return }
    $refresh.Enabled = $false
    $footer.Text = 'Refreshing usage...'
    try {
        $info = [Diagnostics.ProcessStartInfo]::new("$PSHOME/powershell.exe",
            ('-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}"' -f "$PSScriptRoot/read.ps1"))
        $info.UseShellExecute = $false
        $info.CreateNoWindow = $true
        $info.RedirectStandardOutput = $true
        $info.StandardOutputEncoding = [Text.UTF8Encoding]::new($false)
        $script:worker = [Diagnostics.Process]::Start($info)
        $script:workerOutput = $script:worker.StandardOutput.ReadToEndAsync()
        $script:workerAge = [Diagnostics.Stopwatch]::StartNew()
        $poll.Start()
    } catch {
        Stop-WidgetReader
        Set-WidgetFailure
    }
}

$poll.Add_Tick({
    try {
        if ($script:worker.HasExited -and $script:workerOutput.IsCompleted) {
            if ($script:worker.ExitCode -ne 0) { throw 'Reader failed' }
            $cards = ConvertFrom-WidgetQuotaJson $script:workerOutput.GetAwaiter().GetResult()
            Show-WidgetQuota $cards
            $script:lastRead = Get-Date
            $footer.Text = 'Last checked ' + $script:lastRead.ToString('HH:mm')
            $refresh.Enabled = $true
            Stop-WidgetReader
        } elseif ($script:workerAge.Elapsed.TotalSeconds -ge 60) { throw 'Reader timed out' }
    } catch {
        Stop-WidgetReader
        Set-WidgetFailure
    }
})
$refresh.Add_Click({ Start-WidgetRefresh })
$refreshTimer.Add_Tick({ Start-WidgetRefresh })
$form.Add_FormClosed({
    Save-WidgetPosition
    $refreshTimer.Stop()
    Stop-WidgetReader
})

try {
    $script:visibleCards = @(ConvertTo-WidgetQuota $null)
    Set-WidgetStyle $script:styleName
    if ($SmokeTest) {
        $form.Show()
        [Windows.Forms.Application]::DoEvents()
        if (!$form.IsHandleCreated -or $list.Controls.Count -ne 4) { throw 'Widget failed to open' }
        foreach ($provider in $script:visibleCards) {
            $provider.Status = 'Current'
            $provider.Windows = @(
                [pscustomobject]@{ Label = '5-hour session'; Kind = 'session'; Used = 60; Reset = 'Resets Wed 2 Dec, 03:00' }
                [pscustomobject]@{ Label = 'Weekly'; Kind = 'weekly'; Used = 82; Reset = 'Resets Fri 4 Dec, 01:00' }
            )
        }
        foreach ($option in $styleMenu.Items) {
            $option.PerformClick()
            [Windows.Forms.Application]::DoEvents()
            if (!$option.Checked -or $form.BackColor -ne $script:Themes[$option.Text].Paper -or
                $list.Controls.Count -ne 4 -or $list.Controls[3].Bottom -gt $list.ClientSize.Height -or
                ($toolbar.Left + $close.Right) -ne $list.Controls[0].Right -or
                $title.Right -ge $toolbar.Left) {
                throw "Style did not fit or apply: $($option.Text)"
            }
        }
        $form.Close()
    } else {
        $form.Add_Shown({ Start-WidgetRefresh; $refreshTimer.Start() })
        [Windows.Forms.Application]::Run($form)
    }
} finally {
    $poll.Dispose()
    $refreshTimer.Dispose()
    $form.Dispose()
    $script:heading.Dispose()
    $script:titleTypeface.Dispose()
    $styleMenu.Dispose()
    $tooltips.Dispose()
    $detail.Dispose()
    $bold.Dispose()
    foreach ($logoImage in $logos.Values) { $logoImage.Dispose() }
}
