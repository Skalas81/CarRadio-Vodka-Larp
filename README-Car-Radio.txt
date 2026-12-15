CAR RADIO for LarpCity and VODKA  (version 2.0.1)
=================================================

Your own music as a station on the game's radio wheel: Custom. Get in a car,
open the radio wheel, pick Custom: your playlist, Spotify or your favourite
internet radio stations play through the car like the game's own stations.
Works with YouTube Music / YouTube, Spotify, or radio stream links.

The radio wheel comes from GTA6 Custom Radio by kunaiss (a separate mod, not part
of Car Radio: github.com/kunaiss/GTA-6-Custom-Radio-Station), which runs on the
VISE loader by letilav0 (github.com/letilav0/VISE). Car Radio sets them up for you.

NEW IN 2.0: Car Radio plays only on the radio wheel. "Whenever I drive" is gone,
and with it the drive-detecting mod (musicmode.dll): updating removes it.

INSTALL
-------
1. Close the game.
2. Unzip this anywhere and double-click  Install Car Radio.cmd .
   It finds your game folder (or asks you to pick it): LarpCity: the folder with
   series-x.cmd in it; LarpCity Neo: the LarpNeo folder; VODKA: the folder with
   vodka.exe. Then it opens Car Radio.
3. The first time, press  Set up wheel  in Car Radio: it downloads GTA6 Custom
   Radio's latest release (about 18 MB) into car-radio-wheel beside the game, and
   its installer puts it beside vodka.exe (LarpCity: in bin) with the VISE loader.
   A window shows each step. VISE's keyboard plugin (vise-mnk) is switched off
   after, as the game reads the keyboard itself.
4. Choose your music, paste a playlist link (or add stations) and press Save.
5. In the game: get in a car, open the radio wheel and pick Custom. Switch
   Custom's source with Page Down (X on Xbox, Square on PlayStation) while the
   wheel is open: "Car Radio" for YouTube, "Spotify" for Spotify and stations.

Next time: start the game as usual. LarpCity: Car Radio.cmd, series-x.cmd /
series-s.cmd or LarpNeo.exe. VODKA: vodka-launcher.exe or play.ps1 (Car Radio's
"Save & open launcher" opens it). Car Radio lives in the game's mods folder.

Updating: run the new Install Car Radio.cmd. Your settings are kept.
Game updates: update-from-old-folder.cmd brings the mods folder along.

VODKA: do not set LARP_NO_MODS=1 (it turns mod loading off). VODKA's launcher can
switch VISE off (it renames xinput1_4.dll to xinput1_4.dll.off): Custom is then
missing from the wheel. Car Radio says so and has a  Turn on VISE  button; or
turn VISE on again in VODKA's launcher. If the game crashes at start with VISE,
turn it off there.

THE MUSIC
---------
- YouTube Music / YouTube: a playlist's Share > Copy link. It must be public or
  unlisted (the wheel downloads the songs as they play: no sign-in, no ads). The
  first time it fetches yt-dlp, Deno and FFmpeg (about 150 MB) into
  plugins\gta6-custom-radio\tools.
- Spotify: needs the Spotify app (Microsoft Store or spotify.com), signed in.
  A playlist, album or artist link (Share > Copy link), or empty for whatever
  Spotify played last. Save & play opens Spotify on it: press play there once.
  The game plays Spotify through the car, and turns the app itself down meanwhile.
  Spotify Free plays its own ads.
- Radio stations: see RADIO STATIONS below.
- The game plays Custom as a real station: through the car and speakers, muffled
  outside, off when the radio is off. Song, volume and skip controls are on the
  wheel itself (see car-radio-wheel\README.txt).
- Volume: the slider in Car Radio is Custom's own volume (90% = about as loud as
  the game's stations).

SONG CARD: when a new song starts on Custom (a skip, the next song, or tuning to
Custom) while the car radio is on, Car Radio shows a card at the top of the
screen: the cover, the source, the song and its artist, and for Spotify a bar that
moves with the song. It replaces the wheel's own song card, which Save turns off
(now_playing=0 in the wheel's radio.ini; uninstalling turns it back on).

SPOTIFY AND GETTING OUT: Custom shows the Spotify logo while Spotify is chosen
(your own logo.png comes back when you choose other music). The wheel pauses
Spotify when you get out of the car; Car Radio plays it on, muted, so the song
has moved on when you get back in, like the game's own stations. If it was paused
anyway while you were out (a mission, a cutscene), Car Radio presses play when
you get back in on Custom. Pausing it yourself on the wheel, the pause menu and
other music are left alone. When the game closes,
Spotify is unmuted and paused. car-radio-stream\spotify.log says what it did.

RADIO STATIONS
--------------
Internet radio stations instead of a playlist: in Car Radio, Music from >
Radio stream. + Add a station, paste its stream link, for example
  https://live.jacarandafm.com/jacarandahigh.mp3
(.mp3 and .aac links, and .m3u / .pls playlists, work). Add as many as you
like; the arrows set their order, and the first one plays first.

- Changing station: next / previous song on the wheel. The station you were on is
  remembered for next time. A card with the station's logo shows when you change.
- Station name and Logo: leave them empty and Save finds them on the station's
  website (live.station.com -> station.com). Or type the name, and give the logo
  as a picture file (the ... button) or a picture link. The logo is made a 256 x
  256 PNG in mods\car-radio-stream\logos. The list itself is
  car-radio-stream\stations.txt.
- With one station, Custom takes its name and logo; with several, Custom is named
  Car Radio. The stream plays in a hidden browser window of Car Radio's own
  (Brave, Chrome or Edge), which the wheel steers through its source named
  Spotify: pick Custom, then that source. Your own logo.png for Custom is kept
  aside (logo.before-car-radio.png) and put back when you choose other music.
  Keep other browser tabs quiet then; your Spotify app is not used while a stream
  is chosen.

SOMETHING DOES NOT WORK?
------------------------
- Custom is not on the wheel: VISE is not running. Open Car Radio: it says why
  (VISE switched off, loader missing, wheel not set up) and has the button to
  fix it. vise.log beside the game's runner says what VISE did.
- Wheel setup did not finish? Car Radio says why under the buttons, and
  car-radio-wheel\setup.log (in your game folder) has everything the setup
  printed. A common cause: another mod's xinput1_4.dll in the runner folder
  (Larp\bin, or beside vodka.exe); Car Radio asks before putting it aside.
- Custom is silent and the wheel's skip / pause do nothing (Spotify): Windows'
  media controls are stuck (radio.log says "Windows media controls aren't
  available"). Quit apps that may hold a media session (Clipchamp is a known
  one), restart "Now Playing Session Manager Service" in services.msc, and start
  the game again.
- Stations: car-radio-stream\stream.log says what the stream did.
- The wheel's own log: plugins\gta6-custom-radio\radio.log (LarpCity: in bin).
- Windows warning when you open the files: they are not signed. Choose More info
  > Run anyway, or right-click the zip > Properties > Unblock before unzipping.

UNINSTALL
---------
Open Car Radio and click Uninstall (top right). It removes Car Radio and its
settings. Your game, saves, browser and Spotify are not touched. The radio wheel
stays: to remove it too, first run Install-GTA6-Custom-Radio.cmd in
car-radio-wheel (beside the game), option 2.

Car Radio's settings: mods\musicmode.ini .
