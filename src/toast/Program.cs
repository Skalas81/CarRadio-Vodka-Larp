using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

namespace CarRadioToast;

/// <summary>
/// Car Radio's toasts. Started by carradio-toast.dll when the game loads its mods
/// (--pid &lt;game&gt; --log &lt;musicmode.log&gt;); ends with the game. It reads what the radio writes
/// in musicmode.log and shows it as an animated toast in its own click-through window, which
/// never takes the focus from the game.
///   --demo            every kind of toast once, on the main screen
///   --render &lt;dir&gt;    frames of every kind as PNG files (tests)
/// </summary>
public static class Program
{
    [STAThread]
    public static int Main(string[] args)
    {
        string Arg(string name) { int i = Array.IndexOf(args, name); return i >= 0 && i + 1 < args.Length ? args[i + 1] : null; }

        if (Arg("--render") is string dir) { Render(dir); return 0; }

        using var single = new Mutex(true, @"Local\CarRadioToast", out bool first);
        if (!first) return 0;

        var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        int gamePid = int.TryParse(Arg("--pid"), out int pid) ? pid : 0;
        var win = new ToastWindow(gamePid);
        if (args.Contains("--demo"))
        {
            win.QueueDemo();
            win.Idle += () => app.Shutdown();
        }
        else
        {
            string log = Path.GetFullPath(Arg("--log") ?? Path.Combine(AppContext.BaseDirectory, "..", "musicmode.log"));
            string mods = Path.GetDirectoryName(log);
            // Car Radio plays on the radio wheel (GTA6 Custom Radio's Custom station) only.
            // Radio stations: this process plays them, and the wheel steers them (StreamRadio.cs).
            var stream = StreamSettings.Load(mods);
            if (stream != null)
            {
                var wheel = new WheelStreamPlayer(stream, StreamLog(stream));
                wheel.Start();
                app.Exit += (_, _) => wheel.Stop();
                // The wheel's next / previous song change the station: show which, with its logo.
                new WheelStationWatcher(stream, st => win.Show(StationToast(st, stream)));
            }
            // GTA6 Custom Radio pauses Spotify when you get out: keep it going, muted.
            var klog = KeeperLog(mods);
            var keeper = new SpotifyKeeper(Path.GetDirectoryName(mods), mods, klog);
            // The song card on the wheel (the wheel mod's own card is turned off). Radio stations
            // have their own card (WheelStationWatcher).
            if (stream == null) new WheelSongCard(keeper, win, klog);
            keeper.Start();
            app.Exit += (_, _) => keeper.Stop();
        }
        app.Run();
        return 0;
    }

    static IEnumerable<ToastData> Samples()
    {
        yield return new ToastData { Kind = ToastKind.Connected, Service = Service.Spotify, Label = "Spotify", Title = "Connected", Subtitle = "Your music plays when you drive" };
        yield return new ToastData { Kind = ToastKind.Connected, Service = Service.YtMusic, Label = "YouTube Music", Title = "Connected", Subtitle = "Your music plays when you drive" };
        yield return new ToastData { Kind = ToastKind.NowPlaying, Service = Service.Spotify, Label = "Now playing", Title = "BROKEN AND COLD", Subtitle = "Chyde", Cover = ToastVisual.DemoCover() };
        yield return new ToastData { Kind = ToastKind.NowPlaying, Service = Service.YtMusic, Label = "Now playing · on foot", Title = "Fked Up", Subtitle = "Matway" };
        yield return new ToastData { Kind = ToastKind.Connected, Service = Service.Stream, Label = "Radio stream", Title = "Jacaranda FM", Subtitle = "Plays when you drive" };
        yield return new ToastData { Kind = ToastKind.NowPlaying, Service = Service.Stream, Label = "Now playing · live", Title = "Jacaranda FM", Subtitle = "Radio stream", Cover = ToastVisual.DemoCover() };
        yield return new ToastData { Kind = ToastKind.Volume, Service = Service.Spotify, Label = "Radio volume", Title = "60%", Volume = 0.6, HoldMs = 1800 };
        yield return new ToastData { Kind = ToastKind.Track, Service = Service.Spotify, Label = "Spotify", Title = "BROKEN AND COLD", Subtitle = "Chyde", Cover = ToastVisual.DemoCover(), PositionSec = 42, LengthSec = 187 };
        yield return new ToastData { Kind = ToastKind.Track, Service = Service.Local, Label = "Local Music", Title = "Tennessee Flat Top Box", Subtitle = "Johnny Cash", LengthSec = 0 };
        yield return new ToastData { Kind = ToastKind.Warning, Service = Service.Spotify, Label = "Car radio", Title = "Spotify did not open", Subtitle = "Is it installed and signed in?" };
    }

