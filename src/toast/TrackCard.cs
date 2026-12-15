using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Shapes;

namespace CarRadioToast;

/// <summary>What the toast window plays: the Xbox-style pill (ToastVisual) or the song card.</summary>
public interface IToast
{
    ToastData Data { get; }
    double EndMs { get; }
    bool CanUpdate(double nowMs);
    void Update(ToastData d, double nowMs);
    void SetTime(double ms);
}

/// <summary>
/// The song card for the radio wheel: the cover as a rounded square on a blurred, darkened
/// copy of itself, the source, the song and its artist, and a thin bar that keeps moving
/// with the song. It drops in and fades, holds, then lifts away. Like ToastVisual, all of it
/// is a function of the time since it started (SetTime), so tests can render any moment.
/// </summary>
public sealed class TrackCard : Canvas, IToast
{
    public const double CardH = 112, Art = 84, Pad = 14, Radius = 20;
    const double InMs = 380, OutMs = 300, TextDelay = 90, TextIn = 320;

    public ToastData Data { get; private set; }
    public double EndMs => HoldEnd + OutMs;
    double HoldEnd => InMs + Data.HoldMs + holdShift;
    double holdShift, updatedAt = double.NegativeInfinity;

    readonly Grid card, artHost;
    readonly Border art;
    readonly Rectangle backdrop;
    readonly StackPanel texts;
    readonly TextBlock source, title, artist;
    readonly Border barTrack, barFill;
    readonly TranslateTransform cardShift = new(), textShift = new();
    readonly ScaleTransform artScale = new(1, 1);
    readonly StackPanel head;
    double cardW;

