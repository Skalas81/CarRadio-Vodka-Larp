using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Net;
using System.Text;
using System.Text.RegularExpressions;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

namespace CarRadioToast;

/// <summary>One radio station: its name, stream link and logo (car-radio-stream\logos\&lt;key&gt;.png).</summary>
public sealed class Station
{
    public string Name, Url, LogoPath;

    /// <summary>The logo's file name: the first 12 hex digits of the SHA-1 of the link (Car Radio's too).</summary>
    public static string Key(string url) =>
        Convert.ToHexString(System.Security.Cryptography.SHA1.HashData(Encoding.UTF8.GetBytes(url.Trim()))).Substring(0, 12).ToLowerInvariant();
}

/// <summary>
/// Radio stations as Car Radio's music (Car Radio: Music from > Radio stream). The list is
/// car-radio-stream\stations.txt (name TAB link TAB where the logo came from), the logos are in
/// car-radio-stream\logos; musicmode.ini has radio_source = stream and radio_mode. The station
/// playing is remembered in car-radio-stream\current.txt.
/// </summary>
public sealed class StreamSettings
{
    public string Mods;
    public double Volume = 0.5, FadeMs = 1500, DelayMs = 1200;
    public readonly List<Station> Stations = new();
    public string NextKey = "PGDN", PrevKey = "PGUP", NextButton = "UP";
    int current;

    public string Dir => Path.Combine(Mods, "car-radio-stream");
    public Station Now => Stations[current];
    public string Url => Now.Url;
    public string Name => Now.Name;
    public string LogoPath => Now.LogoPath;
    public int Index => current;

    public static StreamSettings Load(string mods)
    {
        var v = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        try
        {
            foreach (var line in File.ReadLines(Path.Combine(mods, "musicmode.ini")))
            {
                var m = Regex.Match(line.Split(';')[0], @"^\s*([A-Za-z_]+)\s*=\s*(.*?)\s*$");
                if (m.Success) v[m.Groups[1].Value] = m.Groups[2].Value;
            }
        }
        catch { return null; }
        if (!v.TryGetValue("radio_source", out var src) || !src.Equals("stream", StringComparison.OrdinalIgnoreCase)) return null;
        var s = new StreamSettings { Mods = mods };
        s.ReadStations();
        // Before the list (Car Radio 1.1.0): one station in musicmode.ini, its logo as logo.png.
        if (s.Stations.Count == 0 && v.TryGetValue("stream_url", out var url) && IsLink(url))
        {
            var old = Path.Combine(s.Dir, "logo.png");
            s.Stations.Add(new Station { Url = url, Name = v.TryGetValue("stream_name", out var n) && n.Length > 0 ? n : new Uri(url).Host, LogoPath = File.Exists(old) ? old : null });
        }
        if (s.Stations.Count == 0) return null;
        double D(string k, double def) => v.TryGetValue(k, out var t) && double.TryParse(t, NumberStyles.Float, CultureInfo.InvariantCulture, out var d) ? d : def;
        s.Volume = Math.Clamp(D("car_volume", 0.5), 0, 1);
        s.FadeMs = Math.Clamp(D("car_fade_ms", 1500), 0, 10000);
        s.DelayMs = Math.Clamp(D("car_delay_ms", 1200), 0, 10000);
        if (v.TryGetValue("stream_next_key", out var nk)) s.NextKey = nk;
        if (v.TryGetValue("stream_prev_key", out var pk)) s.PrevKey = pk;
        if (v.TryGetValue("stream_next_button", out var nb)) s.NextButton = nb;
        try { if (int.TryParse(File.ReadAllText(Path.Combine(s.Dir, "current.txt")).Trim(), out int c)) s.current = Math.Clamp(c, 0, s.Stations.Count - 1); } catch { }
        return s;
    }

    static bool IsLink(string u) => Regex.IsMatch(u ?? "", @"^https?://\S+$", RegexOptions.IgnoreCase);

    void ReadStations()
    {
        var file = Path.Combine(Dir, "stations.txt");
        if (!File.Exists(file)) return;
        foreach (var line in File.ReadLines(file))
        {
            if (line.Length == 0 || line[0] == '#') continue;
            var f = line.Split('\t');
            if (f.Length < 2 || !IsLink(f[1].Trim())) continue;
            var url = f[1].Trim();
            var logo = Path.Combine(Dir, "logos", Station.Key(url) + ".png");
            Stations.Add(new Station { Name = f[0].Trim().Length > 0 ? f[0].Trim() : new Uri(url).Host, Url = url, LogoPath = File.Exists(logo) ? logo : null });
        }
    }

