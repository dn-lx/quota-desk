using System;
using System.Collections.Generic;
using System.Windows.Media;

namespace QuotaWidget
{
    internal sealed class Palette
    {
        public readonly string Name, Font;
        public readonly Brush Paper, Card, Ink, Muted, Track, Warning, Accent;
        public readonly Brush[] Providers;
        public readonly double Radius;
        public readonly string Ornament;

        private static Brush Color(string html)
        {
            var brush = new SolidColorBrush((Color)ColorConverter.ConvertFromString("#" + html));
            brush.Freeze();
            return brush;
        }

        private Palette(string name, string font, double radius, string ornament, string colors, string providers)
        {
            Name = name;
            Font = font;
            Radius = radius;
            Ornament = ornament;
            string[] c = colors.Split(' ');
            Paper = Color(c[0]); Card = Color(c[1]); Ink = Color(c[2]); Muted = Color(c[3]);
            Track = Color(c[4]); Warning = Color(c[5]); Accent = Color(c[6]);
            Providers = Array.ConvertAll(providers.Split(' '), Color);
        }

        public static readonly Palette[] All = {
            new Palette("Modern", "Segoe UI", 9, "plain", "111820 1D2935 F3F6FB B4C0CE 415164 FFD18D 8AC6E4", "78D9BC FFB48C AFC2FF DBB8F4"),
            new Palette("Neon Noir", "Consolas", 2, "neon", "110D17 231827 FFF0D7 DEBECF 694156 FFB54A FF9B63", "FFD166 FF9CA8 79DBE3 F5A9F2"),
            new Palette("Brick", "Segoe UI Black", 5, "studs", "163876 FFECB1 27292F 4E4652 B9A87C 9E2818 FFCB22", "116534 AD281E 244899 682865"),
            new Palette("Cartoon", "Comic Sans MS", 15, "outline", "D6EBFA FFF9ED 31274D 544467 CDC2D9 A33041 62438D", "196D61 9C4130 3C5698 754192"),
            new Palette("Terminal", "Consolas", 0, "plain", "08120E 13241A D7F9D8 A7C7AF 375442 FFE088 9CF6AE", "9CF6AE C0E892 8FE2C2 D3EAA7"),
            new Palette("Paper", "Georgia", 3, "plain", "E6DDC8 FFFDF4 29241D 5E5343 CDBDA4 943F24 71563E", "27604D 964535 3B5684 744C72"),
            new Palette("High Contrast", "Segoe UI", 0, "outline", "000000 161616 FFFFFF E5E5E5 727272 FFDB4E FFFFFF", "FFFFFF FFFFFF FFFFFF FFFFFF"),
            new Palette("Starship", "Bahnschrift", 4, "stars", "090E17 172233 F5F5E9 B9C9DB 435771 FF9B60 F5CB56", "F5CB56 FF886F 91D7FF A6E5B5"),
            new Palette("Old Age", "Georgia", 5, "antique", "D8C6A0 F6E6C7 342318 634838 BB9C70 842A26 755327", "325648 8D3829 3E536E 653C59"),
            new Palette("Aurora", "Segoe UI Variable Display", 12, "aurora", "102126 193138 E9FCF5 AACCC9 3A595F FFCC94 83EACE", "86F2CA FFB69F A5D1FF D7BCFF"),
            new Palette("Cyberpunk", "Bahnschrift", 3, "cyberpunk", "160D21 251633 F8EEFF DBC1E7 624061 FFD36E FF86DD", "FF95E2 91EDFF FFE278 C2A9FF"),
            new Palette("Liquid Glass", "Segoe UI Variable Display", 14, "glass", "12182F 242B47 F5F5FF C4CEE8 525F85 FFCEA6 9BDFF6", "B3ECFF FFC1AE C6BDFF B0F1DD"),
            new Palette("Holographic", "Consolas", 2, "hologram", "170F0D 211612 FFEBD1 DFC2A8 5B3D2B FFCE66 FFBC8A", "FFC08C FFA28F EBD6A4 FFBD6C"),
            new Palette("Black & Gold", "Georgia", 5, "gilt", "14120D 201D15 F6EDDA CFC0A3 55462D FFD99C EAC67F", "F6D28C EBB59F DBCB9D EBD7A8"),
            new Palette("Minimal", "Segoe UI Variable Display", 8, "minimal", "EFF2F6 FFFFFF 242931 475569 D6DFE8 983319 245E91", "165E5E 8F3F25 354B91 704482"),
            new Palette("Futuristic HUD", "Bahnschrift", 2, "hud", "081519 10232B E7F9F9 A8C9CD 305661 FFCD8C 7CE8ED", "7CE8ED FFB197 B1CDFF 8EF2B8"),
            new Palette("Windows", "Segoe UI Variable Display", 10, "windows", "202020 2B2B2B F5F5F5 C2C2C2 484848 FCE100 60CDFF", "60CDFF F99B7D B4A0FF 6CCB5F")
        };

        private static readonly Palette WindowsLight = new Palette("Windows", "Segoe UI Variable Display", 10, "windows",
            "F3F3F3 FFFFFF 1A1A1A 5C5C5C E2E2E2 9D5D00 005FB8", "005FB8 B33A14 5C2D91 107C10");

        public Palette Resolve()
        {
            if (Ornament != "windows") return this;
            try
            {
                using (var key = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"))
                {
                    var raw = key != null ? key.GetValue("AppsUseLightTheme") : null;
                    if (raw is int && (int)raw == 1) return WindowsLight;
                }
            }
            catch { }
            return this;
        }
    }
}