    public TrackCard(ToastData data)
    {
        Width = ToastVisual.W; Height = ToastVisual.H;
        Data = data;
        var accent = ToastVisual.AccentFor(data.Service);
        var font = new FontFamily("Segoe UI Variable Display, Segoe UI");

        card = new Grid
        {
            Height = CardH,
            RenderTransform = cardShift,
            Effect = new DropShadowEffect { BlurRadius = 30, ShadowDepth = 8, Direction = 270, Opacity = 0.5, Color = Colors.Black },
        };
        var clip = new RectangleGeometry { RadiusX = Radius, RadiusY = Radius };
        var inside = new Grid { Clip = clip };
        card.SizeChanged += (_, e) => clip.Rect = new Rect(e.NewSize);

        // Background: the cover, blown up and blurred, under a dark glass.
        backdrop = new Rectangle { Margin = new Thickness(-40), Effect = new BlurEffect { Radius = 46, KernelType = KernelType.Gaussian } };
        inside.Children.Add(backdrop);
        inside.Children.Add(new Rectangle
        {
            Fill = new LinearGradientBrush(Color.FromArgb(0xA8, 0x10, 0x10, 0x14), Color.FromArgb(0xE4, 0x0A, 0x0A, 0x0D), new Point(0, 0), new Point(1, 0)),
        });
        // A soft light along the top edge, as on glass.
        inside.Children.Add(new Rectangle
        {
            Fill = new LinearGradientBrush(Color.FromArgb(0x1C, 0xFF, 0xFF, 0xFF), Color.FromArgb(0x00, 0xFF, 0xFF, 0xFF), 90),
            Height = CardH * 0.45, VerticalAlignment = VerticalAlignment.Top,
        });
        card.Children.Add(inside);
        card.Children.Add(new Border
        {
            CornerRadius = new CornerRadius(Radius),
            BorderThickness = new Thickness(1),
            BorderBrush = new SolidColorBrush(Color.FromArgb(0x2E, 0xFF, 0xFF, 0xFF)),
        });

        // The cover.
        art = new Border { Width = Art, Height = Art, CornerRadius = new CornerRadius(14), ClipToBounds = true };
        artHost = new Grid
        {
            Width = Art, Height = Art, HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(Pad, 0, 0, 0),
            RenderTransformOrigin = new Point(0.5, 0.5), RenderTransform = artScale,
            Effect = new DropShadowEffect { BlurRadius = 14, ShadowDepth = 3, Direction = 270, Opacity = 0.55, Color = Colors.Black },
        };
        artHost.Children.Add(art);
        card.Children.Add(artHost);

        // Text: the source in its colour, the song, the artist, then the bar.
        source = new TextBlock { FontFamily = font, FontSize = 11.5, FontWeight = FontWeights.Bold, VerticalAlignment = VerticalAlignment.Center };
        head = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 0, 0, 3) };
        title = new TextBlock { FontFamily = font, FontSize = 21, FontWeight = FontWeights.SemiBold, Foreground = Brushes.White, TextTrimming = TextTrimming.CharacterEllipsis };
        artist = new TextBlock { FontFamily = font, FontSize = 14.5, Foreground = new SolidColorBrush(Color.FromArgb(0xB0, 0xFF, 0xFF, 0xFF)), TextTrimming = TextTrimming.CharacterEllipsis, Margin = new Thickness(0, 1, 0, 0) };
        barFill = new Border { CornerRadius = new CornerRadius(1.5), Background = new SolidColorBrush(Color.FromArgb(0xF0, 0xFF, 0xFF, 0xFF)), HorizontalAlignment = HorizontalAlignment.Left, Width = 0 };
        barTrack = new Border { Height = 3, CornerRadius = new CornerRadius(1.5), Background = new SolidColorBrush(Color.FromArgb(0x38, 0xFF, 0xFF, 0xFF)), Margin = new Thickness(0, 10, 0, 0), Child = barFill };
        texts = new StackPanel { VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(Pad + Art + 16, 0, 22, 0), RenderTransform = textShift };
        texts.Children.Add(head);
        texts.Children.Add(title);
        texts.Children.Add(artist);
        texts.Children.Add(barTrack);
        card.Children.Add(texts);
        Children.Add(card);

        Fill(data);
        SetTime(0);
    }

    void Fill(ToastData d)
    {
        // The source, in its colour (with Spotify's logo): a new song can come from another source.
        head.Children.Clear();
        if (d.Service == Service.Spotify)
        {
            var icon = Logos.For(Service.Spotify);
            icon.Width = icon.Height = 14; icon.Margin = new Thickness(0, 0, 6, 0);
            head.Children.Add(icon);
        }
        head.Children.Add(source);
        source.Foreground = new SolidColorBrush(ToastVisual.AccentFor(d.Service));
        source.Text = (string.IsNullOrEmpty(d.Label) ? "Now playing" : d.Label).ToUpperInvariant();
        title.Text = d.Title;
        artist.Text = d.Subtitle;
        artist.Visibility = string.IsNullOrEmpty(d.Subtitle) ? Visibility.Collapsed : Visibility.Visible;
        barTrack.Visibility = d.LengthSec > 0 ? Visibility.Visible : Visibility.Collapsed;

        ImageSource cover = d.Cover;
        art.Child = null;
        if (cover != null)
        {
            art.Background = new ImageBrush(cover) { Stretch = Stretch.UniformToFill };
            backdrop.Fill = new ImageBrush(cover) { Stretch = Stretch.UniformToFill, Opacity = 0.9 };
        }
        else
        {
            // No cover: the source's colours, with a note on it.
            var a = ToastVisual.AccentFor(d.Service);
            art.Background = new LinearGradientBrush(Color.FromRgb((byte)(a.R * 0.55), (byte)(a.G * 0.55), (byte)(a.B * 0.55)), Color.FromRgb(0x1A, 0x1A, 0x22), 45);
            art.Child = new TextBlock { Text = "♫", FontSize = 40, Foreground = new SolidColorBrush(Color.FromArgb(0xD0, 0xFF, 0xFF, 0xFF)), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
            backdrop.Fill = new SolidColorBrush(Color.FromArgb(0x80, a.R, a.G, a.B));
        }

        texts.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity));
        double textW = Math.Max(texts.DesiredSize.Width, 200);
        cardW = Math.Clamp(Pad + Art + 16 + textW + 22, 400, ToastVisual.W - 60);
        card.Width = cardW;
        barTrack.Width = cardW - (Pad + Art + 16) - 22;
        SetLeft(card, (ToastVisual.W - cardW) / 2);
        SetTop(card, (ToastVisual.H - CardH) / 2);
    }

    public bool CanUpdate(double nowMs) => nowMs >= InMs * 0.5 && nowMs < HoldEnd;

    public void Update(ToastData d, double nowMs)
    {
        Data = d;
        Fill(d);
        updatedAt = nowMs;
        // Hold the full time again, counted from now.
        holdShift = Math.Max(holdShift, nowMs - InMs);
    }

    static double Clamp01(double t) => t < 0 ? 0 : t > 1 ? 1 : t;
    static double OutCubic(double t) { t = Clamp01(t); return 1 - Math.Pow(1 - t, 3); }
    static double InCubic(double t) { t = Clamp01(t); return t * t * t; }
    static double OutBack(double t) { t = Clamp01(t); const double c1 = 1.2, c3 = c1 + 1; return 1 + c3 * Math.Pow(t - 1, 3) + c1 * Math.Pow(t - 1, 2); }

    public void SetTime(double ms)
    {
        double tin = OutCubic(ms / InMs);
        double tout = InCubic((ms - HoldEnd) / OutMs);
        // Drops in from above, lifts back up and away.
        cardShift.Y = -18 * (1 - tin) - 14 * tout;
        card.Opacity = Clamp01(ms / (InMs * 0.6)) * (1 - tout);

        // The cover settles with a small overshoot; a new song gives it a short bump.
        double bump = ms - updatedAt;
        double b = bump >= 0 && bump < 260 ? Math.Sin(Math.PI * bump / 260) * 0.05 : 0;
        double s = 0.86 + 0.14 * OutBack((ms - 40) / 420) + b;
        artScale.ScaleX = artScale.ScaleY = s;

        // Text slides in just after the card; after an update it fades back in.
        double ti = OutCubic((ms - TextDelay) / TextIn);
        double tu = bump >= 0 ? OutCubic(bump / 240) : 1;
        texts.Opacity = Math.Min(ti, tu);
        textShift.X = 12 * (1 - ti) + 8 * (1 - tu);

        // The bar moves with the song.
        if (Data.LengthSec > 0)
        {
            double since = Math.Max(0, ms - (double.IsNegativeInfinity(updatedAt) ? 0 : updatedAt)) / 1000;
            double p = Clamp01((Data.PositionSec + since) / Data.LengthSec);
            barFill.Width = Math.Max(3, barTrack.Width * p);
        }
    }
}
