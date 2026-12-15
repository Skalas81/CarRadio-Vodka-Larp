# Car Radio

Your own music as a station on the game's radio wheel, for **VODKA** and **LarpCity** (including LarpCity Neo).

Get in a car, open the radio wheel and pick **Custom**: a YouTube / YouTube Music playlist, Spotify, or your favourite internet radio stations play through the car like the game's own stations, through the car's speakers, muffled outside, and off when the radio is off.

- **Three sources:** YouTube Music / YouTube playlists, the Spotify app, or internet radio streams (`.mp3`, `.aac`, `.m3u`, `.pls`), as many stations as you like, each with its name and logo.
- **Song card:** when the song changes on Custom, a card at the top of the screen shows the cover, the song, the artist and, for Spotify, a bar that moves with the song.
- **Like a real station:** when you get out, Spotify keeps playing silently, so the song has moved on when you get back in.
- **A small settings window** (`Car Radio.cmd`) to choose the music, set up the radio wheel, and set Custom's volume.

> **Downloads:** get the latest `CarRadio-x.y.z.zip` from Releases. You don't need to build anything.
> Install steps: **[SETUP.md](SETUP.md)**.

## How it works

Car Radio doesn't add the radio station itself. The station comes from two separate projects, which Car Radio downloads and sets up for you:

| Part | By | What it does |
|---|---|---|
| [GTA6 Custom Radio](https://github.com/kunaiss/GTA-6-Custom-Radio-Station) | kunaiss | Adds the **Custom** station to the radio wheel and plays music through the game's own sound |
| [VISE](https://github.com/letilav0/VISE) | letilav0 | The plugin loader that runs GTA6 Custom Radio inside the game |
| **Car Radio** (this repo) | | Settings window, playlist / Spotify / station setup, radio streams, song cards, keeping Spotify going when you get out |

Car Radio's own parts:

| Path | Language | Role |
|---|---|---|
| `files/mods/car-radio.ps1` | PowerShell (WinForms) | The settings window; writes `musicmode.ini` and the wheel's `radio.ini`; runs the wheel setup |
| `src/toast/` → `CarRadioToast.exe` | C# (.NET 8, WPF) | Runs beside the game: song and station cards, the hidden player for radio streams, keeps Spotify playing (muted) when you get out |
| `src/toast-loader/` → `carradio-toast.dll` | Rust | A tiny mod the game loads from `mods\`; it only starts `CarRadioToast.exe` and does nothing inside the game |
| `install.ps1` / `Install Car Radio.cmd` | PowerShell | Finds the game folder and copies `files\` into it |

`CarRadioToast.exe` reads what the wheel mod writes in its own log (`plugins\gta6-custom-radio\radio.log`): song changes, car radio on/off, and Spotify pauses. It uses Windows' media controls for Spotify's cover and playback, and the Windows audio mixer to mute Spotify.

## Building

Requirements:

- Windows 10/11 x64
- [.NET 8 SDK](https://dotnet.microsoft.com/download/dotnet/8.0)
- [Rust](https://rustup.rs) with either:
  - the **msvc** toolchain, Visual Studio Build Tools ("Desktop development with C++") **and** the Windows SDK, or
  - the **gnu** toolchain: `rustup toolchain install stable-x86_64-pc-windows-gnu`. It needs no Visual Studio. The build uses it when the Windows SDK is missing.

```powershell
.\build.ps1          # builds both programs into files\ and makes dist\CarRadio-<version>.zip
.\build.ps1 -NoZip   # builds only; then Install Car Radio.cmd installs from this folder
```

The version comes from the first line of `README-Car-Radio.txt`. Built files (`CarRadioToast.exe`, `carradio-toast.dll`, `dist\`) are not in git.

## Repository layout

```
Install Car Radio.cmd   install.ps1        what a player runs
README-Car-Radio.txt                       the player's readme (also copied into mods\)
files\                                     copied into the game folder by the installer
  Car Radio.cmd                            opens the settings window
  mods\car-radio.ps1                       the settings window
  mods\musicmode.default.ini               default settings
src\toast\                                 CarRadioToast.exe
src\toast-loader\                          carradio-toast.dll
build.ps1                                  build + release zip
```

## Credits

- **GTA6 Custom Radio** by kunaiss: the radio wheel station. It's a separate mod with its own terms, downloaded from its official releases and not included here.
- **VISE** by letilav0: the plugin loader.
- **VODKA** by skuza and **LarpCity**: the games Car Radio runs in.

See [CHANGELOG.md](CHANGELOG.md) for what changed in each version.
