using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("Quota Desk")]
[assembly: AssemblyProduct("Quota Desk")]
[assembly: AssemblyDescription("Opens the Quota Desk desktop widget")]

internal static class ShortcutLauncher
{
    [DllImport("kernel32.dll")]
    private static extern bool QueryInformationJobObject(IntPtr job, int kind, IntPtr result, int length, IntPtr returned);

    // Whether this program's group still holds a program other than a launcher.
    private static bool HasCompany(string launcher)
    {
        const int length = 8 + 256 * 8;
        IntPtr list = Marshal.AllocHGlobal(length);
        try
        {
            if (!QueryInformationJobObject(IntPtr.Zero, 3, list, length, IntPtr.Zero)) return false; // JobObjectBasicProcessIdList
            for (int index = 0; index < Marshal.ReadInt32(list, 4); index++)
            {
                try
                {
                    using (var process = Process.GetProcessById((int)Marshal.ReadInt64(list, 8 + index * 8)))
                        if (process.ProcessName != launcher) return true;
                }
                catch (ArgumentException) { } // It just ended.
                catch (InvalidOperationException) { }
            }
            return false;
        }
        finally { Marshal.FreeHGlobal(list); }
    }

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
            // Windows closes everything a Store app started once its first program ends, so this one stays.
            if (File.Exists(Path.Combine(Path.GetDirectoryName(script), "store.marker")))
            {
                string launcher;
                using (var self = Process.GetCurrentProcess()) launcher = self.ProcessName;
                do Thread.Sleep(5000); while (HasCompany(launcher));
            }
        }
        catch (Exception error)
        {
            MessageBox.Show(error.Message, "Quota Desk", MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
    }
}
