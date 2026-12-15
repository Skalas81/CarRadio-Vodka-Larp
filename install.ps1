# Installs Car Radio into a LarpCity or VODKA folder: finds it (or asks), copies the mod, keeps
# your settings, puts "Car Radio.cmd" next to the game's launcher, then opens Car Radio.
param([string]$Target, [switch]$Quiet)  # tests: -Target <game folder> -Quiet

Add-Type -AssemblyName System.Windows.Forms
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$pkg = Join-Path $here 'files'

function Say($text, $icon = 'Information') {
    if ($Quiet) { Write-Output $text } else { [Windows.Forms.MessageBox]::Show($text, 'Car Radio setup', 'OK', $icon) | Out-Null }
}
function Test-Larp($dir) { $dir -and (Test-Path (Join-Path $dir 'bin\larp.exe')) -and (Test-Path (Join-Path $dir 'series-x.cmd')) }
# VODKA (and forks such as vodka-rdna) loads .dll mods from a mods folder beside vodka.exe.
function Test-Vodka($dir) { $dir -and (Test-Path (Join-Path $dir 'vodka.exe')) }
function Test-Game($dir) { (Test-Larp $dir) -or (Test-Vodka $dir) }

# 1. Find the game folder: given, the folder this was unzipped into or next to, or picked.
$game = $null
if ($Target) { if (Test-Game $Target) { $game = $Target } }
else {
    $up = Split-Path -Parent $here
    foreach ($c in @($here, $up, (Join-Path $up 'Larp'), (Join-Path $up 'LarpNeo'), (Join-Path $here 'LarpNeo'), (Split-Path -Parent $up))) {
        if (Test-Game $c) { $game = $c; break }
    }
    if (-not $game) {
        $pick = New-Object Windows.Forms.FolderBrowserDialog
        $pick.Description = 'Choose your LarpCity folder (Larp or LarpNeo, with series-x.cmd) or VODKA folder (with vodka.exe).'
        $pick.ShowNewFolderButton = $false
        while ($pick.ShowDialog() -eq 'OK') {
            if (Test-Game $pick.SelectedPath) { $game = $pick.SelectedPath; break }
            # The folder around it: LarpCity's Larp\, LarpCity Neo's LarpNeo\.
            $sub = @('Larp', 'LarpNeo') | ForEach-Object { Join-Path $pick.SelectedPath $_ } | Where-Object { Test-Larp $_ } | Select-Object -First 1
            if ($sub) { $game = $sub; break }
            [Windows.Forms.MessageBox]::Show("That folder has neither series-x.cmd and bin\larp.exe (LarpCity) nor vodka.exe (VODKA). Choose the game's folder.", 'Car Radio setup') | Out-Null
        }
    }
}
if (-not $game) { Say 'Setup stopped: no LarpCity or VODKA folder chosen.' 'Warning'; exit 1 }
$isVodka = Test-Vodka $game

if (Get-Process larp, vodka -ErrorAction SilentlyContinue) {
    Say 'Close the game first, then run this again.' 'Warning'; exit 1
}

# 2. Copy. musicmode.ini (your settings) is never overwritten: the mod and the launcher make
# it from musicmode.default.ini the first time.
$mods = Join-Path $game 'mods'
New-Item -ItemType Directory -Force $mods | Out-Null
try {
    foreach ($f in 'musicmode.default.ini', 'car-radio.ps1', 'README-Car-Radio.txt', 'carradio-toast.dll') {
        Copy-Item (Join-Path $pkg "mods\$f") (Join-Path $mods $f) -Force -ErrorAction Stop
    }
    # Car Radio plays on the radio wheel only: the drive-detecting mod of 1.3 and before goes,
    # with its YouTube Music sign-in.
    foreach ($f in 'musicmode.dll', 'musicmode.dll.off', 'youtube-music-sign-in.cmd') {
        $old = Join-Path $mods $f
        if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Force -ErrorAction Stop }
    }
    $offToast = Join-Path $mods 'carradio-toast.dll.off'
    if (Test-Path -LiteralPath $offToast) { Remove-Item -LiteralPath $offToast -Force -ErrorAction Stop }
    # The animated toasts: started by carradio-toast.dll with the game. In a folder of its own,
    # since the game loads every .dll straight in mods.
    Get-Process CarRadioToast -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force (Join-Path $mods 'car-radio-toast') | Out-Null
    Copy-Item (Join-Path $pkg 'mods\car-radio-toast\CarRadioToast.exe') (Join-Path $mods 'car-radio-toast') -Force -ErrorAction Stop
    Copy-Item (Join-Path $pkg 'Car Radio.cmd') $game -Force -ErrorAction Stop
} catch {
    Say "Could not copy the files: $($_.Exception.Message)" 'Error'; exit 1
}
Get-ChildItem $game, $mods, (Join-Path $mods 'car-radio-toast') -File | Unblock-File -ErrorAction SilentlyContinue

# The toasts replace the mod's own popup: turn that off in kept settings too.
$userIni = Join-Path $mods 'musicmode.ini'
if (Test-Path $userIni) {
    $lines = [IO.File]::ReadAllLines($userIni)
    $new = $lines | ForEach-Object { if ($_ -match '^\s*popup\s*=') { 'popup = 0' } else { $_ } }
    if (-not ($lines | Where-Object { $_ -match '^\s*popup\s*=' })) { $new = @($new) + 'popup = 0' }
    [IO.File]::WriteAllLines($userIni, [string[]]$new)
}

$updated = Test-Path (Join-Path $mods 'musicmode.ini')
$msg = if ($updated) { "Car Radio is updated in`n$game`n`nYour settings were kept." } else { "Car Radio is installed in`n$game" }
if ($Quiet) { Write-Output $msg; exit 0 }
$how = if ($isVodka) { 'start the game as usual (vodka-launcher.exe or play.ps1), or with Car Radio.cmd in that folder: the radio works either way' }
       else { 'start the game with Car Radio.cmd in that folder (or the usual series-x.cmd or LarpNeo.exe: the radio works either way)' }
Say "$msg`n`nCar Radio plays as Custom on the game's radio wheel. Car Radio opens now: choose your music, and press Set up wheel if it asks.`n`nFrom now on, $how."
Start-Process powershell -ArgumentList "-NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$(Join-Path $mods 'car-radio.ps1')`"" -WorkingDirectory $game
