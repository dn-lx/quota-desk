# Whether Windows starts Quota Desk at sign-in. Task Manager can veto the entry, so both keys count.
param([string]$Key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion', [string]$Name = 'Quota Desk')
$script:startupKey = $Key
$script:startupName = $Name

function Get-Startup {
    $run = Get-ItemProperty -Path "$startupKey\Run" -Name $startupName -ErrorAction SilentlyContinue
    if (!$run) { return $false }
    $approved = Get-ItemProperty -Path "$startupKey\Explorer\StartupApproved\Run" -Name $startupName -ErrorAction SilentlyContinue
    # An odd first byte means it was turned off in Task Manager.
    !$approved -or !($approved.$startupName[0] -band 1)
}

function Set-Startup([bool]$Enabled, [string]$App) {
    if ($Enabled) {
        if (!(Test-Path -Path "$startupKey\Run")) { $null = New-Item -Path "$startupKey\Run" -Force }
        $null = New-ItemProperty -Path "$startupKey\Run" -Name $startupName -Value ('"{0}"' -f $App) -PropertyType String -Force
        Remove-ItemProperty -Path "$startupKey\Explorer\StartupApproved\Run" -Name $startupName -ErrorAction SilentlyContinue
    } else {
        Remove-ItemProperty -Path "$startupKey\Run" -Name $startupName -ErrorAction SilentlyContinue
    }
}
