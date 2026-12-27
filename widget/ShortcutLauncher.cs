using System;
using System.ComponentModel;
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

    [StructLayout(LayoutKind.Sequential)]
    private struct StartupInfo
    {
        public int Size;
        public IntPtr Reserved, Desktop, Title;
        public int X, Y, Width, Height, Columns, Rows, Fill, Flags;
        public short Show, ReservedSize;
        public IntPtr ReservedData, Input, Output, Error, Attributes;
    }
    [StructLayout(LayoutKind.Sequential)]
    private struct ProcessInfo { public IntPtr Process, Thread; public int ProcessId, ThreadId; }

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool InitializeProcThreadAttributeList(IntPtr list, int count, int flags, ref IntPtr size);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool UpdateProcThreadAttribute(IntPtr list, int flags, IntPtr attribute, ref int value, IntPtr size, IntPtr previous, IntPtr returned);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool CreateProcess(string file, StringBuilder command, IntPtr processSecurity, IntPtr threadSecurity, bool inherit,
        int flags, IntPtr environment, string folder, ref StartupInfo startup, out ProcessInfo created);

    // Windows lets only programs inside a Store package run the package's other programs. By default the ones that
    // PowerShell starts would be outside it.
    private static void RunInPackage(ProcessStartInfo start)
    {
        IntPtr size = IntPtr.Zero;
        InitializeProcThreadAttributeList(IntPtr.Zero, 1, 0, ref size);
        IntPtr list = Marshal.AllocHGlobal(size);
        int stayInside = 2; // PROCESS_CREATION_DESKTOP_APP_BREAKAWAY_DISABLE_PROCESS_TREE
        var created = new ProcessInfo();
        if (!InitializeProcThreadAttributeList(list, 1, 0, ref size) ||
            !UpdateProcThreadAttribute(list, 0, (IntPtr)0x20012, ref stayInside, (IntPtr)4, IntPtr.Zero, IntPtr.Zero)) // PROC_THREAD_ATTRIBUTE_DESKTOP_APP_POLICY
            throw new Win32Exception();
        var startup = new StartupInfo { Size = Marshal.SizeOf(typeof(StartupInfo)), Attributes = list };
        var command = new StringBuilder("\"" + start.FileName + "\" " + start.Arguments);
        const int flags = 0x80000 | 0x8000000; // EXTENDED_STARTUPINFO_PRESENT, CREATE_NO_WINDOW
        if (!CreateProcess(start.FileName, command, IntPtr.Zero, IntPtr.Zero, false, flags, IntPtr.Zero, start.WorkingDirectory, ref startup, out created))
            throw new Win32Exception();
        CloseHandle(created.Thread);
        CloseHandle(created.Process);
        Marshal.FreeHGlobal(list);
        WaitForPackage();
    }

    // Windows closes everything a Store app started once its first program ends, so this one stays.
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
            if (File.Exists(Path.Combine(Path.GetDirectoryName(script), "store.marker"))) RunInPackage(start);
            else Process.Start(start);
        }
        catch (Exception error)
        {
            MessageBox.Show(error.Message, "Quota Desk", MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
    }
}
