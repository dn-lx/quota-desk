using Microsoft.UI.Xaml.Media;
using Windows.UI;

namespace OrchestraQuota;

internal sealed record Theme(string Name, string Face, string Artwork, string Canvas, string Card, string Ink,
    string Muted, string Border, string Track, string Accent, string Warning, string[] Providers, int Radius = 10,
    bool Light = false)
{
    internal static readonly Theme[] All =
    [
        new("Modern", "Segoe UI Variable Display", "modern", "101722", "1A2635", "F1F6FC", "A8BBD0", "304257", "3A4C60", "83D4F5", "FFD187",
            ["77DEC4", "FFA981", "A8BEFF", "D6ADF7"]),
        new("Neon Noir", "Bahnschrift", "neon", "110E19", "241A2B", "FFF1E2", "D1B7CB", "4B324D", "64435F", "FF9A63", "FFC472",
            ["FFD166", "FF9CA8", "81E1EF", "F3A3EF"], 5),
        new("Brick", "Segoe UI Black", "brick", "16417B", "FFF1C7", "24262E", "514B53", "D2B879", "D2BC85", "FFE263", "9C2D20",
            ["15583B", "9A2D20", "2C4896", "6D387F"], 6),
        new("Cartoon", "Comic Sans MS", "cartoon", "D9EBFF", "FFF8E9", "2B2146", "574568", "C4AEDC", "DECCE8", "69459F", "A42F4A",
            ["17665B", "984632", "3B529C", "763F92"], 14, true),
        new("Terminal", "Consolas", "terminal", "09150F", "14251D", "E0FBE4", "A8C9B2", "284B39", "365543", "9DECB6", "FFDA7C",
            ["9EFFB7", "DEEBA1", "8BE4DD", "CBEAB1"], 3),
        new("Paper", "Georgia", "paper", "EEE6D4", "FFFDF3", "2F271D", "655745", "D7C8AB", "DCCEB7", "755730", "913A24",
            ["275E4C", "93422F", "3B5481", "744665"], 5, true),
        new("High Contrast", "Segoe UI", "contrast", "000000", "161616", "FFFFFF", "EAEAEA", "A2A2A2", "777777", "FFFFFF", "FFE368",
            ["FFFFFF", "FFFFFF", "FFFFFF", "FFFFFF"], 3),
        new("Starship", "Bahnschrift", "starship", "090F1B", "172437", "F8F5E9", "BACDDE", "344C66", "405774", "F7CC60", "FFAD82",
            ["F7CC60", "FF9A89", "9BDEFF", "A7E6C0"], 6),
        new("Old Age", "Georgia", "antique", "E4D1A8", "FAEDD1", "372719", "624D37", "BCA074", "D2B785", "754E2B", "852F27",
            ["315F52", "873B2D", "415878", "69425E"], 6, true),
        new("Aurora", "Segoe UI Variable Display", "aurora", "0C1C22", "142B31", "EAFCF6", "ADCFCB", "2F565D", "35575C", "86F2CA", "FFCC94",
            ["86F2CA", "FFB69F", "A5D1FF", "D7BCFF"], 12),
        new("Cyberpunk", "Bahnschrift", "cyberpunk", "160D21", "251633", "F8EEFF", "DBC1E7", "774268", "624061", "FF86DD", "FFD36E",
            ["FF95E2", "91EDFF", "FFE278", "C2A9FF"], 3),
        new("Liquid Glass", "Segoe UI Variable Display", "glass", "12182F", "242B47", "F5F5FF", "C4CEE8", "546392", "525F85", "9BDFF6", "FFCEA6",
            ["B3ECFF", "FFC1AE", "C6BDFF", "B0F1DD"], 14),
        new("Holographic", "Consolas", "hologram", "170F0D", "211612", "FFEBD1", "DFC2A8", "74513E", "5B3D2B", "FFBC8A", "FFCE66",
            ["FFC08C", "FFA28F", "EBD6A4", "FFBD6C"], 2),
        new("Black & Gold", "Georgia", "gilt", "14120D", "201D15", "F6EDDA", "CFC0A3", "655133", "55462D", "EAC67F", "FFD99C",
            ["F6D28C", "EBB59F", "DBCB9D", "EBD7A8"], 5),
        new("Minimal", "Segoe UI Variable Display", "minimal", "EFF2F6", "FFFFFF", "242931", "475569", "B4C0CC", "D6DFE8", "245E91", "983319",
            ["165E5E", "8F3F25", "354B91", "704482"], 8, true),
        new("Futuristic HUD", "Bahnschrift", "hud", "081519", "10232B", "E7F9F9", "A8C9CD", "31626C", "305661", "7CE8ED", "FFCD8C",
            ["7CE8ED", "FFB197", "B1CDFF", "8EF2B8"], 2),
        new("Windows", "Segoe UI Variable Display", "windows", "202020", "2B2B2B", "F5F5F5", "C2C2C2", "424242", "484848", "60CDFF", "FCE100",
            ["60CDFF", "F99B7D", "B4A0FF", "6CCB5F"], 10)
    ];

    internal static readonly Theme WindowsLight = new("Windows", "Segoe UI Variable Display", "windows",
        "F3F3F3", "FFFFFF", "1A1A1A", "5C5C5C", "D1D1D1", "E2E2E2", "005FB8", "9D5D00",
        ["005FB8", "B33A14", "5C2D91", "107C10"], 10, true);

    internal static bool SystemPrefersLight()
    {
        try
        {
            using var key = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize");
            return key?.GetValue("AppsUseLightTheme") is int value && value == 1;
        }
        catch { return false; }
    }

    internal Theme Resolve() => Artwork == "windows" && SystemPrefersLight() ? WindowsLight : this;

    internal static Color Color(string hex) => Windows.UI.Color.FromArgb(255,
        Convert.ToByte(hex[..2], 16), Convert.ToByte(hex[2..4], 16), Convert.ToByte(hex[4..], 16));

    internal static SolidColorBrush Brush(string hex) => new(Color(hex));
    internal void VerifyContrast()
    {
        foreach (var color in Providers.Append(Ink).Append(Muted).Append(Warning)) Check(color, Card);
        foreach (var color in new[] { HeaderInk, HeaderMuted, Accent }) Check(color, Canvas);
    }

    private void Check(string foreground, string background)
    {
        static double Luminance(Color color)
        {
            static double Linear(byte value)
            {
                double s = value / 255.0;
                return s <= 0.04045 ? s / 12.92 : Math.Pow((s + 0.055) / 1.055, 2.4);
            }
            return 0.2126 * Linear(color.R) + 0.7152 * Linear(color.G) + 0.0722 * Linear(color.B);
        }
        double a = Luminance(Color(foreground)), b = Luminance(Color(background));
        if ((Math.Max(a, b) + 0.05) / (Math.Min(a, b) + 0.05) < 4.5)
            throw new InvalidOperationException($"Insufficient text contrast in {Name}: {foreground} on {background}");
    }
    internal string HeaderInk => Artwork == "brick" ? "FFF6D6" : Ink;
    internal string HeaderMuted => Artwork == "brick" ? "DEEBFF" : Muted;
}