    static void Render(string dir)
    {
        Directory.CreateDirectory(dir);
        int n = 0;
        foreach (var d in Samples())
        {
            n++;
            IToast Make() => d.Kind == ToastKind.Track ? new TrackCard(d) : new ToastVisual(d);
            var first = Make();
            double[] times = first is ToastVisual tv
                ? new[] { 120, 300, 520, 760, 1100, tv.HoldEnd + 200, tv.HoldEnd + 520, tv.HoldEnd + 800 }
                : new[] { 60, 160, 300, 600, 1500, first.EndMs - 220, first.EndMs - 100 };
            for (int i = 0; i < times.Length; i++)
            {
                // A fresh toast per frame: offline rendering has no layout pass between frames.
                var v = (FrameworkElement)Make();
                ((IToast)v).SetTime(times[i]);
                v.Measure(new Size(ToastVisual.W, ToastVisual.H));
                v.Arrange(new Rect(0, 0, ToastVisual.W, ToastVisual.H));
                v.UpdateLayout();
                var bmp = new RenderTargetBitmap((int)ToastVisual.W, (int)ToastVisual.H, 96, 96, PixelFormats.Pbgra32);
                // A dark, game-like backdrop, so the frame reads as on screen.
                var bg = new DrawingVisual();
                using (var dc = bg.RenderOpen())
                    dc.DrawRectangle(new LinearGradientBrush(Color.FromRgb(0x5A, 0x7D, 0x9A), Color.FromRgb(0x2B, 0x33, 0x2E), 90), null, new Rect(0, 0, ToastVisual.W, ToastVisual.H));
                bmp.Render(bg);
                bmp.Render(v);
                var enc = new PngBitmapEncoder();
                enc.Frames.Add(BitmapFrame.Create(bmp));
                using var f = File.Create(Path.Combine(dir, $"{n}-{d.Kind}-{i}-{(int)times[i]}ms.png"));
                enc.Save(f);
            }
        }
    }

    internal static ToastData StationToast(Station st, StreamSettings cfg) => new()
    {
        Kind = ToastKind.NowPlaying, Service = Service.Stream, Label = $"Station {cfg.Stations.IndexOf(st) + 1} of {cfg.Stations.Count} · live",
        Title = st.Name, Subtitle = "Radio stream", Cover = StreamSettings.LoadLogo(st.LogoPath), HoldMs = 3500,
    };

    /// <summary>The stream's own log: car-radio-stream\stream.log (musicmode.log is musicmode's).</summary>
    static Action<string> StreamLog(StreamSettings s)
    {
        string path = Path.Combine(s.Dir, "stream.log");
        try { Directory.CreateDirectory(s.Dir); File.WriteAllText(path, ""); } catch { }
        var t0 = DateTime.Now;
        return msg => { try { File.AppendAllText(path, $"[{(DateTime.Now - t0).TotalSeconds,8:0.0}] {msg}\r\n"); } catch { } };
    }

