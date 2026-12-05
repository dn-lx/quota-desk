$ErrorActionPreference = 'Stop'
$directory = $env:QUOTA_DESK_DIR
if ([string]::IsNullOrWhiteSpace($directory) -or $directory -notmatch '^(?:[A-Za-z]:[\\/]|[\\/]{2})') {
    exit 1
}

$directory = [IO.Path]::GetFullPath($directory)
$root = [IO.Path]::GetPathRoot($directory)
$directory = $directory.TrimEnd('\')
if ($directory -eq $root.TrimEnd('\')) {
    exit 1
}

$prefix = $directory + '\'
$widget = $prefix + 'widget'
$uninstaller = $prefix + 'Uninstall.exe'
$comparison = [StringComparison]::OrdinalIgnoreCase
$self = Get-CimInstance -ClassName Win32_Process -Filter "ProcessId = $PID"
$parentProcessId = $self.ParentProcessId
if (-not $parentProcessId) { exit 1 }
$timeout = [Diagnostics.Stopwatch]::StartNew()

while ($true) {
    $running = @(Get-CimInstance -ClassName Win32_Process | Where-Object {
        $_.ProcessId -ne $PID -and $_.ProcessId -ne $parentProcessId -and
        -not [string]::Equals($_.ExecutablePath, $uninstaller, $comparison) -and (
            ($_.ExecutablePath -and $_.ExecutablePath.StartsWith($prefix, $comparison)) -or
            ($_.Name -ieq 'powershell.exe' -and $_.CommandLine -and (
                $_.CommandLine.IndexOf($widget + '\', $comparison) -ge 0 -or
                $_.CommandLine.IndexOf($widget + '/', $comparison) -ge 0
            ))
        )
    })
    if ($running.Count -eq 0) { exit 0 }
    if ($timeout.ElapsedMilliseconds -ge 10000) { exit 1 }

    Stop-Process -Id $running.ProcessId -Force -ErrorAction SilentlyContinue
    $remaining = 10000 - $timeout.ElapsedMilliseconds
    if ($remaining -gt 0) {
        Start-Sleep -Milliseconds ([Math]::Min(200, $remaining))
    }
}
