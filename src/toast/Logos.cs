using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Shapes;

namespace CarRadioToast;

/// <summary>The icons, drawn in vector on a 24 x 24 grid and scaled to fit.</summary>
static class Logos
{
    public static FrameworkElement For(Service s) => s switch { Service.Spotify => Spotify(), Service.Stream => Stream(), _ => YtMusic() };

    /// <summary>A radio stream: the blue disc with a mast sending out waves.</summary>
    public static FrameworkElement Stream()
    {
        var c = Grid24();
        c.Children.Add(new Ellipse { Width = 24, Height = 24, Fill = new SolidColorBrush(ToastVisual.StreamBlue) });
        var w = Brushes.White;
        var dot = new Ellipse { Width = 3.4, Height = 3.4, Fill = w };
        Canvas.SetLeft(dot, 10.3); Canvas.SetTop(dot, 9.3);
        c.Children.Add(dot);
        c.Children.Add(Arc("M 12,12.6 L 12,18.6", 1.7, w));
        c.Children.Add(Arc("M 8.6,7.6 C 6.9,9.4 6.9,12.2 8.6,14.0", 1.5, w));
        c.Children.Add(Arc("M 15.4,7.6 C 17.1,9.4 17.1,12.2 15.4,14.0", 1.5, w));
        c.Children.Add(Arc("M 6.0,5.2 C 3.2,8.2 3.2,13.4 6.0,16.4", 1.5, w));
        c.Children.Add(Arc("M 18.0,5.2 C 20.8,8.2 20.8,13.4 18.0,16.4", 1.5, w));
        return Box(c);
    }

    static Viewbox Box(Canvas c) => new() { Child = c, Stretch = Stretch.Uniform };
    static Canvas Grid24() => new() { Width = 24, Height = 24 };

    static Path Arc(string data, double thickness, Brush brush) => new()
    {
        Data = Geometry.Parse(data),
        Stroke = brush,
        StrokeThickness = thickness,
        StrokeStartLineCap = PenLineCap.Round,
        StrokeEndLineCap = PenLineCap.Round,
    };

    /// <summary>Spotify: the green disc with three sound arcs, widest at the top.</summary>
    public static FrameworkElement Spotify()
    {
        var c = Grid24();
        c.Children.Add(new Ellipse { Width = 24, Height = 24, Fill = new SolidColorBrush(ToastVisual.SpotifyGreen) });
        var ink = new SolidColorBrush(Color.FromRgb(0x12, 0x12, 0x12));
        c.Children.Add(Arc("M 5.2,9.1 C 9.6,7.7 14.9,8.1 18.9,10.4", 2.3, ink));
        c.Children.Add(Arc("M 6.1,12.6 C 9.7,11.6 13.9,12.0 17.2,13.9", 1.9, ink));
        c.Children.Add(Arc("M 7.0,15.9 C 9.8,15.2 12.9,15.5 15.4,16.9", 1.55, ink));
        return Box(c);
    }

    /// <summary>YouTube Music: the red disc with a white ring and play triangle.</summary>
    public static FrameworkElement YtMusic()
    {
        var c = Grid24();
        c.Children.Add(new Ellipse { Width = 24, Height = 24, Fill = new SolidColorBrush(ToastVisual.YtRed) });
        var ringE = new Ellipse { Width = 13.6, Height = 13.6, Stroke = Brushes.White, StrokeThickness = 1.3 };
        Canvas.SetLeft(ringE, 5.2); Canvas.SetTop(ringE, 5.2);
        c.Children.Add(ringE);
        c.Children.Add(new Path { Data = Geometry.Parse("M 10.2,9.0 L 15.4,12.0 L 10.2,15.0 Z"), Fill = Brushes.White });
        return Box(c);
    }

    public static FrameworkElement Speaker(Color accent)
    {
        var c = Grid24();
        var b = new SolidColorBrush(accent);
        c.Children.Add(new Path { Data = Geometry.Parse("M 3,9.5 L 7,9.5 L 12,5 L 12,19 L 7,14.5 L 3,14.5 Z"), Fill = b });
        c.Children.Add(Arc("M 15,9 C 16.6,10.6 16.6,13.4 15,15", 1.8, b));
        c.Children.Add(Arc("M 17.8,6.5 C 21.2,9.8 21.2,14.2 17.8,17.5", 1.8, b));
        return Box(c);
    }

    public static FrameworkElement Warning(Color accent)
    {
        var c = Grid24();
        c.Children.Add(new Path { Data = Geometry.Parse("M 12,2.5 L 22.5,20.5 L 1.5,20.5 Z"), Fill = new SolidColorBrush(accent), StrokeLineJoin = PenLineJoin.Round, Stroke = new SolidColorBrush(accent), StrokeThickness = 1.5 });
        var ink = new SolidColorBrush(Color.FromRgb(0x14, 0x14, 0x14));
        c.Children.Add(Arc("M 12,8.5 L 12,14", 2.2, ink));
        var dot = new Ellipse { Width = 2.6, Height = 2.6, Fill = ink };
        Canvas.SetLeft(dot, 10.7); Canvas.SetTop(dot, 16.2);
        c.Children.Add(dot);
        return Box(c);
    }
}