    /// <summary>car-radio-stream\spotify.log: what the Spotify keeper did.</summary>
    static Action<string> KeeperLog(string mods)
    {
        string dir = Path.Combine(mods, "car-radio-stream"), path = Path.Combine(dir, "spotify.log");
        try { Directory.CreateDirectory(dir); File.WriteAllText(path, ""); } catch { }
        var t0 = DateTime.Now;
        return msg => { try { File.AppendAllText(path, $"[{(DateTime.Now - t0).TotalSeconds,8:0.0}] {msg}\r\n"); } catch { } };
    }

    internal static void QueueDemo(this ToastWindow w) { foreach (var d in Samples()) w.Show(d); }
}

/// <summary>The click-through, never-focused, topmost window the toasts play in.</summary>
public sealed class ToastWindow : Window
{
    readonly int gamePid;
    readonly Queue<ToastData> queue = new();
    IToast current;
    DateTime started;
    IntPtr hwnd;
    public event Action Idle;

    public ToastWindow(int gamePid)
    {
        this.gamePid = gamePid;
        WindowStyle = WindowStyle.None;
        AllowsTransparency = true;
        Background = Brushes.Transparent;
        Topmost = true;
        ShowInTaskbar = false;
        ShowActivated = false;
        Focusable = false;
        ResizeMode = ResizeMode.NoResize;
        Title = "Car Radio";
        SourceInitialized += (_, _) =>
        {
            hwnd = new WindowInteropHelper(this).Handle;
            long ex = Native.GetWindowLongPtr(hwnd, Native.GWL_EXSTYLE).ToInt64();
            ex |= Native.WS_EX_NOACTIVATE | Native.WS_EX_TRANSPARENT | Native.WS_EX_TOOLWINDOW | Native.WS_EX_LAYERED;
            Native.SetWindowLongPtr(hwnd, Native.GWL_EXSTYLE, new IntPtr(ex));
        };
        // Make the window handle now, hidden, so the first toast shows without a delay.
        new WindowInteropHelper(this).EnsureHandle();

        if (gamePid > 0)
        {
            var alive = new DispatcherTimer { Interval = TimeSpan.FromSeconds(2) };
            alive.Tick += (_, _) => { if (!Native.ProcessAlive(gamePid)) Application.Current.Shutdown(); };
            alive.Start();
        }
    }

    public void Show(ToastData d)
    {
        // The same kind on screen: new content in place (song changes, volume taps).
        if (current != null && current.Data.Kind == d.Kind && d.Kind is ToastKind.NowPlaying or ToastKind.Volume or ToastKind.Track
            && current.CanUpdate(Elapsed))
        {
            current.Update(d, Elapsed);
            return;
        }
        // A newer song or volume makes a waiting one of the same kind stale.
        if (d.Kind is ToastKind.NowPlaying or ToastKind.Volume or ToastKind.Track)
        {
            var keep = queue.Where(q => q.Kind != d.Kind).ToList();
            queue.Clear();
            foreach (var q in keep) queue.Enqueue(q);
        }
        queue.Enqueue(d);
        if (current == null) Next();
    }

    double Elapsed => (DateTime.UtcNow - started).TotalMilliseconds;

    void Next()
    {
        if (queue.Count == 0)
        {
            current = null;
            CompositionTarget.Rendering -= OnFrame;
            Hide();
            Idle?.Invoke();
            return;
        }
        var next = queue.Dequeue();
        current = next.Kind == ToastKind.Track ? new TrackCard(next) : new ToastVisual(next);
        Content = current;
        Place();
        started = DateTime.UtcNow;
        current.SetTime(0);
        if (!IsVisible) base.Show();
        Native.SetWindowPos(hwnd, Native.HWND_TOPMOST, 0, 0, 0, 0, Native.SWP_NOMOVE | Native.SWP_NOSIZE | Native.SWP_NOACTIVATE);
        CompositionTarget.Rendering -= OnFrame;
        CompositionTarget.Rendering += OnFrame;
    }

    void OnFrame(object s, EventArgs e)
    {
        if (current == null) return;
        double t = Elapsed;
        current.SetTime(t);
        if (t >= current.EndMs) Next();
    }

