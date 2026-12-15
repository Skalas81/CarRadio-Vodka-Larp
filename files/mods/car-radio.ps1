# Car Radio launcher for LarpCity and VODKA: pick the music (YouTube Music or Spotify), paste a
# playlist link, sign in if you want, set the radio's volume, then start the game.
# It edits only these settings in mods\musicmode.ini and keeps the rest of the file.
param(
    [string]$Ini,        # tests: another musicmode.ini
    [string]$Shot,       # tests: save a picture of the window here and close
    [string]$SetSource,  # tests: choose before the picture
    [string]$SetLink,
    [switch]$SaveNow,    # tests: press Save before the picture
    [switch]$UninstallNow # tests: uninstall without asking
)

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$mods = Split-Path -Parent $MyInvocation.MyCommand.Path
$larp = Split-Path -Parent $mods
# VODKA (vodka.exe beside the mods folder) starts from its own launcher, or play.ps1.
$vodkaLauncher = Join-Path $larp 'vodka-launcher.exe'
$isVodka = Test-Path (Join-Path $larp 'vodka.exe')
if (-not $Ini) { $Ini = Join-Path $mods 'musicmode.ini' }

# The radio wheel: GTA6 Custom Radio (a VISE plugin) puts a "Custom" station on the game's own
# radio wheel. Car Radio then hands it the playlist instead of guessing when you are in a car.
# Its files sit beside the runner: vodka.exe's folder, or LarpCity's bin.
$runner = if ($isVodka) { $larp } else { Join-Path $larp 'bin' }
$wheelAsi = Join-Path $runner 'plugins\gta6-custom-radio.asi'
$wheelDir = Join-Path $runner 'plugins\gta6-custom-radio'
$wheelIni = Join-Path $wheelDir 'radio.ini'
$wheelLinks = Join-Path $wheelDir 'youtube.txt'
$wheelName = 'Car Radio'   # its music source on the Custom station
function Test-WheelInstalled { Test-Path -LiteralPath $wheelAsi -PathType Leaf }
function Test-ViseLoader { Test-Path -LiteralPath (Join-Path $runner 'xinput1_4.dll') -PathType Leaf }
# The bundled GTA6 Custom Radio installer (Install Car Radio puts it beside the game, outside mods).
# Its setup lives in car-radio-wheel beside the game (never in mods: the game would load its .asi
# without the VISE loader it needs): the official release, downloaded by Get-WheelSetup.
$wheelHome = Join-Path $larp 'car-radio-wheel'
function Find-WheelSetup {
    $c = Get-ChildItem -LiteralPath $wheelHome -Recurse -Filter 'Install-GTA6-Custom-Radio.cmd' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($c -and (Test-Path -LiteralPath (Join-Path $c.DirectoryName 'plugins\gta6-custom-radio.asi'))) { return $c.FullName }
    $null
}
# Downloads GTA6 Custom Radio's latest release from its GitHub page (Car Radio does not ship it:
# it is kunaiss's) and unpacks it into car-radio-wheel. Returns its installer, or $null.
function Get-WheelSetup {
    $headers = @{ 'User-Agent' = 'CarRadio-Setup'; 'Accept' = 'application/vnd.github+json' }
    $rel = Invoke-RestMethod -Uri 'https://api.github.com/repos/kunaiss/GTA-6-Custom-Radio-Station/releases/latest' -Headers $headers -UseBasicParsing -TimeoutSec 20
    $asset = $rel.assets | Where-Object { $_.name -eq 'GTA6-Custom-Radio.zip' } | Select-Object -First 1
    if (-not $asset) { throw "the latest release ($($rel.tag_name)) has no GTA6-Custom-Radio.zip" }
    if (Test-Path -LiteralPath $wheelHome) { Remove-Item -LiteralPath $wheelHome -Recurse -Force }
    New-Item -ItemType Directory -Force $wheelHome | Out-Null
    $zip = Join-Path $wheelHome 'GTA6-Custom-Radio.zip'
    $ProgressPreference = 'SilentlyContinue'
    Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $zip -UseBasicParsing -Headers @{ 'User-Agent' = 'CarRadio-Setup' } -TimeoutSec 300
    Expand-Archive -LiteralPath $zip -DestinationPath $wheelHome -Force
    Remove-Item -LiteralPath $zip -Force
    Get-ChildItem -LiteralPath $wheelHome -Recurse -File | Unblock-File -ErrorAction SilentlyContinue
    Find-WheelSetup
}
function Test-GameRunning { [bool](Get-Process larp, vodka -ErrorAction SilentlyContinue) }
# VODKA and LarpCity load every .dll in mods: a mod is switched off as name.dll.off.
function Set-ModOn([string]$name, [bool]$on) {
    $dll = Join-Path $mods $name; $off = "$dll.off"
    if ($on) {
        if (-not (Test-Path -LiteralPath $dll) -and (Test-Path -LiteralPath $off)) { Move-Item -LiteralPath $off -Destination $dll -ErrorAction Stop }
    } elseif (Test-Path -LiteralPath $dll) {
        if (Test-Path -LiteralPath $off) { Remove-Item -LiteralPath $off -Force -ErrorAction Stop }
        Move-Item -LiteralPath $dll -Destination $off -ErrorAction Stop
    }
}
# A fresh install has only the default settings: they become musicmode.ini.
$default = Join-Path (Split-Path -Parent $Ini) 'musicmode.default.ini'
if (-not (Test-Path $Ini) -and (Test-Path $default)) { Copy-Item $default $Ini }

# --- musicmode.ini: read and write single keys, keeping everything else ---------------
function Read-Ini([string]$Path = $Ini) {
    $v = @{}
    if (Test-Path -LiteralPath $Path) {
        foreach ($line in [IO.File]::ReadAllLines($Path)) {
            $l = ($line -split ';', 2)[0]
            if ($l -match '^\s*([A-Za-z_]+)\s*=\s*(.*?)\s*$') { $v[$Matches[1].ToLower()] = $Matches[2] }
        }
    }
    $v
}
# $Sep: musicmode.ini writes "key = value", the wheel's radio.ini "key=value".
function Write-Ini([hashtable]$set, [string]$Path = $Ini, [string]$Sep = ' = ') {
    $lines = New-Object System.Collections.Generic.List[string]
    if (Test-Path -LiteralPath $Path) { $lines.AddRange([IO.File]::ReadAllLines($Path)) }
    foreach ($k in $set.Keys) {
        $done = $false
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match "^\s*$k\s*=") { $lines[$i] = "$k$Sep$($set[$k])"; $done = $true; break }
        }
        if (-not $done) {
            # New key: under the music section if there is one, else at the end.
            $at = -1
            for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match '^\s*ytmusic_playlist\s*=') { $at = $i + 1 } }
            if ($at -ge 0) { $lines.Insert($at, "$k$Sep$($set[$k])") } else { $lines.Add("$k$Sep$($set[$k])") }
        }
    }
    [IO.File]::WriteAllText($Path, (($lines -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding $false))
}

