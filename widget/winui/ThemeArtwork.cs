using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Shapes;
using Windows.Foundation;

namespace OrchestraQuota;

internal static class ThemeArtwork
{
    internal static FrameworkElement Tile(Theme theme)
    {
        var accent = Theme.Brush(theme.Accent);
        var ink = Theme.Brush(theme.HeaderInk);
        var muted = Theme.Brush(theme.HeaderMuted);
        var art = new Canvas { Width = 45, Height = 45 };
        switch (theme.Artwork)
        {
            case "starship":
                // An original orbital insignia with a small navigation arrow.
                Circle(art, 7, 7, 30, null, accent);
                Circle(art, 12, 12, 20, null, muted, .36);
                Line(art, accent, 1.4, 5, 28, 38, 17);
                Line(art, ink, 1.4, 16, 29, 22, 14, 28, 26, 22, 24, 16, 29);
                Circle(art, 33, 7, 3, accent);
                Circle(art, 5, 13, 2, ink);
                break;
            case "antique":
                Box(art, 8, 8, 29, 29, 8, null, accent);
                Box(art, 11, 11, 23, 23, 6, null, accent, .4);
                Line(art, accent, 1.35, 13, 31, 32, 13, 27, 24, 20, 27, 23, 18, 32, 13);
                Circle(art, 14, 13, 3, muted);
                break;
            case "neon":
                Line(art, accent, 1.7, 5, 17, 40, 17);
                Line(art, accent, 1.4, 9, 21, 36, 21);
                Line(art, accent, 1.2, 13, 25, 32, 25);
                Line(art, muted, 1.2, 6, 34, 15, 28, 22, 32, 31, 26, 39, 31);
                Circle(art, 13, 8, 18, null, accent, .46);
                break;
            case "brick":
                Box(art, 6, 13, 33, 22, 4, Theme.Brush("E9AD22"), ink);
                Box(art, 7, 13, 31, 15, 3, accent, null);
                Circle(art, 12, 10, 7, ink, accent);
                Circle(art, 26, 10, 7, ink, accent);
                break;
            case "cartoon":
                Circle(art, 8, 8, 29, Theme.Brush("FAD78A"), accent);
                Circle(art, 15, 17, 3.5, accent);
                Circle(art, 25, 17, 3.5, accent);
                Line(art, accent, 1.6, 16, 24, 18, 27, 22, 29, 26, 27, 29, 24);
                break;
            case "terminal":
                Box(art, 6, 9, 33, 27, 4, null, accent);
                Line(art, accent, 1.7, 11, 17, 17, 22, 11, 27);
                Line(art, accent, 1.7, 20, 27, 30, 27);
                break;
            case "paper":
                Box(art, 10, 8, 24, 29, 2, Theme.Brush("FFF9EA"), accent);
                foreach (var y in new[] {16, 22, 28}) Line(art, muted, 1, 15, y, 29, y);
                break;
            case "aurora":
                Line(art, accent, 2.2, 4, 27, 13, 17, 20, 19, 28, 11, 39, 13);
                Line(art, ink, 1.2, 5, 33, 14, 24, 21, 26, 29, 18, 40, 21);
                Circle(art, 32, 28, 3, accent);
                break;
            case "cyberpunk":
                Line(art, accent, 1.7, 7, 13, 16, 13, 23, 7, 37, 7, 37, 26, 29, 36, 7, 36, 7, 13);
                Line(art, ink, 1.5, 11, 26, 19, 26, 24, 17, 34, 17);
                break;
            case "glass":
                Box(art, 8, 8, 23, 23, 5, muted, accent, .35);
                Box(art, 15, 15, 23, 23, 5, null, accent);
                break;
            case "hologram":
            case "gilt":
                Line(art, accent, 1.35, 22, 6, 37, 17, 22, 37, 8, 17, 22, 6, 22, 37);
                Line(art, muted, 1, 8, 17, 37, 17);
                if (theme.Artwork == "hologram") Line(art, ink, 1, 8, 28, 37, 28);
                break;
            case "minimal":
                Line(art, muted, 1.6, 10, 14, 35, 14);
                Line(art, accent, 2.2, 10, 22, 26, 22);
                Line(art, muted, 1.6, 10, 30, 30, 30);
                break;
            case "hud":
                Circle(art, 9, 9, 27, null, accent);
                Circle(art, 18, 18, 9, null, ink);
                Line(art, muted, 1, 22, 4, 22, 14);
                Line(art, muted, 1, 31, 22, 41, 22);
                Line(art, muted, 1, 22, 31, 22, 41);
                Line(art, muted, 1, 4, 22, 14, 22);
                break;
            case "windows":
                Box(art, 9, 9, 12, 12, 2, null, accent);
                Box(art, 24, 9, 12, 12, 2, null, accent);
                Box(art, 9, 24, 12, 12, 2, null, accent);
                Box(art, 24, 24, 12, 12, 2, accent, accent, .35);
                break;
            default:
                Box(art, 8, 8, 29, 29, theme.Artwork == "contrast" ? 0 : 7, null, accent);
                for (int i = 0; i < 3; i++)
                    Box(art, 13 + 7 * i, 29 - 5 * i, 4, 4 + 5 * i, 1, accent, null);
                break;
        }
        return new Border { Width = 46, Height = 46, CornerRadius = new CornerRadius(theme.Radius),
            BorderBrush = Theme.Brush(theme.Border), BorderThickness = new Thickness(1),
            Background = Theme.Brush(theme.Canvas), Child = art };
    }

