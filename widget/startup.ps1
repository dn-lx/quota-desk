# Whether Windows starts Quota Desk at sign-in. Task Manager can veto the entry, so both keys count.
param([string]$Key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion', [string]$Name = 'Quota Desk')
$script:startupKey = $Key
$script:startupName = $Name
# A Microsoft Store copy has no fixed program path, so Windows starts it through the task in its package.
$script:storeCopy = Test-Path -LiteralPath "$PSScriptRoot/store.marker"

function Wait-StartupTask($Operation, [type]$Result) {
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $convert = [WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
        $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
    } | Select-Object -First 1
    $convert.MakeGenericMethod($Result).Invoke($null, @($Operation)).GetAwaiter().GetResult()
}

function Get-StoreStartupTask {
    $type = [Windows.ApplicationModel.StartupTask, Windows.ApplicationModel, ContentType = WindowsRuntime]
    Wait-StartupTask ($type::GetAsync('QuotaDesk')) $type
}

function Get-Startup {
    if ($storeCopy) { return [string](Get-StoreStartupTask).State -like 'Enabled*' }
    $run = Get-ItemProperty -Path "$startupKey\Run" -Name $startupName -ErrorAction SilentlyContinue
    if (!$run) { return $false }
    $approved = Get-ItemProperty -Path "$startupKey\Explorer\StartupApproved\Run" -Name $startupName -ErrorAction SilentlyContinue
    # An odd first byte means it was turned off in Task Manager.
    !$approved -or !($approved.$startupName[0] -band 1)
}

function Set-Startup([bool]$Enabled, [string]$App) {
    if ($storeCopy) {
        $task = Get-StoreStartupTask
        if (!$Enabled) { $task.Disable(); return }
        $null = [Windows.ApplicationModel.StartupTaskState, Windows.ApplicationModel, ContentType = WindowsRuntime]
        $state = Wait-StartupTask ($task.RequestEnableAsync()) ([Windows.ApplicationModel.StartupTaskState])
        if ([string]$state -notlike 'Enabled*') { throw 'Windows keeps this off. Turn on Quota Desk in Windows Settings, under Apps, Startup.' }
        return
    }
    if ($Enabled) {
        if (!(Test-Path -Path "$startupKey\Run")) { $null = New-Item -Path "$startupKey\Run" -Force }
        $null = New-ItemProperty -Path "$startupKey\Run" -Name $startupName -Value ('"{0}"' -f $App) -PropertyType String -Force
        Remove-ItemProperty -Path "$startupKey\Explorer\StartupApproved\Run" -Name $startupName -ErrorAction SilentlyContinue
    } else {
        Remove-ItemProperty -Path "$startupKey\Run" -Name $startupName -ErrorAction SilentlyContinue
    }
}