# youtube.txt of the radio wheel: one "name=link" per source. Car Radio owns only its own line.
function Set-WheelLink([string]$link) {
    $lines = New-Object System.Collections.Generic.List[string]
    if (Test-Path -LiteralPath $wheelLinks) {
        foreach ($l in [IO.File]::ReadAllLines($wheelLinks)) { if ($l -notmatch "^\s*$([regex]::Escape($wheelName))\s*=") { $lines.Add($l) } }
    }
    if ($link) { $lines.Add("$wheelName=$link") }
    [IO.File]::WriteAllText($wheelLinks, (($lines -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding $false))
}

# --- radio stream: its logo ---------------------------------------------------------------
# car-radio-stream\logo.png (256 x 256): Custom's logo on the radio wheel, the artwork in Windows'
# media controls, and the toasts' cover.
$stDir = Join-Path $mods 'car-radio-stream'
$stLogo = Join-Path $stDir 'logo.png'
$ua = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Safari/537.36'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }

# Any picture (PNG, JPG, GIF, BMP, ICO) as a square 256 x 256 PNG, centred on transparency.
function Save-LogoPng([byte[]]$bytes, [string]$dest) {
    $ms = New-Object IO.MemoryStream(, $bytes)
    $img = $null
    try {
        if ($bytes.Length -gt 4 -and $bytes[0] -eq 0 -and $bytes[1] -eq 0 -and $bytes[2] -eq 1 -and $bytes[3] -eq 0) {
            $img = (New-Object Drawing.Icon($ms, 256, 256)).ToBitmap()   # .ico: its biggest picture
        } else { $img = [Drawing.Image]::FromStream($ms) }
    } catch { return $false }
    if ($img.Width -lt 16 -or $img.Height -lt 16) { $img.Dispose(); return $false }
    $out = New-Object Drawing.Bitmap 256, 256
    $g = [Drawing.Graphics]::FromImage($out)
    $g.InterpolationMode = 'HighQualityBicubic'; $g.SmoothingMode = 'HighQuality'; $g.PixelOffsetMode = 'HighQuality'
    $k = [Math]::Min(256.0 / $img.Width, 256.0 / $img.Height)
    $w = [int]($img.Width * $k); $h = [int]($img.Height * $k)
    $g.DrawImage($img, [int]((256 - $w) / 2), [int]((256 - $h) / 2), $w, $h)
    $g.Dispose(); $img.Dispose()
    New-Item -ItemType Directory -Force (Split-Path -Parent $dest) | Out-Null
    $out.Save($dest, [Drawing.Imaging.ImageFormat]::Png); $out.Dispose()
    $true
}
function Get-WebBytes([string]$url) {
    $tmp = [IO.Path]::GetTempFileName()
    try { Invoke-WebRequest -Uri $url -OutFile $tmp -UseBasicParsing -TimeoutSec 10 -UserAgent $ua -MaximumRedirection 5; [IO.File]::ReadAllBytes($tmp) }
    catch { $null } finally { Remove-Item $tmp -Force -ErrorAction SilentlyContinue }
}
# The stream's own headers (icy-name, icy-url), read without downloading the stream itself.
function Get-StreamHeaders([string]$url) {
    $h = @{}
    try {
        $req = [Net.HttpWebRequest]::Create($url)
        $req.UserAgent = $ua; $req.Timeout = 6000; $req.Headers.Add('Icy-MetaData', '1')
        $res = $req.GetResponse()
        foreach ($k in 'icy-name', 'icy-url', 'Content-Type') { $h[$k] = "$($res.Headers[$k])".Trim() }
        $res.Close()
    } catch { }
    $h
}
# The station's website: from icy-url, else from the stream's domain (live.station.com -> station.com).
function Get-StationSites([string]$streamUrl, $headers) {
    $sites = New-Object System.Collections.Generic.List[string]
    if ($headers['icy-url'] -match '^https?://') { $sites.Add($headers['icy-url']) }
    try { $hostName = ([Uri]$streamUrl).Host } catch { return $sites }
    $labels = $hostName.Split('.')
    $domains = @($hostName)
    if ($labels.Count -ge 3) { $domains += ($labels[1..($labels.Count - 1)] -join '.') }
    foreach ($d in ($domains | Select-Object -Last 1), ($domains | Select-Object -First 1)) {
        foreach ($u in "https://www.$d/", "https://$d/") { if ($d -notmatch '^www\.' -or $u -eq "https://$d/") { if (-not $sites.Contains($u)) { $sites.Add($u) } } }
    }
    $sites
}
# Finds the station's logo on its website (apple-touch-icon, large icons, og:image, favicon) and
# its name (og:site_name / title) when $want.name. Returns @{ logo = $true/$false; name = '...' }.
function Find-StationLogo([string]$streamUrl, [string]$dest) {
    $headers = Get-StreamHeaders $streamUrl
    $found = @{ logo = $false; name = $headers['icy-name'] }
    foreach ($site in (Get-StationSites $streamUrl $headers)) {
        $html = $null
        try { $html = (Invoke-WebRequest -Uri $site -UseBasicParsing -TimeoutSec 8 -UserAgent $ua -MaximumRedirection 5).Content } catch { continue }
        if (-not $html) { continue }
        if (-not $found.name) {
            if ($html -match '<meta[^>]+property=["'']og:site_name["''][^>]*content=["'']([^"'']+)') { $found.name = $Matches[1] }
            elseif ($html -match '<title[^>]*>\s*([^<]+?)\s*</title>') { $found.name = ($Matches[1] -split '\s+[|\-–—:]\s+')[0] }
            if ($found.name) { $found.name = [Net.WebUtility]::HtmlDecode($found.name).Trim() }
        }
        $cands = @()
        foreach ($m in [regex]::Matches($html, '<link\b[^>]*>', 'IgnoreCase')) {
            $tag = $m.Value
            if ($tag -notmatch 'rel=["'']([^"'']*icon[^"'']*)["'']') { continue }
            $rel = $Matches[1].ToLower()
            if ($tag -notmatch 'href=["'']([^"'']+)["'']') { continue }
            $href = [Net.WebUtility]::HtmlDecode($Matches[1])
            $size = 0; if ($tag -match 'sizes=["''](\d+)x') { $size = [int]$Matches[1] }
            $rank = if ($rel -match 'apple-touch') { 1000 + $size } elseif ($href -match '\.svg') { -1 } else { $size }
            if ($rank -ge 0) { $cands += [pscustomobject]@{ href = $href; rank = $rank } }
        }
        if ($html -match '<meta[^>]+property=["'']og:image["''][^>]*content=["'']([^"'']+)') { $cands += [pscustomobject]@{ href = $Matches[1]; rank = 100 } }
        $cands += [pscustomobject]@{ href = '/apple-touch-icon.png'; rank = 50 }, [pscustomobject]@{ href = '/favicon.ico'; rank = 1 }
        foreach ($c in ($cands | Sort-Object rank -Descending)) {
            try { $abs = (New-Object Uri([Uri]$site, $c.href)).AbsoluteUri } catch { continue }
            $bytes = Get-WebBytes $abs
            if ($bytes -and (Save-LogoPng $bytes $dest)) { $found.logo = $true; return $found }
        }
    }
    $found
}
# A logo given by hand: a picture file, or a link to one.
function Set-LogoFrom([string]$given, [string]$dest) {
    if ($given -match '^https?://') { $b = Get-WebBytes $given; return ($b -and (Save-LogoPng $b $dest)) }
    if (Test-Path -LiteralPath $given -PathType Leaf) { return (Save-LogoPng ([IO.File]::ReadAllBytes($given)) $dest) }
    $false
}
# The stations: car-radio-stream\stations.txt (name TAB link TAB the logo as given), logos in
# car-radio-stream\logos\<key>.png, key = the first 12 hex digits of the link's SHA-1 (the toast app
# finds them the same way).
$stFile = Join-Path $stDir 'stations.txt'
function Get-LogoPath([string]$url) {
    $sha = [Security.Cryptography.SHA1]::Create()
    $hex = -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($url.Trim())) | ForEach-Object { $_.ToString('x2') })
    Join-Path $stDir "logos\$($hex.Substring(0, 12)).png"
}
function Read-Stations {
    $list = New-Object System.Collections.ArrayList
    if (Test-Path -LiteralPath $stFile) {
        foreach ($l in [IO.File]::ReadAllLines($stFile)) {
            if (-not $l -or $l.StartsWith('#')) { continue }
            $f = $l.Split("`t")
            if ($f.Count -ge 2 -and $f[1].Trim()) { [void]$list.Add([pscustomobject]@{ name = $f[0].Trim(); url = $f[1].Trim(); logo = $(if ($f.Count -ge 3) { $f[2].Trim() } else { '' }) }) }
        }
    }
    , $list
}
function Write-Stations($list) {
    New-Item -ItemType Directory -Force $stDir | Out-Null
    $lines = @('# Car Radio''s radio stations: name, stream link, where the logo came from (empty = the station''s website). Tab-separated.')
    foreach ($st in $list) { $lines += "$($st.name)`t$($st.url)`t$($st.logo)" }
    [IO.File]::WriteAllText($stFile, (($lines -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding $false))
    # Logos no station uses any more.
    $keep = @($list | ForEach-Object { Get-LogoPath $_.url })
    Get-ChildItem -LiteralPath (Join-Path $stDir 'logos') -Filter *.png -ErrorAction SilentlyContinue | Where-Object { $keep -notcontains $_.FullName } | Remove-Item -Force -ErrorAction SilentlyContinue
}
function Show-LogoPreview {
    if ($picLogo.Image) { $old = $picLogo.Image; $picLogo.Image = $null; $old.Dispose() }
    $i = $lstSt.SelectedIndex
    if ($i -lt 0 -or -not $script:stations[$i].url) { return }
    $path = Get-LogoPath $script:stations[$i].url
    if (Test-Path -LiteralPath $path) {
        $b = [IO.File]::ReadAllBytes($path)   # not locking the file
        $picLogo.Image = [Drawing.Image]::FromStream((New-Object IO.MemoryStream(, $b)))
    }
}

# The Spotify logo for Custom on the wheel while it plays Spotify (drawn here, 256 x 256: the green
# disc with its three sound waves).
function Save-SpotifyLogo([string]$dest) {
    $bmp = New-Object Drawing.Bitmap 256, 256
    $g = [Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $k = 256 / 24.0
    $g.FillEllipse((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(30, 215, 96))), 0, 0, 256, 256)
    foreach ($a in @(@(5.2, 9.1, 9.6, 7.7, 14.9, 8.1, 18.9, 10.4, 2.3), @(6.1, 12.6, 9.7, 11.6, 13.9, 12.0, 17.2, 13.9, 1.9), @(7.0, 15.9, 9.8, 15.2, 12.9, 15.5, 15.4, 16.9, 1.55))) {
        $pen = New-Object Drawing.Pen ([Drawing.Color]::FromArgb(18, 18, 18)), ($a[8] * $k)
        $pen.StartCap = 'Round'; $pen.EndCap = 'Round'
        $g.DrawBezier($pen, $a[0] * $k, $a[1] * $k, $a[2] * $k, $a[3] * $k, $a[4] * $k, $a[5] * $k, $a[6] * $k, $a[7] * $k)
        $pen.Dispose()
    }
    $g.Dispose()
    New-Item -ItemType Directory -Force (Split-Path -Parent $dest) | Out-Null
    $bmp.Save($dest, [Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
}

function Test-YtLink([string]$s) { $s -eq '' -or $s -eq 'liked' -or ($s -match 'youtube\.com/' -and $s -match '[?&]list=') }
function Test-StLink([string]$s) { $s -match '^https?://[^\s"]+$' }
function Test-SpLink([string]$s) { $s -eq '' -or $s -eq 'liked' -or $s -match '^spotify:' -or $s -match 'open\.spotify\.com/(intl-[a-z-]+/)?(playlist|album|artist|show)/' }

# --- look --------------------------------------------------------------------------------
$bg = [Drawing.Color]::FromArgb(18, 18, 22)
$panel = [Drawing.Color]::FromArgb(30, 30, 37)
$field = [Drawing.Color]::FromArgb(42, 42, 51)
$fg = [Drawing.Color]::FromArgb(240, 240, 244)
$dim = [Drawing.Color]::FromArgb(150, 152, 162)
$ytRed = [Drawing.Color]::FromArgb(255, 45, 70)
$spGreen = [Drawing.Color]::FromArgb(30, 185, 84)
$stBlue = [Drawing.Color]::FromArgb(40, 132, 235)
$fontUi = New-Object Drawing.Font('Segoe UI', 10)
$fontSmall = New-Object Drawing.Font('Segoe UI', 8.75)
$fontBold = New-Object Drawing.Font('Segoe UI Semibold', 10.5)
$fontTitle = New-Object Drawing.Font('Segoe UI Semibold', 17)

function New-Label($text, $x, $y, $w, $h, $font = $fontUi, $color = $fg) {
    $l = New-Object Windows.Forms.Label
    $l.Text = $text; $l.Location = "$x,$y"; $l.Size = "$w,$h"; $l.Font = $font; $l.ForeColor = $color; $l.BackColor = [Drawing.Color]::Transparent
    $l
}
function New-Button($text, $x, $y, $w, $h, $color) {
    $b = New-Object Windows.Forms.Button
    $b.Text = $text; $b.Location = "$x,$y"; $b.Size = "$w,$h"; $b.Font = $fontBold
    $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderSize = 0; $b.BackColor = $color; $b.ForeColor = $fg
    $b.Cursor = [Windows.Forms.Cursors]::Hand
    $b
}
function Set-Round($ctl, $r) {
    $p = New-Object Drawing.Drawing2D.GraphicsPath
    $w = $ctl.Width; $h = $ctl.Height; $d = 2 * $r
    $p.AddArc(0, 0, $d, $d, 180, 90); $p.AddArc($w - $d, 0, $d, $d, 270, 90)
    $p.AddArc($w - $d, $h - $d, $d, $d, 0, 90); $p.AddArc(0, $h - $d, $d, $d, 90, 90); $p.CloseFigure()
    $ctl.Region = New-Object Drawing.Region($p)
}

$form = New-Object Windows.Forms.Form
$form.Text = if ($isVodka) { 'Car Radio - VODKA' } else { 'Car Radio - LarpCity' }; $form.ClientSize = '520,608'; $form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedSingle'; $form.MaximizeBox = $false; $form.BackColor = $bg; $form.ForeColor = $fg; $form.Font = $fontUi

$form.Controls.Add((New-Label 'Car Radio' 28 20 300 36 $fontTitle))
$subtitle = New-Label 'Your music as a station on the radio wheel: Custom.' 30 58 470 20 $fontSmall $dim
$form.Controls.Add($subtitle)
$uninstall = New-Object Windows.Forms.LinkLabel
$uninstall.Text = 'Uninstall'; $uninstall.Location = '430,28'; $uninstall.Size = '70,20'; $uninstall.Font = $fontSmall
$uninstall.LinkColor = $dim; $uninstall.ActiveLinkColor = $fg; $uninstall.BackColor = [Drawing.Color]::Transparent; $uninstall.TextAlign = 'MiddleRight'
$form.Controls.Add($uninstall)

# Music from: three big toggles.
$form.Controls.Add((New-Label 'MUSIC FROM' 30 96 200 18 $fontSmall $dim))
$btnYt = New-Button 'YouTube Music' 28 116 148 46 $field
$btnSp = New-Button 'Spotify' 186 116 148 46 $field
$btnSt = New-Button 'Radio stream' 344 116 148 46 $field
$form.Controls.AddRange(@($btnYt, $btnSp, $btnSt)); Set-Round $btnYt 12; Set-Round $btnSp 12; Set-Round $btnSt 12

# One card per source.
function New-Card { $c = New-Object Windows.Forms.Panel; $c.Location = '28,178'; $c.Size = '464,214'; $c.BackColor = $panel; Set-Round $c 16; $c }
function New-Box($x, $y, $w) {
    $t = New-Object Windows.Forms.TextBox
    $t.Location = "$x,$y"; $t.Size = "$w,26"; $t.BackColor = $field; $t.ForeColor = $fg; $t.BorderStyle = 'FixedSingle'; $t.Font = $fontUi
    $t
}

$cardYt = New-Card
$cardYt.Controls.Add((New-Label 'Playlist link' 18 16 300 20 $fontBold))
$boxYt = New-Box 18 42 428; $cardYt.Controls.Add($boxYt)
$ytHint = New-Label "In YouTube Music: a playlist's Share > Copy link. Public and unlisted playlists play without signing in. Empty = your Liked songs (signed in)." 18 74 430 50 $fontSmall $dim
$cardYt.Controls.Add($ytHint)
$btnSignIn = New-Button 'Sign in (optional)' 18 136 170 36 $field; $cardYt.Controls.Add($btnSignIn); Set-Round $btnSignIn 10
$ytSignHint = New-Label 'For Liked songs, no ads with Premium, and age-restricted songs. Close that window when done.' 200 134 250 44 $fontSmall $dim
$ytFoot = New-Label 'Plays in a hidden browser window of its own; nothing to open first.' 18 182 430 20 $fontSmall $dim
$cardYt.Controls.AddRange(@($ytSignHint, $ytFoot))

$cardSp = New-Card
$cardSp.Controls.Add((New-Label 'Playlist link' 18 16 300 20 $fontBold))
$boxSp = New-Box 18 42 428; $cardSp.Controls.Add($boxSp)
$cardSp.Controls.Add((New-Label "In Spotify: a playlist's Share > Copy link to playlist (albums and artists work too). Empty = whatever Spotify played last; liked = your Liked Songs." 18 74 430 50 $fontSmall $dim))
$btnSpOpen = New-Button 'Open Spotify' 18 136 170 36 $field; $cardSp.Controls.Add($btnSpOpen); Set-Round $btnSpOpen 10
$spSignHint = New-Label 'Plays in your Spotify app: sign in there once. When the game ends Spotify is paused, not closed.' 200 134 250 44 $fontSmall $dim
$cardSp.Controls.Add($spSignHint)
$spFoot = New-Label 'Spotify shows for a moment when the game starts, then minimizes.' 18 182 430 20 $fontSmall $dim
$cardSp.Controls.Add($spFoot)

# A radio station's live stream, its name and its logo.
$cardSt = New-Card
$cardSt.Controls.Add((New-Label 'Stations' 18 12 160 20 $fontBold))
$lstSt = New-Object Windows.Forms.ListBox
$lstSt.Location = '18,36'; $lstSt.Size = '170,124'; $lstSt.BackColor = $field; $lstSt.ForeColor = $fg; $lstSt.BorderStyle = 'None'
$lstSt.Font = $fontUi; $lstSt.IntegralHeight = $false
$btnStAdd = New-Button '+ Add' 18 164 56 26 $field; $btnStDel = New-Button 'Remove' 78 164 62 26 $field
$btnStUp = New-Button ([string][char]0x25B2) 144 164 21 26 $field; $btnStDown = New-Button ([string][char]0x25BC) 167 164 21 26 $field
foreach ($b in $btnStAdd, $btnStDel, $btnStUp, $btnStDown) { $b.Font = $fontSmall }
$cardSt.Controls.AddRange(@($lstSt, $btnStAdd, $btnStDel, $btnStUp, $btnStDown))
$cardSt.Controls.Add((New-Label 'Stream link' 202 12 200 20 $fontBold))
$boxSt = New-Box 202 36 244
$cardSt.Controls.Add((New-Label 'Station name' 202 66 200 20 $fontBold))
$boxStName = New-Box 202 90 244
$cardSt.Controls.Add((New-Label 'Logo' 202 120 120 20 $fontBold))
$boxLogo = New-Box 202 144 158
$btnLogo = New-Button '...' 364 144 28 26 $field; $btnLogo.Font = $fontSmall
$picLogo = New-Object Windows.Forms.PictureBox
$picLogo.Location = '400,124'; $picLogo.Size = '46,46'; $picLogo.SizeMode = 'Zoom'; $picLogo.BackColor = $field
$cardSt.Controls.AddRange(@($boxSt, $boxStName, $boxLogo, $btnLogo, $picLogo)); Set-Round $picLogo 8
$stFoot = New-Label '.mp3 / .aac link, or .m3u / .pls. Empty name or logo: looked up on its website.' 18 192 430 18 $fontSmall $dim
$cardSt.Controls.Add($stFoot)
$form.Controls.AddRange(@($cardYt, $cardSp, $cardSt))

# It plays on the game's radio wheel (GTA6 Custom Radio): the Custom station.
$form.Controls.Add((New-Label 'ON THE RADIO WHEEL' 30 404 250 18 $fontSmall $dim))
$wheelNote = New-Label '' 30 424 362 34 $fontSmall $dim
$btnWheelSetup = New-Button 'Set up wheel' 398 426 94 28 $field
$btnWheelSetup.Font = $fontSmall; Set-Round $btnWheelSetup 8
$form.Controls.AddRange(@($wheelNote, $btnWheelSetup))

# Radio volume.
$volTitle = New-Label 'CUSTOM STATION VOLUME  (90% = AS LOUD AS THE GAME''S OWN)' 30 462 460 18 $fontSmall $dim
$form.Controls.Add($volTitle)
$vol = New-Object Windows.Forms.TrackBar
$vol.Location = '24,482'; $vol.Size = '400,40'; $vol.Minimum = 10; $vol.Maximum = 100; $vol.TickFrequency = 10; $vol.SmallChange = 5; $vol.LargeChange = 10; $vol.BackColor = $bg
$volLabel = New-Label '50%' 430 484 70 24 $fontBold
$form.Controls.AddRange(@($vol, $volLabel))
$vol.Add_ValueChanged({ $volLabel.Text = "$($vol.Value)%" })

# Bottom row.
$status = New-Label '' 30 526 460 20 $fontSmall $dim
$which = New-Object Windows.Forms.ComboBox
$which.DropDownStyle = 'DropDownList'; $which.Items.AddRange(@('Series X', 'Series S')); $which.SelectedIndex = 0
$which.Location = '28,560'; $which.Size = '110,28'; $which.BackColor = $field; $which.ForeColor = $fg; $which.FlatStyle = 'Flat'
$btnSave = New-Button 'Save' 150 554 110 40 $field
$btnPlay = New-Button 'Save && play' 272 554 220 40 $ytRed
$form.Controls.AddRange(@($status, $which, $btnSave, $btnPlay)); Set-Round $btnSave 12; Set-Round $btnPlay 12
# VODKA's launcher has its own Series X / S choice.
if ($isVodka -and (Test-Path $vodkaLauncher)) { $which.Visible = $false; $btnPlay.Text = 'Save && open launcher' }

# --- state -------------------------------------------------------------------------------
$script:source = 'ytmusic'
function Show-Source([string]$s) {
    $script:source = $s
    $cardYt.Visible = $s -eq 'ytmusic'; $cardSp.Visible = $s -eq 'spotify'; $cardSt.Visible = $s -eq 'stream'
    $btnYt.BackColor = if ($s -eq 'ytmusic') { $ytRed } else { $field }
    $btnSp.BackColor = if ($s -eq 'spotify') { $spGreen } else { $field }
    $btnSt.BackColor = if ($s -eq 'stream') { $stBlue } else { $field }
    $btnPlay.BackColor = switch ($s) { 'spotify' { $spGreen } 'stream' { $stBlue } default { $ytRed } }
}
$btnYt.Add_Click({ Show-Source 'ytmusic' })
$btnSp.Add_Click({ Show-Source 'spotify' })
$btnSt.Add_Click({ Show-Source 'stream' })

$v = Read-Ini
if ($v['setup_done'] -ne '1') {
    $subtitle.Text = $(if ($isVodka) { 'Pick your music, paste a playlist link, then ' } else { 'Welcome! Pick your music, paste a playlist link, then ' }) + $btnPlay.Text + '.'
    $subtitle.ForeColor = $fg; $subtitle.Font = $fontBold; $subtitle.Size = '470,22'
}
# radio_source: Car Radio's own key (the mod knows only ytmusic and spotify).
$src = if ($v['radio_source'] -in 'ytmusic', 'spotify', 'stream') { $v['radio_source'] } elseif ($v['source'] -eq 'spotify') { 'spotify' } else { 'ytmusic' }
$yl = if ($v['car_radio_ytmusic']) { "$($v['car_radio_ytmusic'])" } else { "$($v['ytmusic_playlist'])" }; if ($yl -eq 'liked') { $yl = '' }
$script:stations = Read-Stations
# Car Radio 1.1.0 kept one station in musicmode.ini, its logo as logo.png: into the list.
if ($script:stations.Count -eq 0 -and $v['stream_url']) {
    [void]$script:stations.Add([pscustomobject]@{ name = "$($v['stream_name'])"; url = "$($v['stream_url'])"; logo = "$($v['stream_logo'])" })
    if (Test-Path -LiteralPath $stLogo) {
        $to = Get-LogoPath $v['stream_url']; New-Item -ItemType Directory -Force (Split-Path -Parent $to) | Out-Null
        Copy-Item -LiteralPath $stLogo -Destination $to -Force
    }
}
$script:loadingSt = $false
function Get-StLabel($st) { if ($st.name) { $st.name } elseif ($st.url) { try { ([Uri]$st.url).Host } catch { $st.url } } else { '(new station)' } }
function Show-Stations([int]$select) {
    $script:loadingSt = $true
    $lstSt.Items.Clear()
    foreach ($st in $script:stations) { [void]$lstSt.Items.Add((Get-StLabel $st)) }
    $script:loadingSt = $false
    if ($script:stations.Count -gt 0) { $lstSt.SelectedIndex = [Math]::Max(0, [Math]::Min($select, $script:stations.Count - 1)) } else { Show-Station }
}
function Show-Station {
    $i = $lstSt.SelectedIndex
    $script:loadingSt = $true
    $on = $i -ge 0
    foreach ($c in $boxSt, $boxStName, $boxLogo, $btnLogo) { $c.Enabled = $on }
    $boxSt.Text = if ($on) { $script:stations[$i].url } else { '' }
    $boxStName.Text = if ($on) { $script:stations[$i].name } else { '' }
    $boxLogo.Text = if ($on) { $script:stations[$i].logo } else { '' }
    $btnStDel.Enabled = $on; $btnStUp.Enabled = $i -gt 0; $btnStDown.Enabled = $on -and $i -lt $script:stations.Count - 1
    $script:loadingSt = $false
    Show-LogoPreview
}
# What is typed goes into the selected station at once.
function Update-Station {
    if ($script:loadingSt) { return }
    $i = $lstSt.SelectedIndex
    if ($i -lt 0) { return }
    $st = $script:stations[$i]
    $st.url = $boxSt.Text.Trim(); $st.name = $boxStName.Text.Trim(); $st.logo = $boxLogo.Text.Trim()
    $label = Get-StLabel $st
    if ($lstSt.Items[$i] -ne $label) { $script:loadingSt = $true; $lstSt.Items[$i] = $label; $script:loadingSt = $false }
}
$lstSt.Add_SelectedIndexChanged({ if (-not $script:loadingSt) { Show-Station } })
foreach ($b in $boxSt, $boxStName, $boxLogo) { $b.Add_TextChanged({ Update-Station }) }
$btnStAdd.Add_Click({
    [void]$script:stations.Add([pscustomobject]@{ name = ''; url = ''; logo = '' })
    Show-Stations ($script:stations.Count - 1); $boxSt.Focus()
})
$btnStDel.Add_Click({
    $i = $lstSt.SelectedIndex; if ($i -lt 0) { return }
    $script:stations.RemoveAt($i); Show-Stations $i
})
function Move-Station([int]$by) {
    $i = $lstSt.SelectedIndex; $j = $i + $by
    if ($i -lt 0 -or $j -lt 0 -or $j -ge $script:stations.Count) { return }
    $t = $script:stations[$i]; $script:stations[$i] = $script:stations[$j]; $script:stations[$j] = $t
    Show-Stations $j
}
$btnStUp.Add_Click({ Move-Station -1 })
$btnStDown.Add_Click({ Move-Station 1 })
Show-Stations 0
$btnLogo.Add_Click({
    $d = New-Object Windows.Forms.OpenFileDialog
    $d.Title = 'The station''s logo'; $d.Filter = 'Pictures|*.png;*.jpg;*.jpeg;*.gif;*.bmp;*.ico|All files|*.*'
    if ($d.ShowDialog() -eq 'OK') { $boxLogo.Text = $d.FileName }
})
$boxYt.Text = $yl
$boxSp.Text = "$($v['spotify_playlist'])"
# The wheel's Custom station has its own volume (radio.ini volume, 90 = as loud as the game's stations).
$script:wheelVol = 90
$wv = 0; if ([int]::TryParse("$((Read-Ini $wheelIni)['volume'])", [ref]$wv)) { $script:wheelVol = [Math]::Max(10, [Math]::Min(100, $wv)) }

# Car Radio plays on the radio wheel only (saved as radio_mode = wheel).
$script:plays = 'wheel'
function Update-WheelNote {
    $btnWheelSetup.Visible = $false
    if (-not (Test-WheelInstalled)) {
        $wheelNote.ForeColor = $fg
        $wheelNote.Text = 'The radio wheel needs GTA6 Custom Radio and the VISE loader (downloaded from GitHub).'
        $btnWheelSetup.Visible = $true; $btnWheelSetup.Text = 'Set up wheel'
        return
    }
    # VODKA's launcher can switch VISE off: it renames the loader to xinput1_4.dll.off.
    if (-not (Test-ViseLoader) -and (Test-Path -LiteralPath (Join-Path $runner 'xinput1_4.dll.off'))) {
        $wheelNote.ForeColor = $ytRed
        $wheelNote.Text = 'VISE is switched off (xinput1_4.dll.off), so Custom is not on the wheel. Turn it on here or in the VODKA launcher.'
        $btnWheelSetup.Visible = $true; $btnWheelSetup.Text = 'Turn on VISE'
        return
    }
    if (-not (Test-ViseLoader)) {
        $wheelNote.ForeColor = $fg
        $wheelNote.Text = 'GTA6 Custom Radio is here, but the VISE loader (xinput1_4.dll) is missing.'
        $btnWheelSetup.Visible = $true; $btnWheelSetup.Text = 'Repair'
        return
    }
    $wheelNote.ForeColor = $dim
    $wheelNote.Text = "Pick Custom on the radio wheel, then the `"$wheelName`" source (Page Down / X). Radio off = silent."
    if ($script:source -eq 'spotify') { $wheelNote.Text = 'Pick Custom on the radio wheel, then its Spotify source (Page Down / X). Radio off = silent.' }
    if ($script:source -eq 'stream') { $wheelNote.Text = 'Pick Custom, then its source named Spotify (Page Down / X). Next / previous song change the station.' }
}
function Show-Plays {
    $volLabel.Text = "$($vol.Value)%"
    # The cards say how the music gets to the game on the wheel.
    $btnSignIn.Visible = $false; $ytSignHint.Visible = $false
    $ytHint.Text = "In YouTube Music or YouTube: a playlist's Share > Copy link. It must be public or unlisted: the radio wheel downloads the songs as they play (no sign-in, no ads)."
    $ytFoot.Text = 'First time: the wheel fetches yt-dlp, Deno and FFmpeg (about 150 MB).'
    $spFoot.Text = 'Spotify opens on this playlist with Save && play: press play there once.'
    $spSignHint.Text = 'Sign in there once. The game plays it through the car, and turns the app itself down meanwhile.'
    if ($subtitle.Font -ne $fontBold) { $subtitle.Text = 'Your music as a station on the radio wheel: Custom.' }
    Update-WheelNote
}
$btnYt.Add_Click({ Show-Plays })
$btnSp.Add_Click({ Show-Plays })
$btnSt.Add_Click({ Show-Plays })

Show-Source $src
$vol.Value = $script:wheelVol
Show-Plays

function Save-Settings {
    $yl = $boxYt.Text.Trim(); $sl = $boxSp.Text.Trim()
    $stream = $script:source -eq 'stream'
    if (-not (Test-YtLink $yl)) { $status.ForeColor = $ytRed; $status.Text = 'That is not a YouTube Music playlist link (it needs "list=").'; return $false }
    if (-not (Test-SpLink $sl)) { $status.ForeColor = $ytRed; $status.Text = 'That is not a Spotify playlist, album or artist link.'; return $false }
    if ($stream) {
        # Stations with nothing typed in are left out; a station needs its stream link.
        for ($i = $script:stations.Count - 1; $i -ge 0; $i--) { $st = $script:stations[$i]; if (-not ($st.url -or $st.name -or $st.logo)) { $script:stations.RemoveAt($i) } }
        Show-Stations $lstSt.SelectedIndex
        if ($script:stations.Count -eq 0) { $status.ForeColor = $ytRed; $status.Text = 'Add a station (+ Add) and paste its stream link.'; return $false }
        for ($i = 0; $i -lt $script:stations.Count; $i++) {
            if (-not (Test-StLink $script:stations[$i].url)) { $lstSt.SelectedIndex = $i; $status.ForeColor = $ytRed; $status.Text = "Paste $(Get-StLabel $script:stations[$i])'s stream link (it starts with http:// or https://)."; return $false }
        }
    }
    $wheel = $true
    if (-not (Test-WheelInstalled)) { $status.ForeColor = $ytRed; $status.Text = 'Set up the radio wheel first: press Set up wheel.'; return $false }
    # The wheel downloads the songs itself: it plays only links anyone can open.
    if ($wheel -and $script:source -eq 'ytmusic' -and -not $yl) { $status.ForeColor = $ytRed; $status.Text = 'On the radio wheel, paste a public or unlisted playlist link (Liked songs are private).'; return $false }
    $script:wheelVol = $vol.Value

    $old = Read-Ini
    $logoNote = ''
    $sn = ''
    if ($stream) {
        # Each station's logo: given by hand, else found on its website. Name: given, else found.
        $before = @{}; foreach ($st in (Read-Stations)) { $before[$st.url] = $st.logo }
        $form.Cursor = 'WaitCursor'
        try {
            foreach ($st in $script:stations) {
                $status.ForeColor = $dim; $status.Text = "Looking up $(Get-StLabel $st)..."; $form.Refresh()
                $dest = Get-LogoPath $st.url
                $have = Test-Path -LiteralPath $dest
                if ($st.logo) {
                    if (-not $have -or -not $before.ContainsKey($st.url) -or $before[$st.url] -ne $st.logo) {
                        if (-not (Set-LogoFrom $st.logo $dest)) { $logoNote = " $(Get-StLabel $st)'s logo could not be read (PNG, JPG, GIF, BMP or ICO)." }
                    }
                } elseif (-not $have -or -not $st.name) {
                    $f = Find-StationLogo $st.url $(if ($have) { Join-Path $env:TEMP 'car-radio-logo-unused.png' } else { $dest })
                    if (-not $st.name -and $f.name) { $st.name = $f.name }
                    if (-not (Test-Path -LiteralPath $dest)) { $logoNote = " No logo found for $(Get-StLabel $st): give one under Logo." }
                }
                if (-not $st.name) { $st.name = ([Uri]$st.url).Host }
                $st.name = $st.name -replace "[;`t`r`n]", ' '
            }
        } finally { $form.Cursor = 'Default' }
        Show-Stations $lstSt.SelectedIndex
        try { Write-Stations $script:stations } catch { $status.ForeColor = $ytRed; $status.Text = "Could not save the stations: $($_.Exception.Message)"; return $false }
        $sn = if ($script:stations.Count -eq 1) { $script:stations[0].name } else { "$($script:stations.Count) stations" }
    }
    # Custom's name and logo on the wheel: one station's own; several: "Car Radio" (each station's
    # logo shows when you change station); Spotify: the Spotify logo.
    $wheelName = if ($stream -and $script:stations.Count -eq 1) { $script:stations[0].name } elseif ($stream) { 'Car Radio' } else { '' }
    $wheelLogo = if ($stream -and $script:stations.Count -eq 1) { Get-LogoPath $script:stations[0].url }
                 elseif ($script:source -eq 'spotify') { $p = Join-Path $stDir 'spotify-logo.png'; Save-SpotifyLogo $p; $p } else { $null }
    if ($wheelLogo -and -not (Test-Path -LiteralPath $wheelLogo)) { $wheelLogo = $null }

    $set = @{
        radio_source      = $script:source
        car_radio_ytmusic = $yl
        spotify_playlist  = $sl
        car_radio_wheel_name = $wheelName
        radio_mode        = 'wheel'
        setup_done        = '1'
    }
    try {
        Write-Ini $set
        # Car Radio shows its own song card on the wheel: the wheel's card would show it twice.
        $w = @{ mode = 'wheel'; volume = "$($script:wheelVol)"; spotify = '1'; now_playing = '0' }
        # Stations play in Car Radio's hidden browser window: the wheel steers it as its Spotify
        # source's web player.
        if ($stream) { $w.spotify_player = 'browser'; $w.spotify_launch = '0'; $w.station_name = $wheelName }
        if ($wheelLogo) { $w.custom_logo = 'logo.png' }
        Write-Ini $w $wheelIni '='
        if (-not $stream) { Reset-WheelStream $old }
        if ($wheelLogo) { Set-WheelLogo $wheelLogo } elseif ($stream) { Set-WheelLogo $null }
        # YouTube Music: its own source on Custom. Spotify and streams: the wheel's Spotify source.
        Set-WheelLink $(if ($script:source -eq 'ytmusic') { $yl } else { '' })
    } catch { $status.ForeColor = $ytRed; $status.Text = "Could not save: $($_.Exception.Message)"; return $false }
    $status.ForeColor = $dim
    $where = 'on the radio wheel'
    $what = switch ($script:source) { 'spotify' { 'Spotify' } 'stream' { $sn } default { 'YouTube Music' } }
    $status.Text = "Saved: $what $where, at $($vol.Value)%.$logoNote"
    # The wheel plays the music: the old drive-detecting mod (Car Radio 1.3 and before) stays off;
    # the toast app is on (song cards, streams, Spotify kept going when you leave the car).
    if (Test-GameRunning) { $status.Text += ' Restart the game for this to apply.' }
    else {
        try { Set-ModOn 'musicmode.dll' $false; Set-ModOn 'carradio-toast.dll' $true }
        catch { $status.ForeColor = $ytRed; $status.Text = "Saved, but could not switch the mod: $($_.Exception.Message)"; return $false }
    }
    $true
}