    internal static FrameworkElement Preview(Theme theme)
    {
        var content = new StackPanel { Spacing = 2 };
        content.Children.Add(new Viewbox { Width = 13, Height = 13, HorizontalAlignment = HorizontalAlignment.Left, Child = Tile(theme) });
        var meters = new StackPanel { Spacing = 2 };
        foreach (var width in new[] { 28, 18, 32 })
        {
            meters.Children.Add(new Border { Background = Theme.Brush(theme.Track), Width = 35, Height = 2,
                Child = new Rectangle { Width = width, Fill = Theme.Brush(theme.Providers[0]), HorizontalAlignment = HorizontalAlignment.Left } });
        }
        content.Children.Add(new Border { Background = Theme.Brush(theme.Card), Padding = new Thickness(2), Child = meters });
        return new Border { Width = 49, Height = 35, Padding = new Thickness(4, 2, 4, 2),
            CornerRadius = new CornerRadius(Math.Min(theme.Radius, 5)), BorderThickness = new Thickness(1),
            BorderBrush = Theme.Brush(theme.Border), Background = Theme.Brush(theme.Canvas), Child = content };
    }

    private static void Line(Canvas parent, Brush ink, double width, params double[] xy)
    {
        var points = new PointCollection();
        for (int i = 0; i < xy.Length; i += 2) points.Add(new Point(xy[i], xy[i + 1]));
        parent.Children.Add(new Polyline { Points = points, Stroke = ink, StrokeThickness = width });
    }

    private static void Circle(Canvas parent, double x, double y, double size, Brush? fill = null, Brush? stroke = null, double opacity = 1)
        => Place(parent, new Ellipse { Width = size, Height = size, Fill = fill, Stroke = stroke, StrokeThickness = 1, Opacity = opacity }, x, y);

    private static void Box(Canvas parent, double x, double y, double width, double height, double radius, Brush? fill, Brush? stroke, double opacity = 1)
        => Place(parent, new Rectangle { Width = width, Height = height, RadiusX = radius, RadiusY = radius,
            Fill = fill, Stroke = stroke, StrokeThickness = 1, Opacity = opacity }, x, y);

    private static void Place(Canvas parent, FrameworkElement child, double x, double y)
    {
        Canvas.SetLeft(child, x);
        Canvas.SetTop(child, y);
        parent.Children.Add(child);
    }
}
