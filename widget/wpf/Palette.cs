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
            new Palette("Old Age", "Georgia", 5, "antique", "D8C6A0 F6E6C7 342318 634838 BB9C70 842A26 755327", "325648 8D3829 3E536E 653C59")
        };
    }
}
