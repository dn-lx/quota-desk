using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Windows.Forms;

[assembly: AssemblyTitle("Quota Desk")]
[assembly: AssemblyProduct("Quota Desk")]
[assembly: AssemblyDescription("Opens the Quota Desk desktop widget")]

internal static class ShortcutLauncher
{
    [STAThread]
    private static void Main()
    {
        try
        {
            string locationFile = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "widget-path.txt");
            string script = File.Exists(locationFile)
                ? File.ReadAllText(locationFile).TrimEnd('\r', '\n')
                : Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "widget", "Launch.ps1");
            if (!File.Exists(script))
                throw new FileNotFoundException("Quota Desk moved. Run Install-Shortcuts.ps1 from its new folder.");

            var start = new ProcessStartInfo
            {
                FileName = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe"),
                Arguments = "-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File \"" + script + "\"",
                WorkingDirectory = Path.GetDirectoryName(script),
                UseShellExecute = false,
                CreateNoWindow = true
            };
            Process.Start(start);
        }
        catch (Exception error)
        {
            MessageBox.Show(error.Message, "Quota Desk", MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
    }
}
