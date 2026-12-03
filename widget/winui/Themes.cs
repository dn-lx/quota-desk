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
        new("Aurora", "Segoe UI Variable Display", "aurora", "102126", "193138", "E9FCF5", "AACCC9", "315259", "3A595F", "83EACE", "FFCC94",
            ["86F2CA", "FFB69F", "A5D1FF", "D7BCFF"], 12)
    ];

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
