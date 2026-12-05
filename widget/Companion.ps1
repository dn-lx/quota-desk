param([string]$PreviewDirectory, [switch]$DefineOnly)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase,System.Xaml,System.Web.Extensions,System.Windows.Forms,System.Drawing
$references = @(
    [Windows.Window].Assembly.Location
    [Windows.Media.Visual].Assembly.Location
    [Windows.DependencyObject].Assembly.Location
    [System.Xaml.XamlReader].Assembly.Location
    [Web.Script.Serialization.JavaScriptSerializer].Assembly.Location
    [Windows.Forms.Screen].Assembly.Location
    [Drawing.Icon].Assembly.Location
    'System.dll'
    'System.Core.dll'
) | Select-Object -Unique
Add-Type -Path "$PSScriptRoot/Companion.cs" -ReferencedAssemblies $references
if ($DefineOnly) { return }
if ($PreviewDirectory) {
    $output = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($PreviewDirectory)
    [QuotaDesk.Companion]::Preview($PSScriptRoot, $output)
    return
}
$mutex = [Threading.Mutex]::new($false, 'Local\QuotaDeskCompanion')
$locked = $false
try {
    try { $locked = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $locked = $true }
    if ($locked) { [QuotaDesk.Companion]::Run($PSScriptRoot) }
} finally {
    if ($locked) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