    /// <summary>Moves to the next (+1) or previous (-1) station and remembers it.</summary>
    public void Step(int by)
    {
        current = ((current + by) % Stations.Count + Stations.Count) % Stations.Count;
        try { File.WriteAllText(Path.Combine(Dir, "current.txt"), current.ToString()); } catch { }
    }

    public ImageSource Logo() => LoadLogo(LogoPath);

    public static ImageSource LoadLogo(string path)
    {
        if (path == null) return null;
        try
        {
            var b = new BitmapImage();
            b.BeginInit();
            b.CacheOption = BitmapCacheOption.OnLoad;
            b.UriSource = new Uri(path);
            b.EndInit();
            b.Freeze();
            return b;
        }
        catch { return null; }
    }
}

/// <summary>
/// "On the radio wheel": the stream plays in a hidden browser window of its own (its own profile,
/// beside this). GTA6 Custom Radio, with spotify_player = browser, steers that window's media
/// session as Custom's Spotify source: it presses play when you tune to Custom, pause when you tune
/// away or get out, and sets its volume. The page reconnects on play, so it is always live.
/// </summary>
public sealed class WheelStreamPlayer
{
    readonly StreamSettings cfg;
    readonly Action<string> log;
    Process browser;

    public WheelStreamPlayer(StreamSettings cfg, Action<string> log) { this.cfg = cfg; this.log = log; }

    public void Start()
    {
        try
        {
            Directory.CreateDirectory(cfg.Dir);
            string page = Path.Combine(cfg.Dir, "player.html");
            File.WriteAllText(page, Page(), new UTF8Encoding(false));
            string exe = FindBrowser();
            if (exe == null) { log("Car radio: no Brave, Chrome or Edge found for the radio stream"); return; }
            string profile = Path.Combine(cfg.Dir, "player-profile");
            StopLeftovers();
            var psi = new ProcessStartInfo(exe) { UseShellExecute = false };
            foreach (var a in new[] {
                "--user-data-dir=" + profile, "--no-first-run", "--no-default-browser-check",
                "--autoplay-policy=no-user-gesture-required", "--disable-background-media-suspend",
                "--disable-backgrounding-occluded-windows", "--disable-renderer-backgrounding",
                "--window-position=-32000,-32000", "--window-size=320,240",
                "--app=" + new Uri(page).AbsoluteUri })
                psi.ArgumentList.Add(a);
            browser = Process.Start(psi);
            File.WriteAllText(PidFile, $"{browser.Id} {browser.StartTime.ToUniversalTime().Ticks}");
            log($"stream: wheel player started ({Path.GetFileName(exe)}): {cfg.Url}");
        }
        catch (Exception e) { log("stream: wheel player did not start: " + e.Message); }
    }

    public void Stop()
    {
        try { if (browser is { HasExited: false }) browser.Kill(entireProcessTree: true); } catch { }
        try { File.Delete(PidFile); } catch { }
    }

    // The player's browser is remembered in player.pid, so one left over from a game that crashed
    // (it holds the profile) is closed before the next starts.
    string PidFile => Path.Combine(cfg.Dir, "player.pid");

    void StopLeftovers()
    {
        try
        {
            if (!File.Exists(PidFile)) return;
            var parts = File.ReadAllText(PidFile).Split(' ');
            File.Delete(PidFile);
            if (parts.Length < 2 || !int.TryParse(parts[0], out int pid) || !long.TryParse(parts[1], out long started)) return;
            var p = Process.GetProcessById(pid);
            // The same process, not a new one that got its number.
            if (p.StartTime.ToUniversalTime().Ticks == started) p.Kill(entireProcessTree: true);
        }
        catch { }
    }

    static string FindBrowser()
    {
        var roots = new[] { Environment.GetEnvironmentVariable("LOCALAPPDATA"), Environment.GetEnvironmentVariable("ProgramFiles"), Environment.GetEnvironmentVariable("ProgramFiles(x86)") };
        foreach (var (dir, exe) in new[] { (@"BraveSoftware\Brave-Browser", "brave.exe"), (@"Google\Chrome", "chrome.exe"), (@"Microsoft\Edge", "msedge.exe") })
            foreach (var r in roots)
            {
                if (string.IsNullOrEmpty(r)) continue;
                var p = Path.Combine(r, dir, "Application", exe);
                if (File.Exists(p)) return p;
            }
        return null;
    }

