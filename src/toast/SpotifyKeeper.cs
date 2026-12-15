using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Threading;
using Windows.Media.Control;

namespace CarRadioToast;

/// <summary>
/// Radio-wheel mode with Spotify: GTA6 Custom Radio pauses Spotify when the car radio turns off,
/// which the game does when you get out. A game station keeps going meanwhile, so Spotify should
/// too: when the wheel mod pauses it right after "car radio off", this mutes Spotify's sound and
/// plays it again; "car radio on" unmutes it. The wheel mod's own radio.log says what it does.
/// Paused while you were out anyway (later than that, or during a mission, a cutscene, near a
/// radio): back in the car on Custom, this presses play if the wheel mod doesn't.
/// Spotify is never left muted: the game closing (or the next start, after a crash) unmutes it,
/// and pauses it if it was only playing because of this.
/// </summary>
public sealed class SpotifyKeeper
{
    readonly string[] candidates;
    readonly string flag;
    readonly Action<string> log;
    readonly DispatcherTimer timer;
    string path;
    long pos = -1;
    string partial = "";
    bool spotifySource, away, gamePaused, kept, busy, radioOff, onCustom, pausedOut;
    int tries;
    DateTime awayAt;

    // Spotify paused this soon after "car radio off" is the wheel mod's pause, not yours.
    static readonly TimeSpan Window = TimeSpan.FromSeconds(8);

    /// <summary>Every line of the wheel mod's log, without its time; live = written after this started.</summary>
    public event Action<string, bool> Line;

