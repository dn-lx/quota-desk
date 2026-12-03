param([switch]$SmokeTest, [string]$PreviewDirectory)
$ErrorActionPreference = 'Stop'
try {
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Web.Extensions, System.Windows.Forms
    $refs = @(
        [Windows.Window].Assembly.Location
        [Windows.Media.Visual].Assembly.Location
        [Windows.DependencyObject].Assembly.Location
        [System.Xaml.XamlReader].Assembly.Location
        [Web.Script.Serialization.JavaScriptSerializer].Assembly.Location
        [Windows.Forms.Screen].Assembly.Location
        'System.dll'
        'System.Core.dll'
        'System.Xml.dll'
        'System.Drawing.dll'
    ) | Select-Object -Unique
    Add-Type -Path "$PSScriptRoot/wpf/QuotaNote.cs", "$PSScriptRoot/wpf/Palette.cs" -ReferencedAssemblies $refs
    if ($SmokeTest) {
        [QuotaWidget.Note]::Smoke($PSScriptRoot, $PreviewDirectory)
    } else {
        $mutex = [Threading.Mutex]::new($false, 'Local\OrchestraQuotaNote')
        try {
            try { $locked = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $locked = $true }
            if ($locked) {
                try { [QuotaWidget.Note]::Run($PSScriptRoot) } finally { $mutex.ReleaseMutex() }
            }
        } finally { $mutex.Dispose() }
    }
} catch {
    if (!$SmokeTest) {
        $null = [Windows.MessageBox]::Show("The quota widget could not start: " + $_.Exception.Message, 'Subscription usage')
    }
    throw
}