# The wheel back from playing Car Radio's stream: its Spotify source back to the Spotify app,
# Custom's name and logo back to what they were. $old: musicmode.ini as it was.
function Reset-WheelStream($old) {
    $cur = Read-Ini $wheelIni
    $w = @{}
    if ($cur['spotify_player'] -eq 'browser' -and $old['radio_source'] -eq 'stream') { $w.spotify_player = 'auto'; $w.spotify_launch = '1' }
    # Custom's name back, if it is still the one Car Radio gave it.
    $given = if ($old['car_radio_wheel_name']) { $old['car_radio_wheel_name'] } else { $old['stream_name'] }
    if ($given -and $cur['station_name'] -eq $given) { $w.station_name = 'Custom' }
    if ($w.Count) { Write-Ini $w $wheelIni '=' }
    Set-WheelLogo $null
}

# Custom's logo on the wheel (plugins\gta6-custom-radio\logo.png): the station's, or back to what
# was there before. A logo of your own is kept aside as logo.before-car-radio.png meanwhile.
function Set-WheelLogo([string]$from) {
    $logo = Join-Path $wheelDir 'logo.png'
    $mark = Join-Path $wheelDir 'logo.car-radio'          # says logo.png is Car Radio's
    $kept = Join-Path $wheelDir 'logo.before-car-radio.png'
    if ($from) {
        if ((Test-Path -LiteralPath $logo) -and -not (Test-Path -LiteralPath $mark)) { Move-Item -LiteralPath $logo -Destination $kept -Force }
        Copy-Item -LiteralPath $from -Destination $logo -Force
        Set-Content -LiteralPath $mark -Value 'logo.png is the radio stream''s logo, put there by Car Radio.'
    } elseif (Test-Path -LiteralPath $mark) {
        Remove-Item -LiteralPath $logo, $mark -Force -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $kept) { Move-Item -LiteralPath $kept -Destination $logo -Force }
    }
}