    /// <summary>Top centre of the game's monitor (the bottom has the subtitles), sized to it.</summary>
    void Place()
    {
        IntPtr game = gamePid > 0 ? Native.MainWindowOf(gamePid) : IntPtr.Zero;
        var mon = game != IntPtr.Zero ? Native.MonitorFromWindow(game, 2) : Native.MonitorFromPoint(new Native.POINT(), 1);
        var mi = new Native.MONITORINFO { cbSize = Marshal.SizeOf<Native.MONITORINFO>() };
        Native.GetMonitorInfo(mon, ref mi);
        var r = mi.rcMonitor;
        int monW = r.Right - r.Left, monH = r.Bottom - r.Top;
        Native.GetDpiForMonitor(mon, 0, out uint dpiX, out _);
        double dpi = dpiX == 0 ? 96 : dpiX;
        double s = 0.7 * Math.Clamp(monH / 1080.0, 0.75, 2.4);   // physical px per toast unit (70% of full size)
        int wPx = (int)(ToastVisual.W * s), hPx = (int)(ToastVisual.H * s);
        int x = r.Left + (monW - wPx) / 2, y = r.Top + (int)(monH * 0.02);
        double toDip = 96.0 / dpi;
        ((FrameworkElement)current).LayoutTransform = new ScaleTransform(s * toDip, s * toDip);
        Width = wPx * toDip; Height = hPx * toDip;
        Native.SetWindowPos(hwnd, Native.HWND_TOPMOST, x, y, wPx, hPx, Native.SWP_NOACTIVATE);
    }
}

static class Native
{
    public const int GWL_EXSTYLE = -20;
    public const long WS_EX_NOACTIVATE = 0x08000000, WS_EX_TRANSPARENT = 0x20, WS_EX_TOOLWINDOW = 0x80, WS_EX_LAYERED = 0x80000;
    public static readonly IntPtr HWND_TOPMOST = new(-1);
    public const uint SWP_NOSIZE = 1, SWP_NOMOVE = 2, SWP_NOACTIVATE = 0x10;

    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] public struct MONITORINFO { public int cbSize; public RECT rcMonitor, rcWork; public uint dwFlags; }

    [DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW")] public static extern IntPtr GetWindowLongPtr(IntPtr h, int i);
    [DllImport("user32.dll", EntryPoint = "SetWindowLongPtrW")] public static extern IntPtr SetWindowLongPtr(IntPtr h, int i, IntPtr v);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")] public static extern IntPtr MonitorFromWindow(IntPtr h, uint flags);
    [DllImport("user32.dll")] public static extern IntPtr MonitorFromPoint(POINT p, uint flags);
    [DllImport("user32.dll")] public static extern bool GetMonitorInfo(IntPtr m, ref MONITORINFO mi);
    [DllImport("shcore.dll")] public static extern int GetDpiForMonitor(IntPtr m, int type, out uint x, out uint y);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr l);
    delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, uint pid);
    [DllImport("kernel32.dll")] static extern bool GetExitCodeProcess(IntPtr h, out uint code);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);

    /// <summary>The game's biggest visible window.</summary>
    public static IntPtr MainWindowOf(int pid)
    {
        IntPtr best = IntPtr.Zero; long area = 0;
        EnumWindows((h, _) =>
        {
            GetWindowThreadProcessId(h, out uint p);
            if (p == pid && IsWindowVisible(h) && GetWindowRect(h, out var r))
            {
                long a = (long)(r.Right - r.Left) * (r.Bottom - r.Top);
                if (a > area) { area = a; best = h; }
            }
            return true;
        }, IntPtr.Zero);
        return best;
    }

    public static bool ProcessAlive(int pid)
    {
        IntPtr h = OpenProcess(0x1000 /* QUERY_LIMITED_INFORMATION */, false, (uint)pid);
        if (h == IntPtr.Zero) return false;
        try { return GetExitCodeProcess(h, out uint code) && code == 259 /* STILL_ACTIVE */; }
        finally { CloseHandle(h); }
    }
}
