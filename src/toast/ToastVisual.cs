using System.Globalization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Media.Imaging;
using System.Windows.Shapes;

namespace CarRadioToast;

public enum ToastKind { Connected, NowPlaying, Volume, Info, Warning, Track }
public enum Service { Spotify, YtMusic, Stream, Local }

public sealed class ToastData
{
    public ToastKind Kind;
    public Service Service;
    public string Label = "";
    public string Title = "";
    public string Subtitle = "";
    public double Volume;          // 0..1, Volume toasts
    public ImageSource Cover;      // NowPlaying, optional
    public double HoldMs = 4500;
    public double PositionSec, LengthSec;   // Track: where the song is, and its length (0 = no bar)
}

/// <summary>
/// An Xbox-achievement-style toast, drawn in vector. Everything is a function of the time
/// since it started (SetTime), so it can be rendered at any moment for tests.
/// The circle pops in, a ring ripples out, the pill grows out of it with the text sliding in
/// and a light sweeping across, it holds, then the text fades, the pill folds back into the
/// circle and the circle shrinks away.
/// </summary>
public sealed class ToastVisual : Canvas, IToast
{
    public const double W = 760, H = 170;
    const double D = 92;                 // circle diameter = pill height
    const double CircleIn = 320, PillStart = 260, PillDur = 520, TextStart = 560, TextDur = 320;
    const double GlintStart = 700, GlintDur = 750, TextOut = 220, PillOutDur = 420, CircleOutDur = 300;

    public static readonly Color SpotifyGreen = Color.FromRgb(0x1E, 0xD7, 0x60);
    public static readonly Color YtRed = Color.FromRgb(0xFF, 0x00, 0x33);
    public static readonly Color StreamBlue = Color.FromRgb(0x3D, 0x9B, 0xFF);   // a radio stream
    static readonly Color Amber = Color.FromRgb(0xFF, 0xB0, 0x20);

    public ToastData Data { get; private set; }
    public double TotalMs => TextStart + TextDur + Data.HoldMs + TextOut + PillOutDur + CircleOutDur;
    /// <summary>The moment the hold ends (text starts fading out).</summary>
    public double HoldEnd => TextStart + TextDur + Data.HoldMs;

    readonly Grid textHost, circle;
    readonly Path pillShape;
    readonly RectangleGeometry pillGeo = new(), clipGeo = new();
    readonly Ellipse ripple, ring;
    readonly Rectangle glint;
    readonly TranslateTransform textShift = new(), glintShift = new();
    readonly ScaleTransform circleScale = new(1, 1), rippleScale = new(1, 1);
    readonly StackPanel texts;
    readonly TextBlock label, title, subtitle;
    readonly Border volTrack, volFill;
    readonly Grid circleContent;
    double fullWidth;