    public SpotifyKeeper(string gameDir, string mods, Action<string> log)
    {
        this.log = log;
        flag = Path.Combine(mods, "car-radio-spotify-muted");
        candidates = new[]
        {
            Path.Combine(gameDir, "plugins", "gta6-custom-radio", "radio.log"),
            Path.Combine(gameDir, "bin", "plugins", "gta6-custom-radio", "radio.log"),
        };
        // Left muted by a crash: give Spotify its sound back first.
        if (File.Exists(flag)) { Mute(false); TryDelete(flag); log("spotify: unmuted (left muted last time)"); }
        timer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(250) };
        timer.Tick += (_, _) => Poll();
    }

    public void Start() { Poll(); timer.Start(); }

    public void Stop()
    {
        timer.Stop();
        if (!kept) return;
        kept = false;
        Mute(false);
        TryDelete(flag);
        // It only plays because of this: don't leave it playing aloud after the game.
        // Off the UI thread: the app is closing and this must finish first.
        Task.Run(() => RunMedia(s => s.TryPauseAsync().AsTask())).Wait(2000);
        log("spotify: game closed: unmuted and paused");
    }

    void Poll()
    {
        if (path == null || !File.Exists(path))
        {
            path = candidates.Where(File.Exists).OrderByDescending(File.GetLastWriteTimeUtc).FirstOrDefault();
            if (path == null) return;
            pos = -1;
            log($"spotify: following {path}");
        }
        string text;
        try
        {
            using var f = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
            bool first = pos < 0;
            if (pos < 0 || f.Length < pos) { pos = 0; partial = ""; }   // new file (the mod starts a new log each game)
            if (f.Length == pos) return;
            f.Position = pos;
            var buf = new byte[f.Length - pos];
            int n = f.Read(buf, 0, buf.Length);
            pos += n;
            text = partial + Encoding.UTF8.GetString(buf, 0, n);
            int cut = text.LastIndexOf('\n');
            partial = cut < 0 ? text : text[(cut + 1)..];
            text = cut < 0 ? "" : text[..cut];
            // What is in the log already only sets the state: it happened before this started.
            foreach (var raw in text.Split('\n'))
            {
                string line = raw.TrimEnd('\r');
                Read(line, act: !first);
                int b = line.IndexOf("] ");
                Line?.Invoke(b >= 0 ? line[(b + 2)..] : line, !first);
            }
        }
        catch { }
    }

    void Read(string line, bool act)
    {
        int b = line.IndexOf("] ");
        string m = b >= 0 ? line[(b + 2)..] : line;

        if (m.StartsWith("custom-radio: [Spotify]") || m.Contains("starts on its last source: Spotify")) spotifySource = true;
        else if (m.StartsWith("custom-radio: [")) spotifySource = false;     // a song from another source
        else if (m.StartsWith("custom-radio: game paused")) gamePaused = true;
        else if (m.StartsWith("custom-radio: game resumed")) gamePaused = false;
        else if (m.StartsWith("custom-radio: game radio station "))
        {
            // "... F60CF1EA = Custom (...)": Custom; another station: not; 00000000 is a moment between.
            if (m.Contains(" = Custom")) onCustom = true;
            else if (!m.StartsWith("custom-radio: game radio station 00000000")) onCustom = false;
        }
        else if (m.StartsWith("media: Spotify reports playing")) pausedOut = false;
        else if (m.StartsWith("custom-radio: car radio off"))
        {
            radioOff = true;
            away = spotifySource;
            awayAt = DateTime.Now;
            tries = 0;
        }
        else if (m.StartsWith("custom-radio: car radio on"))
        {
            away = false;
            radioOff = false;
            // Paused while you were out, and nothing played it since: play it, unless the wheel
            // mod does so itself in a moment.
            if (pausedOut && act && spotifySource && onCustom) ResumeSoon();
            pausedOut = false;
            if (kept && act)
            {
                kept = false;
                Mute(false);
                TryDelete(flag);
                log("spotify: car radio on: unmuted");
            }
        }
        else if (m.StartsWith("media: Spotify reports paused") && radioOff)
        {
            pausedOut = true;
            if (!act || !away || gamePaused || busy) return;
            // Your own pause long after leaving the car is left alone; so is the pause menu's.
            if (!kept && DateTime.Now - awayAt > Window) return;
            // If the wheel mod keeps pausing it, it wins: no tug of war.
            if (++tries > 3) { log("spotify: paused again and again: left paused"); away = false; return; }
            KeepPlaying();
        }
    }

    async void ResumeSoon()
    {
        await Task.Delay(1500);
        if (radioOff || !onCustom || !spotifySource) return;      // out again, or tuned away
        bool ok = await RunMedia(async s =>
        {
            if (s.GetPlaybackInfo().PlaybackStatus != GlobalSystemMediaTransportControlsSessionPlaybackStatus.Paused) return false;
            return await s.TryPlayAsync();
        });
        if (ok) log("spotify: back in the car: Spotify was paused while you were out: playing it");
    }

    async void KeepPlaying()
    {
        busy = true;
        try
        {
            if (!Mute(true)) { log($"spotify: no Spotify app sound to mute (web player?): left paused {LastError}"); away = false; return; }
            try { File.WriteAllText(flag, ""); } catch { }
            kept = true;
            bool ok = await RunMedia(s => s.TryPlayAsync().AsTask());
            log(ok ? "spotify: out of the car: keeps playing, muted" : "spotify: could not play it again");
        }
        finally { busy = false; }
    }

    static async Task<bool> RunMedia(Func<GlobalSystemMediaTransportControlsSession, Task<bool>> f)
    {
        try
        {
            var mgr = await GlobalSystemMediaTransportControlsSessionManager.RequestAsync();
            var s = mgr.GetSessions().FirstOrDefault(x => x.SourceAppUserModelId.Contains("Spotify", StringComparison.OrdinalIgnoreCase));
            return s != null && await f(s);
        }
        catch { return false; }
    }

    static void TryDelete(string p) { try { File.Delete(p); } catch { } }

    /// <summary>Silences (all channels at 0) or restores (all at 1, Windows' default) every sound
    /// session of the Spotify app, on every output device.</summary>
    internal static string LastError = "";

    internal static bool Mute(bool mute)
    {
        var pids = Process.GetProcessesByName("Spotify").Select(p => (uint)p.Id).ToHashSet();
        if (pids.Count == 0) return false;
        bool any = false;
        try
        {
            var en = (CoreAudio.IMMDeviceEnumerator)new CoreAudio.MMDeviceEnumerator();
            en.EnumAudioEndpoints(0 /* render */, 1 /* active */, out var devs);
            devs.GetCount(out uint nd);
            for (uint d = 0; d < nd; d++)
            {
                devs.Item(d, out var dev);
                var iid = typeof(CoreAudio.IAudioSessionManager2).GUID;
                dev.Activate(ref iid, 23 /* CLSCTX_ALL */, IntPtr.Zero, out object o);
                ((CoreAudio.IAudioSessionManager2)o).GetSessionEnumerator(out var sessions);
                sessions.GetCount(out int ns);
                for (int i = 0; i < ns; i++)
                {
                    sessions.GetSession(i, out var ctl);
                    if (((CoreAudio.IAudioSessionControl2)ctl).GetProcessId(out uint pid) != 0 || !pids.Contains(pid)) continue;
                    // Its channel levels, not its volume: the volume is yours (and the wheel mod's).
                    var ch = (CoreAudio.IChannelAudioVolume)ctl;
                    if (ch.GetChannelCount(out uint n) != 0 || n == 0) continue;
                    var ctx = Guid.Empty;
                    var levels = Enumerable.Repeat(mute ? 0f : 1f, (int)n).ToArray();
                    if (ch.SetAllVolumes(n, levels, ref ctx) == 0) any = true;
                }
            }
        }
        catch (Exception e) { LastError = e.GetType().Name + ": " + e.Message; }
        return any;
    }
}

