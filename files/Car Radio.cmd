@echo off
rem Car Radio: choose YouTube Music or Spotify, a playlist, the volume, then start the game.
start "" powershell -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0mods\car-radio.ps1"
