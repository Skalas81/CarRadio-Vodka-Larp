@echo off
rem Installs Car Radio into your LarpCity folder (it finds it, or asks).
powershell -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0install.ps1"