# The Spotify link as the app's own URI, so Spotify opens on it ($null: whatever played last).
function Get-SpotifyUri([string]$s) {
    if ($s -eq 'liked') { return 'spotify:collection:tracks' }
    if ($s -match '^spotify:') { return $s }
    if ($s -match 'open\.spotify\.com/(?:intl-[a-z-]+/)?(playlist|album|artist|show)/([A-Za-z0-9]+)') { return "spotify:$($Matches[1]):$($Matches[2])" }
    $null
}
# Before the game on the wheel with Spotify: open Spotify on the playlist. The wheel's Spotify
# source steers whatever Spotify has, so press play there once.
function Open-SpotifyForWheel {
    if ($script:plays -ne 'wheel' -or $script:source -ne 'spotify') { return }
    $uri = Get-SpotifyUri $boxSp.Text.Trim()
    try { Start-Process $(if ($uri) { $uri } else { 'spotify:' }) } catch { }
}

$btnSave.Add_Click({ [void](Save-Settings) })
$btnPlay.Add_Click({
    if (-not (Save-Settings)) { return }
    Open-SpotifyForWheel
    if ($isVodka) {
        if (Test-Path $vodkaLauncher) { Start-Process -FilePath $vodkaLauncher -WorkingDirectory $larp; $form.Close(); return }
        $play = Join-Path $larp 'play.ps1'
        if (-not (Test-Path $play)) { $status.ForeColor = $ytRed; $status.Text = 'vodka-launcher.exe or play.ps1 not found next to the mods folder.'; return }
        $console = if ($which.SelectedIndex -eq 1) { 'series-s' } else { 'series-x' }
        # A visible window: play.ps1 asks for the game folder the first time and shows progress.
        Start-Process powershell -ArgumentList "-NoProfile -ExecutionPolicy Bypass -NoExit -File `"$play`" -Console $console" -WorkingDirectory $larp
        $form.Close(); return
    }
    $cmd = if ($which.SelectedIndex -eq 1) { 'series-s.cmd' } else { 'series-x.cmd' }
    $path = Join-Path $larp $cmd
    if (-not (Test-Path $path)) { $status.ForeColor = $ytRed; $status.Text = "$cmd not found next to the mods folder."; return }
    Start-Process -FilePath $path -WorkingDirectory $larp
    $form.Close()
})
$btnSignIn.Add_Click({
    $c = Join-Path $mods 'youtube-music-sign-in.cmd'
    if (Test-Path $c) { Start-Process -FilePath $c -WorkingDirectory $mods -WindowStyle Hidden; $status.ForeColor = $dim; $status.Text = 'Sign in in the window that opened, then close it.' }
})
$uninstall.Add_LinkClicked({
    if (Get-Process larp, vodka -ErrorAction SilentlyContinue) {
        [Windows.Forms.MessageBox]::Show('Close the game first, then uninstall.', 'Car Radio') | Out-Null; return
    }
    $ok = [Windows.Forms.MessageBox]::Show("Remove Car Radio from this game folder?`n`nThis deletes the mod, its settings and its YouTube Music player (with its sign-in). Your game, saves and your own browser and Spotify are not touched. The radio wheel (GTA6 Custom Radio) stays: remove it with its own installer.", 'Uninstall Car Radio', 'YesNo', 'Question')
    if ($ok -ne 'Yes') { return }
    $left = Remove-CarRadio
    $msg = if ($left) { "Removed, except: $($left -join ', ') (in use?). Delete them from the mods folder by hand." } else { 'Car Radio is removed.' }
    [Windows.Forms.MessageBox]::Show($msg, 'Car Radio') | Out-Null
    $form.Close()
})
function Remove-CarRadio {
    $mine = Read-Ini   # before musicmode.ini goes
    # The radio stream's browser (car-radio-stream\player.pid) must not be running either.
    $pidFile = Join-Path $stDir 'player.pid'
    if (Test-Path -LiteralPath $pidFile) {
        $id = ((Get-Content -LiteralPath $pidFile -Raw) -split ' ')[0]
        if ($id -match '^\d+$') { & taskkill.exe /PID $id /T /F 2>$null | Out-Null }
    }
    # Its own browser (the YouTube Music player) must not be running.
    Get-CimInstance Win32_Process -Filter "Name='brave.exe' OR Name='chrome.exe' OR Name='msedge.exe'" |
        Where-Object { $_.CommandLine -like "*$(Join-Path $mods 'musicmode-player')*" -and $_.CommandLine -notlike '*--type=*' } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    Start-Sleep -Milliseconds 800
    Get-Process CarRadioToast -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    $files = 'musicmode.dll', 'musicmode.ini', 'musicmode.default.ini', 'musicmode.log', 'musicmode.state', 'youtube-music-sign-in.cmd', 'car-radio.ps1', 'README-Car-Radio.txt', 'carradio-toast.dll', 'musicmode.dll.off', 'carradio-toast.dll.off'
    $left = @()
    foreach ($f in $files) { $p = Join-Path $mods $f; if (Test-Path $p) { try { Remove-Item $p -Force -ErrorAction Stop } catch { $left += $f } } }
    $toast = Join-Path $mods 'car-radio-toast'
    if (Test-Path $toast) { try { Remove-Item $toast -Recurse -Force -ErrorAction Stop } catch { $left += 'car-radio-toast' } }
    $prof = Join-Path $mods 'musicmode-player'
    if (Test-Path $prof) { try { Remove-Item $prof -Recurse -Force -ErrorAction Stop } catch { $left += 'musicmode-player' } }
    $cmd = Join-Path $larp 'Car Radio.cmd'; if (Test-Path $cmd) { Remove-Item $cmd -Force -ErrorAction SilentlyContinue }
    # The radio wheel stays (it is GTA6 Custom Radio's, with its own uninstaller): only Car Radio's
    # source leaves it, and the copy of its setup.
    if (Test-Path -LiteralPath $wheelLinks) { try { Set-WheelLink '' } catch { $left += 'youtube.txt (Car Radio line)' } }
    # A radio stream on the wheel: the wheel's Spotify source back to the Spotify app, Custom's name
    # and logo back to what they were.
    if (Test-Path -LiteralPath $wheelIni) { try { Reset-WheelStream $mine; Write-Ini @{ now_playing = '1' } $wheelIni '=' } catch { $left += 'radio.ini (stream settings)' } }
    if (Test-Path -LiteralPath $stDir) { try { Remove-Item -LiteralPath $stDir -Recurse -Force -ErrorAction Stop } catch { $left += 'car-radio-stream' } }
    $setup = Join-Path $larp 'car-radio-wheel'
    if (Test-Path -LiteralPath $setup) { try { Remove-Item -LiteralPath $setup -Recurse -Force -ErrorAction Stop } catch { $left += 'car-radio-wheel' } }
    $left
}

# Set up wheel / Repair: GTA6 Custom Radio's own installer, in a window of its own (it shows what
# it downloads: the VISE loader from GitHub, and the radio's files from this package).
$script:setupProc = $null
$setupLog = Join-Path $wheelHome 'setup.log'
$setupCode = Join-Path $wheelHome 'setup.exitcode'
$setupTimer = New-Object Windows.Forms.Timer
$setupTimer.Interval = 1000
$setupTimer.Add_Tick({
    if ($script:setupProc -and -not $script:setupProc.HasExited) { return }
    $setupTimer.Stop(); $btnWheelSetup.Enabled = $true
    # VISE's own keyboard plugin doubles the keys of VODKA and LarpCity, which read the keyboard
    # themselves (its README says so too): off, in VISE's own place for switched-off plugins.
    $mnk = Join-Path $runner 'plugins\vise-mnk.asi'
    if (Test-Path -LiteralPath $mnk) {
        $off = Join-Path $runner 'plugins\.disabled'
        New-Item -ItemType Directory -Force $off | Out-Null
        if (-not (Test-Path -LiteralPath (Join-Path $off 'vise-mnk.asi'))) { Move-Item -LiteralPath $mnk -Destination $off -ErrorAction SilentlyContinue }
    }
    Update-WheelNote
    # What the setup said: its exit code and, when it stopped, its last error or warning.
    $code = $null; try { $code = [int](Get-Content -LiteralPath $setupCode -TotalCount 1 -ErrorAction Stop) } catch { }
    $why = ''
    if (Test-Path -LiteralPath $setupLog) {
        $said = @(Get-Content -LiteralPath $setupLog -ErrorAction SilentlyContinue | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^\[(ERROR|ERR|WARN|!|X)\]|error|cancel|stopped|could not|couldn''t|not found|running' -and $_ -notmatch '^Exit codes' })
        if ($said.Count) { $why = ($said[-1] -replace '^\[[^\]]*\]\s*', '') }
    }
    if ((Test-WheelInstalled) -and (Test-ViseLoader) -and ($code -eq 0 -or $null -eq $code)) { $status.ForeColor = $dim; $status.Text = 'The radio wheel is set up. Save to hand it your playlist.' }
    else {
        $status.ForeColor = $ytRed
        $status.Text = "The radio wheel was not set up$(if ($null -ne $code) { " (code $code)" }): $(if ($why) { $why } else { 'see the setup window' }). Full log: car-radio-wheel\setup.log"
    }
})
$btnWheelSetup.Add_Click({
    if (Test-GameRunning) { $status.ForeColor = $ytRed; $status.Text = 'Close the game first, then set up the radio wheel.'; return }
    if ($btnWheelSetup.Text -eq 'Turn on VISE') {
        try {
            Move-Item -LiteralPath (Join-Path $runner 'xinput1_4.dll.off') -Destination (Join-Path $runner 'xinput1_4.dll') -ErrorAction Stop
            $status.ForeColor = $dim; $status.Text = 'VISE is on again: Custom is back on the wheel next time the game starts.'
        } catch { $status.ForeColor = $ytRed; $status.Text = "Could not turn VISE on: $($_.Exception.Message)" }
        Update-WheelNote
        return
    }
    $ok = [Windows.Forms.MessageBox]::Show("Set up the radio wheel in`n$runner`n`nThis downloads and installs GTA6 Custom Radio by kunaiss (github.com/kunaiss/GTA-6-Custom-Radio-Station, about 18 MB) and the VISE loader by letilav0 (github.com/letilav0/VISE) that loads it. A window shows each step.`n`nThe radio wheel is a separate mod with its own rules: see its README in car-radio-wheel.", 'Car Radio: radio wheel', 'OKCancel', 'Question')
    if ($ok -ne 'OK') { return }
    # Another mod's XInput loader in the runner's folder: the setup, asking no questions, stops rather
    # than replace it. Asked here instead; yes = it is kept aside (xinput1_4.dll.before-car-radio).
    $xi = Join-Path $runner 'xinput1_4.dll'
    if ((Test-Path -LiteralPath $xi) -and -not (Test-Path -LiteralPath (Join-Path $runner 'vise_core.dll'))) {
        $ans = [Windows.Forms.MessageBox]::Show("$runner already has an xinput1_4.dll from another mod (a loader such as Weather Fix). The radio wheel needs VISE's loader in its place.`n`nYes: keep the other one aside as xinput1_4.dll.before-car-radio and go on (the mod it loads stops loading; rename it back to undo).`nNo: stop, nothing changes.", 'Car Radio: radio wheel', 'YesNo', 'Warning')
        if ($ans -ne 'Yes') { $status.ForeColor = $ytRed; $status.Text = 'Wheel setup stopped: another mod''s xinput1_4.dll is in that folder.'; return }
        try { Move-Item -LiteralPath $xi -Destination (Join-Path $runner 'xinput1_4.dll.before-car-radio') -Force -ErrorAction Stop }
        catch { $status.ForeColor = $ytRed; $status.Text = "Could not move xinput1_4.dll: $($_.Exception.Message)"; return }
    }
    $setup = Find-WheelSetup
    if (-not $setup) {
        $form.Cursor = 'WaitCursor'; $status.ForeColor = $dim; $status.Text = 'Downloading GTA6 Custom Radio...'; $form.Refresh()
        try { $setup = Get-WheelSetup } catch { $status.ForeColor = $ytRed; $status.Text = "Could not download the radio wheel: $($_.Exception.Message)"; return }
        finally { $form.Cursor = 'Default' }
        if (-not $setup) { $status.ForeColor = $ytRed; $status.Text = 'The radio wheel download had no installer in it.'; return }
    }
    # /install: no questions; VISE's own mouse-and-keyboard plugin is turned off, since VODKA and
    # LarpCity read the keyboard themselves.
    # Its window shows each step, and everything it says is kept in car-radio-wheel\setup.log (with
    # its exit code beside it) so a setup that stops can be read afterwards.
    New-Item -ItemType Directory -Force $wheelHome | Out-Null
    Remove-Item -LiteralPath $setupLog, $setupCode -Force -ErrorAction SilentlyContinue
    $run = Join-Path $wheelHome 'run-setup.ps1'
    [IO.File]::WriteAllText($run, @'
param([string]$Setup, [string]$Runner, [string]$Log, [string]$Code)
$host.UI.RawUI.WindowTitle = 'Car Radio: setting up the radio wheel'
"Car Radio: radio wheel setup, $(Get-Date -Format 'yyyy-MM-dd HH:mm')" | Set-Content -LiteralPath $Log -Encoding UTF8
"Runner folder: $Runner" | Add-Content -LiteralPath $Log -Encoding UTF8
& cmd.exe /d /c "`"$Setup`" /install `"$Runner`" 2>&1" | ForEach-Object { Write-Host $_; Add-Content -LiteralPath $Log -Value $_ -Encoding UTF8 }
$rc = $LASTEXITCODE
"exit code: $rc" | Add-Content -LiteralPath $Log -Encoding UTF8
"$rc" | Set-Content -LiteralPath $Code
Write-Host ''
if ($rc -eq 0) { Write-Host 'Done. You can close this window.' -ForegroundColor Green }
else { Write-Host "The setup stopped (code $rc). Its messages are above and in $Log" -ForegroundColor Yellow }
Read-Host 'Press Enter to close'
'@, (New-Object Text.UTF8Encoding $true))
    $script:setupProc = Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$run`" -Setup `"$setup`" -Runner `"$runner`" -Log `"$setupLog`" -Code `"$setupCode`"" -PassThru
    $btnWheelSetup.Enabled = $false
    $status.ForeColor = $dim; $status.Text = 'Setting up the radio wheel in its own window...'
    $setupTimer.Start()
})
$btnSpOpen.Add_Click({ Start-Process 'spotify:'; $status.ForeColor = $dim; $status.Text = 'Spotify opened: sign in there if it asks.' })

# --- look: dark, with a dusk-coloured header ----------------------------------------------------------
# A painted header (a night-to-sunset sky, a striped sun on the sea, palm silhouettes), condensed
# lettering, buttons that draw sunset gradients, rounded fields and a slider of its own. Applied
# after everything above is built, so the logic above only sets plain colors.
$W = $form.ClientSize.Width
$hdrH = 96
$shift = $hdrH - 82
$neonPink = [Drawing.Color]::FromArgb(255, 79, 154)
$sunOrange = [Drawing.Color]::FromArgb(255, 146, 72)
$teal = [Drawing.Color]::FromArgb(38, 214, 196)
$night = [Drawing.Color]::FromArgb(20, 8, 31)
function Get-Font([string]$family, [float]$size, [string]$style = 'Regular') {
    $f = New-Object Drawing.Font($family, $size, [Drawing.FontStyle]$style)
    if ($f.Name -ne $family) { $f = New-Object Drawing.Font('Segoe UI Semibold', ($size * 0.92), ([Drawing.FontStyle]$style)) }
    $f
}
$fontCond = Get-Font 'Bahnschrift SemiBold Condensed' 11.5
$fontCondSmall = Get-Font 'Bahnschrift SemiBold Condensed' 9.5
$fontCondTitle = Get-Font 'Bahnschrift Bold Condensed' 34
$fontLabel = Get-Font 'Bahnschrift SemiBold' 10

# The header: a quiet dusk gradient and the name, nothing more.
function New-HeaderArt([int]$w, [int]$h) {
    $bmp = New-Object Drawing.Bitmap $w, $h
    $g = [Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAliasGridFit'
    $sky = New-Object Drawing.Drawing2D.LinearGradientBrush((New-Object Drawing.Rectangle 0, 0, $w, $h), [Drawing.Color]::Black, [Drawing.Color]::Black, 0)
    $blend = New-Object Drawing.Drawing2D.ColorBlend
    $blend.Colors = @([Drawing.Color]::FromArgb(30, 16, 52), [Drawing.Color]::FromArgb(58, 24, 78), [Drawing.Color]::FromArgb(120, 38, 92))
    $blend.Positions = @(0, 0.6, 1)
    $sky.InterpolationColors = $blend
    $g.FillRectangle($sky, 0, 0, $w, $h)
    $line = New-Object Drawing.Drawing2D.LinearGradientBrush((New-Object Drawing.Rectangle 0, 0, $w, 2), $neonPink, $sunOrange, 0)
    $g.FillRectangle($line, 0, $h - 2, $w, 2)
    $title = New-Object Drawing.Drawing2D.GraphicsPath
    $title.AddString('Car Radio', $fontCondTitle.FontFamily, [int][Drawing.FontStyle]::Bold, 34, (New-Object Drawing.Point 26, 14), [Drawing.StringFormat]::GenericTypographic)
    $g.FillPath([Drawing.Brushes]::White, $title)
    $g.Dispose()
    $bmp
}

# Header: the picture, with the subtitle and Uninstall on it.
foreach ($c in @($form.Controls)) { if ($c -is [Windows.Forms.Label] -and $c.Text -eq 'Car Radio') { $form.Controls.Remove($c) } }
foreach ($c in @($form.Controls)) { if ($c.Top -ge 80) { $c.Top += $shift } }
$form.ClientSize = New-Object Drawing.Size $W, ($form.ClientSize.Height + $shift)
$header = New-Object Windows.Forms.Panel
$header.Location = '0,0'; $header.Size = "$W,$hdrH"; $header.BackgroundImage = New-HeaderArt $W $hdrH
$form.Controls.Remove($subtitle); $form.Controls.Remove($uninstall)
$subtitle.Location = '28,58'; $subtitle.Size = '460,30'; $subtitle.ForeColor = [Drawing.Color]::FromArgb(215, 200, 225); $subtitle.Font = $fontCondSmall
$subtitle.Add_TextChanged({ $this.Font = $fontCondSmall; $this.Size = '460,30' })
$subtitle.Font = $fontCondSmall
$tag = New-Label $(if ($isVodka) { 'ON VODKA' } else { 'ON LARPCITY' }) 176 30 110 18 $fontCondSmall ([Drawing.Color]::FromArgb(170, 150, 190))
$uninstall.Location = "$($W - 92),8"; $uninstall.LinkColor = [Drawing.Color]::FromArgb(210, 255, 220, 235); $uninstall.Font = $fontCondSmall
$header.Controls.AddRange(@($subtitle, $tag, $uninstall))
$form.Controls.Add($header)
$form.BackColor = [Drawing.Color]::FromArgb(16, 9, 28)

# Every control: the night palette, condensed lettering for headings.
function Set-Look($parent) {
    foreach ($c in @($parent.Controls)) {
        if ($c -is [Windows.Forms.Label] -and -not ($c -is [Windows.Forms.LinkLabel]) -and $c.Parent -ne $header) {
            if ($c.Font -eq $fontSmall -and $c.Text -cmatch '^[A-Z0-9 ()%=''.,]+$') { $c.Font = $fontLabel; $c.ForeColor = [Drawing.Color]::FromArgb(160, 140, 180) }
            elseif ($c.Font -eq $fontBold) { $c.Font = $fontCond }
        }
        if ($c -is [Windows.Forms.Panel] -and $c -ne $header -and $c.BackColor -eq $panel) {
            $c.BackColor = [Drawing.Color]::FromArgb(30, 19, 52)
        }
        if ($c.HasChildren) { Set-Look $c }
    }
}
Set-Look $form

# Buttons draw themselves, flat; hover lifts them a little.
$fieldDark = [Drawing.Color]::FromArgb(44, 31, 74)
function Set-ButtonLook($parent) {
    foreach ($b in @($parent.Controls)) {
        if ($b -is [Windows.Forms.Button]) {
            $b.Tag = @{ hover = $false }
            if ($b.Font -eq $fontBold) { $b.Font = $fontCond } elseif ($b.Font -eq $fontSmall) { $b.Font = $fontCondSmall }
            $b.Add_MouseEnter({ $this.Tag.hover = $true; $this.Invalidate() })
            $b.Add_MouseLeave({ $this.Tag.hover = $false; $this.Invalidate() })
            $b.Add_Paint({
                $g = $_.Graphics; $g.SmoothingMode = 'AntiAlias'
                $rect = New-Object Drawing.Rectangle 0, 0, $this.Width, $this.Height
                $on = $this.BackColor.ToArgb() -ne $field.ToArgb()
                if ($on) {
                    $br = New-Object Drawing.SolidBrush $this.BackColor
                } else {
                    $br = New-Object Drawing.SolidBrush $(if ($this.Tag.hover) { [Drawing.Color]::FromArgb(62, 45, 100) } else { $fieldDark })
                }
                $g.FillRectangle($br, $rect); $br.Dispose()
                if ($on -and $this.Tag.hover) { $g.FillRectangle((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(36, 255, 255, 255))), $rect) }
                $fgc = if (-not $this.Enabled) { [Drawing.Color]::FromArgb(120, 110, 140) } else { [Drawing.Color]::White }
                [Windows.Forms.TextRenderer]::DrawText($g, $this.Text.Replace('&&', '&'), $this.Font, $rect, $fgc, [Windows.Forms.TextFormatFlags]'HorizontalCenter, VerticalCenter, SingleLine, NoPrefix')
            })
        }
        if ($b.HasChildren) { Set-ButtonLook $b }
    }
}
Set-ButtonLook $form

# Fields: borderless text in a rounded well.
function Set-FieldLook($parent) {
    foreach ($t in @($parent.Controls)) {
        if ($t -is [Windows.Forms.TextBox]) {
            $well = New-Object Windows.Forms.Panel
            $well.Location = New-Object Drawing.Point $t.Left, ($t.Top - 2); $well.Size = New-Object Drawing.Size $t.Width, 30
            $well.BackColor = $fieldDark
            $p = $t.Parent; $p.Controls.Add($well); $well.BringToFront()
            $p.Controls.Remove($t); $well.Controls.Add($t)
            $t.BorderStyle = 'None'; $t.BackColor = $fieldDark; $t.Location = '9,6'; $t.Width = $well.Width - 18
            Set-Round $well 8
            $t.Add_EnabledChanged({ $this.Parent.Visible = $true })
        } elseif ($t.HasChildren -and -not ($t -is [Windows.Forms.TextBox])) { Set-FieldLook $t }
    }
}
Set-FieldLook $form
$lstSt.BackColor = $fieldDark; Set-Round $lstSt 8
# The list and the console picker draw their rows: the chosen one in a sunset gradient.
$lstSt.DrawMode = 'OwnerDrawFixed'; $lstSt.ItemHeight = 24
$lstSt.Add_DrawItem({
    if ($_.Index -lt 0) { return }
    $g = $_.Graphics; $r = $_.Bounds
    $sel = ($_.State -band [Windows.Forms.DrawItemState]::Selected) -ne 0
    if ($sel) { $g.FillRectangle((New-Object Drawing.SolidBrush $stBlue), $r) }
    else { $g.FillRectangle((New-Object Drawing.SolidBrush $fieldDark), $r) }
    $num = "$($_.Index + 1)"
    [Windows.Forms.TextRenderer]::DrawText($g, $num, $fontCondSmall, (New-Object Drawing.Rectangle ($r.X + 6), $r.Y, 18, $r.Height), $(if ($sel) { [Drawing.Color]::White } else { [Drawing.Color]::FromArgb(150, 135, 170) }), [Windows.Forms.TextFormatFlags]'VerticalCenter, SingleLine')
    [Windows.Forms.TextRenderer]::DrawText($g, "$($this.Items[$_.Index])", $fontUi, (New-Object Drawing.Rectangle ($r.X + 24), $r.Y, ($r.Width - 28), $r.Height), [Drawing.Color]::White, [Windows.Forms.TextFormatFlags]'VerticalCenter, SingleLine, EndEllipsis, NoPrefix')
})
$which.DrawMode = 'OwnerDrawFixed'
$which.Add_DrawItem({
    if ($_.Index -lt 0) { return }
    $g = $_.Graphics; $r = $_.Bounds
    $hot = ($_.State -band [Windows.Forms.DrawItemState]::Selected) -ne 0 -and ($_.State -band [Windows.Forms.DrawItemState]::ComboBoxEdit) -eq 0
    $g.FillRectangle((New-Object Drawing.SolidBrush $(if ($hot) { $stBlue } else { $fieldDark })), $r)
    [Windows.Forms.TextRenderer]::DrawText($g, "$($this.Items[$_.Index])", $fontUi, (New-Object Drawing.Rectangle ($r.X + 4), $r.Y, $r.Width, $r.Height), [Drawing.Color]::White, [Windows.Forms.TextFormatFlags]'VerticalCenter, SingleLine')
})
$picLogo.BackColor = $fieldDark
$btnLogo.Text = [string][char]0x2026; $btnLogo.Font = $fontCond
$which.BackColor = $fieldDark

# The volume: a slider of its own over the (hidden) TrackBar that keeps the value.
$slider = New-Object Windows.Forms.PictureBox
$slider.Location = New-Object Drawing.Point ($vol.Left + 6), ($vol.Top + 4); $slider.Size = New-Object Drawing.Size ($vol.Width - 12), 26
$slider.BackColor = $form.BackColor; $slider.Cursor = [Windows.Forms.Cursors]::Hand
$vol.Visible = $false
$form.Controls.Add($slider)
$slider.Add_Paint({
    $g = $_.Graphics; $g.SmoothingMode = 'AntiAlias'
    $w = $this.Width; $h = $this.Height; $r = 9
    $frac = ($vol.Value - $vol.Minimum) / [double]($vol.Maximum - $vol.Minimum)
    $x = [float]($r + $frac * ($w - 2 * $r))
    $g.FillRectangle((New-Object Drawing.SolidBrush $fieldDark), $r, ($h / 2 - 3), $w - 2 * $r, 6)
    if ($x -gt $r) {
        $fill = New-Object Drawing.SolidBrush $btnPlay.BackColor
        $g.FillRectangle($fill, [float]$r, [float]($h / 2 - 3), [float]($x - $r), [float]6)
    }
    $g.FillEllipse([Drawing.Brushes]::White, $x - $r, $h / 2 - $r, 2 * $r, 2 * $r)
})
function Set-FromMouse([int]$mx) {
    $r = 9; $frac = ($mx - $r) / [double]($slider.Width - 2 * $r)
    $v = $vol.Minimum + [Math]::Round([Math]::Max(0, [Math]::Min(1, $frac)) * ($vol.Maximum - $vol.Minimum) / 5) * 5
    $vol.Value = [int][Math]::Max($vol.Minimum, [Math]::Min($vol.Maximum, $v))
}
$slider.Add_MouseDown({ Set-FromMouse $_.X })
$slider.Add_MouseMove({ if ($_.Button -eq 'Left') { Set-FromMouse $_.X } })
$vol.Add_ValueChanged({ $slider.Invalidate() })
$btnPlay.Add_BackColorChanged({ $slider.Invalidate() })
$volLabel.Font = $fontCond; $volLabel.ForeColor = [Drawing.Color]::White

# A dark title bar in the sky's colour (Windows 10 20H1+ / 11; elsewhere it stays as it was).
if (-not ('CarRadio.Dwm' -as [type])) { Add-Type -Namespace CarRadio -Name Dwm -MemberDefinition '[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(System.IntPtr h, int a, ref int v, int n);' }
function Set-TitleBar($h) {
    try {
        $one = 1; [void][CarRadio.Dwm]::DwmSetWindowAttribute($h, 20, [ref]$one, 4)
        $cap = 0x00300916; [void][CarRadio.Dwm]::DwmSetWindowAttribute($h, 35, [ref]$cap, 4)   # BGR of the sky's top
    } catch { }
}
if ($form.IsHandleCreated) { Set-TitleBar $form.Handle } else { $form.Add_HandleCreated({ Set-TitleBar $this.Handle }) }

# --- tests ------------------------------------------------------------------------------
if ($UninstallNow) { $left = Remove-CarRadio; "left: $($left -join ', ')"; return }
if ($Shot) {
    if ($SetSource) { Show-Source $SetSource; Show-Plays $script:plays }
    # Stream: links separated by | become stations.
    if ($SetLink) { switch ($script:source) { 'spotify' { $boxSp.Text = $SetLink } 'stream' { $script:stations.Clear(); foreach ($l in $SetLink.Split('|')) { [void]$script:stations.Add([pscustomobject]@{ name = ''; url = $l; logo = '' }) }; Show-Stations 0 } default { $boxYt.Text = $SetLink } } }
    $form.Add_Shown({
        if ($SaveNow) { [void](Save-Settings) }
        $form.Refresh(); Start-Sleep -Milliseconds 300
        $bmp = New-Object Drawing.Bitmap $form.Width, $form.Height
        $form.DrawToBitmap($bmp, (New-Object Drawing.Rectangle 0, 0, $form.Width, $form.Height))
        $bmp.Save($Shot); $bmp.Dispose()
        $form.Close()
    })
}

[void]$form.ShowDialog()
