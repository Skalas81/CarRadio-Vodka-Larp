using System.Text.RegularExpressions;

namespace CarRadioToast;

/// <summary>
/// Radio wheel: Car Radio's song card in place of GTA6 Custom Radio's own. Each new song on
/// Custom (the wheel mod's log says "custom-radio: [Source] Artist - Title") shows the card,
/// while the car radio is on and tuned to Custom, so a skip shows the new song at once. Spotify's
/// cover and position come from Windows' media session; other sources show the song alone.
/// </summary>
public sealed class WheelSongCard
{
    readonly ToastWindow win;
    readonly MediaInfo media = new();
    readonly Action<string> log;
    bool radioOn, onCustom;
    string lastSong;
    int shown;
    static readonly Regex Song = new(@"^custom-radio: \[(?<src>[^\]]+)\] (?<song>.+)$");

    public WheelSongCard(SpotifyKeeper radioLog, ToastWindow win, Action<string> log)
    {
        this.win = win; this.log = log;
        radioLog.Line += Read;
    }

    void Read(string m, bool live)
    {
        if (m.StartsWith("custom-radio: car radio on")) radioOn = true;
        else if (m.StartsWith("custom-radio: car radio off")) radioOn = false;
        else if (m.StartsWith("custom-radio: game radio station "))
        {
            bool now = m.Contains("= Custom");
            // Tuning to Custom shows what plays on it.
            if (now && !onCustom && live && radioOn && lastSong != null) { onCustom = true; Show(lastSong, force: true); return; }
            onCustom = now;
        }
        else if (Song.Match(m) is { Success: true } s)
        {
            string key = s.Groups["src"].Value + "|" + s.Groups["song"].Value;
            bool fresh = key != lastSong;
            lastSong = key;
            if (live && fresh && radioOn && onCustom) Show(key, force: false);
        }
    }

    async void Show(string key, bool force)
    {
        int me = ++shown;
        var parts = key.Split('|', 2);
        string src = parts[0], song = parts[1];
        // "Artist - Title": the artist can't hold " - " but a title can.
        int dash = song.IndexOf(" - ", StringComparison.Ordinal);
        string artist = dash > 0 ? song[..dash] : "", title = dash > 0 ? song[(dash + 3)..] : song;
        bool spotify = src.Equals("Spotify", StringComparison.OrdinalIgnoreCase);
        var d = new ToastData
        {
            Kind = ToastKind.Track, Service = spotify ? Service.Spotify : Service.Local,
            Label = src, Title = title, Subtitle = artist, HoldMs = 4000,
        };
        if (spotify && await media.Now(Service.Spotify, title) is SongInfo info)
        {
            if (me != shown) return;     // a newer song came meanwhile
            d.Cover = info.Cover;
            if (!string.IsNullOrEmpty(info.Title)) { d.Title = info.Title; d.Subtitle = info.Artist; }
            d.LengthSec = info.LengthSec; d.PositionSec = info.PositionSec;
        }
        win.Show(d);
        log($"card: {src}: {artist} - {title}");
    }
}
