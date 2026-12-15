# Setting up Car Radio

## What you need

- **VODKA** (or vodka-rdna) or **LarpCity** / **LarpCity Neo** on Windows 10/11.
- An internet connection the first time, to download the radio wheel (about 18 MB).
- For **Spotify**: the Spotify app (Microsoft Store or spotify.com), signed in. Spotify Free works.
- For **radio stations**: Brave, Chrome or Edge installed. Stations play in a hidden window of their own.
- For **YouTube**: a *public or unlisted* playlist. The first time, the wheel downloads yt-dlp, Deno and FFmpeg (about 150 MB).

## Install

1. **Close the game.**
2. Unzip `CarRadio-x.y.z.zip` anywhere and double-click **`Install Car Radio.cmd`**.
   It finds your game folder, or asks you to choose it:

   | Game | Folder to choose |
   |---|---|
   | VODKA | the folder with `vodka.exe` |
   | LarpCity | the folder with `series-x.cmd` |
   | LarpCity Neo | the `LarpNeo` folder |

   Car Radio goes into that folder's `mods\` folder, and **Car Radio** opens.
3. Press **Set up wheel** (only the first time). A window shows each step:
   - It downloads the latest **GTA6 Custom Radio** release into `car-radio-wheel\` beside the game.
   - Its installer adds GTA6 Custom Radio and the **VISE** loader (`xinput1_4.dll`, `vise_core.dll`, `plugins\`) beside `vodka.exe`, or in `bin\` for LarpCity.
   - VISE's keyboard plugin (`vise-mnk`) is then switched off, because the game reads the keyboard itself.

   If another mod already has an `xinput1_4.dll` there, Car Radio asks before moving it aside (`xinput1_4.dll.before-car-radio`).
4. Choose **YouTube Music**, **Spotify** or **Radio stream**, paste a link (or **+ Add** stations), set the volume and press **Save** (or **Save & play**).

## In the game

1. Get in a car and open the radio wheel.
2. Pick **Custom**.
3. While the wheel is open, switch Custom's source with **Page Down** (X on Xbox, Square on PlayStation):
   - **Car Radio** for your YouTube playlist
   - **Spotify** for Spotify *and* for radio stations
4. **Next / previous song** on the wheel skips songs, or changes station.

Spotify: **Save & play** opens Spotify on your playlist. Press play there once, and the wheel takes it from there.

## Starting the game later

Start the game as usual: VODKA's `vodka-launcher.exe` or `play.ps1`; LarpCity's `Car Radio.cmd`, `series-x.cmd` / `series-s.cmd` or `LarpNeo.exe`. Car Radio loads with the game.

## Updating

Run the new `Install Car Radio.cmd`. Your settings are kept.

Updating from 1.x removes the old drive-detecting mod (`musicmode.dll`), because Car Radio now plays only on the radio wheel.

## Troubleshooting

| Problem | What to do |
|---|---|
| **Custom isn't on the radio wheel** | VISE isn't running. Open Car Radio: it says why and has the button to fix it. On VODKA, the launcher can switch VISE off: it renames `xinput1_4.dll` to `xinput1_4.dll.off`. Press **Turn on VISE** in Car Radio, or switch VISE on in VODKA's launcher. |
| **Set up wheel did not finish** | The reason is under Car Radio's buttons. Everything the setup printed is in `car-radio-wheel\setup.log` in the game folder. |
| **No song card** | The card shows only while the car radio is on and tuned to Custom. Check that `mods\carradio-toast.dll` exists (not `.off`). `mods\car-radio-stream\spotify.log` lists each card. |
| **Spotify stops when I get out** | `mods\car-radio-stream\spotify.log` says what happened. This works with the Spotify **app**, not the web player. |
| **A radio station is silent** | `mods\car-radio-stream\stream.log`. Check the link plays in a browser. |
| **Custom is silent and the wheel's skip / pause do nothing** (Spotify) | Windows' media controls are stuck, so the wheel can't find Spotify. `radio.log` then says *"Windows media controls aren't available"*. Quit apps that may hold a media session (Clipchamp is a known one), then restart **Now Playing Session Manager Service** in `services.msc` and start the game again. |
| **The game crashes at start with VISE** | Switch VISE off (VODKA launcher, or rename `xinput1_4.dll` to `xinput1_4.dll.off`) and report it to the VISE project. |
| **Windows warns about the files** | They aren't signed. Choose *More info → Run anyway*, or right-click the zip → *Properties → Unblock* before unzipping. |

Logs at a glance:

- `mods\car-radio-stream\spotify.log`: song cards and Spotify
- `mods\car-radio-stream\stream.log`: radio stations
- `plugins\gta6-custom-radio\radio.log`: the radio wheel (LarpCity: under `bin\`)
- `vise.log`: VISE, beside `vodka.exe` (LarpCity: in `bin\`)

## Uninstall

Open Car Radio and click **Uninstall** (top right). It removes Car Radio and its settings, and switches the wheel's own song card back on.

The radio wheel stays. To remove it too, run `Install-GTA6-Custom-Radio.cmd` in `car-radio-wheel\` and choose option 2.
