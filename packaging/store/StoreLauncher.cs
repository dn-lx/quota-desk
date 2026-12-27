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

// The Quota Desk.exe of the Microsoft Store package. Without arguments it opens the widget.
// With --run-hidden or --run-window it starts the command that follows outside the package and returns its exit code.
internal static class StoreLauncher
{
    private const int StayInside = 2; // PROCESS_CREATION_DESKTOP_APP_BREAKAWAY_DISABLE_PROCESS_TREE
    private const int GoOutside = 4;  // PROCESS_CREATION_DESKTOP_APP_BREAKAWAY_OVERRIDE
    private const int NewConsole = 0x10, NoWindow = 0x8000000, ExtendedStartup = 0x80000, UseHandles = 0x100;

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
    private static extern bool UpdateProcThreadAttribute(IntPtr list, int flags, IntPtr attribute, IntPtr value, IntPtr size, IntPtr previous, IntPtr returned);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool CreateProcess(string file, StringBuilder command, IntPtr processSecurity, IntPtr threadSecurity, bool inherit,
        int flags, IntPtr environment, string folder, ref StartupInfo startup, out ProcessInfo created);
    [DllImport("kernel32.dll")]
    private static extern IntPtr GetStdHandle(int kind);
    [DllImport("kernel32.dll")]
    private static extern uint WaitForSingleObject(IntPtr handle, uint milliseconds);
    [DllImport("kernel32.dll")]
    private static extern bool GetExitCodeProcess(IntPtr process, out int code);
    [DllImport("kernel32.dll")]
    private static extern IntPtr OpenProcess(uint access, bool inherit, int id);
    [DllImport("kernel32.dll")]
    private static extern bool CloseHandle(IntPtr handle);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetPackageFamilyName(IntPtr process, ref uint length, StringBuilder name);

    // Returns the handle of the new process.
    private static IntPtr Start(string command, int policy, int flags, bool passHandles)
    {
        IntPtr size = IntPtr.Zero;
        InitializeProcThreadAttributeList(IntPtr.Zero, 1, 0, ref size);
        IntPtr list = Marshal.AllocHGlobal(size);
        IntPtr value = Marshal.AllocHGlobal(4);
        Marshal.WriteInt32(value, policy);
        if (!InitializeProcThreadAttributeList(list, 1, 0, ref size) ||
            !UpdateProcThreadAttribute(list, 0, (IntPtr)0x20012, value, (IntPtr)4, IntPtr.Zero, IntPtr.Zero)) // PROC_THREAD_ATTRIBUTE_DESKTOP_APP_POLICY
            throw new Win32Exception();
        var startup = new StartupInfo { Size = Marshal.SizeOf(typeof(StartupInfo)), Attributes = list };
        if (passHandles)
        {
            startup.Flags = UseHandles;
            startup.Input = GetStdHandle(-10);
            startup.Output = GetStdHandle(-11);
            startup.Error = GetStdHandle(-12);
        }
        ProcessInfo created;
        if (!CreateProcess(null, new StringBuilder(command), IntPtr.Zero, IntPtr.Zero, passHandles, ExtendedStartup | flags,
            IntPtr.Zero, null, ref startup, out created)) throw new Win32Exception();
        CloseHandle(created.Thread);
        return created.Process;
    }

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
        bool running = package != null;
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
    private static int Main()
    {
        // The rest of the line is passed on untouched, with the quotes it has.
        foreach (string mode in new[] { " --run-hidden ", " --run-window " })
        {
            int at = Environment.CommandLine.IndexOf(mode, StringComparison.Ordinal);
            if (at < 0) continue;
            bool hidden = mode == " --run-hidden ";
            try
            {
                IntPtr process = Start(Environment.CommandLine.Substring(at + mode.Length), GoOutside, hidden ? NoWindow : NewConsole, hidden);
                WaitForSingleObject(process, 0xFFFFFFFF);
                int code;
                return GetExitCodeProcess(process, out code) ? code : 1;
            }
            catch (Win32Exception) { return 1; }
        }
        try
        {
            string script = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "widget", "Launch.ps1");
            string shell = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
            // Windows lets only programs inside the package run its other programs. By default the ones that
            // PowerShell starts would be outside.
            CloseHandle(Start("\"" + shell + "\" -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File \"" + script + "\"", StayInside, NoWindow, false));
            WaitForPackage();
            return 0;
        }
        catch (Exception error)
        {
            MessageBox.Show(error.Message, "Quota Desk", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }
}
