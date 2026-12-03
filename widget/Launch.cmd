@echo off
setlocal
set "WIDGET_TAURI=%~dp0..\.orchestra\widget-tauri\orchestra-quota.exe"
if exist "%WIDGET_TAURI%" (
    start "" "%WIDGET_TAURI%" "%~dp0."
    exit /b
)
set "WIDGET_WINUI=%~dp0..\.orchestra\widget-winui\QuotaNote.exe"
if exist "%WIDGET_WINUI%" (
    start "" "%WIDGET_WINUI%" "%~dp0."
) else (
    start "" "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "%~dp0Start-Wpf.ps1"
)