/// <summary>Just enough of Windows' Core Audio to mute one app (method order = the COM tables).</summary>
static class CoreAudio
{
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] public class MMDeviceEnumerator { }

    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IMMDeviceEnumerator
    {
        [PreserveSig] int EnumAudioEndpoints(int flow, int mask, out IMMDeviceCollection devices);
    }

    [ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IMMDeviceCollection
    {
        [PreserveSig] int GetCount(out uint count);
        [PreserveSig] int Item(uint i, out IMMDevice device);
    }

    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IMMDevice
    {
        [PreserveSig] int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o);
    }

    [ComImport, Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IAudioSessionManager2
    {
        [PreserveSig] int GetAudioSessionControl(IntPtr guid, int flags, out IntPtr ctl);
        [PreserveSig] int GetSimpleAudioVolume(IntPtr guid, int flags, out IntPtr vol);
        [PreserveSig] int GetSessionEnumerator(out IAudioSessionEnumerator e);
    }

    [ComImport, Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IAudioSessionEnumerator
    {
        [PreserveSig] int GetCount(out int count);
        [PreserveSig] int GetSession(int i, [MarshalAs(UnmanagedType.IUnknown)] out object session);
    }

    [ComImport, Guid("BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IAudioSessionControl2
    {
        [PreserveSig] int GetState(out int state);
        [PreserveSig] int GetDisplayName(out IntPtr name);
        [PreserveSig] int SetDisplayName(IntPtr name, IntPtr ctx);
        [PreserveSig] int GetIconPath(out IntPtr path);
        [PreserveSig] int SetIconPath(IntPtr path, IntPtr ctx);
        [PreserveSig] int GetGroupingParam(out Guid g);
        [PreserveSig] int SetGroupingParam(IntPtr g, IntPtr ctx);
        [PreserveSig] int RegisterAudioSessionNotification(IntPtr n);
        [PreserveSig] int UnregisterAudioSessionNotification(IntPtr n);
        [PreserveSig] int GetSessionIdentifier(out IntPtr id);
        [PreserveSig] int GetSessionInstanceIdentifier(out IntPtr id);
        [PreserveSig] int GetProcessId(out uint pid);
    }

    [ComImport, Guid("1C158861-B533-4B30-B1CF-E853E51C59B8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IChannelAudioVolume
    {
        [PreserveSig] int GetChannelCount(out uint count);
        [PreserveSig] int SetChannelVolume(uint i, float level, ref Guid ctx);
        [PreserveSig] int GetChannelVolume(uint i, out float level);
        [PreserveSig] int SetAllVolumes(uint count, [MarshalAs(UnmanagedType.LPArray)] float[] levels, ref Guid ctx);
        [PreserveSig] int GetAllVolumes(uint count, [MarshalAs(UnmanagedType.LPArray)] float[] levels);
    }
}
