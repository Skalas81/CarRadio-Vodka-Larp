using System.IO;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using Windows.Media.Control;

namespace CarRadioToast;

public sealed class SongInfo
{
    public string Title, Artist;
    public ImageSource Cover;
    public double PositionSec, LengthSec;
}

/// <summary>
/// The song and its cover from Windows' media sessions: Spotify's app, or the browser the
/// radio plays YouTube Music in. Read-only: it never presses play or pause.
/// </summary>
public sealed class MediaInfo
{
    GlobalSystemMediaTransportControlsSessionManager mgr;
    string preferredApp;

    /// <summary>The app id the radio said it plays in ("player: playing (...)").</summary>
    public void PreferApp(string appId) => preferredApp = appId;

    public async Task<SongInfo> Now(Service svc, string titleHint)
    {
        try
        {
            mgr ??= await GlobalSystemMediaTransportControlsSessionManager.RequestAsync();
            var sessions = mgr.GetSessions();
            GlobalSystemMediaTransportControlsSession pick = null;
            if (preferredApp != null)
                pick = sessions.FirstOrDefault(s => s.SourceAppUserModelId.Equals(preferredApp, StringComparison.OrdinalIgnoreCase));
            pick ??= svc == Service.Spotify
                ? sessions.FirstOrDefault(s => s.SourceAppUserModelId.Contains("Spotify", StringComparison.OrdinalIgnoreCase))
                : sessions.FirstOrDefault(s => IsBrowser(s.SourceAppUserModelId));
            if (pick == null) return null;

            var props = await pick.TryGetMediaPropertiesAsync();
            // Right after a song change the session can still have the last one: wait a moment.
            for (int i = 0; i < 6 && !string.IsNullOrEmpty(titleHint) && props != null
                 && !props.Title.Contains(titleHint, StringComparison.OrdinalIgnoreCase)
                 && !titleHint.Contains(props.Title, StringComparison.OrdinalIgnoreCase); i++)
            {
                await Task.Delay(250);
                props = await pick.TryGetMediaPropertiesAsync();
            }
            if (props == null) return null;
            var info = new SongInfo { Title = props.Title, Artist = props.Artist };
            try
            {
                var tl = pick.GetTimelineProperties();
                info.LengthSec = (tl.EndTime - tl.StartTime).TotalSeconds;
                info.PositionSec = (tl.Position - tl.StartTime).TotalSeconds;
                // The position is as of LastUpdatedTime: add what has played since, while playing.
                if (pick.GetPlaybackInfo().PlaybackStatus == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing)
                    info.PositionSec += Math.Max(0, (DateTimeOffset.Now - tl.LastUpdatedTime).TotalSeconds);
            }
            catch { }
            if (props.Thumbnail != null)
            {
                using var ras = await props.Thumbnail.OpenReadAsync();
                using var s = ras.AsStreamForRead();
                var ms = new MemoryStream();
                await s.CopyToAsync(ms);
                ms.Position = 0;
                var bmp = new BitmapImage();
                bmp.BeginInit();
                bmp.CacheOption = BitmapCacheOption.OnLoad;
                bmp.StreamSource = ms;
                bmp.EndInit();
                bmp.Freeze();
                info.Cover = bmp;
            }
            return info;
        }
        catch
        {
            return null;
        }
    }

    static bool IsBrowser(string id) =>
        id.Contains("Brave", StringComparison.OrdinalIgnoreCase) || id.Contains("Chrome", StringComparison.OrdinalIgnoreCase)
        || id.Contains("Edge", StringComparison.OrdinalIgnoreCase);
}
