param([int]$WidgetProcessId, [ValidateSet('tauri','winui','wpf')][string]$Interface = 'tauri')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
$path = Join-Path $env:LOCALAPPDATA 'OrchestraWidget/position.json'
$state = if (Test-Path $path) { Get-Content $path -Raw | ConvertFrom-Json } else { [pscustomobject]@{} }
$form = [Windows.Forms.Form]::new()
$form.Text = 'Quota widget settings'
$form.ClientSize = [Drawing.Size]::new(470,480)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.Font = [Drawing.Font]::new('Segoe UI',10)
$form.BackColor = [Drawing.ColorTranslator]::FromHtml('#142131')
$form.ForeColor = [Drawing.Color]::White
function Label($text,$y) {
  $label = [Windows.Forms.Label]::new()
  $label.Text = $text; $label.AutoSize = $true; $label.Location = [Drawing.Point]::new(22,$y)
  $form.Controls.Add($label)
}
Label 'Appearance and interface' 22
$selector = [Windows.Forms.ComboBox]::new()
$selector.DropDownStyle = 'DropDownList'
$selector.Bounds = [Drawing.Rectangle]::new(22,52,426,32)
$null = $selector.Items.AddRange(@('Tauri / TypeScript + CSS','WinUI 3 / C#','WPF / C#'))
$ids = @('tauri','winui','wpf')
$selector.SelectedIndex = [array]::IndexOf($ids,$Interface)
$form.Controls.Add($selector)
Label 'Subscriptions on this widget' 105
$names = @('Codex / ChatGPT','Claude','Antigravity','GitHub Copilot')
$checks = @()
for ($i=0; $i -lt $names.Count; $i++) {
  $box = [Windows.Forms.CheckBox]::new()
  $box.Text = $names[$i]; $box.AutoSize = $true
  $box.Location = [Drawing.Point]::new(24,(140+$i*32))
  $box.Checked = $null -eq $state.providers -or $state.providers -contains $names[$i]
  $form.Controls.Add($box); $checks += $box
}
Label 'Add a provider' 284
$catalog = Get-Content "$PSScriptRoot/providers.json" -Raw | ConvertFrom-Json
$more = [Windows.Forms.CheckedListBox]::new()
$more.Bounds = [Drawing.Rectangle]::new(22,310,426,82)
$more.CheckOnClick = $true
foreach ($property in $catalog.PSObject.Properties) {
    if ($names -notcontains $property.Name) {
        $null = $more.Items.Add($property.Name, ($state.providers -contains $property.Name))
    }
}
$form.Controls.Add($more)
$status = [Windows.Forms.Label]::new()
$status.Bounds = [Drawing.Rectangle]::new(22,398,426,30)
$status.ForeColor = [Drawing.Color]::LightSalmon
$form.Controls.Add($status)
$apply = [Windows.Forms.Button]::new()
$apply.Text = 'Apply and reopen'
$apply.Bounds = [Drawing.Rectangle]::new(258,434,190,32)
$apply.BackColor = [Drawing.Color]::FromArgb(45,76,106)
$apply.FlatStyle = 'Flat'
$form.Controls.Add($apply)
$apply.Add_Click({
  try {
    $selected = $ids[$selector.SelectedIndex]
    $exe = switch ($selected) {
      tauri { Join-Path $PSScriptRoot '../.orchestra/widget-tauri/orchestra-quota.exe' }
      winui { Join-Path $PSScriptRoot '../.orchestra/widget-winui/QuotaNote.exe' }
      wpf { Join-Path $PSScriptRoot 'Start-Wpf.ps1' }
    }
    if (!(Test-Path $exe)) { throw "Build the selected interface first using Publish-$selected.ps1." }
    $process = if ($WidgetProcessId -gt 0) { Get-Process -Id $WidgetProcessId -ErrorAction SilentlyContinue } else { $null }
    if ($process) {
      Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class SettingsClose { [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hwnd,int msg,IntPtr wp,IntPtr lp); }'
      Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes
      $root = [Windows.Automation.AutomationElement]::RootElement
      $pidMatch = [Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::ProcessIdProperty,$WidgetProcessId)
      $title = [Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::NameProperty,'Subscription usage')
      $win = $root.FindFirst([Windows.Automation.TreeScope]::Children,[Windows.Automation.AndCondition]::new($pidMatch,$title))
      if (!$win) { throw 'Could not locate the widget. Reopen settings from its gear button.' }
      $null = [SettingsClose]::PostMessage([IntPtr]$win.Current.NativeWindowHandle,0x10,[IntPtr]::Zero,[IntPtr]::Zero)
      if (!$process.WaitForExit(10000)) { throw 'The widget is still closing. Please try again.' }
    }
    # Reload after close, since each interface saves its final position on exit.
    if (Test-Path $path) { $state = Get-Content $path -Raw | ConvertFrom-Json }
    $state | Add-Member -NotePropertyName interface -NotePropertyValue $selected -Force
    $enabled = @($checks | Where-Object Checked | ForEach-Object Text) + @($more.CheckedItems | ForEach-Object { [string]$_ })
    $state | Add-Member -NotePropertyName providers -NotePropertyValue $enabled -Force
    $null = New-Item -ItemType Directory -Force (Split-Path $path)
    $state | ConvertTo-Json -Depth 5 | Set-Content $path -Encoding ascii
    & "$PSScriptRoot/Launch.ps1"
    $form.Close()
  } catch { $status.Text = $_.Exception.Message }
})
$null = $form.ShowDialog()
$form.Dispose()