    public ToastVisual(ToastData data)
    {
        Width = W; Height = H;
        Data = data;
        var accent = AccentOf(data);

        // --- the pill -------------------------------------------------------------------
        // Drawn as a shape whose geometry changes each frame: no layout pass in between.
        pillGeo.RadiusX = pillGeo.RadiusY = D / 2;
        clipGeo.RadiusX = clipGeo.RadiusY = D / 2;
        pillShape = new Path
        {
            Data = pillGeo,
            Fill = new LinearGradientBrush(Color.FromArgb(0xF4, 0x26, 0x26, 0x2A), Color.FromArgb(0xF4, 0x12, 0x12, 0x14), 90),
            Stroke = new SolidColorBrush(Color.FromArgb(0x40, 0xFF, 0xFF, 0xFF)),
            StrokeThickness = 1,
            Effect = new DropShadowEffect { BlurRadius = 28, ShadowDepth = 6, Direction = 270, Opacity = 0.55, Color = Colors.Black },
        };
        Children.Add(pillShape);

        // Inside the pill, clipped to its rounded shape: an accent wash, the light sweep, the text.
        textHost = new Grid { Height = D, Clip = clipGeo };
        var wash = new Rectangle
        {
            Fill = new LinearGradientBrush(new GradientStopCollection
            {
                new GradientStop(Color.FromArgb(0x55, accent.R, accent.G, accent.B), 0),
                new GradientStop(Color.FromArgb(0x00, accent.R, accent.G, accent.B), 0.55),
            }, new Point(0, 0.5), new Point(1, 0.5)),
        };
        textHost.Children.Add(wash);
        glint = new Rectangle
        {
            Width = 120,
            HorizontalAlignment = HorizontalAlignment.Left,
            Fill = new LinearGradientBrush(new GradientStopCollection
            {
                new GradientStop(Color.FromArgb(0x00, 0xFF, 0xFF, 0xFF), 0),
                new GradientStop(Color.FromArgb(0x38, 0xFF, 0xFF, 0xFF), 0.5),
                new GradientStop(Color.FromArgb(0x00, 0xFF, 0xFF, 0xFF), 1),
            }, new Point(0, 0.5), new Point(1, 0.5)),
            RenderTransform = new TransformGroup { Children = { new SkewTransform(-22, 0), glintShift } },
        };
        textHost.Children.Add(glint);

        var font = new FontFamily("Segoe UI Variable Display, Segoe UI");
        label = new TextBlock { Text = data.Label.ToUpperInvariant(), FontFamily = font, FontSize = 12.5, FontWeight = FontWeights.Bold, Foreground = new SolidColorBrush(Lighten(accent)), TextTrimming = TextTrimming.CharacterEllipsis };
        title = new TextBlock { Text = data.Title, FontFamily = font, FontSize = 22, FontWeight = FontWeights.SemiBold, Foreground = Brushes.White, TextTrimming = TextTrimming.CharacterEllipsis, Margin = new Thickness(0, 1, 0, 0) };
        subtitle = new TextBlock { Text = data.Subtitle, FontFamily = font, FontSize = 14.5, Foreground = new SolidColorBrush(Color.FromArgb(0xB8, 0xFF, 0xFF, 0xFF)), TextTrimming = TextTrimming.CharacterEllipsis, Margin = new Thickness(0, 1, 0, 0) };
        texts = new StackPanel { VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(D + 18, 0, 34, 0), RenderTransform = textShift };
        texts.Children.Add(label);
        texts.Children.Add(title);
        if (data.Kind == ToastKind.Volume)
        {
            volFill = new Border { CornerRadius = new CornerRadius(3), Background = new SolidColorBrush(accent), HorizontalAlignment = HorizontalAlignment.Left };
            volTrack = new Border { Height = 6, Width = 220, CornerRadius = new CornerRadius(3), Background = new SolidColorBrush(Color.FromArgb(0x40, 0xFF, 0xFF, 0xFF)), Margin = new Thickness(0, 8, 0, 0), HorizontalAlignment = HorizontalAlignment.Left, Child = volFill };
            texts.Children.Add(volTrack);
        }
        else if (!string.IsNullOrEmpty(data.Subtitle)) texts.Children.Add(subtitle);
        textHost.Children.Add(texts);
        Children.Add(textHost);

        // --- the ripple and the circle --------------------------------------------------
        ripple = new Ellipse { Width = D, Height = D, Stroke = new SolidColorBrush(accent), StrokeThickness = 3, RenderTransformOrigin = new Point(0.5, 0.5), RenderTransform = rippleScale, Opacity = 0 };
        Children.Add(ripple);

        circle = new Grid { Width = D, Height = D, RenderTransformOrigin = new Point(0.5, 0.5), RenderTransform = circleScale };
        circle.Children.Add(new Ellipse
        {
            Fill = new RadialGradientBrush(Color.FromRgb(0x30, 0x30, 0x34), Color.FromRgb(0x10, 0x10, 0x12)) { GradientOrigin = new Point(0.35, 0.3) },
            Effect = new DropShadowEffect { BlurRadius = 18, ShadowDepth = 3, Direction = 270, Opacity = 0.6, Color = Colors.Black },
        });
        circleContent = new Grid { Margin = new Thickness(6) };
        circle.Children.Add(circleContent);
        ring = new Ellipse { Stroke = new SolidColorBrush(accent), StrokeThickness = 3 };
        circle.Children.Add(ring);
        Children.Add(circle);
        BuildCircleContent();

        fullWidth = MeasureFullWidth();
        textHost.Width = fullWidth;
        SetTime(0);
    }