    static string Js(string s) => "\"" + (s ?? "").Replace("\\", "\\\\").Replace("\"", "\\\"").Replace("<", "\\u003c").Replace("\r", "").Replace("\n", " ") + "\"";

    string Page()
    {
        string Art(Station st) => st.LogoPath != null ? "data:image/png;base64," + Convert.ToBase64String(File.ReadAllBytes(st.LogoPath)) : "";
        string list = string.Join(",\n", cfg.Stations.Select(st => $"  {{ name: {Js(st.Name)}, url: {Js(st.Url)}, art: {Js(Art(st))} }}"));
        return $$"""
            <!doctype html>
            <html><head><meta charset="utf-8"><title>{{WebUtility.HtmlEncode(cfg.Name)}}</title></head>
            <body style="background:#111;color:#eee;font:14px Segoe UI">
            <audio id="a" preload="none"></audio>
            <script>
            // Car Radio's stream player. The radio wheel presses play and pause through Windows' media
            // controls; its next / previous song buttons change the station.
            const stations = [
            {{list}}
            ];
            let i = {{cfg.Index}};
            const a = document.getElementById('a');
            const ms = navigator.mediaSession;
            let want = false;
            function show() {
                const s = stations[i];
                document.title = s.name;
                ms.metadata = new MediaMetadata({ title: s.name, artist: 'Live radio', album: s.name,
                    artwork: s.art ? [{ src: s.art, sizes: '256x256', type: 'image/png' }] : [] });
            }
            function live() { want = true; a.src = stations[i].url; a.play().catch(() => {}); ms.playbackState = 'playing'; }
            function hold() { want = false; a.pause(); ms.playbackState = 'paused'; }
            function step(by) {
                i = (i + by + stations.length) % stations.length;
                show();
                // Paused: only the name and logo change (a new source would end the media session);
                // play tunes in to it.
                if (want) live();
            }
            show();
            // Start once, nearly silent, so Windows has a media session the wheel can find (muted media
            // gets none); then wait, paused, for the wheel to press play.
            a.volume = 0.01; a.src = stations[i].url;
            a.play().then(() => setTimeout(() => { if (!want) { a.pause(); ms.playbackState = 'paused'; } a.volume = 1; }, 1500))
                    .catch(() => { a.volume = 1; });
            ms.setActionHandler('play', live);
            ms.setActionHandler('pause', hold);
            ms.setActionHandler('stop', hold);
            // One station: next / previous tune in again. More: they change the station.
            ms.setActionHandler('nexttrack', () => stations.length > 1 ? step(1) : (want && live()));
            ms.setActionHandler('previoustrack', () => stations.length > 1 ? step(-1) : (want && live()));
            a.addEventListener('error', () => { if (want) setTimeout(() => { if (want) live(); }, 3000); });
            a.addEventListener('ended', () => { if (want) live(); });
            </script></body></html>
            """;
    }
}

/// <summary>
/// On the wheel the browser changes station; this watches its media session (Windows' media
/// controls) and shows the station with its logo when it changes.
/// </summary>
public sealed class WheelStationWatcher
{
    readonly StreamSettings cfg;
    readonly Action<Station> changed;
    Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager mgr;
    string last;
    bool busy;

    public WheelStationWatcher(StreamSettings cfg, Action<Station> changed)
    {
        this.cfg = cfg;
        this.changed = changed;
        var t = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
        t.Tick += async (_, _) => await Poll();
        if (cfg.Stations.Count > 1) t.Start();
    }

    async Task Poll()
    {
        if (busy) return;
        busy = true;
        try
        {
            mgr ??= await Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager.RequestAsync();
            var s = mgr.GetSessions().FirstOrDefault(x => x.SourceAppUserModelId.Contains("player.html", StringComparison.OrdinalIgnoreCase)
                                                         || x.SourceAppUserModelId.Contains("playerprof", StringComparison.OrdinalIgnoreCase));
            if (s == null) return;
            var p = await s.TryGetMediaPropertiesAsync();
            string title = p?.Title;
            if (string.IsNullOrEmpty(title)) return;
            if (last != null && title != last)
            {
                var st = cfg.Stations.FirstOrDefault(x => x.Name == title);
                if (st != null) changed(st);
            }
            last = title;
        }
        catch { }
        finally { busy = false; }
    }
}
