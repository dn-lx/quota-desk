using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("Quota Desk")]
[assembly: AssemblyProduct("Quota Desk")]
[assembly: AssemblyDescription("Opens the Quota Desk desktop widget")]

internal static class ShortcutLauncher
{
    [DllImport("kernel32.dll")]
    private static extern IntPtr OpenProcess(uint access, bool inherit, int id);
    [DllImport("kernel32.dll")]
    private static extern bool CloseHandle(IntPtr handle);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetPackageFamilyName(IntPtr process, ref uint length, StringBuilder name);

    private static string PackageOf(int id)
    {
        IntPtr process = OpenProcess(0x1000, false, id); // PROCESS_QUERY_LIMITED_INFORMATION
        if (process == IntPtr.Zero) return null;
        try
        {
            uint length = 256;
            var name = new StringBuilder(256);
            return GetPackageFamilyName(process, ref length, name) == 0 ? name.ToString() : null;
        }
        finally { CloseHandle(process); }
    }

    private static void WaitForPackage()
    {
        string own;
        string package;
        using (var self = Process.GetCurrentProcess())
        {
            own = self.ProcessName;
            package = PackageOf(self.Id);
        }
        if (package == null) return;
        bool running = true;
        while (running)
        {
            Thread.Sleep(5000);
            running = false;
            foreach (var process in Process.GetProcesses())
                using (process)
                    running = running || (process.ProcessName != own && PackageOf(process.Id) == package);
        }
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
            if (File.Exists(Path.Combine(Path.GetDirectoryName(script), "store.marker"))) WaitForPackage();
        }
        catch (Exception error)
        {
            MessageBox.Show(error.Message, "Quota Desk", MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
    }
}