    static Color AccentOf(ToastData d) => d.Kind == ToastKind.Warning ? Amber : AccentFor(d.Service);

    public static Color AccentFor(Service s) => s switch { Service.Spotify => SpotifyGreen, Service.Stream => StreamBlue, Service.Local => LocalViolet, _ => YtRed };
    static readonly Color LocalViolet = Color.FromRgb(0xB4, 0x8C, 0xFF);   // the wheel's own music

    static Color Lighten(Color c) => Color.FromRgb((byte)(c.R + (255 - c.R) * 0.25), (byte)(c.G + (255 - c.G) * 0.25), (byte)(c.B + (255 - c.B) * 0.25));

    void BuildCircleContent()
    {
        circleContent.Children.Clear();
        var d = Data;
        if (d.Kind == ToastKind.NowPlaying && d.Cover != null)
        {
            circleContent.Children.Add(new Ellipse { Fill = new ImageBrush(d.Cover) { Stretch = Stretch.UniformToFill } });
            // The service's logo as a small badge on the cover.
            var badge = new Grid { Width = 32, Height = 32, HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(0, 0, -6, -6) };
            badge.Children.Add(new Ellipse { Fill = new SolidColorBrush(Color.FromRgb(0x12, 0x12, 0x14)), Margin = new Thickness(-2) });
            badge.Children.Add(Logos.For(d.Service));
            circleContent.Children.Add(badge);
            return;
        }
        FrameworkElement icon = d.Kind switch
        {
            ToastKind.Volume => Logos.Speaker(AccentOf(d)),
            ToastKind.Warning => Logos.Warning(Amber),
            _ => Logos.For(d.Service),
        };
        icon.Margin = new Thickness(10);
        circleContent.Children.Add(icon);
    }

