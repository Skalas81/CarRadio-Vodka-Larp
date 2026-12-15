# Changelog

## 2.0.1

- **Spotify plays again when you get back in the car after a mission.** If Spotify was paused while you were out of the car (a mission, a cutscene), Car Radio presses play when you get back in on Custom. Before, you had to press play in Spotify yourself. A pause you make yourself with the radio on is still left alone.
- SETUP.md: what to do when Windows' media controls are stuck (Custom silent, the wheel's skip / pause doing nothing).

## 2.0.0

**Car Radio now plays only on the radio wheel.**

- Removed the "Whenever I drive" option and the drive-detecting mod (`musicmode.dll`), along with its YouTube Music sign-in. Updating removes them.
- The settings window shows the wheel's state instead of the old choice:
  - not set up: **Set up wheel**
  - VISE loader missing: **Repair**
  - VISE switched off: **Turn on VISE**
- Detects when VODKA's launcher has switched VISE off (`xinput1_4.dll.off`), the usual reason Custom is missing from the wheel.
- Shorter default settings file. The installer switches the toast app back on if it was off.
- New `build.ps1`, with the toast loader built by Rust's msvc or gnu toolchain.

## 1.3.0

- New **song card** on the wheel: cover, source, song, artist and a live progress bar for Spotify. It shows when a song starts on Custom while the car radio is on.
- Save turns off the wheel's own song card (`now_playing=0`) so you never see two.

## 1.2.1

- **Spotify on the wheel keeps playing when you get out of the car.** The wheel pauses it; Car Radio mutes Spotify and plays it on, then unmutes it when the car radio comes back on. When the game closes, Spotify is unmuted and paused, and a mute left over from a crash is undone at the next start.

## Before 1.2.1

- **Radio wheel:** your music plays as the Custom station through GTA6 Custom Radio and VISE, set up from Car Radio.
- **Radio streams:** several internet radio stations, each with its name and logo; change station with next / previous on the wheel.
- The **Spotify logo** on Custom while Spotify is chosen.
- **VODKA**, **LarpCity** and **LarpCity Neo** support.
- Wheel setup log (`car-radio-wheel\setup.log`), the reason shown when setup stops, and a prompt before moving another mod's `xinput1_4.dll` aside.