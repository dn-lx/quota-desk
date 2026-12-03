using System.Diagnostics;
using System.Text;
using System.Text.Json;

namespace OrchestraQuota;

internal sealed record Quota(string Label, string Kind, double Used, string Reset);
internal sealed record Provider(string Name, string Status, Quota[] Windows);
internal sealed record Position(double? x, double? y, bool topmost, string? style, string? @interface = null, string[]? providers = null);

internal static class QuotaData
{
    internal static readonly string[] Names = ["Codex / ChatGPT", "Claude", "Antigravity", "GitHub Copilot"];
    internal static readonly string[] Logos = ["openai.png", "claude-color.png", "antigravity-color.png", "githubcopilot.png"];
    internal static Provider[] Empty() => Names.Select(name => new Provider(name, "Waiting for reading", [])).ToArray();

    internal static Provider[] Fixture() => Names.Select((name, i) => new Provider(name, "Current",
        Enumerable.Range(0, new[] {2, 2, 4, 3}[i]).Select(n =>
            new Quota(i == 2 ? (n < 2 ? "Gemini" : "Claude and GPT") + (n % 2 == 0 ? " / 5-hour" : " / weekly") :
                      i == 3 ? new[] { "Chat", "Completions", "Premium requests" }[n] : n == 0 ? "5-hour session" : "Weekly",
                      i == 3 ? "monthly" : n % 2 == 0 ? "session" : "weekly",
                      Math.Min(98, 11 * i + 13 * n + 21), "Resets Wed 2 Dec, 04:16")).ToArray())).ToArray();

    internal static async Task<Provider[]> ReadAsync(string root, CancellationToken stop)
    {
        if (!File.Exists(Path.Combine(root, "read.ps1"))) throw new FileNotFoundException("Quota reader missing");
        var windows = Environment.GetFolderPath(Environment.SpecialFolder.Windows);
        var shell = Path.Combine(windows, "System32", "WindowsPowerShell", "v1.0", "powershell.exe");
        var info = new ProcessStartInfo(shell)
        {
            UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true,
            StandardOutputEncoding = Encoding.UTF8, WorkingDirectory = root
        };
        foreach (var arg in new[] {"-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", Path.Combine(root, "read.ps1")})
            info.ArgumentList.Add(arg);
        using var child = Process.Start(info) ?? throw new InvalidOperationException("Could not start quota reader");
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(stop);
        timeout.CancelAfter(TimeSpan.FromMinutes(1));
        try
        {
            var output = child.StandardOutput.ReadToEndAsync(timeout.Token);
            await child.WaitForExitAsync(timeout.Token).ConfigureAwait(false);
            var text = await output.ConfigureAwait(false);
            if (child.ExitCode != 0) throw new InvalidDataException("Quota reader failed");
            var providers = JsonSerializer.Deserialize<Provider[]>(text);
            if (providers == null || providers.Length > 15 ||
                providers.Where((provider, i) => provider == null || string.IsNullOrWhiteSpace(provider.Name) || provider.Windows == null ||
                    provider.Windows.Any(q => q == null || !double.IsFinite(q.Used) || q.Used < 0 || q.Used > 100)).Any())
                throw new InvalidDataException("Invalid quota reading");
            return providers;
        }
        catch (OperationCanceledException)
        {
            try { if (!child.HasExited) child.Kill(entireProcessTree: true); }
            catch (InvalidOperationException) { }
            catch (System.ComponentModel.Win32Exception) { }
            throw;
        }
    }

    private static string StatePath => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
        "OrchestraWidget", "position.json");

    internal static Position Load()
    {
        try { return JsonSerializer.Deserialize<Position>(File.ReadAllText(StatePath)) ?? new(null, null, false, null); }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
        catch (JsonException) { }
        return new(null, null, false, null);
    }

    internal static void Save(Position state)
    {
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(StatePath)!);
            var temp = StatePath + ".tmp";
            File.WriteAllText(temp, JsonSerializer.Serialize(state));
            File.Move(temp, StatePath, overwrite: true);
        }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
    }
}