    double MeasureFullWidth()
    {
        texts.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity));
        double w = texts.DesiredSize.Width + D + 18 + 34;
        return Math.Clamp(w, D + 220, W - 40);
    }

    /// <summary>Show new content in the toast already on screen (same kind): no new pop.</summary>
    public void Update(ToastData d, double nowMs)
    {
        label.Text = d.Label.ToUpperInvariant();
        title.Text = d.Title;
        subtitle.Text = d.Subtitle;
        Data.Volume = d.Volume;
        Data.Cover = d.Cover;
        Data.Label = d.Label; Data.Title = d.Title; Data.Subtitle = d.Subtitle;
        BuildCircleContent();
        fullWidth = Math.Max(fullWidth, MeasureFullWidth());
        textHost.Width = fullWidth;
        // Hold the full time again, counted from now.
        holdShift = Math.Max(holdShift, nowMs - (TextStart + TextDur));
    }
    /// <summary>True while the text is fully shown, so new content can go in without a new pop.</summary>
    public bool CanUpdate(double nowMs) => nowMs >= TextStart && nowMs < HoldEnd + holdShift;
    double holdShift;
    public double EndMs => TotalMs + holdShift;

    static double Clamp01(double t) => t < 0 ? 0 : t > 1 ? 1 : t;
    static double OutCubic(double t) { t = Clamp01(t); return 1 - Math.Pow(1 - t, 3); }
    static double InCubic(double t) { t = Clamp01(t); return t * t * t; }
    static double OutBack(double t) { t = Clamp01(t); const double c1 = 1.70158, c3 = c1 + 1; return 1 + c3 * Math.Pow(t - 1, 3) + c1 * Math.Pow(t - 1, 2); }
    static double InBack(double t) { t = Clamp01(t); const double c1 = 1.4, c3 = c1 + 1; return c3 * t * t * t - c1 * t * t; }

    /// <summary>Lay the toast out as it is at <paramref name="ms"/> since it started.</summary>
    public void SetTime(double ms)
    {
        // After an Update, the outro is pushed back by holdShift.
        double outStart = HoldEnd + holdShift;
        double tOutText = (ms - outStart) / TextOut;
        double tOutPill = (ms - outStart - TextOut * 0.6) / PillOutDur;
        double tOutCircle = (ms - outStart - TextOut * 0.6 - PillOutDur * 0.85) / CircleOutDur;

        // Circle: pops in with an overshoot, shrinks away at the end.
        double cIn = OutBack(ms / CircleIn);
        double cOut = 1 - InBack(tOutCircle);
        double cs = ms < outStart ? 0.35 + 0.65 * cIn : 0.35 + 0.65 * cOut;
        circleScale.ScaleX = circleScale.ScaleY = cs;
        circle.Opacity = ms < outStart ? Clamp01(ms / (CircleIn * 0.6)) : Clamp01(1 - InCubic(tOutCircle));

        // Ripple ring: once at the pop, and a softer one on Connected.
        double rp = (ms - 120) / 700;
        double rs = 1 + 0.75 * OutCubic(rp);
        rippleScale.ScaleX = rippleScale.ScaleY = rs;
        ripple.Opacity = rp <= 0 || rp >= 1 ? 0 : 0.85 * (1 - OutCubic(rp));
        ring.Opacity = 0.35 + 0.65 * (1 - Clamp01(rp));

        // Pill: grows out of the circle, folds back into it.
        double pIn = OutCubic((ms - PillStart) / PillDur);
        double pOut = 1 - InCubic(tOutPill);
        double p = ms < outStart ? pIn : pOut;
        double width = D + (fullWidth - D) * p;
        var shape = new Rect(0, 0, width, D);
        pillGeo.Rect = shape;
        clipGeo.Rect = shape;
        pillShape.Opacity = textHost.Opacity = p <= 0.001 ? 0 : Clamp01(p * 3);

        // The whole thing stays centred as it grows (as on Xbox).
        double left = (W - width) / 2, top = (H - D) / 2;
        SetLeft(pillShape, left); SetTop(pillShape, top);
        SetLeft(textHost, left); SetTop(textHost, top);
        SetLeft(circle, left); SetTop(circle, top);
        SetLeft(ripple, left); SetTop(ripple, top);

        // Text: slides in after the pill, fades out first.
        double tIn = OutCubic((ms - TextStart) / TextDur);
        double tOut = 1 - Clamp01(tOutText);
        texts.Opacity = Math.Min(tIn, tOut);
        textShift.X = 14 * (1 - tIn);

        // Light sweep across the pill, once.
        double g = (ms - GlintStart) / GlintDur;
        glint.Opacity = g <= 0 || g >= 1 ? 0 : 1;
        glintShift.X = -140 + (fullWidth + 200) * OutCubic(g);

        if (volFill != null)
        {
            double v = Clamp01(Data.Volume) * OutCubic((ms - TextStart - 80) / 500);
            volFill.Width = Math.Max(6, volTrack.Width * v);
        }
    }

    /// <summary>A 0..1 cover-like picture for tests and the demo.</summary>
    public static ImageSource DemoCover()
    {
        var dv = new DrawingVisual();
        using (var dc = dv.RenderOpen())
        {
            dc.DrawRectangle(new LinearGradientBrush(Color.FromRgb(0xFF, 0x5F, 0x6D), Color.FromRgb(0x3A, 0x1C, 0x71), 45), null, new Rect(0, 0, 200, 200));
            dc.DrawEllipse(new SolidColorBrush(Color.FromArgb(0x90, 0xFF, 0xC3, 0x71)), null, new Point(130, 70), 50, 50);
            var ft = new FormattedText("NILE", CultureInfo.InvariantCulture, FlowDirection.LeftToRight, new Typeface("Segoe UI Black"), 46, Brushes.White, 1);
            dc.DrawText(ft, new Point(20, 125));
        }
        var bmp = new RenderTargetBitmap(200, 200, 96, 96, PixelFormats.Pbgra32);
        bmp.Render(dv);
        bmp.Freeze();
        return bmp;
    }
}
